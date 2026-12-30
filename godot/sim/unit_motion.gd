extends RefCounted
## Translate a group order into individual goals, then advance one unit
## along that route each tick. No purchases, casualties or order history.
const FirePace=preload("res://sim/fire_pace.gd")
const Progress=preload("res://sim/order_progress.gd")
const Drive=preload("res://sim/drive.gd")
const Squad=preload("res://sim/squad.gd")
const Catalog=preload("res://sim/air_catalog.gd")
const Garrison=preload("res://sim/garrison.gd")
const Terrain = preload("res://sim/terrain.gd")
const Defilade=preload("res://sim/defilade.gd")
const Rotation = preload("res://sim/rotation.gd")
const Group=preload("res://sim/battlegroup.gd")
const DT:=Squad.DT

static func assign(b,g:Group,u:Squad,i:int):
	var map:Terrain=b.map
	var time:int=b.time
	if u.state!=Rotation.FRONT: return
	u.regroup=false
	Defilade.reset(u)
	Progress.restart(b,g,u)
	u.wait_since=-1
	u.next_plan=mini(u.next_plan,time+1+u.id%5)
	u.hold_fire=false
	u.search_at=0
	u.site_chosen=false
	u.shunt_left=0.
	u.bend=Vector2.INF
	u.recheck=0
	if u.people.relay: u.people.release()
	u.approach_speed=1.
	u.fire_site=null
	u.site_after=0
	u.fire_window=FirePace.EMPTY
	if u.people.foot: u.people.fire_windows.fill(FirePace.EMPTY)
	u.covering_ally=-1
	u.cover_until=0
	u.cover_after=0
	u.secure_after=0
	u.leg = 0
	u.waypoint = 0
	u.route.clear()
	u.goals.clear()
	u.retry = 0
	if g.mode == b.HOLD or g.line.is_empty():
		return
	var n := maxi(g.size, 1)
	if u.slot>=0 and g.mode!=b.ADVANCE: i=u.slot
	var side := (float(i % g.columns) - (g.columns-1)*.5) * 15
	var last := g.line.size() - 1
	if g.mode == b.ADVANCE:
		var place:=g.position_in_rank(b.data.units,u,i)
		i=place.x
		n=place.y
		# Keep the ordered frontage. A narrow sector gets staggered ranks
		# on the approach side rather than several goals at the same point.
		var span:=g.path.get_baked_length()
		var files:=clampi(floori(span/13.),1,n)
		var rank:=i/files
		var count:=mini(files,n-rank*files)
		var fraction:=(float(i%files)+.5)/maxi(1,count)
		var mark:=g.path.sample_baked(span*fraction)
		if rank>0:
			# If even five ranks won't fit, keep the front on the requested
			# segment and fan the remaining squads out behind its midpoint.
			var lateral:=4. if rank%2 else -4.
			if n>5*files:
				var reserve:=ceili((n-files)/4.)
				var row:=(i-files)/reserve
				var width:=mini(reserve,n-files-row*reserve)
				rank=row+1
				mark=g.path.sample_baked(span*.5)
				lateral=((i-files)%reserve-(width-1)*.5)*17.+(2. if rank%2 else -2.)
			var back:=mark.direction_to(g.entry)
			if back==Vector2.ZERO: back=Vector2.LEFT if g.team==0 else Vector2.RIGHT
			var candidate:=mark+back*minf(60.,rank*16.)+back.orthogonal()*lateral
			if u.aerial or map.passable(mark,candidate,u.swim,u.clearance): mark=candidate
		u.goals.append(mark)
	elif g.spear:
		g.spear.goals(b,g,u,i)
	elif g.mode == b.COLUMN:
		for j in g.line.size():
			var dir := g.line[maxi(0, j - 1)].direction_to(g.line[mini(last, j + 1)])
			# All files reach the exit of the ordered corridor. Pack the
			# final ranks tightly instead of cutting off a whole bend.
			var depth:=minf(30.,(i/g.columns)*6.) if j==last else 0.
			if j==last and last>0: depth=minf(depth,g.line[last-1].distance_to(g.line[last])*.25)
			var spread:=side
			if j==last and i/g.columns>5: spread+=(1. if i%2 else -1.)*6.*(i/g.columns-5)
			u.goals.append(g.line[j] + dir.orthogonal() * spread - dir * depth)
	else:
		u.goals.append(g.line[last] + Vector2.RIGHT.rotated(i * 2.4) * sqrt(i) * 12)
	if (u.model.k >= 4 or u.defence) and g.mode==b.ADVANCE:
		var rear := 92 if u.model.k==5 else 190
		if u.defence: rear=88 if u.model.id==Catalog.SAM else 42
		var d := u.goals[-1].distance_to(g.entry)
		u.goals[-1] = u.goals[-1].move_toward(g.entry,minf(rear,d*.45))
	for j in u.goals.size():
		var goal := u.goals[j].clampf(2, map.extent-2)
		if u.aerial: u.goals[j]=goal
		elif j==u.goals.size()-1:
			u.goals[j]=map.landing(goal,u.swim,g.id*31+u.slot if u.slot>=0 else u.id,u.clearance)
			if u.id==g.shelter_squad and g.shelter_id>=0 and g.mode==b.MOVE:
				var gate:=Garrison.door(b,u,g.shelter_id)
				if gate.is_finite(): u.goals[j]=gate
		else:
			u.goals[j]=goal if u.aerial else map.safe_point(goal,u.swim,u.clearance)

static func move(b,u:Squad,g:Group):
	var map:Terrain=b.map
	var time:int=b.time
	u.before = u.prev
	u.prev = u.pos
	u.moving = false
	if u.ride or time<=u.crash_until or u.staging: return
	if b.transport.collecting(u):
		b.transport.pickup(b,u)
		return
	if u.garrison>=0:
		for seat in u.people.facing.size():
			u.people.last_face[seat]=u.people.old_face[seat]
			u.people.old_face[seat]=u.people.facing[seat]
		return
	if u.house_goal>=0:
		b.quarters.approach(b,u)
		return
	if u.aerial:
		b.air.helicopter(b,g,u)
		return
	if u.state in [Rotation.WAITING,Rotation.WORKING]: return
	if u.state==Rotation.FRONT and time<u.avoid_until and not g.retreat:
		var cell:=map.index(u.pos)
		var drift:float=b.environment.mobility(cell,u.people.foot,u.tracked)
		drift*=minf(1.,u.speed[map.tiles[cell]])
		var rate:float=u.model.speed*drift
		if u.brush_until>=time: rate*=.6
		if rate<=0.: return
		if u.people.foot:
			var next:=u.pos.move_toward(u.avoid,rate*DT)
			if next!=u.pos and map.passable(u.pos,next,u.swim,u.clearance):
				u.face=(next-u.pos).angle()
				u.pos=next
				u.moving=true
		else:
			Drive.advance(u,map,u.avoid,b.traffic.safe_speed(u,u.avoid,rate/u.crew_delay(),DT),DT,true)
		if u.moving: u.route.clear()
		return
	if u.regroup and u.state==Rotation.FRONT and not g.retreat: return
	var speed_limit:=2.75 if time<=u.yield_until else INF
	if g.spear and u.state==Rotation.FRONT:
		speed_limit=minf(speed_limit,g.spear.limit(b,g,u))
		if speed_limit<=0.: return
	elif u.state==Rotation.FRONT and g.mode==b.COLUMN and u.leg==0 and g.units.size()>g.columns and not u.goals.is_empty():
		var row := g.units.find(u)-g.columns
		if row>=0:
			var ahead := g.units[row]
			if ahead.state==Rotation.FRONT and not ahead.ride and ahead.garrison<0 and ahead.leg==u.leg:
				# Follow the file continuously. A binary 8-unit gate made a
				# faster follower brake to zero whenever it caught up.
				var headroom:=u.pos.distance_to(u.goals[0])-ahead.pos.distance_to(u.goals[0])
				if headroom<=3.:
					if u.column_wait<0: u.column_wait=time
					if time-u.column_wait<[50,30,10][g.tempo]: return
				else:
					u.column_wait=-1
					speed_limit=minf(speed_limit,(headroom-3.)/1.1)
	if u.leg >= u.goals.size() or time < u.retry:
		return
	var tactical:=u.state==Rotation.FRONT and not g.retreat and not u.resume_order and g.mode in [b.ADVANCE,b.COLUMN]
	var braking:=0
	if tactical and time<=u.fire_window.x:
		if u.sight_tick<time-1 or u.sight_id!=u.fire_window.z or u.sight_slot!=u.fire_window.w:
			u.fire_window=FirePace.EMPTY
		else:
			braking=u.fire_window.y
			if braking==FirePace.STOP and g.mode==b.ADVANCE: return
	var site:=u.fire_site if tactical and not u.people.foot else null
	if site and site.arrived>=0: return
	if tactical and g.mode==b.ADVANCE and u.covering_ally>=0: return
	var cruise:=1.
	if tactical and u.engaged_until>=time and g.mode==b.ADVANCE:
		if u.people.foot:
			if not b.tactics or (u.pace==1 and (time+u.id)%10<6) or (u.pace==2 and (time/5+u.id)%2==0): return
		else:
			cruise=u.approach_speed*[1.,.62,.76][u.pace]
	if tactical and u.pace==1 and u.response>=time and u.model.k>=4: return
	if not u.people.foot:
		u.throttle=move_toward(u.throttle,cruise,.14)
		# Keep a clear firing lane on contact. Only a visible, engageable
		# enemy directly ahead limits travel. Passing and egress stay free.
		if tactical and u.close_tick==time-1 and is_finite(u.headway):
			var clearance:=u.headway-(9. if g.mode==b.COLUMN else 15.)
			if clearance<.35: return
			speed_limit=minf(speed_limit,clearance/.92)
	# Carry unused travel time through bends and closely spaced hand-drawn points.
	var remaining := DT
	while remaining>.00001 and u.leg<u.goals.size():
		if u.route.is_empty():
			u.route = Progress.route(b,u)
			if u.route.is_empty() and u.rider and map.budget>0:
				u.route=b.transport.drop_route(b,g,u)
			if u.route.is_empty():
				u.retry = time + (1 if map.budget == 0 else (6 if u.route_attempt<=3 else 30))
				return
			u.waypoint = 0
		var dest := site.point if site else u.route[u.waypoint]
		var ground_cell:=map.index(u.pos)
		var speed := float(u.model.speed)*u.speed[map.tiles[ground_cell]]
		speed*=b.environment.mobility(ground_cell,u.people.foot,u.tracked)
		if tactical and b.tactics: speed*=[1.,.94,.97][u.pace]
		if braking==FirePace.SLOW: speed*=FirePace.CREEP
		if u.model.k!=0:
			speed*=u.throttle/u.crew_delay()
			if u.brush_until>=time: speed*=.60 if u.tracked else .42
		speed=minf(speed,speed_limit)
		if speed<=0: return
		if u.people.foot:
			var distance:=u.pos.distance_to(dest)
			if distance>.00001: u.face=(dest-u.pos).angle()
			var next:=u.pos.move_toward(dest,speed*remaining)
			if not map.passable(u.pos,next,u.swim,u.clearance):
				u.route.clear()
				return
			u.moving=u.moving or next!=u.pos
			u.pos=next
			if u.pos!=dest: return
			remaining-=distance/speed
		else:
			speed=b.traffic.safe_speed(u,dest,speed,DT)
			remaining=Drive.advance(u,map,dest,speed,remaining)
			if u.pos.distance_squared_to(dest)>Drive.EPS*Drive.EPS: return
		if site:
			if site.stop:
				site.arrived=time
				return
			# Resume the pending route, including unused travel time.
			u.fire_site=null
			site=null
			continue
		u.waypoint += 1
		if u.waypoint == u.route.size():
			u.route.clear()
			u.leg += 1
