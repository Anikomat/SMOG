extends RefCounted
const Catalog=preload("res://sim/air_catalog.gd")
enum { READY, INBOUND, PATROL, PURSUE, ATTACK, EXTEND, RETURN, SERVICE, LOST }
const BREAK_SPEED:=.86
const DESCENT_RATE:=202.
const BANK_LOSS:=.145
const STATUS:=["待命","进场","巡场","追击","攻击","脱离","返航","整备","损失"]

var id:int
var index:int
var team:int
var model:Dictionary
var kind:int
var flight:int
var fixed:=true
var active:=false
var state:=READY
var hp:=0.
var launch_hp:=0.
# Only a newly paid hull still in SERVICE can be cancelled and refunded.
var pending_cost:=0
var rounds:=0
var missiles:=0
var bombs:=0
var flares:=0
var decoy_ready:=-1
# Second store of a pair. Only the launch time and rack are retained:
# every physical launch must still have a visible, safe target.
var next_store:=-1
var bombing:=false
var fuel:=0.
var service:=0.
var pos:=Vector2.ZERO
var prev:=Vector2.ZERO
var before:=Vector2.ZERO
var velocity:=Vector2.ZERO
var heading:=0.
var turn_from:=0.
var turn_before:=0.
var bank:=0.
var old_bank:=0.
var last_bank:=0.
var speed:=0.
var altitude:=0.
var old_alt:=0.
var last_alt:=0.
var home:=Vector2.ZERO
var wing_offset:=Vector2.ZERO
var sweeping:=false
var sweep_goal:=Vector2.ZERO
var ingress:=Vector2.RIGHT
var outward:=Vector2.LEFT
var exit_gate:=Vector2.INF
var exit_bias:=0.
# Only display persistence is extended. Fire control uses confirmed tracks.
var last_report:Dictionary={}
var visible_until:=-1
var seen:=-1:
	set(value):
		seen=value
		visible_until=value+6 if value>=0 else -1
		if value<0: last_report={}
const NO_TARGET:=-2147483647
var target:=NO_TARGET
var lock:=0.
var cooldown:=0.
# Outbound time is bounded independently of the contact list. The director
# can change this sortie's assignment but cannot reset its attack budget.
var sortie_until:=-1
var contact_until:=-1
var follow_until:=-1
var release_heading:=0.
var last_target:=NO_TARGET
var evade_until:=-1
var break_side:=1.
var first_tick:=0
var stationed:=false
var exit_side:=1.

func _init(flight_id:int,team_id:int,type:int,member:int,era:=1,nato:=false):
	id=-1-Catalog.FORMATION*flight_id-member
	index=member
	flight=flight_id
	team=team_id
	kind=type
	model=Catalog.jet(type,era,nato)
	refill()

func refill(repair:=true):
	if repair: hp=model.hp
	pending_cost=0
	fuel=model.fuel
	rounds=model.ordnance
	missiles=model.missiles
	bombs=model.bombs
	flares=model.flares
	decoy_ready=-1
	next_store=-1
	service=0.
	state=READY
	active=false
	seen=-1

func turnaround(replacement:=false):
	next_store=-1
	service=model.service+(1.-hp/model.hp)*22. if not replacement else model.service+20.
	if replacement: hp=model.hp
	active=false
	state=SERVICE
	seen=-1
	velocity=Vector2.ZERO

func launch(at:Vector2,dest:Vector2,now:int,extent:float,dt:float):
	launch_hp=hp
	pos=at
	prev=at
	before=at
	home=at
	ingress=Vector2.RIGHT if team==0 else Vector2.LEFT
	outward=-ingress
	exit_gate=Vector2.INF
	sweeping=false
	sweep_goal=dest
	exit_bias=0.
	heading=at.direction_to(dest).angle()
	turn_from=heading
	turn_before=heading
	speed=model.speed
	velocity=Vector2.from_angle(heading)*speed*Catalog.Pace.MAP_PER_MPS
	bank=0.
	old_bank=0.
	last_bank=0.
	altitude=model.alt*.82
	old_alt=altitude
	last_alt=altitude
	first_tick=now
	stationed=false
	state=INBOUND
	target=NO_TARGET
	lock=0.
	cooldown=1.25/Catalog.FLIGHT_RATE
	seen=-1
	evade_until=-1
	next_store=-1
	var cruise:float=model.speed*Catalog.Pace.MAP_PER_MPS
	sortie_until=now+ceili((1.22*extent/(cruise*.82)+3.2)/dt)
	contact_until=now+ceili(2./dt)
	follow_until=-1
	last_target=NO_TARGET
	release_heading=heading
	active=true

func reset_lock():
	lock=0.
	target=NO_TARGET

func recall():
	if not active: return
	next_store=-1
	state=RETURN
	stationed=false
	reset_lock()

func attacks() -> int:
	return int(model.ordnance)-rounds

func use_bombs(target) -> bool:
	if next_store>=0: return bombing
	if bombs!=missiles: return bombs>missiles
	return bombs>0 and not target.defence and target.model.k not in [1,2]

func leaving() -> bool:
	return state==EXTEND or state==RETURN

func can_attack(tick:int) -> bool:
	if not active or leaving() or tick>=sortie_until: return false
	if next_store>=0: return true
	if rounds<1: return false
	if attacks()==0 or kind==Catalog.BOMBER: return true
	return attacks()<Catalog.MAX_ATTACKS and tick<follow_until

func can_follow(point:Vector2) -> bool:
	# After the initial release, only accept a second shot ahead on the
	# current pass. Never chase a target that has crossed behind the wing.
	var toward:=pos.direction_to(point)
	return Vector2.from_angle(release_heading).dot(toward)>.70 and Vector2.from_angle(heading).dot(toward)>.64

func break_off(extent:float):
	if leaving() or not active: return
	next_store=-1
	state=EXTEND
	stationed=false
	reset_lock()
	var dir:=Vector2.from_angle(heading)
	var homeward:=outward
	# For a near head-on reversal, bank towards the side with room to turn.
	# Keep that choice through roll-in so the jet cannot alternate banks.
	if dir.dot(homeward)<(-.69 if sweeping else -.83):
		# Break away from the other aircraft where there is room on both
		# sides. Near a boundary both wingmen turn toward open airspace.
		var center:=pos-wing_offset if sweeping else pos
		var side_room:=minf(center.y,extent-center.y) if homeward.x!=0. else minf(center.x,extent-center.x)
		# Estimate the diameter at break speed and full bank, with margin
		# for roll-in. Using straight-line cruise here crosses the pair
		# over the centreline on a short map.
		var diameter:=2.2*radius(model.speed*BREAK_SPEED*(1.-BANK_LOSS))
		var lateral:=dir.cross(wing_offset) if not sweeping and side_room>diameter else dir.cross(Vector2.ONE*extent*.5-center)
		exit_side=1. if lateral>=0. else -1.
	else:
		exit_side=1. if dir.cross(homeward)>=0. else -1.

func released(tick:int,dt:float,target_id:int,extent:float,interval:float):
	rounds-=1
	if kind!=Catalog.STRIKER: missiles=rounds
	cooldown=interval
	last_target=target_id
	release_heading=heading
	follow_until=tick+ceili((interval+.86)/dt)
	reset_lock()
	if next_store<0 and (rounds==0 or attacks()>=Catalog.MAX_ATTACKS): break_off(extent)

func reserve() -> float:
	# Budget for a turn, the actual distance home and a landing margin.
	return 18.+pos.distance_to(exit_gate if exit_gate.is_finite() else home)/(model.speed*Catalog.Pace.MAP_PER_MPS)

func radius(at_speed:=-1.) -> float:
	var v:=speed if at_speed<0. else at_speed
	return v*v/(Catalog.Pace.METRES*9.81*tan(deg_to_rad(model.turn)))

# Both distance and heading use the same simulation clock. Roll takes
# time. Airspeed stays positive and the vehicle is never pinned to a map edge.
func steer(aim:Vector2,want_speed:float,want_alt:float,seconds:float):
	before=prev
	prev=pos
	turn_before=turn_from
	turn_from=heading
	last_bank=old_bank
	old_bank=bank
	last_alt=old_alt
	old_alt=altitude
	# Integrate roll, heading, and distance at 20 Hz but publish just one
	# history pair per battle tick for the renderer and the swept hit tests.
	for i in Catalog.SUBSTEPS:
		integrate(aim,want_speed,want_alt,seconds/Catalog.SUBSTEPS)
	velocity=(pos-prev)/seconds
	cooldown=maxf(0.,cooldown-seconds)

func integrate(aim:Vector2,want_speed:float,want_alt:float,seconds:float):
	var h:=seconds*Catalog.AIR_TIME
	var delta:=angle_difference(heading,(aim-pos).angle())
	var limit:=deg_to_rad(model.turn)
	var desired:=clampf(atan(delta*speed/(9.81*1.55)), -limit,limit)
	# Anticipate roll-out and avoid oscillation around the desired heading.
	if delta*bank>0. and absf(delta)<absf(9.81*tan(bank)*bank/(2.3*speed)): desired=0.
	bank=move_toward(bank,desired,deg_to_rad(72.)*h)
	var load:=absf(bank)/limit
	var target_speed:=clampf(want_speed*(1.-load*BANK_LOSS),model.speed*.70,model.dash)
	var prior_speed:=speed
	speed=move_toward(speed,target_speed,h*(13. if speed<target_speed else 21.))
	var turn:=9.81*tan(bank)*h/maxf(1.,(speed+prior_speed)*.5)
	var travel:=Vector2.from_angle(heading+turn*.5)*(prior_speed+speed)*.5*h/Catalog.Pace.METRES
	heading=wrapf(heading+turn,-PI,PI)
	pos+=travel
	altitude=move_toward(altitude,want_alt,h*(156. if want_alt>altitude else DESCENT_RATE))
	fuel=maxf(0.,fuel-seconds*(1.+.15*load+.35*maxf(0.,speed/model.speed-1.)))
