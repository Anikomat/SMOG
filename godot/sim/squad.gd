extends RefCounted
# The moving entity shared by land command, fire control and air defence.
const FireSite=preload("res://sim/fire_site.gd")
const Personnel=preload("res://sim/personnel.gd")
var car:RefCounted

func riding_car() -> bool:
	return car!=null and car.mode==car.MOUNTED

func collecting_car() -> bool:
	return car!=null and car.mode==car.COLLECT

const DT:=.2
const ISOLATED_HEALTH:=.92
# The formation fills the first open position of this model, independent
# of which sanctioned vacancy was funded. Neither ID is the unit ID.
var spear_depth:=0.
var slot:=-1
var roster_slot:=-1
var staging:=false
# Only a new ticket starts unjoined. Separation never resets this record.
var joined:=true
var in_body:=true # Current spatial membership, independent of the permanent credit.
var split_since:=-1
var rejoin_point:=Vector2.INF
var rejoin_after:=-1
var rejoin_idle:=false
var brush_until:=-1
# No owning link to the threat or to a friendly screen.
var concealment:=0
var cover_probe:=-1
var covered_from:=-1
var last_escape:=-100
var prone:=false
# Positive at the start of going down, negative on rising. Recorded after
# the complete stance decision, never inside an individual render pass.
var stance_tick:=0
var duck_until:=-1
var duck_after:=-1

func record_stance(now:int):
	if prone==(stance_tick>0): return
	# On an early reversal start partway through the other movement.
	# The stamp is in simulation ticks so recordings and peers agree.
	var partial:=maxi(0,4-(now-absi(stance_tick))) if stance_tick else 0
	stance_tick=maxi(1,now-partial)*(1 if prone else -1)
var cover_axis:=Vector2.RIGHT

# A local action never owns the command, destination or formation slot.
# Only fixed, previously checked marks may survive a lost observation.
class Engagement:
	enum { RIDE, CLOSE, FIRE, SUPPORT }
	var mode:int
	var order:int
	var leg:int
	var until:int
	var focus:Vector2
	var target:WeakRef
	var partner:WeakRef
	var marks:=PackedVector2Array()
	var covered:=false
	var low:=false
	var slot:=-1
	var gunner:=-1
	var last_seen:=-1
	func _init(action:int,g,u,v,limit:int):
		mode=action
		order=g.order_id
		leg=u.leg
		until=limit
		if v:
			target=weakref(v)
			focus=v.pos

var engagement:Engagement
var review_at:=0
var bound_after:=-1
var incoming:=-100

func deploying() -> bool:
	return engagement!=null and engagement.mode!=Engagement.RIDE

func disengage(after:=0):
	engagement=null
	review_at=after

var wait_since:=-1
var regroup:=false
# Requested world speeds. They never replace the terrain or emergency caps.
var march_speed:=INF
var follow_speed:=INF
var panels:=0
var last_face:=-1
var last_pen:=0.
var last_plate:=0.
var last_hit:=-100
var fixed:=false
var aerial:=false
var tracked:=false
var defence:=false
var altitude:=0.
var old_alt:=0.
var last_alt:=0.
var velocity:=Vector2.ZERO
var air_lock:=0.
var air_target:=-2147483648
var last_aa_fire:=-100000
var man_rounds:=0
var man_hold:=-1
var man_ready:=-1

func has_launcher() -> bool:
	return people.foot and man_rounds>0 and people.health[-1]>0.

# Units waiting at the gate can defend it. Units moving to a door,
# inside a vehicle or structure, or recovering from a retreat cannot.
func can_watch_air(retreat:bool) -> bool:
	return has_launcher() and not riding_car() and not ride and garrison<0 and house_goal<0 and state==0 and not retreat

var last_clash:=-100
var posture:=PackedFloat32Array()
# Local fire control and driving use the last visible contact sample only.
var close_tick:=-100
var headway:=INF
var approach_speed:=1.
var throttle:=1.
var lane_held:=false
var lane_until:=-1
var lane_cap:=INF
var settle_until:=-1
var drive_load:=Vector3.ZERO
var fire_site:FireSite
var site_after:=0
var fire_window:=Vector4i(-100,0,-1,-1)
var covering_ally:=-1
var cover_focus:=Vector2.INF
var cover_until:=0
var cover_after:=0
var secure_after:=0
# The intent network can modulate a squad decision without changing
# the group's command or the base policy's action space.
var intent_pace:=1
var intent_shape:=1
var intent_lead:=0.
var pace:=0
var shape:=0
var aim:=0
var hold_fire:=false
var next_plan:=0
var site_chosen:=false
var bend:=Vector2.INF
var recheck:=0
var contact:=Vector2.ZERO
var contact_until:=-1
# Mutual references use IDs and a weak link so casualties cannot retain a group.
var garrison:=-1
var house_goal:=-1
var house_order:=-1
var house_gate:=Vector2.INF
var house_timeout:=0
var house_cover_until:=-1
var house_after:=0
var passed_house:=-1
var ride:WeakRef
var rider:WeakRef
var boarding:=false
var ride_review:=-1
var rendezvous_until:=-1
var remount_after:=0
var failed_lift_order:=-1
var ride_origin:=Vector2.INF
var ride_check:=0
var last_drop:=Vector2.INF
var clearance:=.26
var traffic_body:=-1
var yield_until:=-1
var cross_wait:=-100
var back_out:=false
var parking_back:=-100
var lane_guide:=Vector2.INF
var blocked_tick:=-1
var crash_until:=-1
var last_collision:=-100
var last_hit_by:WeakRef
var last_hit_team:=-1
func embarked() -> bool: return ride!=null and not boarding
var people:=Personnel.new()
var state:=0
var station:=-1
var started:=0
var service_deadline:=-1
var arrival:=0
var saved:=Vector2.ZERO
var saved_leg:=0
var saved_order:=0
var depart_strength:=0.0
var retry_service:=0
var progress:=0
func crew_delay() -> float:
	return 1.0+.9*(1.0-float(people.alive)/model.seats)

var role:int
var protection:int
var model: Dictionary
var id: int
var team: int
var group: int
var pos: Vector2
var prev: Vector2
var before: Vector2
var motion_start:=-100
var turn_before := 0.0
var face: float
var heading := 0.0
var turn_from := 0.0
# Hull and mount are authoritative simulation angles. Aiming is bounded
# relative to the moving hull, even when the hull counter-rotates.
var gun_before := 0.0
var gun_from := 0.0
var gun_yaw := 0.0
var last_shot := -100
var carriage:=Vector3.ZERO
var travel := 0.0
var drive_yaw:=INF
# Vehicle spacing changes the next steering request, never the position.
var steering_force:=Vector2.ZERO
var formation_mark:=Vector2.INF
var formation_order:=-2
var bypass_after:=-1
var parking_route:=false
var bypass_mark:=Vector2.INF
var shunt_dest:=Vector2.INF
var shunt_left:=0.
var turn_left:=0.
var turn_step:=0.
var slewing:=false
var sight_tick:=-100
var sight_id:=-1
var sight_slot:=-1
var sight_angle:=0.
var steady_at:=-1
var locked:WeakRef
var search_at:=0
var mission:=Vector2.INF
var mission_zone:=Vector3.ZERO
var spot:WeakRef

# One angular budget per step, including the tail of a previous route leg.
# Large corners require a pivot. Keep rolling through small path corrections.
func steer(bearing:float,seconds:float):
	face=bearing
	if people.foot: return
	if is_inf(drive_yaw):
		drive_yaw=heading
		turn_step=model.hull_step/crew_delay()
		turn_left=turn_step
	var diff:=angle_difference(drive_yaw,bearing)
	var limit:=minf(turn_left,turn_step*seconds/DT)
	var yaw:=clampf(diff,-limit,limit)
	drive_yaw+=yaw
	turn_left-=absf(yaw)

func orient(now:int):
	var delta_pos:=pos-prev
	turn_before=turn_from
	turn_from=heading
	if people.foot: return
	if not aerial and before==prev and delta_pos.length_squared()>.0001: motion_start=now
	# Signed distance keeps wheel and tread phase continuous in reverse.
	travel+=delta_pos.length()*(-1. if delta_pos.dot(Vector2.from_angle(heading))<0. else 1.)
	gun_before=gun_from
	gun_from=gun_yaw
	var driving:=not is_inf(drive_yaw)
	if driving:
		heading=wrapf(drive_yaw,-PI,PI)
		drive_yaw=INF
	else:
		turn_step=model.hull_step/crew_delay()
		if aerial: heading=rotate_toward(heading,face,turn_step)
		elif delta_pos.length_squared()>.01: heading=rotate_toward(heading,delta_pos.angle(),turn_step)
	slewing=absf(angle_difference(turn_from,heading))>.0001
	if model.k==4:
		var transport:=4. if delta_pos.length_squared()>.01 and now-last_shot>2 and sight_tick<now-1 else 0.
		carriage=Vector3(carriage.y,carriage.z,move_toward(carriage.z,transport,1.))
	# Traverse back to the bow after a brief hold on the last observed
	# bearing. A later fire-control request replaces this idle pose.
	if model.ring_step==0.:
		gun_yaw=heading
		return
	var idle:=heading
	if state==0:
		if now-sight_tick<=7: idle=sight_angle
		elif contact_until>=now and not defence: idle=(contact-pos).angle()
	rotate_mount(idle)

func rotate_mount(angle:float):
	# Always start at the previous relative azimuth. This prevents a second
	# slot, an idle update or a second call from buying another slew step.
	var old:=angle_difference(turn_from,gun_from)
	var target:=angle_difference(heading,angle)
	var arc:float=model.yaw_arc
	var speed:float=model.ring_step/crew_delay()
	var local:float
	if arc<PI:
		local=move_toward(clampf(old,-arc,arc),clampf(target,-arc,arc),speed)
	else:
		local=rotate_toward(old,target,speed)
	gun_yaw=wrapf(heading+local,-PI,PI)

func aim_mount(now:int,angle:float):
	if aerial:
		# The flight controller spends the yaw budget. A sight cannot
		# turn the fuselage independently while the aircraft is moving.
		gun_yaw=heading
	else:
		# Turn a parked, limited-traverse carriage under its gun. A route
		# command has precedence. Never rotate a tank hull to chase a shot.
		var arc:float=model.yaw_arc
		if arc>0. and arc<PI and not moving and not slewing and absf(angle_difference(heading,angle))>arc:
			heading=rotate_toward(turn_from,angle,turn_step)
			slewing=true
		rotate_mount(angle)
	if model.k==4: carriage.z=move_toward(carriage.y,0.,1.)
	sight_angle=angle
	sight_tick=now

func track(now:int,who:int,slot:int,point:Vector2,w:Dictionary) -> bool:
	var angle:float=(point-pos).angle()
	var cone:float=w.cone
	var fresh:=sight_tick<now-1 or sight_id!=who or sight_slot!=slot
	sight_id=who
	sight_slot=slot
	aim_mount(now,angle)
	if absf(angle_difference(gun_yaw,angle))>cone or (w.indirect and (carriage.z>0. or (model.id==15 and slewing))):
		steady_at=-1
		return false
	if steady_at<0 or fresh:
		# A weapon already laid on the bearing can take a snap shot. A
		# traversing mount first has to settle. Loading continues in parallel.
		var laid:=fresh and absf(angle_difference(gun_from,angle))<=cone
		steady_at=now if laid else now+int(model.settle)
	return now>=steady_at

var hp: float
var isolated:=false
# Keep wounds in normal HP so losing and regaining the route never
# inflicts attrition, heals casualties or creates a repair bill.
func health_scale() -> float:
	return ISOLATED_HEALTH if isolated else 1.

var ammo := 100.0
var at_rounds:=0

func can_fire(w:Dictionary) -> bool:
	return not riding_car() and supplied(w)

func supplied(w:Dictionary) -> bool:
	return at_rounds>0 if w.anti_tank else ammo>=w.cost

func ammo_level() -> float:
	var percent:=ammo
	if model.at_capacity>0: percent=minf(percent,100.*at_rounds/model.at_capacity)
	if people.foot and man_rounds<model.manpads.rounds: percent=minf(percent,40.)
	return percent

func out_of_ammo() -> bool:
	return model.k!=5 and ((is_finite(model.min_cost) and ammo<model.min_cost) or (model.at_capacity>0 and at_rounds==0))

var cargo: float
var freight:=false
var exit_survey:RefCounted
var next_route_check:=0
var delivery_point:=Vector2.INF
var delivered:=0.
var cooldown := PackedFloat32Array()
var round_index := PackedInt32Array()
var goals := PackedVector2Array()
var column_wait:=-1
var march_leg:=-1
var march_since:=-1
var march_best:=INF
var march_origin:=Vector2.ZERO
var march_waypoint:=0
var next_detour:=0
var route_attempt:=0
var force_move_until:=-1
var resume_order:=false
var leg := 0
var route := PackedVector2Array()
var waypoint := 0
var retry := 0
# Only display persistence is extended. Fire control uses confirmed tracks.
var last_seen_at:=Vector2.ZERO
var last_seen_alt:=0.
var visible_until:=-1
var seen:=-1:
	set(value):
		seen=value
		visible_until=value+6 if value>=0 else -1
		if value>=0:
			last_seen_at=pos
			if aerial: last_seen_alt=altitude
var engaged_until := -1
var avoid_until := -1
var avoid := Vector2.ZERO
var response := -1
var source := -1
var moving := false
var swim: bool
var speed: PackedFloat32Array

# Crossing the map boundary starts a new pose history, not a new vehicle.
# Preserve crew, damage, inventory, delivery credit, identity and slots.
func reset_truck_pose(point:Vector2,now:int):
	pos=point
	prev=point
	before=point
	last_seen_at=point
	seen=-1
	isolated=false
	in_body=false
	moving=false
	motion_start=-100
	velocity=Vector2.ZERO
	heading=PI*team
	face=heading
	turn_before=heading
	turn_from=heading
	gun_before=heading
	gun_from=heading
	gun_yaw=heading
	drive_yaw=INF
	turn_left=0.
	turn_step=0.
	slewing=false
	drive_load=Vector3.ZERO
	steering_force=Vector2.ZERO
	traffic_body=-1
	yield_until=-1
	cross_wait=-100
	back_out=false
	parking_back=-100
	lane_guide=Vector2.INF
	blocked_tick=-1
	crash_until=-1
	brush_until=-1
	shunt_left=0.
	shunt_dest=Vector2.INF
	bypass_mark=Vector2.INF
	bypass_after=-1
	formation_order=-2
	formation_mark=Vector2.INF
	parking_route=false
	route.clear()
	goals.clear()
	leg=0
	waypoint=0
	retry=0
	column_wait=-1
	regroup=false
	wait_since=-1
	march_leg=-1
	march_since=-1
	march_origin=point
	march_best=INF
	next_detour=0
	route_attempt=0
	force_move_until=-1
	resume_order=false
	next_route_check=0
	exit_survey=null
	freight=false
	delivery_point=Vector2.INF
	station=-1
	service_deadline=-1
	progress=0
	locked=null
	spot=null
	mission=Vector2.INF
	mission_zone=Vector3.ZERO
	sight_id=-1
	sight_slot=-1
	sight_tick=-100
	sight_angle=heading
	search_at=0
	steady_at=-1
	contact_until=-1
	contact=Vector2.ZERO
	last_hit_by=null
	last_hit_team=-1
	close_tick=-100
	headway=INF
	engaged_until=-1
	avoid_until=-1
	response=-1
	source=-1
	fire_site=null
	fire_window=Vector4i(-100,0,-1,-1)
	covering_ally=-1
	hold_fire=false
	next_plan=now+1+id%5

# The same living member carries the group's map marker and its capture
# position. For a garrison the marker is attached to the building.
func badge_member() -> int:
	if not people.foot: return -1
	var best:=-1
	var distance:=INF
	for i in people.health.size():
		if people.health[i]<=0: continue
		var d:=pos.distance_squared_to(people.pos[i])
		if d<distance:
			best=i
			distance=d
	return best

func badge_position() -> Vector2:
	if not people.foot or garrison>=0: return pos
	var member:=badge_member()
	return people.pos[member] if member>=0 else Vector2.INF
