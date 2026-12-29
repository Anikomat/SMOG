extends RefCounted
# A reversible local movement, never part of the player's order or AStar path.
# A squad can give this to one specialist or to the vehicle itself.
var point:Vector2
var member:int
var slot:int
var stop:bool
var leg:int
var waypoint:Vector2
var expires:int
var target:WeakRef
var arrived:=-1
var wait_from:=-1
var epoch:int

func _init(b,u,v,mark:Vector2,seat:int,weapon:int,plant:bool,ticks:int):
	point=mark
	member=seat
	slot=weapon
	stop=plant
	leg=u.leg
	waypoint=u.route[u.waypoint] if member<0 else Vector2.INF
	expires=b.time+ticks
	target=weakref(v)
	epoch=b.map.routing_epoch

func valid(b,g,u) -> bool:
	if b.time>expires or g.retreat or u.state!=0 or u.avoid_until>b.time or b.map.routing_epoch!=epoch: return false
	if g.mode!=b.ADVANCE and (g.mode!=b.COLUMN or member>=0 or stop): return false
	if u.leg!=leg or u.leg>=u.goals.size() or not u.can_fire(u.model.weapons[slot]): return false
	if member>=0:
		if u.people.health[member]<=0 or u.pos.distance_squared_to(point)>16.*16.: return false
	elif u.waypoint>=u.route.size() or u.route[u.waypoint]!=waypoint:
		return false
	var v=target.get_ref()
	if not v or v.hp<=0 or v.seen<b.time or v.altitude>3. or v.aerial: return false
	var weapon:Dictionary=u.model.weapons[slot]
	var reach:float=weapon.range+(11. if v.people.foot else 3.)
	if point.distance_squared_to(v.pos)>reach*reach: return false
	if not v.people.foot and point.distance_squared_to(v.pos)<weapon.min*weapon.min: return false
	if arrived>=0:
		if b.time-arrived>4: return false
		if member<0 and u.pos.distance_squared_to(point)>2.25: return false
		if b.time==arrived+1:
			if v.people.foot:
				if not b.weapons.member_target(b,point,v,weapon,u.id+v.id).is_finite(): return false
			elif not b.map.clear(point,v.pos,true): return false
	return true

# Give a moving hull one full tick to settle before the existing shot
# deadline. Use the nearby position only when it preserves cover and aim.
func settle(b,u):
	var left:int=wait_from+3-b.time
	if left<0 or left>1 or u.sight_tick<b.time-1 or u.sight_slot!=slot: return
	var step:float=u.model.step_speed/u.crew_delay()
	if u.pos.distance_to(point)>minf(2.5,step*(1.+left)): return
	if b.map.cover_at(b.map.index(u.pos))<b.map.cover_at(b.map.index(point)): return
	var v=target.get_ref()
	if not v or v.id!=u.sight_id: return
	var w:Dictionary=u.model.weapons[slot]
	if v.people.foot:
		if not b.weapons.member_target(b,u.pos,v,w,u.id+v.id).is_finite(): return
	else:
		var d:float=u.pos.distance_to(v.pos)
		if d>w.range or d<w.min or not b.map.clear(u.pos,v.pos,true): return
	point=u.pos
	arrived=b.time

# The site can reserve just its own shot for at most three ticks. Losing
# that shot never spends a round, and independent mounts are unaffected.
func waiting(now:int,v,i:int,seat:int,pos:Vector2,step:float) -> bool:
	if not stop or member!=seat or i!=slot or target.get_ref()!=v: return false
	if wait_from<0:
		if arrived<0 and pos.distance_to(point)>step*2.65: return false
		wait_from=now
	return now<wait_from+3 and (arrived<0 or now<=arrived)
