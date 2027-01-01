extends RefCounted
# One shared position scorer per battle. Inference sees only live contacts
# already reported by that side, never whether this squad has been spotted.
const Squad=preload("res://sim/squad.gd")
const TRIAL:="res://assets/siting_trial.json"
const SHAPE:=[24,12,8,1]
const Ballistics=preload("res://sim/ballistics.gd")
var layers:=[]
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var out:=PackedFloat32Array([0.])
var strength:=0.
var landing_only:=false
var guard_spacing:=false
var observer # Optional training collector, never set by the client.
var calls:=0
var changed:=0
var enabled:=[true,true]

func _init():
	h.resize(SHAPE[1])
	z.resize(SHAPE[2])
	if "--siting-trial" in OS.get_cmdline_user_args() and not load_model(TRIAL):
		push_warning("Invalid position policy. Keeping the local planner.")

func load_model(path:String) -> bool:
	if not FileAccess.file_exists(path): return false
	var cfg=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not cfg is Dictionary or cfg.get("schema")!="siting1": return false
	var stack=cfg.get("layers")
	if not stack is Array or stack.size()!=3: return false
	var params:=[]
	for i in 3:
		if not stack[i] is Dictionary: return false
		for key in ["w","b"]:
			var a=stack[i].get(key)
			if not a is Array or a.size()!=SHAPE[i+1]*(SHAPE[i] if key=="w" else 1): return false
			for v in a:
				if not (v is int or v is float) or not is_finite(v) or absf(v)>100: return false
			params.append(PackedFloat32Array(a))
	var gain=cfg.get("strength")
	if not (gain is float or gain is int) or not is_finite(gain) or gain<0. or gain>2.: return false
	if cfg.get("scope","lane") not in ["lane","landing","reserved"]: return false
	layers=params
	guard_spacing=cfg.get("scope","lane")=="reserved"
	landing_only=guard_spacing or cfg.get("scope","lane")=="landing"
	strength=gain
	return true

func predict(brain,x:PackedFloat32Array) -> float:
	out=brain.evaluate(x,layers,h,z,out)
	return out[0]

# Route and firing-position planners can ask for the same two reports.
# The scope ends before the squad moves. Later squads must see any earlier
# movement, even in the same tick. Training probes outside this scope get
# their own live read.
var _review_id:=-1
var _reports

func begin_review(id:int):
	_review_id=id
	_reports=null

func end_review():
	_review_id=-1
	_reports=null

func contacts(b,u:Squad,for_path:=false) -> Array:
	if for_path and _review_id>=0 and u.id==_review_id:
		if _reports==null: _reports=_scan(b,u,true)
		return _reports
	return _scan(b,u,for_path)

# At most two lines of sight per option. Reuse the visible spatial index.
func _scan(b,u:Squad,for_path:bool) -> Array:
	if not for_path and (not enabled[u.team] or (observer==null and (layers.is_empty() or strength==0.))): return []
	var gun=b.weapons
	if gun.active.is_empty(): return []
	var p:Vector2=u.pos
	var radius:=maxf(176.,minf(320.,maxf(u.model.directRange,u.model.sight)+32.))
	var bins:Array=gun.bins[1-u.team]
	var left:=maxi(0,floori((p.x-radius)/gun.CELL))
	var right:=mini(gun.side,1+floori((p.x+radius)/gun.CELL))
	var first:Squad
	var second:Squad
	var now:int=b.time
	var side:int=gun.side
	var span:float=gun.CELL*.5+gun.ground_step
	var pitch:int=gun.CELL
	var a:=radius*radius
	var c:=a
	var lows:PackedInt32Array=gun.live_left[1-u.team]
	var highs:PackedInt32Array=gun.live_right[1-u.team]
	for y in range(maxi(0,floori((p.y-radius)/gun.CELL)),mini(gun.side,1+floori((p.y+radius)/gun.CELL))):
		for x in range(maxi(left,lows[y]),mini(right,highs[y])):
			var list:Array=bins[x+y*side]
			if list.size()>7:
				var dx:=maxf(0.,absf(p.x-(x+.5)*pitch)-span)
				var dy:=maxf(0.,absf(p.y-(y+.5)*pitch)-span)
				if dx*dx+dy*dy>c: continue
			for v:Squad in list:
				if v.seen<now or v.hp<=0 or v.aerial: continue
				var d:=p.distance_squared_to(v.pos)
				if d>=c: continue
				if d<a:
					second=first
					c=a
					first=v
					a=d
				else:
					second=v
					c=d
	var result:=[]
	for target:Squad in [first,second]:
		if not target: continue
		# Public unit type is known. Hidden ammunition and reloads are not.
		var interval:=Vector2(INF,0.)
		for w:Dictionary in target.model.weapons:
			if w.indirect or w.get("air_only",false) or w.vs[u.model.protection]<=.02: continue
			interval.x=minf(interval.x,w.min)
			interval.y=maxf(interval.y,w.range)
		var own:=[]
		for j in u.model.weapons.size():
			var w:Dictionary=u.model.weapons[j]
			if w.indirect or w.get("air_only",false) or not u.can_fire(w) or w.vs[target.model.protection]<=.02: continue
			if u.people.foot:
				var staffed:=false
				for m in u.people.health.size():
					if u.people.health[m]>0 and j in u.model.kits[m]:
						staffed=true
						break
				if not staffed: continue
			own.append(w)
		var report:=[target.pos,float(target.model.sight*b.map.visibility),interval,own]
		if for_path: report.append(target.model.protection)
		result.append(report)
	return result

# 6 role flags + health, supplies, incoming fire, woodland, buildings,
# occlusion, spot risk, threat, scouting, firing lane, usable range,
# relative distance, crowding, support, progress, supply link, order, speed.
func features(b,g,u,p:Vector2,intel:Array,neighbors:Array,progress:float) -> PackedFloat32Array:
	var tile:int=b.map.tiles[b.map.index(p)]
	var masked:=0.
	var risk:=0.
	var threat:=0.
	var scouting:=0.
	var lane:=0.
	var quality:=0.
	var distance:=1.
	for target in intel:
		var d:=p.distance_to(target[0])
		distance=minf(distance,d/maxf(1.,target[1]))
		if not b.map.clear(p,target[0],true):
			masked+=1.
			continue
		if d<=target[1]: risk+=1.
		if d>=target[2].x and d<=target[2].y: threat+=1.
		if d<=u.model.sight*b.map.visibility: scouting=1.
		for w in target[3]:
			if d<w.min or d>w.range: continue
			lane=1.
			quality=maxf(quality,Ballistics.accuracy(w,d)*Ballistics.power(w,d))
	var near:=INF
	for q in neighbors: near=minf(near,p.distance_squared_to(q))
	var crowd:=maxf(0.,1.-sqrt(near)/19.)
	var stock:float=u.cargo/maxf(1.,u.model.cargo) if u.role==5 else u.ammo_level()*.01
	var n:=maxi(1,intel.size())
	var x:=PackedFloat32Array([0,0,0,0,0,0,u.hp/u.model.hp,stock,float(u.response>=b.time),
		float(tile==2),float(tile==3),masked/n,risk/n,threat/n,scouting,lane,quality,distance,
		crowd,float(near>=100. and near<=42.*42.),progress,float(b.front.linked[u.team][b.front.cell(p)]),
		float(g.mode==b.COLUMN),minf(1.,u.speed[tile]/1.5)])
	x[u.role]=1.
	return x

func choose(brain,b,u,points:Array,inputs:Array,prior:Array) -> Vector2:
	var best:=0
	var original:=0
	var top:=-INF
	for i in points.size():
		if prior[i]>prior[original]: original=i
		var s:float=prior[i]
		if not layers.is_empty(): s+=strength*clampf(predict(brain,inputs[i]),-2.5,2.5)
		if s>top:
			top=s
			best=i
	if observer!=null: best=observer.sample(b,u,inputs,prior,best)
	calls+=1
	if best!=original: changed+=1
	return points[best]
# A single adjustment on the final straight leg. Preserve the capture
# footprint, dry land, leg index and ordered hex even beside a bridge.
func settle(brain,b,g,u,neighbors:Array):
	if u.site_chosen or u.leg!=u.goals.size()-1: return
	if not u.route.is_empty() and u.waypoint<u.route.size()-1: return
	var mark:Vector2=u.goals[-1]
	var distance:float=u.pos.distance_to(mark)
	if distance<3. or distance>36. or not b.map.traversable(u.pos,mark): return
	var intel:=contacts(b,u)
	if intel.is_empty(): return
	u.site_chosen=true
	var hex=b.map.hex
	var cell:int=hex.cell(mark)
	var center:Vector2=hex.point(cell)
	var points:=[mark]
	# Include intended positions so two approaching squads don't independently
	# choose the same piece of cover. A moving friendly can still pass through.
	var occupancy:=neighbors.duplicate()
	if guard_spacing:
		for ally in g.units:
			if ally==u or ally.hp<=0 or ally.state!=0 or ally.aerial or ally.goals.is_empty(): continue
			if mark.distance_squared_to(ally.goals[-1])<38.*38.: occupancy.append(ally.goals[-1])
	var inputs:=[features(b,g,u,mark,intel,occupancy,1.)]
	var prior:=[0.]
	var capture:=[]
	for index in b.points.size():
		if b.point_masks[index] and b.sectors.contains(index,mark-b.points[index]): capture.append(index)
	for i in 7:
		var p:=center if i==0 else center+Vector2.from_angle((i-1)*PI/3.)*6.7
		if p.x<1 or p.y<1 or p.x>b.map.extent-1 or p.y>b.map.extent-1: continue
		if hex.cell(p)!=cell or p.distance_squared_to(mark)<4. or not b.map.traversable(u.pos,p): continue
		var valid:=true
		for index in capture:
			if not b.sectors.contains(index,p-b.points[index]):
				valid=false
				break
		if not valid: continue
		var x:=features(b,g,u,p,intel,occupancy,clampf(1.-p.distance_to(mark)/36.,0.,1.))
		if x[18]>maxf(.64,inputs[0][18]) or x[21]<inputs[0][21]: continue
		if guard_spacing:
			# Never sacrifice an already safe interval, coverage or arrival
			# time to shuffle between two equivalent open positions.
			var original:PackedFloat32Array=inputs[0]
			if x[18]>maxf(.18,original[18]) or x[18]>.36: continue
			if x[9]+x[10]<original[9]+original[10] or p.distance_to(mark)>10.: continue
			if x[12]>original[12] or x[13]>original[13]: continue
			var gain:bool=x[9]+x[10]>original[9]+original[10] or x[12]<original[12] or x[13]<original[13]
			gain=gain or (u.role<3 and x[15]>original[15]) or (u.role==3 and x[14]>original[14])
			if not gain and x[18]+.2>=original[18]: continue
		# Preserve an effective line of fire and a scout's current observation.
		if u.role<3 and inputs[0][15]>x[15]: continue
		if u.role==3 and inputs[0][14]>x[14]: continue
		points.append(p)
		inputs.append(x)
		prior.append(-.018*p.distance_to(mark)-.025*maxf(0.,u.pos.distance_to(p)-distance))
	if points.size()<2: return
	var selected:=choose(brain,b,u,points,inputs,prior)
	if selected==mark: return
	u.goals[-1]=selected
	u.route=PackedVector2Array([selected])
	u.waypoint=0
