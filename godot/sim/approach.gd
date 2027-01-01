extends RefCounted
# Short, reversible choices inside the current route segment. One model for
# all six roles. Never change a route's destination, ordered leg or bridge.
const Group=preload("res://sim/battlegroup.gd")
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const Relay=preload("res://sim/relay.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const PATH:="res://assets/approach.json"
const SHAPE:=[32,16,12,4]
var relay:=[true,true]
var relay_kits:={}
var enabled:=[false,false]
var escort:=[false,false]
var secure:=[false,false]
var screens:=0
var shifted:=0
var gain:=1.
var observer # Optional paired rollout sampler. Unset in a game.
var scans:=0
var choices:=0
var bends:=0
var layers:=[]
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var forecast:=PackedFloat32Array()

func _init():
	h.resize(SHAPE[1])
	z.resize(SHAPE[2])
	forecast.resize(SHAPE[3])
	# Historical arrival experiment stays isolated for A/B comparisons.
	if "--siting-trial" in OS.get_cmdline_user_args():
		configure("base")
	else:
		escort=[true,true]
		secure=[true,true]
		if load_model(PATH): enabled=[true,true]
		else: push_warning("Approach model unavailable. Keeping the formation planner.")

func configure(variant:String,model_path:=""):
	relay=[variant in ["relay","full","screen","secure","joint"],variant in ["relay","full","screen","secure","joint"]]
	escort=[variant in ["screen","joint"],variant in ["screen","joint"]]
	secure=[variant in ["secure","joint"],variant in ["secure","joint"]]
	enabled=[false,false]
	if variant in ["route","full","screen","secure","joint"]:
		if not load_model(model_path if model_path!="" else PATH): push_error("Missing approach forecast")
		else: enabled=[true,true]

func load_model(path:String) -> bool:
	if not FileAccess.file_exists(path): return false
	var cfg=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not cfg is Dictionary or cfg.get("schema")!="approach1": return false
	var stack=cfg.get("layers")
	if not stack is Array or stack.size()!=3: return false
	var params:=[]
	for i in 3:
		if not stack[i] is Dictionary: return false
		for key in ["w","b"]:
			var row=stack[i].get(key)
			if not row is Array or row.size()!=SHAPE[i+1]*(SHAPE[i] if key=="w" else 1): return false
			for n in row:
				if not (n is int or n is float) or not is_finite(n) or absf(n)>100: return false
			params.append(PackedFloat32Array(row))
	var weight=cfg.get("gain")
	if not (weight is int or weight is float) or not is_finite(weight) or weight<0. or weight>3.: return false
	gain=weight
	layers=params
	return true

func predict(brain,x:PackedFloat32Array) -> PackedFloat32Array:
	forecast=brain.evaluate(x,layers,h,z,forecast)
	return forecast

func audit() -> Dictionary:
	return {"route_scans":scans,"route_choices":choices,"bends":bends,"screens":screens,"shifted":shifted}

# Neighbours count as support only if a living, loaded operator has a
# compatible direct weapon, an open firing lane and a reachable target.
static func supports(b,v:Squad,report:Array) -> bool:
	var d:float=v.pos.distance_to(report[0])
	for i in v.model.weapons.size():
		var w:Dictionary=v.model.weapons[i]
		if w.indirect or w.get("air_only",false) or w.vs[report[4]]<=.02 or not v.can_fire(w): continue
		if d>w.range or d<w.min: continue
		if v.people.foot:
			var available:=false
			for j in v.people.health.size():
				if v.people.health[j]<=0: continue
				var slot:int=v.model.kits[j].find(float(i))
				if slot<0 or (v.people.reload_at[2*j+slot]>b.time+2 and b.time-v.people.last_shot[j]>2): continue
				available=true
				break
			if not available: continue
		elif v.cooldown[i]>.4 and b.time-v.last_shot>2: continue
		return b.map.clear(v.pos,report[0],true)
	return false

func friends(b,g,u:Squad,intel:Array) -> PackedVector2Array:
	var result:=PackedVector2Array()
	for v:Squad in g.units:
		if v==u or v.state!=0 or v.hp<=0 or v.aerial or v.role>=4: continue
		if v.pos.distance_squared_to(u.pos)>88.*88.: continue
		if v.hold_fire and b.time<v.next_plan-3: continue
		for report in intel:
			if supports(b,v,report):
				result.append(v.pos)
				break
		if result.size()>=3: break
	return result

# Estimate the time spent along an option. All threat information comes
# from sightings, never the opposing side's real visibility or reloads.
func features(b,g,u:Squad,p:Vector2,end:Vector2,intel:Array,neighbors:Array,buddies:PackedVector2Array) -> PackedFloat32Array:
	var x:=PackedFloat32Array()
	x.resize(SHAPE[0])
	x[u.role]=1.
	x[6]=u.hp/u.model.hp
	x[7]=u.cargo/maxf(1,u.model.cargo) if u.role==5 else .01*u.ammo_level()
	x[8]=float(u.response>=b.time)
	x[9]=float(g.mode==b.COLUMN)
	x[10]=float(u.isolated)
	x[11]=float(b.map.sheltered(u.pos))
	var total:=0.
	var stretch:=0.
	var count:=maxi(1,intel.size())
	var reach:float=u.pos.distance_to(p)
	var closest:=INF
	var supply:PackedByteArray=b.front.linked[u.team]
	var gap:=0.
	for step in range(1,5):
		var q:Vector2=u.pos.lerp(p,step*.25)
		var tile:int=b.map.tiles[b.map.index(q)]
		var dt:=1./maxf(.3,u.speed[tile])
		total+=dt
		var cover:bool=b.map.sheltered(q)
		var spotted:=0
		var incoming:=0
		var lane:=0.
		var observe:=false
		var rel:=1.
		for report in intel:
			var d:=q.distance_to(report[0])
			rel=minf(rel,d/maxf(1.,report[1]))
			if d>maxf(report[1],maxf(report[2].y,maxf(u.model.sight,u.model.directRange))): continue
			if not b.map.clear(q,report[0],true): continue
			if d<=report[1]: spotted+=1
			if d>=report[2].x and d<=report[2].y: incoming+=1
			if d<=u.model.sight*b.map.visibility: observe=true
			for w in report[3]:
				if d>=w.min and d<=w.range: lane=maxf(lane,Ballistics.accuracy(w,d)*Ballistics.power(w,d))
		var open:=not cover and spotted>0
		if open: x[12]+=dt
		stretch=(stretch+dt) if open else 0.
		x[13]=maxf(x[13],stretch)
		x[14]+=dt*incoming/count
		x[15]+=dt*float(cover)
		x[16]+=dt*lane
		x[17]+=dt*float(observe)
		x[18]+=dt*float(incoming>=2)
		for ally in buddies:
			if q.distance_squared_to(ally)<56.*56.:
				x[19]+=dt
				break
		for neighbor in neighbors:
			closest=minf(closest,q.distance_squared_to(neighbor))
		if supply[b.front.cell(q)]: x[20]+=dt
		gap=0. if cover or not spotted else gap+dt
		if step==4:
			x[21]=float(cover)
			x[22]=float(spotted>0)
			x[23]=float(incoming>0)
			x[24]=lane
			x[25]=rel
	for i in range(12,21): x[i]/=total
	# A short way back from this bend must be dry and connected. A nearby
	# sheltered exit is preferable to a long open crossing on the way back.
	var exit:Vector2=p.move_toward(g.entry,24.)
	if supply[b.front.cell(exit)] and b.map.traversable(p,exit):
		x[26]=1. if b.map.sheltered(exit) or not b.map.clear(exit,intel[0][0],true) else .5
	x[27]=maxf(0.,1.-sqrt(closest)/19.)
	x[28]=minf(1.,reach*total/(4.*u.model.speed*8.))
	x[29]=clampf((u.pos.distance_to(end)-p.distance_to(end))/maxf(1.,reach),0.,1.)
	x[30]=minf(1.,u.pos.distance_to(end)/160.)
	x[31]=gap/total
	return x

func value(brain,x:PackedFloat32Array,k:int) -> float:
	var y:=predict(brain,x)
	var risk:float=[1.,.96,.89,.88,1.5,1.7][k]
	var pressure:float=[1.,1.12,1.15,1.22,.6,.1][k]
	return gain*(pressure*y[3]+.85*y[2]-risk*(1.4*y[1]+.85*y[0]))

# Three inexpensive path integrals can rule out a bend before calculating
# friendly readiness, return paths or running any dense layers. Match the
# four samples and Float32 rounding of features() exactly.
static func exposure(map:Terrain,u:Squad,p:Vector2,intel:Array) -> PackedFloat32Array:
	var cost:=PackedFloat32Array([0.,0.,0.])
	var total:=0.
	var n:=intel.size()
	for step in range(1,5):
		var q:=u.pos.lerp(p,step*.25)
		var tile:=map.tiles[map.index(q)]
		var dt:=1./maxf(.3,u.speed[tile])
		total+=dt
		var cover:=map.sheltered(q)
		var spotted:=false
		var incoming:=0
		for report:Array in intel:
			var target:Vector2=report[0]
			var d:=q.distance_to(target)
			var interval:Vector2=report[2]
			var watch:bool=not cover and d<=report[1]
			var gun:=d>=interval.x and d<=interval.y
			if (watch or gun) and map.clear(q,target,true):
				if watch: spotted=true
				if gun: incoming+=1
		if spotted: cost[0]+=dt
		cost[1]+=dt*incoming/n
		if cover: cost[2]+=dt
	for i in 3: cost[i]/=total
	return cost

# Low byte holds the passable alternatives. The next byte holds either
# clear firing lanes (Doctrine) or bends that pass the exposure comparison.
static func route_mask(map:Terrain,u:Squad,end:Vector2,points:PackedVector2Array,reports:PackedFloat64Array) -> int:
	var buildings:=map.structures
	if not buildings.bins.is_empty() and buildings.rows.is_empty(): return -1
	return ClassDB.class_call_static(&"SmogKernel",&"plan_routes",u.pos,end,points,reports,u.speed,
		float(map.extent-1),map.steep,map.shelter,buildings.FOOT,map.width,map.pitch,map.has_relief,
		map.planes,map.relief_area,map.tiles,map.obscurity,map.smoke,buildings.stride,buildings.BIN,
		buildings.rows,buildings.bounds_data,buildings.standing)

static func exposure_mask(map:Terrain,u:Squad,end:Vector2,options:Array,intel:Array) -> int:
	var reports:=PackedFloat64Array()
	for report:Array in intel:
		var pos:Vector2=report[0]
		var interval:Vector2=report[2]
		reports.append(pos.x)
		reports.append(pos.y)
		reports.append(report[1])
		reports.append(interval.x)
		reports.append(interval.y)
	return route_mask(map,u,end,PackedVector2Array(options),reports)

func plan(brain,b,g,u:Squad,neighbors:Array,preferred:=Vector2.INF) -> bool:
	if not enabled[u.team] or (observer==null and layers.is_empty()) or u.state!=0 or g.retreat or u.aerial or u.defence: return false
	if g.mode not in [b.ADVANCE,b.COLUMN] or u.leg>=u.goals.size() or b.time<u.avoid_until: return false
	if u.waypoint<u.route.size() and u.bend==u.route[u.waypoint]: return true
	if b.time<u.recheck: return observer!=null
	if observer!=null and not observer.wants(u): return false
	var end:Vector2=u.route[u.waypoint] if u.waypoint<u.route.size() else u.goals[u.leg]
	var length:float=u.pos.distance_to(end)
	if length<29. or b.weapons.active.is_empty(): return false
	var intel:Array=brain.siting.contacts(b,u,true)
	if intel.is_empty() or not b.map.traversable(u.pos,end): return false
	scans+=1
	var reach:=minf(length*.6,clampf(u.model.speed*4.,20.,36.))
	var forward:Vector2=u.pos.direction_to(end)
	var base:Vector2=u.pos+forward*reach
	var across:Vector2=forward.orthogonal()*minf(reach*.65,6. if g.mode==b.COLUMN else 19.)
	var points:=[]
	var inputs:=[]
	# Sample the committed bearing as option zero. Score genuine bends and
	# straight travel on the same time horizon, including the return to course.
	var reference:Vector2=base
	if preferred.is_finite(): reference=u.pos.move_toward(preferred,reach)
	var options:=[reference,base+across,base-across]
	if reference.distance_squared_to(base)>16.: options.append(base)
	var mask:=-1
	if observer==null and b.map.native: mask=exposure_mask(b.map,u,end,options,intel)
	if mask>=0:
		if not (mask&1) or not (mask&254): return false
		for i in options.size():
			if mask&(256<<i): points.append(options[i])
	else:
		for p:Vector2 in options:
			if not points.is_empty() and p.distance_squared_to(reference)<5.: continue
			if p.x<1. or p.y<1. or p.x>b.map.extent-1 or p.y>b.map.extent-1: continue
			if not b.map.traversable(u.pos,p) or not b.map.traversable(p,end): continue
			points.append(p)
		if points.size()<2 or points[0]!=reference: return false
	choices+=1
	if observer==null:
		u.recheck=b.time+10
		if mask<0:
			var prior:=exposure(b.map,u,reference,intel)
			for i in range(points.size()-1,0,-1):
				var risk:=exposure(b.map,u,points[i],intel)
				if risk[0]>prior[0]+.05 or risk[1]>prior[1]+.05 or (risk[0]>=prior[0] and risk[1]>=prior[1] and risk[2]<=prior[2]):
					points.remove_at(i)
		if points.size()==1: return false
	var support:=friends(b,g,u,intel)
	var crowd:=neighbors.duplicate()
	for ally:Squad in g.units:
		if ally==u or ally.state!=0 or ally.hp<=0 or ally.aerial: continue
		if ally.waypoint<ally.route.size() and ally.route[ally.waypoint]==ally.bend: crowd.append(ally.bend)
	for p in points: inputs.append(features(b,g,u,p,end,intel,crowd,support))
	var pick:=0
	if observer!=null:
		pick=observer.sample(b,u,end,points,inputs)
	else:
		var first:PackedFloat32Array=inputs[0]
		var top:=value(brain,first,u.role)+.05
		for i in range(1,points.size()):
			var x:PackedFloat32Array=inputs[i]
			if x[20]<first[20] or x[27]>maxf(.53,first[27]): continue
			if u.role in [1,2] and first[24]>0. and x[24]==0: continue
			if u.role==3 and x[17]<first[17]: continue
			if x[19]<first[19] and x[12]>=first[12]: continue
			var merit:=value(brain,x,u.role)
			if merit>top:
				pick=i
				top=merit
	u.recheck=b.time+10
	if pick==0: return observer!=null
	# Insert exactly one point immediately before the pending waypoint.
	# The entire rest of the path, including a required ford, is retained.
	if u.route.is_empty(): u.route=PackedVector2Array([end])
	else: u.route=u.route.slice(u.waypoint)
	u.bend=points[pick]
	u.route.insert(0,u.bend)
	u.waypoint=0
	bends+=1
	return true

# IFVs and tanks may take one short firing pause while foot soldiers are
# moving in the open. No waiting for an absent squad, a reload or a scout.
func screen(b,g:Group,u:Squad):
	var now:int=b.time
	var previous:int=u.covering_ally
	u.covering_ally=-1
	var keeping:bool=previous>=0 and now<u.cover_until
	if not keeping and now<u.cover_after: return
	if g.mode!=b.ADVANCE or g.retreat or u.state!=0 or u.leg>=u.goals.size() or u.avoid_until>now: return
	if not keeping and not u.moving: return
	if b.weapons.active.is_empty(): return
	var engaged:bool=u.contact_until>=0 and u.contact_until>=now-8
	if not keeping and not engaged and (now+u.id)%3: return
	if u.hold_fire and now<u.next_plan-3: return
	var ally:Squad
	var best:=50.*50.
	var fwd:Vector2=u.pos.direction_to(u.goals[u.leg])
	for v:Squad in g.units:
		if not v.people.foot or v.hp<=0 or v.state!=0 or v.leg>=v.goals.size(): continue
		if v.avoid_until>now or (not keeping and not v.moving) or (keeping and v.id!=previous): continue
		var d:Vector2=v.pos-u.pos
		if d.dot(fwd)>12. or d.length_squared()>best or b.map.sheltered(v.pos): continue
		ally=v
		best=d.length_squared()
	if ally==null: return
	var threat
	if keeping:
		threat=Relay.visible(b,u,u.cover_focus)
	else:
		if engaged: threat=Relay.visible(b,u,u.contact)
		# A foot squad can report a nearby contact before the gun vehicle
		# has fired. Use the same visible grid, never the opposing roster.
		if threat==null: threat=Relay.visible(b,u,ally.pos,63.)
	if threat==null or not b.map.clear(u.pos,threat.pos,true): return
	if not keeping:
		var d:float=u.pos.distance_to(threat.pos)
		var shot:=false
		for i in u.model.weapons.size():
			var w:Dictionary=u.model.weapons[i]
			if w.indirect or w.get("air_only",false) or w.vs[threat.protection]<=.05: continue
			if w.anti_tank and (threat.protection==5 or (threat.role==3 and u.at_rounds<=1 and threat.id!=u.source)): continue
			if u.cooldown[i]>b.DT+.0001 or not u.can_fire(w) or d<w.min or d>w.range: continue
			if threat.people.foot and not b.weapons.member_target(b,u.pos,threat,w,u.id+now).is_finite(): continue
			shot=true
			break
		if not shot: return
		screens+=1
		u.cover_until=now+4
		u.cover_after=now+16
	# An escort asked to cover infantry no longer detours to a firing site.
	u.fire_site=null
	u.covering_ally=ally.id
	u.cover_focus=threat.pos

# Once the front is occupied, use the side of the same hex that lets a
# unit work. One adjustment per order, with no access to its own seen flag.
func edge(brain,b,g,u:Squad,neighbors:Array):
	if g.mode!=b.ADVANCE or u.site_chosen or u.goals.is_empty() or u.leg<u.goals.size(): return
	if b.time<u.secure_after or b.time<u.avoid_until or g.retreat or u.state!=0: return
	if b.weapons.active.is_empty() or b.map.tiles[b.map.index(u.pos)] in [2,3,5,6]: return
	u.secure_after=b.time+32
	var cell:int=b.map.hex.cell(u.goals[-1])
	if cell!=b.map.hex.cell(u.pos): return
	var intel:Array=brain.siting.contacts(b,u,true)
	if intel.is_empty(): return
	var first:PackedFloat32Array=brain.siting.features(b,g,u,u.pos,intel,neighbors,1.)
	if first[12]+first[13]==0. and u.response<b.time: return
	var center:Vector2=b.map.hex.point(cell)
	var capture:=[]
	for index in b.points.size():
		if b.point_masks[index] and b.sectors.contains(index,u.pos-b.points[index]): capture.append(index)
	var best:Vector2=u.pos
	var score:=0.
	for j in 7:
		var p:Vector2=center if j==6 else center+Vector2.from_angle(PI*j/3.)*6.9
		if p.x<1. or p.y<1. or p.x>b.map.extent-1 or p.y>b.map.extent-1: continue
		if b.map.hex.cell(p)!=cell or not b.map.sheltered(p): continue
		var dist:float=p.distance_to(u.pos)
		if dist>10. or dist<1. or not b.map.traversable(u.pos,p): continue
		var valid:=true
		for index in capture:
			if not b.sectors.contains(index,p-b.points[index]):
				valid=false
				break
		if not valid: continue
		var x:PackedFloat32Array=brain.siting.features(b,g,u,p,intel,neighbors,1.)
		if x[18]>maxf(.28,first[18]) or x[18]>.5 or x[21]<first[21]: continue
		if x[12]>first[12] or x[13]>first[13]: continue
		if u.role<3 and (x[15]<first[15] or x[16]+.1<first[16]): continue
		if u.role==3 and x[14]<first[14]: continue
		var benefit:=1.-dist*.058-x[18]*.55-x[13]*.12+x[16]*.3
		if benefit>score:
			best=p
			score=benefit
	if best==u.pos: return
	u.site_chosen=true
	u.goals[-1]=best
	u.route=PackedVector2Array([best])
	u.waypoint=0
	u.leg=u.goals.size()-1
	u.retry=0
	shifted+=1
