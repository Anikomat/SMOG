extends RefCounted
# Continuous preferences, shared by every member of a squad. The local
# planner may insert a bend, never replace the order or its final hex.
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const Approach=preload("res://sim/approach.gd")
const SIDES:=[0.,1.,-1.,.52,-.52]
const PATH:="res://assets/doctrine.json"
const SIZE:=[20,16,12,11]
var weights:=[]
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var calls:=[0,0,0,0,0,0]
var lanes:=0
var concentrations:=0
var packed_lane:=preload("res://sim/compute.gd").enabled and ClassDB.class_has_method(&"SmogKernel",&"lane_choice")

func load_model(path:=PATH) -> bool:
	if not FileAccess.file_exists(path): return false
	var model=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not model is Dictionary or model.get("schema")!="posture1": return false
	var stack=model.get("layers")
	if not stack is Array or stack.size()!=3: return false
	var params:=[]
	for i in 3:
		if not stack[i] is Dictionary: return false
		for key in ["w","b"]:
			var row=stack[i].get(key)
			if not row is Array or row.size()!=SIZE[i+1]*(SIZE[i] if key=="w" else 1): return false
			for n in row:
				if not (n is float or n is int) or not is_finite(n) or absf(n)>100: return false
			params.append(PackedFloat32Array(row))
	weights=params
	h.resize(16)
	z.resize(12)
	return true

func plan(brain,b,g,unit,contact:bool,focus:Vector2):
	var u:Squad=unit
	var map:Terrain=b.map
	var k:=u.role
	var tile:=map.tiles[map.index(u.pos)]
	var leader:=Vector2.INF
	var nearest:=90.*90.
	var crowd:=0.
	var neighbors:=[]
	for v:Squad in g.units:
		if v==u or v.embarked() or v.hp<=0 or v.state!=0: continue
		var d:float=u.pos.distance_squared_to(v.pos)
		if d<2500.:
			neighbors.append(v.pos)
			if d<324.: crowd+=.24
		if v.role==0 and d<nearest:
			nearest=d
			leader=v.pos
	var terrain:=0.
	var road:=0.
	var direction:=Vector2.RIGHT.rotated(u.face)
	var travelling:bool=g.mode in [b.ADVANCE,b.COLUMN] and u.leg<u.goals.size()
	if travelling: direction=u.pos.direction_to(u.goals[u.leg])
	for i in range(1,5):
		var t:=map.tiles[map.index(u.pos+direction*(i*9.))]
		if t>=2 and t<=5: terrain+=.25
		if t==1 or t==6: road+=.25
	var dist:=minf(1.,u.pos.distance_to(focus)/maxf(1,u.model.range)) if contact else 1.
	var x:=PackedFloat32Array([0,0,0,0,0,0,u.hp/u.model.hp,u.ammo_level()*.01,float(g.mode==b.COLUMN),
		float(contact),float(u.response>=b.time),float(tile in [2,3]),float(u.isolated),minf(1.,crowd),
		1.-sqrt(nearest)/90.,b.heat,dist,road,terrain,float(g.mode==b.MOVE or (k==4 and b.fire_zone(b.groups[u.group].account).z>0))])
	x[k]=1
	var values:PackedFloat32Array=u.posture
	values.resize(11)
	values=brain.evaluate(x,weights,h,z,values)
	for i in 11: values[i]=clampf(values[i],0.,1.)
	# Intent shifts local spacing/cover preferences, never the player's
	# endpoint, the road graph or the set of legal firing positions.
	if u.intent_shape!=1:
		values[0]=lerpf(values[0],float(u.intent_shape)*.5,.60)
	if u.intent_pace==0: values[1]=lerpf(values[1],1.,.35)
	u.posture=values
	calls[k]+=1
	u.approach_speed=1.
	if u.deploying(): return
	# A local firing route must hand control back to this same segment.
	if u.fire_site and not u.people.foot: return
	if not travelling:
		if brain.approach.secure[u.team]: brain.approach.edge(brain,b,g,u,neighbors)
		return
	# The posture net sets a sustained approach speed. Only a laid, loaded
	# weapon may request a full firing stop through FirePace.
	if k in [1,2] and g.mode==b.ADVANCE and contact and u.engaged_until>=b.time and dist<.8 and b.map.clear(u.pos,focus,true):
		u.approach_speed=1.-.38*values[6]
	if brain.approach.observer!=null and brain.approach.plan(brain,b,g,u,neighbors): return
	if u.pos.distance_squared_to(u.goals[u.leg])<42.*42.:
		if brain.siting.landing_only and brain.siting.enabled[u.team]:
			brain.siting.settle(brain,b,g,u,neighbors)
		return
	# Keep hex-planned bottlenecks intact. Never delete a necessary bridge
	# or cut across the bank. Adjust a long open segment just once.
	if not u.route.is_empty() and u.waypoint<u.route.size()-1: return
	var end:Vector2=u.goals[u.leg]
	if not map.traversable(u.pos,end): return
	var fwd:Vector2=u.pos.direction_to(end)
	var lateral:=fwd.orthogonal()
	var reach:=minf(34.,u.pos.distance_to(end)*.52)
	var width:=minf(reach*.62,6.+values[9]*17.)
	if u.intent_shape==0: width*=.55
	if u.intent_shape==2: width=minf(reach*.72,width*1.25)
	if g.mode==b.COLUMN: width=minf(width,6.)
	var base:Vector2=u.pos+fwd*reach
	var best:Vector2=base
	var top:=-INF
	var intel:Array=[] if brain.siting.landing_only else brain.siting.contacts(b,u)
	var options:=[]
	var inputs:=[]
	var prior:=[]
	var preferred:float=(1 if u.id%2 else -1)*[0.,.55,1.][u.shape]
	var points:=PackedVector2Array()
	for side:float in SIDES:
		points.append((base+lateral*width*side).clampf(1,map.extent-1))
	var mask:=-1
	var pick:=-1
	if map.native:
		var target:=PackedFloat64Array([focus.x,focus.y]) if contact else PackedFloat64Array()
		var boxes:=map.structures
		# Training and the optional secondary scorer need every candidate.
		# Ordinary play only needs the best legal bend.
		if packed_lane and brain.native and intel.is_empty() and points[0]==base and (boxes.bins.is_empty() or not boxes.rows.is_empty()):
			var q:=PackedFloat64Array([preferred,u.intent_pace,u.intent_shape,k,u.team,int(u.people.foot),b.front.width])
			q.append_array(PackedFloat64Array(SIDES))
			pick=ClassDB.class_call_static(&"SmogKernel",&"lane_choice",u.pos,end,points,target,u.speed,
				float(map.extent-1),map.steep,map.shelter,boxes.FOOT,map.width,map.pitch,map.has_relief,
				map.planes,map.relief_area,map.tiles,map.obscurity,map.smoke,boxes.stride,boxes.BIN,
				boxes.rows,boxes.bounds_data,boxes.standing,q,values,PackedVector2Array(neighbors),leader,
				b.front.zones,b.front.PERIOD,map.debris)
		if pick<0: mask=Approach.route_mask(map,u,end,points,target)
		else: best=points[pick]
	for i in (points.size() if pick<0 else 0):
		var p:=points[i]
		if mask>=0:
			if not (mask&(1<<i)): continue
		elif not map.traversable(u.pos,p) or not map.traversable(p,end): continue
		var side:float=SIDES[i]
		var cell:=map.index(p)
		var t:=map.tiles[cell]
		var score:float=-absf(side)*.26-.16*absf(side-preferred)
		if u.intent_pace==2: score-=absf(side)*.35
		if u.intent_shape==0: score-=absf(side)*.32
		if map.cover_at(cell)>=.34: score+=values[1]-.25
		score-=map.debris[cell]*(.15 if u.people.foot else 1.05)
		if t in [1,6]: score+=values[2]*.63
		if t==4: score-=.65
		if b.front.zones[b.front.cell(p)]==2-u.team: score-=values[4]*1.4
		if leader.is_finite() and k in [1,2]:
			score-=absf(leader.distance_to(p)-26.)*.032*values[3]
		for q:Vector2 in neighbors:
			var gap:=25. if u.intent_shape==2 else (13. if u.intent_shape==0 else 18.)
			score-=maxf(0.,1.-p.distance_to(q)/gap)*(1.+values[0])
		if contact:
			var clear:=bool(mask&(256<<i)) if mask>=0 else map.clear(p,focus,true)
			if clear: score+=values[10] if k<4 else -values[4]
			if k>=4: score+=clampf((p.distance_to(focus)-base.distance_to(focus))*.08,-1.,1.)*values[5]
		if not intel.is_empty():
			var progress:=clampf((u.pos.distance_to(end)-p.distance_to(end))/maxf(1.,u.pos.distance_to(p)),0.,1.)
			options.append(p)
			prior.append(score)
			inputs.append(brain.siting.features(b,g,u,p,intel,neighbors,progress))
		if score>top:
			top=score
			best=p
	if options.size()>1: best=brain.siting.choose(brain,b,u,options,inputs,prior)
	# Compare the existing posture network's preferred path with alternatives.
	# A low-confidence prediction leaves that path entirely intact.
	if brain.approach.enabled[u.team] and brain.approach.observer==null and brain.approach.plan(brain,b,g,u,neighbors,best): return
	if best.distance_squared_to(base)>1.:
		u.route=PackedVector2Array([best,end])
		u.waypoint=0
		lanes+=1

# Score a short list of observed targets using the weapon spatial index.
# The blast is resolved independently at the actual scattered impact point.
func concentration(b,u,v,w:Dictionary) -> float:
	var gun=b.weapons
	var r:float=w.blast
	var at:Vector2=v.pos
	var count:=0.
	var buckets:Array=gun.bins[1-u.team]
	for y in range(maxi(0,floori((at.y-r)/gun.CELL)),mini(gun.side,1+floori((at.y+r)/gun.CELL))):
		for x in range(maxi(0,floori((at.x-r)/gun.CELL)),mini(gun.side,1+floori((at.x+r)/gun.CELL))):
			for other in buckets[x+y*gun.side]:
				if other==v or other.hp<=0 or other.seen<b.time: continue
				var d:float=at.distance_squared_to(other.pos)
				if d<r*r: count+=(1.-d/(r*r))*w.vs[other.model.protection]
				if count>4: return 4.
	return count
