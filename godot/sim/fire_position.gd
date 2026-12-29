extends RefCounted
const Pace=preload("res://sim/pace.gd")
# One additional movement within the current leg. Candidates are evaluated
# against continuing the existing path. Only public contacts can be used.
const Squad=preload("res://sim/squad.gd")
const Relay=preload("res://sim/relay.gd")
const Stability=preload("res://sim/stability.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const Armour=preload("res://sim/armour.gd")
const PATH:="res://assets/firing_positions.json"
const SHAPE:=[44,16,8,1]
const FEATURES:=[
	"mg_team","at_team","ifv","tank","scout","mg","auto","main","launcher","stop","column",
	"pitch","yaw","retention","target_speed","accuracy","range","health","returning_fire",
	"reload","eta","steer","rejoin","lay","ready_gap","open","original_open","choice_open",
	"original_lane","choice_lane","cover","original_cover","choice_cover","original_shelter",
	"choice_shelter","original_stability","choice_stability","progress","travel","crowd",
	"option_range","before_fire","after_fire","ammunition"]
var enabled:=[false,false]
var layers:=[]
var margin:=PackedFloat32Array()
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var value:=PackedFloat32Array([0.])
var run:=""
var calls:=[0,0]
var considered:=[0,0]
var orders:=[[0,0,0,0,0],[0,0,0,0,0]]
var rolling:=[0,0]
var lost:=[0,0]

func _init():
	h.resize(SHAPE[1])
	z.resize(SHAPE[2])
	var args:=OS.get_cmdline_user_args()
	if "--no-fire-sites" in args or "--siting-trial" in args: return
	if FileAccess.file_exists(PATH):
		if load_model(PATH): enabled=[true,true]
		else: push_warning("Invalid firing position model. Continuing ordered movements.")

func load_model(path:String) -> bool:
	if not FileAccess.file_exists(path): return false
	var cfg=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not cfg is Dictionary or cfg.get("schema")!="fire_site1" or cfg.get("features")!=FEATURES: return false
	var shape=cfg.get("shape")
	var gates=cfg.get("margins")
	var stack=cfg.get("layers")
	if not shape is Array or shape.size()!=SHAPE.size() or not gates is Array or gates.size()!=8: return false
	if not stack is Array or stack.size()!=3: return false
	for i in SHAPE.size():
		if shape[i]!=SHAPE[i]: return false
	for gate in gates:
		if not (gate is int or gate is float) or not is_finite(gate) or gate<0. or gate>2.: return false
	var weights:=[]
	for i in 3:
		if not stack[i] is Dictionary: return false
		for k in ["w","b"]:
			var row=stack[i].get(k)
			if not row is Array or row.size()!=SHAPE[i+1]*(SHAPE[i] if k=="w" else 1): return false
			for n in row:
				if not (n is int or n is float) or not is_finite(n) or absf(n)>100.: return false
			weights.append(PackedFloat32Array(row))
	layers=weights
	margin=PackedFloat32Array(gates)
	run=str(cfg.get("run",""))
	return true

func predict(brain,x:PackedFloat32Array) -> float:
	brain.dense(x,h,layers[0],layers[1])
	brain.dense(h,z,layers[2],layers[3])
	brain.dense(z,value,layers[4],layers[5],true)
	return value[0]

static func role(u:Squad,w:Dictionary) -> int:
	return int(w.anti_tank) if u.people.foot else u.role+1

# Only an available, living operator can request a site. Use the actual
# weapon slot, including a dismounted operator's secondary equipment.
static func operator(b,u:Squad,v:Squad) -> Vector3i:
	var result:=Vector3i(-1,-1,0)
	var best:=0.
	var foot:=u.people.foot
	for i in u.model.weapons.size():
		var w:Dictionary=u.model.weapons[i]
		if w.indirect or w.get("air_only",false) or not u.can_fire(w) or w.vs[v.protection]<=.05: continue
		if w.anti_tank and (v.protection==5 or (v.role==3 and u.at_rounds<=1 and not (u.response>=b.time and v.id==u.source))): continue
		if foot and w.kind not in ["mg","rocket","missile"]: continue
		var j:=-1
		var wait:=13
		if foot:
			for seat in u.people.health.size():
				if u.people.health[seat]<=0: continue
				var channel:int=u.model.kits[seat].find(float(i))
				if channel<0 or u.people.fire_windows[seat].x>=b.time: continue
				var delay:=maxi(0,u.people.reload_at[seat*2+channel]-b.time)
				if delay<wait:
					j=seat
					wait=delay
			if j<0: continue
		else: wait=maxi(0,ceili(u.cooldown[i]/b.DT-.001))
		if wait>(7 if foot else 11): continue
		var p:Vector2=u.people.pos[j] if foot else u.pos
		var d:=p.distance_to(v.pos)
		if d>w.range+(10. if foot else 16.) or d<w.min: continue
		# Use the catalogue and the observed facing, never hidden panel counts.
		if not v.people.foot and w.kind in ["mg","hmg","auto"]:
			var plate:float=v.model.armour[Armour.face(v,p,false)]
			if Armour.penetration(w,d)<=.45*plate: continue
		var priority:float=w.damage*w.vs[v.protection]*(1.-.035*wait)
		if i==u.sight_slot and v.id==u.sight_id: priority*=1.2
		if priority>best:
			best=priority
			result=Vector3i(j,i,wait)
	return result

func plan(b,g,u:Squad,contact:bool,focus:Vector2):
	if u.fire_site or b.time<u.site_after or g.mode not in [b.ADVANCE,b.COLUMN] or u.leg>=u.goals.size(): return
	if u.role>3 or u.aerial or u.defence or u.avoid_until>b.time or u.covering_ally>=0 or u.hold_fire: return
	if u.fire_window.x>=b.time or b.weapons.active.is_empty(): return
	if u.people.foot:
		if g.mode!=b.ADVANCE or not u.people.relay: return
	elif u.waypoint>=u.route.size() or u.pos.distance_squared_to(u.route[u.waypoint])<144.: return
	u.site_after=b.time+9
	var v:Squad=u.locked.get_ref() if u.locked else null
	if not v or v.seen<b.time or v.hp<=0 or v.aerial: v=null
	if not v and contact: v=Relay.visible(b,u,focus)
	if not v:
		# A spotter can see a contact even when our initial firing ray is blocked.
		# Reuse the spatial index, without inspecting the opposing roster.
		if not contact and not u.people.foot and u.sight_tick>=b.time-5: return
		var reports:Array=b.tactics.siting.contacts(b,u,true)
		for report in reports:
			if report[3].is_empty(): continue
			var seen:Squad=Relay.visible(b,u,report[0],1.)
			if seen and operator(b,u,seen).y>=0:
				v=seen
				break
	if not v: return
	var op:=operator(b,u,v)
	if op.y<0: return
	var choices:=options(b,g,u,v,op)
	if choices.is_empty(): return
	considered[u.team]+=1
	var kind:=role(u,u.model.weapons[op.y])
	var pick:=select(b.tactics,choices,kind)
	calls[u.team]+=choices.size()
	if pick>=0: commit(b,u,v,op,choices[pick])

func select(brain,choices:Array,kind:int) -> int:
	var best:=0.
	var pick:=-1
	for i in choices.size():
		var score:=predict(brain,choices[i][2])-margin[kind if choices[i][1] else kind+3]
		if score>best:
			best=score
			pick=i
	return pick

func commit(b,u:Squad,v:Squad,op:Vector3i,choice:Array):
	var stop:bool=choice[1]
	var limit:=clampi(ceili(choice[2][20]*12.)+6,6,17)
	u.fire_site=Squad.FireSite.new(b,u,v,choice[0],op.x,op.y,stop,limit)
	u.site_after=b.time+(15 if op.x>=0 else 21)
	orders[u.team][role(u,u.model.weapons[op.y])]+=1
	if not stop: rolling[u.team]+=1

func review(b,g,u:Squad):
	if not enabled[u.team] or not u.fire_site.valid(b,g,u):
		lost[u.team]+=int(u.fire_site.arrived<0)
		u.fire_site=null
	elif u.fire_site.wait_from>=0 and u.fire_site.member<0 and u.fire_site.arrived<0:
		u.fire_site.settle(b,u)

# Evaluate an ordered movement and a short alternative on the same grid.
# XYZ track: open muzzle at the mark, usable fraction on the way, shelter.
# W is precision retained during motion, before any stop.
static func path_sample(b,u:Squad,w:Dictionary,a:Vector2,p:Vector2,target:Vector2,steer:float) -> Vector4:
	var mid:=a.lerp(p,.5)
	var d:=p.distance_to(target)
	var clear:bool=d<=w.range and d>=w.min and b.map.clear(p,target,true)
	var across:=mid.distance_to(target)
	var earlier:bool=across<=w.range and across>=w.min and b.map.clear(mid,target,true)
	var route_cell:int=b.map.index(mid)
	var end_cell:int=b.map.index(p)
	var cover:float=(b.map.cover_at(end_cell)+b.map.cover_at(route_cell))*.5
	var ratio:=0.
	if u.people.foot:
		var pace:=minf(1.48,Pace.foot_step(b,u,mid)/u.model.step_speed)
		ratio=Stability.retention(w,Vector4(pace,pace,0.,0.),d)
	else:
		var delay:=u.crew_delay()
		var yaw:=minf(1.,steer*.22)
		var speed:float=u.speed[b.map.tiles[route_cell]]/delay
		var rough:=Stability.cell_roughness(b.map,route_cell)
		ratio=Stability.retention(w,Vector4(speed,speed*rough,yaw,0.),d)
		# On a uniform surface both samples have identical motion loads.
		if route_cell!=end_cell:
			var last:float=u.speed[b.map.tiles[end_cell]]/delay
			var surface:=Stability.cell_roughness(b.map,end_cell)
			if last!=speed or rough!=surface:
				ratio=(ratio+Stability.retention(w,Vector4(last,last*surface,yaw,0.),d))*.5
	return Vector4(float(clear),.5*(int(clear)+int(earlier)),cover,ratio)

static func crowding(g,u:Squad,op:Vector3i,p:Vector2) -> float:
	var near:=0.
	if op.x>=0:
		for j in u.people.health.size():
			if op.x==j or u.people.health[j]<=0: continue
			near=maxf(near,1.-p.distance_squared_to(u.people.pos[j])/42.)
			if u.people.shelter[j].is_finite(): near=maxf(near,1.-p.distance_squared_to(u.people.shelter[j])/42.)
			if near>.80: return near
		for q in u.people.nearby: near=maxf(near,1.-p.distance_squared_to(q)/49.)
	else:
		for other:Squad in g.units:
			if other==u or other.hp<=0 or other.state!=0 or other.aerial: continue
			near=maxf(near,1.-p.distance_squared_to(other.pos)/156.)
			if other.fire_site: near=maxf(near,1.-p.distance_squared_to(other.fire_site.point)/156.)
			if near>.80: return near
	return near

static func options(b,g,u:Squad,v:Squad,op:Vector3i) -> Array:
	var foot:=op.x>=0
	var w:Dictionary=u.model.weapons[op.y]
	var origin:=u.people.pos[op.x] if foot else u.pos
	var end:Vector2=u.goals[u.leg] if foot else u.route[u.waypoint]
	if b.map.tiles[b.map.index(origin)] in [5,6]: return []
	var length:=origin.distance_to(end)
	if length<10.: return []
	var aim:=v.pos
	if v.people.foot:
		# Use a real visible member, not a fictitious muzzle at the anchor.
		var near:=INF
		for j in v.people.health.size():
			if v.people.health[j]<=0: continue
			var dist:=origin.distance_squared_to(v.people.pos[j])
			if dist<near:
				aim=v.people.pos[j]
				near=dist
	var d:=origin.distance_to(aim)
	var column:bool=g.mode==b.COLUMN
	var forward:=origin.direction_to(end)
	var step:float=Pace.foot_step(b,u,origin) if foot else u.model.step_speed/u.crew_delay()
	# Keep the whole detour inside the operator's eight-tick travel budget.
	var reach:=minf(length*.54,minf(step*5.,10.) if foot else clampf(step*9.,5.5,19.))
	var line:=origin+forward*reach
	var lateral:=forward.orthogonal()*minf(reach*(.8 if foot else .48),2.5 if column else 7.)
	var reference:=line
	if foot:
		var existing:=u.people.shelter[op.x]
		if not existing.is_finite(): existing=u.people.spot(b.map,u,op.x)
		reference=origin.move_toward(existing,reach)
	var heading:=float(u.people.facing[op.x]) if foot else u.heading
	var slew:float=u.model.hull_step if foot else maxf(.01,u.model.ring_step/u.crew_delay())
	var yaw:float=u.model.hull_step if foot else maxf(.01,u.model.hull_step/u.crew_delay())
	var sight:=heading if foot else u.gun_yaw
	var before:=absf(angle_difference(heading,forward.angle()))/yaw
	var visible:bool=d<=w.range and d>=w.min and b.map.clear(origin,aim,true)
	var old:=path_sample(b,u,w,origin,reference,aim,before)
	var own_cover:float=b.map.cover_at(b.map.index(origin))
	var old_cover:float=b.map.cover_at(b.map.index(reference))
	var motion:=Stability.load_at(u,op.x)
	var retain:=Stability.retention(w,motion,d)
	var category:=role(u,w)
	var x:=PackedFloat32Array()
	x.resize(SHAPE[0])
	x[category]=1.
	x[8 if w.anti_tank else (6 if w.kind=="auto" else (7 if w.kind in ["light","cannon"] else 5))]=1.
	x[10]=float(column)
	x[11]=w.damping.x
	x[12]=w.damping.y
	x[13]=retain
	x[14]=(1.-Stability.target_factor(v,origin,aim))/.28
	x[15]=Ballistics.accuracy(w,d)
	x[16]=minf(d/w.range,1.3)
	x[17]=u.hp/u.model.hp
	x[18]=float(u.response>=b.time)
	x[19]=op.z/12.
	x[25]=float(visible)
	x[26]=old.x
	x[28]=old.y
	x[30]=own_cover
	x[31]=old_cover
	x[33]=old.z
	x[35]=old.w
	x[41]=old.x*old.w*Ballistics.accuracy(w,reference.distance_to(aim))
	x[43]=u.ammo_level()*.01
	var marks:=[line+lateral,line-lateral]
	# Small arcs require much less turret counter-rotation than the wide
	# alternatives. Keep both when there is a real change of surface or lane.
	if not foot and not column:
		var shallow:=forward.orthogonal()*minf(reach*.17,2.9)
		marks.append(line+shallow)
		marks.append(line-shallow)
	if not column:
		marks.append(origin+forward*reach*.56)
		if foot:
			var toward:=origin.direction_to(aim).orthogonal()*minf(5.,reach*.73)
			marks.append(origin+toward)
			marks.append(origin-toward)
		if visible and op.z<=3 and (own_cover>.3 or retain<.56): marks.append(origin)
	# Stay inside a capture circle when the route itself would stay inside.
	# The squad anchor represents infantry presence, not a single operator.
	var keep:=PackedVector2Array()
	var capture2:float=b.CAPTURE_RADIUS*b.CAPTURE_RADIUS
	if not foot:
		for objective:Vector2 in b.points:
			if origin.distance_squared_to(objective)<=capture2 and end.distance_squared_to(objective)<=capture2:
				keep.append(objective)
	var choices:=[]
	for point:Vector2 in marks:
		if point.x<2. or point.y<2. or point.x>b.map.extent-2 or point.y>b.map.extent-2: continue
		if not keep.is_empty():
			var outside:=false
			for objective in keep:
				if point.distance_squared_to(objective)>capture2: outside=true; break
			if outside: continue
		var cell:int=b.map.index(point)
		if b.map.tiles[cell] in [5,6] or b.map.debris[cell]>.84: continue
		if foot and point.distance_squared_to(u.pos)>14.*14.: continue
		if point!=origin and b.map.tiles[b.map.index(origin.lerp(point,.5))] in [5,6]: continue
		var length_to:=origin.distance_to(point)
		var steer:=absf(angle_difference(heading,origin.direction_to(point).angle()))/yaw if length_to>.1 else 0.
		var back:=0. if foot or length_to<.1 else absf(angle_difference(origin.direction_to(point).angle(),point.direction_to(end).angle()))/yaw
		if not foot and length_to>.1 and (steer>6. or back>7.): continue
		var eta:=length_to/step
		if not foot: eta=eta/maxf(.3,u.speed[b.map.tiles[b.map.index(origin.lerp(point,.5))]])+maxf(0.,steer-1.)
		if eta>(8. if foot else 13.) or (column and back>4.): continue
		var lay:=absf(angle_difference(sight,point.direction_to(aim).angle()))/slew
		if lay>15.: continue
		var cover:float=b.map.cover_at(cell)
		if cover+.2<old_cover: continue
		if not b.map.traversable(origin,point) or not b.map.traversable(point,u.pos if foot else end): continue
		# Reject crowded alternatives before tracing both firing rays.
		var crowd:=crowding(g,u,op,point)
		if crowd>.80: continue
		var state:=path_sample(b,u,w,origin,point,aim,steer)
		if state.x==0.: continue
		var progress:=(length-point.distance_to(end))/reach
		var improved:bool=state.x>old.x or state.y>old.y or cover>old_cover+.2
		var mobile:bool=not foot and progress>.75 and (improved or state.w>old.w+.02 or state.z>old.z+.18)
		# No cross-country swerves for negligible terrain changes. Columns
		# keep rolling and neither offer nor execute stationary placements.
		if column and not mobile: continue
		var stop:bool=not column and (improved or old.w<.72 or (foot and w.anti_tank))
		if not foot and progress>.75 and state.w>.58 and state.x==old.x: stop=false
		if not stop and not mobile: continue
		if cover+.2<own_cover and visible and not mobile: continue
		if state.z+.1<old.z and state.y<=old.y: continue
		if stop and op.z-eta>4.: stop=false
		if not mobile and not stop: continue
		x[20]=eta/12.
		x[21]=minf(1.,steer/8.)
		x[22]=minf(1.,back/8.)
		x[23]=minf(1.,lay/12.)
		x[24]=clampf((op.z-eta)/10.,-1.,1.)
		x[27]=state.x
		x[29]=state.y
		x[32]=cover
		x[34]=state.z
		x[36]=state.w
		x[37]=progress
		x[38]=length_to/20.
		x[39]=crowd
		x[40]=point.distance_to(aim)/w.range
		for plant in ([false,true] if stop and mobile else [stop]):
			x[9]=float(plant)
			x[42]=Ballistics.accuracy(w,point.distance_to(aim))*(1. if plant else state.w)
			choices.append([point,plant,x.duplicate()])
	return choices
