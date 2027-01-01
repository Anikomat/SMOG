extends RefCounted
# Longitudinal controller. Requested speeds are world units per simulation
# second, measured speeds come from the previous *completed* movement step.
const Squad=preload("res://sim/squad.gd")
const DT:=Squad.DT
const MODEL:="res://assets/ground_pace.json"
const INITIAL:={"accel":1.65,"brake":2.5,"deadband":.09,"release":1.6,"follow":1.1,"memory":2.0,"rejoin":2.0,"cautious":.4,"bound":.55}
const BOUNDS:={
	"accel":[1.25,2.85],"brake":[2.1,4.6],"deadband":[.025,.195],
	"release":[.55,2.8],"follow":[.70,1.44],"memory":[1.,5.],
	"rejoin":[1.,6.],"cautious":[.33,.53],"bound":[.53,.74]}
static var policy:=read_policy()

static func read_policy(path:=MODEL) -> Dictionary:
	if not FileAccess.file_exists(path): return INITIAL
	var json:=JSON.new()
	if json.parse(FileAccess.get_file_as_string(path))!=OK: return INITIAL
	return validated(json.data)

static func validated(model:Variant) -> Dictionary:
	if not model is Dictionary or not model.get("parameters") is Dictionary: return INITIAL
	for k in BOUNDS:
		var value:Variant=model.parameters.get(k)
		if not value is float and not value is int: return INITIAL
		if not is_finite(value) or value<BOUNDS[k][0] or value>BOUNDS[k][1]: return INITIAL
	return model.parameters

static func reset(u:Squad):
	u.march_speed=INF
	u.follow_speed=INF
	u.lane_held=false
	u.lane_until=-1
	u.lane_cap=INF
	u.settle_until=-1
	u.throttle=1.

# Gap error changes the requested speed, not the chassis ceiling. The
# braking ramp stays active even if the lead has just stopped for a bend.
static func file_speed(gap:float,front:Squad) -> float:
	var rolling:=front.pos.distance_to(front.prev)/DT if front.moving else 0.
	return maxf(0.,rolling+(gap-4.-.62*rolling)*.52)

static func foot_pace(pace:int) -> float:
	return 1. if pace==0 else float(policy.cautious if pace==1 else policy.bound)

static func throttle(u:Squad,demand:float) -> float:
	# The tactical AI picks a band rather than a gear on every sample.
	# Reacquisition or completion of an order always restores road cruise.
	if demand==1. or absf(demand-u.throttle)>policy.deadband:
		u.throttle=demand
	return u.throttle

static func lane(u:Squad,now:int,column:bool) -> float:
	# A single missing observation must not release a stopped unit straight
	# into the same obstruction. Never query an enemy through the fog.
	if u.close_tick!=now-1 or not is_finite(u.headway):
		if now<=u.lane_until: return u.lane_cap
		u.lane_held=false
		return INF
	var gap:=u.headway-(9. if column else 15.)
	u.lane_held=gap<(.35+float(policy.release) if u.lane_held else .35)
	u.lane_cap=0. if u.lane_held else gap/float(policy.follow)
	u.lane_until=now+roundi(policy.memory)
	return u.lane_cap

static func accelerate(u:Squad,demand:float,limit:float,remaining:float,reverse:=false) -> float:
	# Ramp once per tick, even when a short waypoint carries the unused time
	# into the next leg. Crew loss, terrain, traffic and fire orders are caps.
	var foot:=u.people.foot
	var accel:float=1.18 if foot else float(policy.accel)*(1. if u.tracked else 1.28)/u.crew_delay()
	var brake:float=1.62 if foot else float(policy.brake)*(1. if u.tracked else 1.16)
	var travel:=u.prev-u.before
	var measured:=travel.length()/DT
	if not foot and (travel.dot(Vector2.from_angle(u.heading))<0.)!=reverse:
		measured=0.
	var target:=move_toward(measured,demand,DT*(accel if demand>measured else brake))
	if is_finite(remaining):
		# Integrate backward from zero at the final mark. Internal hex
		# waypoints have no stop line. The final tick may consume the mark.
		var step:=brake*DT
		var arrival:=maxf(step,sqrt(step*step*.25+2.*brake*remaining)-.5*step)
		limit=minf(limit,arrival)
	return minf(target,limit)
