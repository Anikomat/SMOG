extends RefCounted
# The player's route belongs to the group. Local tactics own only a temporary
# detour. A long pause cannot silently consume the pending leg or change it.
const Squad=preload("res://sim/squad.gd")
const ParkingRoute=preload("res://sim/parking_route.gd")
const Group=preload("res://sim/battlegroup.gd")
const Rotation=preload("res://sim/rotation.gd")
# Soft time limit on yielding to local tactics and a bounded window to
# advance along the original leg. Indexed by CAREFUL / TOGETHER / PRESSURE.
const Policy=Group.Policy

# A tap has no drawn direction. Lay a frontage across the selected force's
# approach, or a short final corridor in line with its direction of march.
static func point_order(b,groups:Array,mode:int,target:Vector2) -> PackedVector2Array:
	var start:=Vector2.ZERO
	var count:=0
	for g in groups:
		start+=g.center
		count+=maxi(1,g.size)
	start/=groups.size()
	var axis:=start.direction_to(target)
	if axis==Vector2.ZERO: axis=Vector2.RIGHT if groups[0].team==0 else Vector2.LEFT
	if mode==b.COLUMN:
		var lead:=clampf(start.distance_to(target)*.25,6.,36.)
		return PackedVector2Array([target-axis*lead,target])
	var reach:=minf(clampf(count*6.5,36.,135.)*1.5,b.map.extent*.48)
	var normal:=axis.orthogonal().abs()
	# Narrow the frontage at the boundary instead of moving the ordered point.
	for i in 2:
		if normal[i]>.0001: reach=minf(reach,maxf(2.,minf(target[i]-2.,b.map.extent-2.-target[i])/normal[i]))
	var side:=-axis.orthogonal()*reach
	var centre:=target.clamp(Vector2.ONE*2.+side.abs(),Vector2.ONE*(b.map.extent-2.)-side.abs())
	return PackedVector2Array([centre-side,centre+side])

static func restart(b,g:Group,u:Squad):
	u.disengage()
	u.duck_until=-1
	u.ride_review=-1
	u.bound_after=-1
	u.march_leg=-1
	u.march_since=-1
	u.march_best=INF
	u.next_detour=0
	u.column_wait=-1
	u.cross_wait=-100
	u.route_attempt=0
	u.force_move_until=-1
	u.resume_order=false
	u.avoid_until=-1
	# A redirect starts immediately, including when the unit was backing
	# away from a previous hit. Reserve short self-defence stops later.
	if not g.allied_ai and not b.pilot[g.team] and g.issued_at==b.time and not g.retreat:
		if g.mode==b.MOVE: u.force_move_until=b.time+18
		elif g.mode==b.COLUMN: u.force_move_until=b.time+11

# A slow squad may need to walk away from its final destination to reach
# a bridge, a gap in a wall, or the edge of a steep slope. Measure progress
# along its existing route before choosing another side of the obstacle.
static func checkpoint(u:Squad):
	u.march_origin=u.pos
	u.march_waypoint=u.waypoint if u.waypoint<u.route.size() else 0

static func progressing(b,u:Squad) -> bool:
	# Keep a valid leg when a slow convoy is still closing on its next
	# waypoint. Never count backing out of a turn or drifting sideways.
	if u.waypoint>=u.route.size() or u.shunt_left!=0.: return false
	var progress:=.75 if u.people.foot else 1.5
	if u.pos.distance_squared_to(u.march_origin)<progress*progress: return false
	var next:=u.route[u.waypoint]
	if not u.people.foot and not b.map.passable(u.pos,next,u.swim,u.clearance): return false
	if u.waypoint>u.march_waypoint: return true
	return u.pos.distance_to(next)+progress<=u.march_origin.distance_to(next)

static func track(b,g:Group,u:Squad):
	u.resume_order=false
	if u.staging or u.ride or u.leg>=u.goals.size() or u.state==Rotation.WAITING or u.state==Rotation.WORKING:
		u.march_since=-1
		return
	# A lateral walk to a door has its own travel deadline. Measuring it
	# against the distant order point would cancel the claim mid-street.
	# A temporary post has a bounded firing period after arrival.
	var using_house:=u.house_goal>=0 or (u.garrison>=0 and u.house_cover_until>=0)
	if using_house and u.house_order==g.order_id and b.time<=u.house_timeout and b.time>=u.force_move_until:
		u.march_since=-1
		return
	if u.march_leg!=u.leg or u.march_since<0:
		u.march_leg=u.leg
		u.march_since=b.time
		u.march_best=u.pos.distance_to(u.goals[u.leg])
		checkpoint(u)
		u.route_attempt=0
	elif (b.time+u.id)%5==0:
		var gap:=u.pos.distance_to(u.goals[u.leg])
		if gap+3.<u.march_best:
			u.march_best=gap
			u.march_since=b.time
			checkpoint(u)
			u.route_attempt=0
		else:
			var waited:int=b.time-u.march_since
			# Never chase a shorter straight-line distance in place of a
			# necessary turn around a river. Distinguish net movement from
			# repeated shunting near the same obstacle.
			var tactical:bool=u.avoid_until>=b.time or u.concealment!=0 or u.covering_ally>=0 or u.fire_site!=null or u.garrison>=0 or u.house_goal>=0 or u.engaged_until>=b.time or (u.aerial and u.contact_until>=b.time)
			var pause:int=int(Policy.rows[g.tempo][1])
			if u.intent_pace==2: pause=mini(pause,15)
			if g.mode==b.MOVE: pause=mini(pause,50)
			if g.mode==b.COLUMN: pause=mini(pause,34)
			if tactical and waited>=pause and not g.retreat and u.state==Rotation.FRONT and b.time>=u.force_move_until:
				var duration:int=int(Policy.rows[g.tempo][2])
				if u.hp<u.model.hp*.48 and g.tempo!=Group.Tempo.PRESSURE: duration=mini(12,duration)
				u.force_move_until=b.time+duration
				u.march_since=u.force_move_until
				u.march_best=gap
				checkpoint(u)
			elif not u.aerial and not tactical and waited>=(13 if u.yield_until>=b.time and not u.people.foot else 30) and not b.transport.collecting(u):
				# A queue with a reserved crossing should restart in order.
				# An ordinary stall still requests a local detour.
				if u.cross_wait<b.time-5 and u.pos.distance_squared_to(u.march_origin)<10.*10. and not progressing(b,u):
					u.route.clear()
					u.shunt_left=0.
					u.retry=0
					u.route_attempt+=1
				checkpoint(u)
				u.march_since=b.time
	if u.force_move_until>b.time and not g.retreat and u.state==Rotation.FRONT:
		u.resume_order=true
		if u.engagement: u.disengage(u.force_move_until)
		u.covering_ally=-1
		u.cover_until=-1
		u.fire_site=null
		u.avoid_until=-1
		if u.concealment: b.Defilade.reset(u)
	if u.aerial or u.people.foot or u.route.is_empty() or u.waypoint>=u.route.size() or u.next_detour>b.time: return
	# The steering arc may leave a formerly clear tangent behind a wall.
	# Re-test after an obstructed turn, without waiting for the order to time out.
	if u.shunt_left!=0. and absf(u.shunt_left)<maxf(.8,u.model.wheel_radius*.24):
		u.next_detour=b.time+9
		if not b.map.passable(u.pos,u.route[u.waypoint],u.swim,u.clearance):
			u.route.clear()
			u.shunt_left=0.
			u.retry=0

# Bend one leg locally, with both halves solved by the normal pathfinder.
# An impassable road is never a license to cut through a wall or across water.
static func elbow(b,u:Squad,goal:Vector2,attempt:int) -> PackedVector2Array:
	var axis:=u.pos.direction_to(goal)
	var radius:=clampf(u.pos.distance_to(goal)*.5,3.,11.)
	var side:=axis.orthogonal()*(1. if attempt%2 else -1.)
	var mid:=u.pos.lerp(goal,.5)
	var start:=(attempt/2)%4
	for j in 4:
		var width:float=radius*[1.,1.65,.52,2.45][(start+j)%4]
		for sign_side in [1.,-1.]:
			var p:Vector2=mid+side*sign_side*width
			if p.x<1. or p.y<1. or p.x>b.map.extent-1. or p.y>b.map.extent-1.: continue
			if b.map.passable(u.pos,p,u.swim,u.clearance) and b.map.passable(p,goal,u.swim,u.clearance):
				return PackedVector2Array([p,goal])
	return PackedVector2Array()

static func route(b,u:Squad) -> PackedVector2Array:
	var goal:=u.goals[u.leg]
	var attempt:=u.route_attempt
	u.parking_route=false
	if attempt>0 and not u.people.foot and u.leg==u.goals.size()-1 and b.map.budget>1 and not u.rider:
		var approach:=ParkingRoute.around(b,u,goal)
		if not approach.is_empty():
			u.bypass_after=b.time+30
			u.parking_route=true
			return approach
	if attempt>0 and u.pos.distance_squared_to(goal)<34.*34.:
		# Turning in place and slow walking through a tight formation do
		# not need a detour when the short final approach is still clear.
		# Wheels may need a setup arc even on an unobstructed bearing.
		if (u.people.foot or u.tracked or attempt%3==1) and b.map.passable(u.pos,goal,u.swim,u.clearance):
			return PackedVector2Array([goal])
		var short:=elbow(b,u,goal,attempt)
		if not short.is_empty(): return short
	# Tracks can pivot in place. Reconnect once from the new position
	# before picking a lateral detour that could send a convoy backwards.
	if u.tracked and attempt==1 and b.map.budget>1:
		var fresh:PackedVector2Array=b.map.route(u.pos,goal,u.swim,u.clearance)
		if not fresh.is_empty(): return fresh
	if attempt>0 and b.map.budget>1:
		var lateral:=u.pos.direction_to(goal).orthogonal()
		var side:=1. if attempt%2 else -1.
		var radius:=minf(74.,14.+8.*((attempt-1)/2%7))
		var mid:=u.pos.lerp(goal,.47) if attempt%4 in [1,2] else u.pos.move_toward(goal,radius)
		var via:Vector2=b.map.safe_point(mid+lateral*radius*side,u.swim,u.clearance)
		if via.distance_squared_to(u.pos)>16.:
			var near:PackedVector2Array=b.map.route(u.pos,via,u.swim,u.clearance)
			if not near.is_empty():
				var far:PackedVector2Array=b.map.route(via,goal,u.swim,u.clearance)
				if not far.is_empty():
					near.append_array(far)
					return near
	var path:PackedVector2Array=b.map.route(u.pos,goal,u.swim,u.clearance)
	# Between two painted column marks, tracks can use the direct dry
	# corridor. The hex chain may otherwise turn a lead tank repeatedly
	# on open ground and hold the entire file behind it. Preserve the
	# original route for water, cliffs, walls and all recovery attempts.
	if attempt==0 and u.leg>0 and u.tracked and path.size()>1 and b.groups[u.group].mode==b.COLUMN and b.map.passable(u.pos,goal,false,u.clearance):
		return PackedVector2Array([goal])
	if path.is_empty() and u.people.foot and attempt>=2:
		path=b.map.foot_bends(u.pos,goal,u.swim,u.clearance)
	if path.is_empty() and b.map.budget>0: u.route_attempt+=1
	return path
