extends RefCounted
## A short, optional approach to the main badge. It is never a new order.
## A moving wing keeps all its marks. Only idle stragglers get a temporary
## goal of their own, and the main body never waits for this manoeuvre.
const Group=preload("res://sim/battlegroup.gd")
const Squad=Group.Squad
const GRACE:=10
const REFRESH:=20

static func forget(u:Squad):
	u.split_since=-1
	u.rejoin_point=Vector2.INF
	u.rejoin_idle=false

static func cancel(u:Squad):
	if u.rejoin_point.is_finite() and u.state==0:
		if u.rejoin_idle and u.goals.size()==1 and u.goals[0]==u.rejoin_point:
			u.goals.clear()
			u.leg=0
		if not u.route.is_empty() and u.route[-1]==u.rejoin_point:
			u.route.clear()
			u.waypoint=0
	forget(u)

static func available(b,g:Group,u:Squad) -> bool:
	return u.joined and u.hp>0. and not u.staging and not g.halted and not g.retreat and not g.covering(u) \
		and u.state==0 and not u.aerial and u.role<4 and not u.defence and not u.ride and not u.rider \
		and u.house_goal<0 and u.garrison<0 and not u.concealment and not u.fire_site and u.covering_ally<0 and not u.deploying() \
		and maxi(u.avoid_until,maxi(u.engaged_until,u.response))<b.time and b.time-u.last_shot>=GRACE \
		and b.time>u.crash_until and g.mode!=b.COLUMN and not g.spear

# Called once per second, using one badge lookup shared by the stragglers.
static func sample(b,g:Group,u:Squad,pin:Vector2,link:float) -> Vector2:
	var active:=u.rejoin_point.is_finite()
	if u.in_body or not available(b,g,u):
		if u.in_body and u.rejoin_idle and u.leg<u.goals.size() and available(b,g,u): return pin
		cancel(u)
		return pin
	if u.split_since<0: u.split_since=b.time
	if b.time-u.split_since<GRACE or b.time<u.rejoin_after or b.map.budget<=0: return pin
	var idle:bool=g.mode==b.HOLD
	# A larger wave can briefly take the badge on the way in. A defender
	# already holding the rally point must not walk out to meet it.
	if idle and not active and not g.line.is_empty() and u.pos.distance_squared_to(g.line[-1])<=38.*38.: return pin
	# Preserve an arrival route, a completed deployment, every drawn bend,
	# and the vehicle's own manoeuvre around a stalled neighbour.
	if idle and not u.goals.is_empty() and not u.rejoin_idle: return pin
	if not idle and (u.leg!=u.goals.size()-1 or g.line.is_empty() or u.route_attempt>0 or u.resume_order): return pin
	if not pin.is_finite():
		var badge:=g.badge_unit()
		if not badge: return pin
		pin=badge.badge_position()
	var radius:=link
	var dir:=pin.direction_to(u.pos)
	var forward:=Vector2.ZERO
	if not idle:
		var goal:=u.goals[-1]
		var middle:=g.path.sample_baked(g.path.get_baked_length()*.5) if g.mode==b.ADVANCE else g.line[-1]
		radius+=goal.distance_to(middle)
		forward=u.pos.direction_to(goal)
		# A tail already travelling through the body can simply accelerate.
		# Never turn a leader around or narrow an intentionally broad flank.
		if goal.distance_squared_to(u.pos)<link*link or forward.dot(dir)<-.90 or forward.dot(dir)>.06:
			cancel(u)
			return pin
	if u.pos.distance_squared_to(pin)<radius*radius: return pin
	var offset:=dir.rotated(((u.id*7)%9-4)*.079)*(32.+float((u.id*11)%13))
	var target:Vector2=(pin+offset+forward*24.).clampf(2.,b.map.extent-2.)
	if active and target.distance_squared_to(u.rejoin_point)<38.*38. and u.leg<u.goals.size(): return pin
	u.rejoin_after=b.time+REFRESH
	var point:Vector2=b.map.landing(target,u.swim,u.id,u.clearance)
	if not u.people.foot: point=b.Motion.parking(b,g,u,point)
	if point.distance_squared_to(pin)>=u.pos.distance_squared_to(pin): return pin
	# Request a route through the normal budget. An unreachable badge must
	# never discard a valid route to the commander's original destination.
	var route:PackedVector2Array=b.map.route(u.pos,point,u.swim,u.clearance)
	if route.is_empty(): return pin
	u.rejoin_point=point
	u.rejoin_idle=idle
	if idle:
		u.goals=PackedVector2Array([point])
		u.leg=0
	u.route=route
	u.waypoint=0
	u.retry=0
	u.march_since=-1
	u.parking_route=false
	return pin
