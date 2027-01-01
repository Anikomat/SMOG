extends RefCounted
# Short-range chassis guidance beneath the shared hex route. Each step is
# an arc (or its straight limit) along the vehicle's longitudinal axis.
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const Pace=preload("res://sim/ground_pace.gd")
const TRACK_RADIUS:=1.65
const BACK_SPEED:=.52
const EPS:=.0001
static var native:=preload("res://sim/compute.gd").enabled and ClassDB.class_has_method(&"SmogKernel",&"drive_leg")

static func clear_path(u:Squad,map:Terrain,p:Vector2) -> bool:
	return p.x>=1. and p.y>=1. and p.x<=map.extent-1. and p.y<=map.extent-1. and map.passable(u.pos,p,u.swim,u.clearance)

static func chord(yaw:float,turn:float,arc:float) -> Vector2:
	var half_angle:=.5*turn
	return Vector2.from_angle(yaw+half_angle)*(arc if absf(turn)<.0001 else arc*sin(half_angle)/half_angle)

# Return the unused part of the tick only after touching the requested mark.
static func advance(u:Squad,map:Terrain,dest:Vector2,speed:float,seconds:float,evasion:=false,ratio:=1.,to_stop:=INF,traffic=null) -> float:
	# Keep emergency braking, shunts and second legs in the reference path.
	# No state has changed if a blocked arc needs a second manoeuvre.
	if native and map.native and not evasion and not u.moving and is_inf(u.drive_yaw) and u.shunt_left==0. and not u.people.foot and (not map.structures.rows.is_empty() or map.structures.boxes.is_empty()):
		var walls:=map.structures
		var travel:=u.prev-u.before
		var delay:=u.crew_delay()
		var step:PackedFloat64Array=ClassDB.class_call_static(&"SmogKernel",&"drive_leg",
			u.pos,dest,u.swim,u.clearance,map.width,map.pitch,map.has_relief,map.tiles,map.steep,
			walls.stride,Terrain.Structures.BIN,walls.rows,walls.bounds_data,walls.standing,
			travel,u.steering_force,u.heading,u.model.wheel_radius,float(u.model.hull_step),
			speed,seconds,ratio,to_stop,float(Pace.policy.accel)*(1. if u.tracked else 1.28)/delay,
			float(Pace.policy.brake)*(1. if u.tracked else 1.16),u.route_attempt>0,map.extent,delay)
		if not step.is_empty():
			var point:=Vector2(step[0],step[1])
			u.face=step[2]
			u.drive_yaw=step[4]
			u.turn_step=step[5]
			u.turn_left=step[6]
			u.moving=point!=u.pos
			u.pos=point
			return step[3]
	return advance_script(u,map,dest,speed,seconds,evasion,ratio,to_stop,traffic)

# After touching an intermediate mark, spend the rest of this tick on
# the same arc. A second, unrelated turn would slide the hull sideways.
# Only a shallow forward correction may wait until next tick.
static func coast(u:Squad,map:Terrain,dest:Vector2,speed:float,seconds:float,ratio:float,to_stop:float,yaw:float):
	var chord_length:=u.prev.distance_to(u.pos)
	if chord_length<EPS or (u.pos-u.prev).dot(Vector2.from_angle(yaw))<=0.: return
	var arc:=Pace.accelerate(u,speed*ratio,speed,to_stop)*seconds
	if arc<=EPS or u.pos.distance_to(dest)<=arc+speed*Squad.DT: return
	# A very short first chord can amplify coordinate rounding.
	var curvature:=2.*sin(.5*angle_difference(u.heading,yaw))/chord_length
	var radius:float=u.model.wheel_radius if u.model.wheel_radius>0. else TRACK_RADIUS
	if absf(curvature)>1./radius+.00001: return
	var turn:=curvature*arc
	if absf(turn)>minf(u.turn_left,u.turn_step*seconds/Squad.DT): return
	var point:=u.pos+chord(yaw,turn,arc)
	if absf(angle_difference(yaw+turn,(dest-point).angle()))>u.turn_step: return
	if not clear_path(u,map,point) or not map.passable(u.prev,point,u.swim,u.clearance): return
	if not map.passable(point,dest,u.swim,u.clearance): return
	u.steer(yaw+turn,seconds)
	u.pos=point

static func advance_script(u:Squad,map:Terrain,dest:Vector2,speed:float,seconds:float,evasion:=false,ratio:=1.,to_stop:=INF,traffic=null) -> float:
	var offset:=dest-u.pos
	var distance:=offset.length()
	if distance<EPS: return seconds
	var yaw:=u.heading if is_inf(u.drive_yaw) else u.drive_yaw
	var heading:=offset.angle()
	var error:=angle_difference(yaw,heading)
	var wheel:float=u.model.wheel_radius
	var radius:=wheel if wheel>0. else TRACK_RADIUS
	var reverse:=absf(error)>PI*.56 and (evasion or (wheel>0. and distance<radius*3.))
	if reverse: error=angle_difference(yaw+PI,heading)
	# At the last centimetres the map's float precision can put the mark
	# just inside a mathematically impossible steering circle. Ignore only
	# a cross-track error under 0.4 mm, never a real side step.
	if distance<.04 and absf(error)<.12 and absf(sin(error)*distance)<.0002:
		error=0.
	if u.moving and (absf(error)>.0001 or reverse or absf(angle_difference(u.heading,yaw))>.0001):
		# A freight detour can place the next guide inside one turning
		# diameter. Keep the room required for a low-speed gear change.
		if u.freight and distance<2.*radius: return 0.
		if not reverse and not evasion and absf(error)<=u.turn_step and u.steering_force==Vector2.ZERO \
				and not u.lane_guide.is_finite() and not u.bypass_mark.is_finite() and not u.parking_route and u.route_attempt==0:
			coast(u,map,dest,speed,seconds,ratio,to_stop,yaw)
		return 0.
	# Before switching to reverse, spend a short emergency braking stroke
	# along the old axis. Never enter blocked ground or roll through cover.
	if evasion and reverse and u.shunt_left==0.:
		var axis:=Vector2.from_angle(yaw)
		var old_speed:=(u.prev-u.before).dot(axis)/Squad.DT
		if old_speed>.05:
			var braking:=minf(speed*.54,maxf(0.,old_speed-speed*.42))
			if traffic:
				braking=minf(braking,traffic.safe_speed(u,u.pos+axis*speed*seconds,speed,seconds))
			var point:=u.pos+axis*braking*seconds
			if braking>EPS and clear_path(u,map,point):
				u.pos=point
				u.moving=true
			return 0.
	var rate:float=u.model.hull_step/(Squad.DT*u.crew_delay())
	var budget:=rate*seconds
	if not is_inf(u.drive_yaw): budget=minf(budget,u.turn_left)
	# A tracked vehicle may face a new leg in place. A wheeled vehicle
	# must spend road distance on the same manoeuvre.
	var pivot_limit:=.63 if u.prev!=u.before else .39
	if wheel==0. and (absf(error)>pivot_limit or 2.*radius*absf(sin(error))>distance):
		u.steer(yaw+error,seconds)
		return 0.
	# An obstructed steering arc needs room, not a one-tick gear change.
	# Keep the backing leg until a usable angle, a new destination, or
	# another obstacle ends it. The same turn and speed budgets apply.
	if u.shunt_left!=0.:
		if u.shunt_dest==dest:
			var gear:=signf(u.shunt_left)
			var correction:=angle_difference(yaw+(PI if gear>0. else 0.),heading)
			if absf(correction)>.06:
				var cap:=speed*BACK_SPEED
				var backing:=Pace.accelerate(u,cap,cap,absf(u.shunt_left),gear<0.)
				var length:=minf(minf(absf(u.shunt_left),backing*seconds),budget*radius)
				var sweep:=clampf(correction,-length/radius,length/radius)
				var point:=u.pos+chord(yaw,sweep,gear*length)
				if clear_path(u,map,point):
					u.shunt_left=move_toward(u.shunt_left,0.,length)
					u.steer(yaw+sweep,seconds)
					u.moving=true
					u.pos=point
					return 0.
		u.shunt_left=0.
	var force:=u.steering_force
	var bias:=0.
	if force!=Vector2.ZERO and not evasion:
		var axis:=offset/distance
		var weight:=smoothstep(4.,15.,distance)
		bias=axis.cross(force)*.31*weight
		speed*=1.-.28*maxf(0.,-axis.dot(force))*weight
	var aim:=clampf(error+bias,-PI,PI)
	var sine:=sin(aim)
	var curvature:=0.
	var arc_limit:=INF
	var approach:=maxf(2.*radius,.80*speed/rate)
	var close:=distance<=approach and absf(bias)<.00001
	# Pure pursuit. Use a bounded look-ahead at cruise, then fit an exact
	# circle through the final point instead of snapping sideways onto it.
	if absf(aim)>=PI*.5:
		curvature=signf(aim)/radius
	else:
		curvature=2.*sine/minf(distance,approach)
		if close: arc_limit=distance*(aim/sine if absf(aim)>.0001 else 1.)
	if absf(curvature)>1./radius+.00001:
		# The destination lies inside the turning circle. Make room for
		# the next forward arc with a short counter-steered backing arc.
		# A maximum-lock backing arc followed by the equal forward
		# arc retraces itself to the millimetre at short waypoints.
		# Use a wider set-up arc so the return arc passes through the mark.
		reverse=not reverse
		curvature=signf(error)*.5/radius
		arc_limit=INF
	if absf(aim)<.00001 and absf(error)<.00001:
		curvature=0.
		arc_limit=distance
	# Apply the reverse-gear ceiling to the target, not repeatedly to each
	# measured step. Reapplying BACK_SPEED after acceleration stalls in reverse.
	var ceiling:=speed*(BACK_SPEED if reverse else 1.)
	var cruise:=Pace.accelerate(u,ceiling*ratio,ceiling,to_stop,reverse)
	var arc:=minf(arc_limit,cruise*seconds)
	if absf(curvature)>.000001: arc=minf(arc,budget/absf(curvature))
	var turn:=arc*curvature
	var next:=dest if arc>=arc_limit else u.pos+chord(yaw,turn,-arc if reverse else arc)
	# Keep a narrow clear tangent when an earlier turn already failed. A
	# curve may be legal for this tick yet point into the wall on the next.
	var tangent:=not evasion and u.route_attempt>0 and distance<34. and next!=dest and absf(error)>.002
	var clips:=tangent and not map.passable(next,dest,u.swim,u.clearance) and map.passable(u.pos,dest,u.swim,u.clearance)
	if clips or not clear_path(u,map,next):
		# A headland or river bank can deny the turning circle. Tracks
		# pivot onto a clear bearing. Wheels back away on the other arc.
		if wheel==0. and absf(error)>.0001:
			u.steer(yaw+error,seconds)
			return 0.
		if wheel>0. and absf(error)>.0001:
			var cap:=speed*BACK_SPEED
			arc=minf(Pace.accelerate(u,cap,cap,INF,not reverse)*seconds,budget*radius)
			turn=signf(error)*arc/radius
			next=u.pos+chord(yaw,turn,arc if reverse else -arc)
			if clear_path(u,map,next):
				u.shunt_dest=dest
				u.shunt_left=(1. if reverse else -1.)*maxf(0.,radius*.82-arc)
		if not clear_path(u,map,next):
			# Standard arcs may both be too long between adjacent corners.
			# Spend the remaining yaw budget in smaller, fully steered
			# arcs. A wheel must move to turn, even at walking speed.
			if wheel>0. and not evasion and u.route_attempt>0:
				var step:=minf(speed*BACK_SPEED*seconds,budget*radius)
				var sign_yaw:=1. if error>0. else -1.
				for trial in 4:
					if step<=EPS: break
					for gear in [1.,-1.]:
						var sweep:float=sign_yaw*step/radius
						var point:=u.pos+chord(yaw,sweep,gear*step)
						if not clear_path(u,map,point): continue
						u.steer(yaw+sweep,seconds)
						u.pos=point
						u.moving=true
						return 0.
					step*=.5
			if not evasion: u.route_attempt+=1
			u.route.clear()
			return 0.
	u.steer(yaw+turn,seconds)
	u.moving=u.moving or next!=u.pos
	u.pos=next
	return maxf(0.,seconds-arc/cruise) if next==dest else 0.
