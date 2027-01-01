extends RefCounted
const Pace=preload("res://sim/pace.gd")

# Only current, allied observations enter this query. No access to a
# hostile unit's remaining ammunition, route, assigned target or cooldown.
const Geometry=preload("res://sim/fire_geometry.gd")
const Armour=preload("res://sim/armour.gd")
const Squad=preload("res://sim/squad.gd")
const Weapons=preload("res://sim/weapons.gd")
const Group=preload("res://sim/battlegroup.gd")
enum { NONE, DOWN, HULL, WALL, WOODS, FOLD, HOUSE, BREAK, LOW }
const NAMES:=["","就地隐蔽","借友军掩护","绕至墙后","林中隐蔽","地形遮蔽","进入掩体","脱离射界","低姿接近"]
const SAMPLE:=[0.,.60,-.60,1.16,-1.16,1.66,-1.66,2.18,-2.18]
var decisions:=[0,0]
var kinds:=[0,0,0,0,0,0,0,0,0]
var packed_cover:=preload("res://sim/compute.gd").enabled and ClassDB.class_has_method(&"SmogKernel",&"cover_choice")

static func reset(u:Squad):
	if u.concealment!=NONE: u.avoid_until=-1
	u.concealment=NONE
	u.covered_from=-1
	u.prone=false

# A battle owns its catalogue. Cache only static matchups, keyed by
# friendly type and the slots currently manned and supplied. Never cache
# sight, distance, panels, heading, or an enemy's active inventory.
class Loadout:
	var mask:=0
	var guns:Array=[]
	var answers:=PackedByteArray()

var loadouts:={}
enum Answer { UNKNOWN, CHECK, ALWAYS, NEVER }

static func classify(loaded:Array,target:Dictionary) -> int:
	var fallback:=Answer.NEVER
	# Penetration only decreases with range. If a working, zero-minimum
	# gun beats the strongest face even at max range, it works from every
	# aspect. Any uncertainty falls through to the ordinary per-target test.
	var plate:float=maxf(target.armour[0],maxf(target.armour[1],target.armour[2]))
	for w:Dictionary in loaded:
		if w.get("air_only",false): continue
		var strength:float=w.vs[target.protection]*w.damage
		if strength<=0.: continue
		fallback=Answer.CHECK
		if w.min>0. or strength<.36: continue
		if target.protection==0 or plate<.01 or not w.has("pen"): return Answer.ALWAYS
		if w.chemical and target.reactive>0: continue
		if Armour.penetration(w,w.range)>plate+.0001: return Answer.ALWAYS
	return fallback

func ready(u:Squad,count:int,after_exit:=false) -> Loadout:
	var staffed:=0
	if u.people.foot:
		for j in u.people.health.size():
			if u.people.health[j]<=0.: continue
			for slot in u.model.kits[j]: staffed|=1<<int(slot)
	var slots:=0
	for j in u.model.weapons.size():
		var w:Dictionary=u.model.weapons[j]
		if w.indirect or not (u.supplied(w) if after_exit else u.can_fire(w)) or (u.people.foot and not (staffed&(1<<j))): continue
		slots|=1<<j
	var key:=Vector2i(u.model.sku,slots)
	if loadouts.has(key): return loadouts[key]
	var result:=Loadout.new()
	result.mask=slots
	for j in u.model.weapons.size():
		if slots&(1<<j): result.guns.append(u.model.weapons[j])
	result.answers.resize(count)
	loadouts[key]=result
	return result

static func effect(attacker:Squad,target:Squad,w:Dictionary,d:float) -> float:
	if w.indirect or (w.get("air_only",false) and target.altitude<=3.): return 0.
	if target.altitude>3. and not Geometry.air_capable(w): return 0.
	var weight:float=w.vs[target.protection]
	if weight<=0.: return 0.
	# Tiny residual spall is not an answer to an armoured threat.
	if target.protection>0 and not target.aerial:
		var factor:=Armour.factor(target,w,attacker.pos,d)
		if factor<.09: return 0.
		weight*=factor
	return weight*w.damage

static func can_answer(u:Squad,v:Squad,d:float,loaded:Array) -> bool:
	if v.aerial and u.has_launcher() and v.altitude<=u.model.manpads.ceiling:
		var slant:=Vector2(u.people.pos[-1].distance_to(v.pos),(v.altitude-1.5)/Pace.METRES).length()
		if slant>=u.model.manpads.min: return true
	# A short-ranged weapon can still close the gap. Check the plate,
	# launcher operator and actual magazine, not just nominal directRange.
	for w:Dictionary in loaded:
		if w.get("air_only",false) and v.aerial:
			if v.altitude>u.model.aa.ceiling or Vector2(d,v.altitude/Pace.METRES).length()<w.min: continue
		elif d<w.min: continue
		if effect(u,v,w,minf(d,w.range))>=.36: return true
	return false

static func danger(v:Squad,u:Squad,d:float) -> float:
	var strength:=0.
	# An observed infantry squad might have its shoulder missile. Never
	# read the hostile gunner's health, reload progress or ammunition here.
	if u.altitude>3. and v.people.foot and v.garrison<0:
		var aa:Dictionary=v.model.manpads
		var slant:=Vector2(d,(u.altitude-1.5)/Pace.METRES).length()
		if slant>=aa.min and slant<=aa.range and u.altitude<=aa.ceiling: strength=8.
	for w in v.model.weapons:
		if w.get("air_only",false) and u.altitude>3.:
			var slant:=Vector2(d,u.altitude/Pace.METRES).length()
			if u.altitude>v.model.aa.ceiling or slant<w.min or slant>w.range: continue
		elif w.min>d or w.range<d: continue
		strength=maxf(strength,effect(v,u,w,d))
	if strength<=.1: return 0.
	return strength/(1.+d*.012)

func find_threat(b,u:Squad) -> Squad:
	var grid:Weapons=b.weapons
	if grid.active.is_empty(): return null
	var team:int=1-u.team
	var airborne:bool=u.altitude>3.
	var distance:=grid.live_reach[team]
	if airborne: distance=maxf(distance,grid.sky_reach[team])
	if distance<=0.: return null
	if not airborne and not u.aerial and grid.table.active and not grid.table.contacts[team].is_empty():
		return ranked_threat(b,u,grid,team,distance)
	var loaded:Loadout
	var buckets:Array=grid.bins[team]
	var l:=maxi(0,floori((u.pos.x-distance)/grid.CELL))
	var r:=mini(grid.side,1+floori((u.pos.x+distance)/grid.CELL))
	var weight:=0.
	var choice:Squad
	var examined:=0
	# Dense formations are sampled in rings to protect frame time.
	var origin:=Vector2i(u.pos/grid.CELL)
	var reach:=ceili(distance/grid.CELL)
	# Only occupied cells can produce a contact. Sort by Chebyshev ring
	# then row and column to preserve the old scan order and the 22 cap.
	var order:=PackedInt32Array()
	var area:=grid.side*grid.side
	for cell:int in grid.occupied[team]:
		var x:=cell%grid.side
		if x<l or x>=r: continue
		var radius:=maxi(absi(x-origin.x),absi(cell/grid.side-origin.y))
		if radius<=reach: order.append(radius*area+cell)
	order.sort()
	var last:=0
	for key in order:
		var radius:=key/area
		if choice and radius>maxi(last,1): break
		last=radius
		for v:Squad in buckets[key%area]:
			if v.hp<=0. or v.seen<b.time or v.embarked(): continue
			var d:float=u.pos.distance_to(v.pos)
			if d>v.model.directRange:
				if not airborne: continue
				if v.defence:
					if d>v.model.aa.range: continue
				elif not v.people.foot or d>v.model.manpads.range: continue
			if examined>=22: return choice
			if not examined: loaded=ready(u,b.data.units.size())
			examined+=1
			var status:=Answer.CHECK
			if not v.aerial:
				var sku:int=v.model.sku
				status=loaded.answers[sku]
				if status==Answer.UNKNOWN:
					status=classify(loaded.guns,v.model)
					loaded.answers[sku]=status
				if status==Answer.ALWAYS: continue
			if status==Answer.CHECK and can_answer(u,v,d,loaded.guns): continue
			var value:=danger(v,u,d)
			if v.id==u.source and u.response>=b.time: value*=1.7
			# Only trace a line for a candidate that could outrank the
			# best visible threat already found.
			if value>weight and Geometry.visible(b,v.pos,v,u):
				choice=v
				weight=value
	return choice

# Same 22-contact cap and ring stop as the script loop. The numeric pass
# can reject harmless matches but never decides line of sight or movement.
func ranked_threat(b,u:Squad,grid:Weapons,team:int,distance:float) -> Squad:
	var loaded:=ready(u,b.data.units.size())
	var rows:=grid.table.threats(grid,u,loaded.mask,distance)
	var list:Array=grid.table.contacts[team]
	var choice:Squad
	var weight:=0.
	var last:=0
	for i in range(0,rows.size(),3):
		var radius:=int(rows[i+1])
		if choice and radius>maxi(last,1): break
		last=radius
		var v:Squad=list[int(rows[i])]
		var value:=rows[i+2]
		if value<0.:
			var d:=u.pos.distance_to(v.pos)
			if can_answer(u,v,d,loaded.guns): continue
			value=danger(v,u,d)
		if v.id==u.source and u.response>=b.time: value*=1.7
		if value>weight and Geometry.visible(b,v.pos,v,u):
			choice=v
			weight=value
	return choice

static func accessible(b,u,p:Vector2) -> bool:
	if p!=p.clampf(1.,b.map.extent-1.): return false
	if u.aerial: return true
	return b.map.passable(u.pos,p,u.swim,u.clearance)

static func screen(b,u,v,limit:float) -> Vector2:
	var grid=b.traffic
	var best:=Vector2.INF
	var cost:=limit
	if not u.people.foot or v.aerial: return best
	for y in range(floori((u.pos.y-limit)/grid.CELL),floori((u.pos.y+limit)/grid.CELL)+1):
		for x in range(floori((u.pos.x-limit)/grid.CELL),floori((u.pos.x+limit)/grid.CELL)+1):
			# A cover probe visits at most nine buckets. Reading grid.bins
			# here would expand the entire native grid into a dictionary.
			var bodies=grid.bucket(x,y)
			if not bodies: continue
			for body in bodies:
				if grid.seats[body]>=0: continue
				var ally=grid.owners[body]
				if ally==u or ally.team!=u.team or ally.hp<=0 or ally.aerial or ally.state!=0 or ally.role not in [1,2] or ally.defence: continue
				if ally.pos.distance_squared_to(u.pos)>(limit+5.)*(limit+5.): continue
				var behind:Vector2=ally.pos+v.pos.direction_to(ally.pos)*4.7
				var dist:float=u.pos.distance_to(behind)
				var merit:float=dist+(4. if ally.moving else 0.)+(2. if ally.role==1 else 0.)
				if merit>=cost or not accessible(b,u,behind): continue
				var projection:=Geometry2D.get_closest_point_to_segment(ally.pos,u.pos,behind)
				if projection.distance_to(ally.pos)<2.6: continue
				var contact:Vector2=grid.intercept(b,u,v,-1,v.pos,behind,b.map.altitude(v.pos)+Geometry.height(v),b.map.altitude(behind)+Geometry.height(u),true)
				if contact.y<0. or grid.owners[int(contact.y)]!=ally: continue
				best=behind
				cost=merit
	return best

static func shelter(b,g,u,limit:float) -> bool:
	if not u.people.foot or b.map.structures.bins.is_empty() or u.house_after>b.time: return false
	var best:=-1
	var door:=Vector2.INF
	for id in b.map.structures.nearby(u.pos,limit):
		if not b.quarters.suitable(b,id) or not b.quarters.unclaimed(id): continue
		var entrance:Vector2=b.Garrison.door(b,u,id)
		var d:float=u.pos.distance_to(entrance)
		if d>=limit or not accessible(b,u,entrance): continue
		best=id
		limit=d
		door=entrance
	if best<0: return false
	b.quarters.claim(b,g,u,best,door,true)
	return true

static func quality(terrain,u:Squad,v:Squad,p:Vector2,start:float,low:float) -> int:
	var end:float=terrain.altitude(p)+low
	if terrain.obstruction(v.pos,p,start,end,v.garrison,-1)<1.:
		return WALL if terrain.structures.first(v.pos,p,0.,start,end,v.garrison,-1).x<1. else FOLD
	if u.aerial: return NONE
	var cell:int=terrain.index(p)
	if terrain.cover_at(cell)>=.32 or not terrain.foliage(v.pos,p): return WOODS
	return NONE

# Bounded local movement, never a replacement order. Use a real wall, tree
# layer, reverse slope or armoured body before resorting to a low posture.
func choose(b,g,u,v):
	var urgent:bool=g.tempo==Group.Tempo.PRESSURE and g.mode in [b.ADVANCE,b.COLUMN]
	var radius:=10. if urgent else (24. if g.tempo==Group.Tempo.CAREFUL else 18.)
	var target:Vector2=u.pos
	var kind:=DOWN
	var duration:=5 if urgent else 20
	if shelter(b,g,u,radius):
		kind=HOUSE
	else:
		var shield:=screen(b,u,v,radius)
		var value:=0.
		if shield.is_finite():
			target=shield
			kind=HULL
			value=2.20-u.pos.distance_to(target)*.042
		var away:Vector2=v.pos.direction_to(u.pos)
		if away.is_zero_approx(): away=Vector2.from_angle(u.face+PI)
		var tactical_range:float=v.model.directRange
		if u.altitude>3.:
			if v.defence: tactical_range=maxf(tactical_range,v.model.aa.range)
			elif v.people.foot: tactical_range=maxf(tactical_range,v.model.manpads.range)
		var start:float=b.map.altitude(v.pos)+Geometry.height(v)
		var low:=Geometry.height(u) if not u.aerial else 11.
		var pick:=Vector2(-1.,0.)
		var m=b.map
		var boxes=m.structures
		var radii:=[0.,radius*.46,radius]
		if packed_cover and m.native and (boxes.bins.is_empty() or not boxes.rows.is_empty()):
			var dirs:=PackedVector2Array()
			for angle in SAMPLE: dirs.append(away.rotated(angle))
			var q:=PackedFloat64Array([radius,value,m.extent-1,int(u.swim),u.clearance,start,low,v.garrison,
				int(u.aerial),int(u.role==5),tactical_range])
			q.append_array(PackedFloat64Array(SAMPLE))
			pick=ClassDB.class_call_static(&"SmogKernel",&"cover_choice",u.pos,v.pos,dirs,q,m.steep,m.shelter,m.heights,
				m.width,m.pitch,m.has_relief,m.planes,m.relief_area,m.tiles,m.obscurity,m.smoke,
				boxes.stride,boxes.BIN,boxes.rows,boxes.bounds_data,boxes.standing)
			if pick.x>=0.:
				target=u.pos+dirs[int(pick.x)%SAMPLE.size()]*radii[int(pick.x)/SAMPLE.size()]
				kind=int(pick.y)
		for reach in (radii if pick.x==-1. else []):
			for angle in SAMPLE:
				if reach==0. and angle!=0.: break
				# Angles increase by absolute magnitude. No later sample at
				# this radius can beat even a solid wall at this location.
				if 2.65-.036*reach-.08*absf(angle)<=value: break
				var p:Vector2=u.pos+away.rotated(angle)*reach
				if not accessible(b,u,p): continue
				var test:=quality(b.map,u,v,p,start,low)
				if test==NONE and (u.aerial or u.role==5) and tactical_range>0 and v.pos.distance_to(p)>tactical_range+1.: test=BREAK
				if test==NONE: continue
				var score:float=(2.65 if test in [WALL,FOLD] else (1.34 if test==BREAK else .88+b.map.cover_at(b.map.index(p))*.36))-.036*reach-.08*absf(angle)
				if score>value:
					value=score
					target=p
					kind=test
			if value>2.: break
		if u.aerial and kind==DOWN:
			target=(u.pos+away*radius).clampf(1.,b.map.extent-1.)
			kind=BREAK
		if not urgent:
			duration+=clampi(ceili(u.pos.distance_to(target)/maxf(.2,u.model.speed*b.DT)),0,46)
		u.avoid=target
		u.avoid_until=b.time+duration
		u.prone=kind==DOWN or target.distance_squared_to(u.pos)<.6
		u.route.clear()
		u.waypoint=0
		u.fire_site=null
		u.covering_ally=-1
		if u.people.foot:
			u.people.release()
			u.cover_axis=v.pos.direction_to(u.pos)
	u.concealment=kind
	u.covered_from=v.id
	u.last_escape=b.time
	u.cover_probe=b.time+(25 if urgent else (10 if kind in [DOWN,HULL] else 14))
	decisions[u.team]+=1
	kinds[kind]+=1

# A stationary squad cannot close a range gap without disobeying its order.
# After a real hit check the reported attacker and the current reach of
# the surviving crew. Never turn a hidden damage source into a contact.
func outranged(b,u:Squad) -> Squad:
	if not u.people.foot or u.moving or u.leg<u.goals.size() or not u.last_hit_by: return null
	if b.time-u.last_hit>10 or b.time-u.last_shot<=10 or u.last_hit_team!=1-u.team: return null
	var v:Squad=u.last_hit_by.get_ref()
	if not v or v.seen<b.time or v.hp<=0 or v.aerial or v.embarked(): return null
	var d:=u.pos.distance_to(v.pos)
	if d>v.model.directRange or danger(v,u,d)<=0.: return null
	for w:Dictionary in ready(u,b.data.units.size()).guns:
		if w.min<=d and d<=w.range and effect(u,v,w,d)>=.36: return null
	return v if Geometry.visible(b,v.pos,v,u) else null

# A real nearby explosion can prompt a short drop. No prediction of
# projectile destinations, hidden gunners or their next firing times.
static func concussion(b,center:Vector2,radius:float):
	var near_sq:=pow(radius+12.,2.)
	for u:Squad in b.living:
		if not u.people.foot or u.hp<=0. or u.pos.distance_squared_to(center)>near_sq or u.duck_after>b.time: continue
		if u.ride or u.riding_car() or u.collecting_car() or u.house_goal>=0 or u.garrison>=0 or u.staging or u.state: continue
		var g:Group=b.groups[u.group]
		if g.retreat or g.disbanding or g.mode not in [b.HOLD,b.ADVANCE] or g.release_until>=b.time or u.resume_order: continue
		if g.mode==b.ADVANCE and (g.spear or g.tempo==Group.Tempo.PRESSURE): continue
		u.duck_until=b.time+12+u.id%4
		u.duck_after=b.time+42

func update(b,u:Squad):
	var g:Group=b.groups[u.group]
	if u.hp<=0 or u.state!=0 or g.retreat or u.resume_order or u.ride or u.riding_car() or u.staging or u.garrison>=0 or u.house_goal>=0:
		reset(u)
		return
	if u.duck_until>b.time and not u.collecting_car() and g.release_until<b.time:
		if u.concealment==NONE or u.concealment==DOWN:
			u.avoid=u.pos
			u.avoid_until=u.duck_until
			u.concealment=DOWN
			u.prone=true
			return
	# A visible firing opportunity or a surveyed approach through cover
	# replaces repeated local hide orders, never a service move or retreat.
	if u.engagement and (u.engagement.mode==Squad.Engagement.FIRE or u.engagement.covered or u.engagement.low):
		reset(u)
		return
	if u.concealment!=NONE:
		u.prone=u.avoid.distance_squared_to(u.pos)<.65 and not u.moving
		if u.avoid_until<=b.time: reset(u)
	if u.cover_probe>b.time or ((b.time+u.id)%5 and u.response!=b.time+7): return
	if u.concealment==NONE and u.avoid_until>b.time: return
	var threat=find_threat(b,u)
	if threat==null: threat=outranged(b,u)
	if threat==null:
		# Wait briefly behind cover rather than walking straight back into
		# the same firing lane the moment it blocks observation.
		if u.concealment==DOWN: reset(u)
		u.cover_probe=b.time+5
		return
	if u.covered_from==threat.id and u.avoid_until>b.time and u.concealment not in [DOWN,HULL]: return
	choose(b,g,u,threat)
