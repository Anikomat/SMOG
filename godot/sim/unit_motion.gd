extends RefCounted
## Translate a group order into individual goals, then advance one unit
## along that route each tick. No purchases, casualties or order history.
const FirePace=preload("res://sim/fire_pace.gd")
const Progress=preload("res://sim/order_progress.gd")
const Intent=preload("res://sim/intent_policy.gd")
const Drive=preload("res://sim/drive.gd")
const GroundPace=preload("res://sim/ground_pace.gd")
const Cohesion=preload("res://sim/cohesion.gd")
const Squad=preload("res://sim/squad.gd")
const Catalog=preload("res://sim/air_catalog.gd")
const Garrison=preload("res://sim/garrison.gd")
const Terrain = preload("res://sim/terrain.gd")
const Defilade=preload("res://sim/defilade.gd")
const Rotation = preload("res://sim/rotation.gd")
const Group=preload("res://sim/battlegroup.gd")
const DT:=Squad.DT
const PLAN_SPEED:=[1.,.94,.97]
const CONTACT_SPEED:=[1.,.62,.76]

const GAP:=5.6

# One command can reassign a whole column. Outside reservations do not
# change during that command. Insert our own vehicles in roster order,
# always *after* their final landing point has been chosen.
class Parking:
	const RADIUS:=18.
	var bins:={}
	var ready:=false
	# One unchanged roster per order. Prefix counts include unfilled
	# slots so a reinforcement still gets its place in the front line.
	# Units without a ticket can use the live order in the same batch.
	var roster_support:=PackedInt32Array()
	var live_support:=PackedInt32Array()

	func position_in_rank(models:Array,g:Group,u:Squad,index:int) -> Vector2i:
		var nominal:=u.slot>=0 and u.slot<g.roster.size()
		var prefix:=roster_support if nominal else live_support
		var n:=g.roster.size() if nominal else g.units.size()
		if prefix.is_empty():
			prefix.resize(n+1)
			for i in n:
				var model:Dictionary=models[g.roster[i]] if nominal else g.units[i].model
				prefix[i+1]=prefix[i]+int(Group.echelon(model))
		var slot:=u.slot if nominal else index
		if Group.echelon(u.model): return Vector2i(prefix[slot],maxi(1,prefix[n]))
		return Vector2i(slot-prefix[slot],maxi(1,n-prefix[n]))

	func reserve(v:Squad,own:bool):
		if v.hp<=0. or v.aerial or v.people.foot or v.staging or v.state!=Rotation.FRONT: return
		if own and v.goals.is_empty(): return
		var p:=v.pos if v.leg>=v.goals.size() else v.goals[-1]
		var cell:=Vector2i(floori(p.x/RADIUS),floori(p.y/RADIUS))
		if not bins.has(cell): bins[cell]=[]
		bins[cell].append(p)

	func near(b,g:Group,p:Vector2) -> PackedVector2Array:
		if not ready:
			for wing:Group in b.groups:
				if wing==g or not wing.alive or wing.team!=g.team: continue
				for v:Squad in wing.units: reserve(v,false)
			ready=true
		var result:=PackedVector2Array()
		var cell:=Vector2i(floori(p.x/RADIUS),floori(p.y/RADIUS))
		for y in range(cell.y-1,cell.y+2):
			for x in range(cell.x-1,cell.x+2):
				var list=bins.get(Vector2i(x,y))
				if list==null: continue
				for mark:Vector2 in list:
					if mark.distance_squared_to(p)<RADIUS*RADIUS: result.append(mark)
		return result

static func assign_all(b,g:Group,repartition:=false):
	var batch:Parking
	if g.units.size()>1 and not g.retreat and (g.mode==b.ADVANCE or g.mode==b.MOVE):
		batch=Parking.new()
	for i in g.units.size():
		var u:Squad=g.units[i]
		# Changing the roster is not a new order. Keep an active squad's
		# route, firing solution and cover while the rest of the front
		# makes room. Foot squads do not reserve vehicle parking spots.
		if repartition and u.people.foot and (u.engagement or u.house_goal>=0 or u.garrison>=0 \
				or u.prone or u.avoid_until>=b.time or (u.leg>0 and u.leg<u.goals.size())):
			continue
		assign(b,g,u,i,batch)
		if batch: batch.reserve(u,true)

static func occupied(nearby:PackedVector2Array,p:Vector2) -> bool:
	for point in nearby:
		if p.distance_squared_to(point)<GAP*GAP: return true
	return false

# Reserve a place once at assignment, including the final stops of other
# friendly groups. A neighbouring formation must not continuously push a
# parked tank off its spot as friends pass by. No enemy positions are used.
static func nearby_marks(b,g:Group,u:Squad,p:Vector2) -> PackedVector2Array:
	# A single replacement joining an existing order does not need a grid.
	var nearby:=PackedVector2Array()
	for wing:Group in b.groups:
		if not wing.alive or wing.team!=g.team: continue
		for v:Squad in wing.units:
			# The rest of our formation is about to be assigned in roster order.
			if v==u: break
			if v.hp<=0. or v.aerial or v.people.foot or v.staging or v.state!=Rotation.FRONT: continue
			if wing==g and v.goals.is_empty(): continue
			var mark:=v.pos if v.leg>=v.goals.size() else v.goals[-1]
			if mark.distance_squared_to(p)<Parking.RADIUS*Parking.RADIUS: nearby.append(mark)
	return nearby

static func parking(b,g:Group,u:Squad,p:Vector2,batch:Parking=null) -> Vector2:
	var map:Terrain=b.map
	var nearby:=batch.near(b,g,p) if batch else nearby_marks(b,g,u,p)
	if not occupied(nearby,p): return p
	var cell:=map.hex.cell(p)
	var best:=p
	var cost:=INF
	var bearing:=p.direction_to(u.pos).angle()
	for ring in 3:
		var radius:float=[4.,6.5,10.5][ring]
		for j in 12:
			var q:=p+Vector2.from_angle(bearing+TAU*j/12.)*radius
			if q.x<1. or q.y<1. or q.x>map.extent-1 or q.y>map.extent-1: continue
			if occupied(nearby,q): continue
			var d:=radius+.12*(q.distance_to(u.pos)-p.distance_to(u.pos))
			if map.hex.cell(q)!=cell: d+=2.
			if d>=cost or not map.passable(p,q,u.swim,u.clearance): continue
			cost=d
			best=q
		if cost<radius+1.: break
	return best

static func assign(b,g:Group,u:Squad,i:int,batch:Parking=null):
	var time:int=b.time
	if u.state!=Rotation.FRONT: return
	var same_front:bool=g.mode==b.ADVANCE and not g.retreat and not u.people.foot and not u.aerial and not u.rider
	var preserve:bool=same_front and u.formation_order==g.order_id and u.goals.size()==1
	var previous:=u.goals[0] if preserve else Vector2.INF
	u.formation_order=g.order_id if same_front else -2
	GroundPace.reset(u)
	Cohesion.forget(u)
	u.rejoin_after=-1
	Intent.reset(u)
	u.regroup=false
	Defilade.reset(u)
	Progress.restart(b,g,u)
	u.wait_since=-1
	u.next_plan=mini(u.next_plan,time+1+u.id%5)
	u.hold_fire=false
	u.search_at=0
	u.site_chosen=false
	u.shunt_left=0.
	u.bypass_after=-1
	u.parking_back=-100
	u.parking_route=false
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
	place_goals(b,g,u,i,batch,same_front,preserve,previous)

# A spacing change owns only the remaining route. Preserve firing/cover
# decisions, the command history, service destinations and passed bends.
static func reform(b,g:Group):
	var batch:=Parking.new()
	g.gathering=false
	for i in g.units.size():
		var u:=g.units[i]
		if u.state!=Rotation.FRONT or u.garrison>=0 or u.house_goal>=0: continue
		var leg:=u.leg
		if u.engagement and not u.engagement.marks.is_empty(): u.disengage()
		u.regroup=false
		u.march_speed=INF
		Cohesion.forget(u)
		u.wait_since=-1
		u.column_wait=-1
		u.route.clear()
		u.waypoint=0
		u.retry=0
		u.march_leg=-1
		u.goals.clear()
		var same_front:bool=g.mode==b.ADVANCE and not u.people.foot and not u.aerial and not u.rider
		place_goals(b,g,u,i,batch,same_front,false,Vector2.INF)
		u.leg=clampi(leg,0,maxi(0,u.goals.size()-1))
		batch.reserve(u,true)

static func place_goals(b,g:Group,u:Squad,i:int,batch:Parking,same_front:bool,preserve:bool,previous:Vector2):
	var map:Terrain=b.map
	var n := maxi(g.size, 1)
	if u.slot>=0 and g.mode!=b.ADVANCE: i=u.slot
	var interval:=1. if g.retreat else Group.Policy.interval(g.density)
	var side := interval * (float(i % g.columns) - (g.columns-1)*.5) * 15
	var last := g.line.size() - 1
	if g.mode == b.ADVANCE:
		var place:=batch.position_in_rank(b.data.units,g,u,i) if batch else g.position_in_rank(b.data.units,u,i)
		i=place.x
		n=place.y
		# Keep the ordered frontage. A narrow sector gets staggered ranks
		# on the approach side rather than several goals at the same point.
		var span:=g.path.get_baked_length()
		var pitch:=13.*interval
		var files:=clampi(roundi(span/pitch),1,n)
		var rank:=i/files
		var count:=mini(files,n-rank*files)
		var fraction:=(float(i%files)+.5)/maxi(1,count)
		# A long user-painted front still spans the ordered sector. A tap
		# leaves room for the widest preset around the same midpoint.
		var occupied_span:=minf(span,interval*maxf(n*13.,span/1.5))
		var mark:=g.path.sample_baked(span*.5+occupied_span*(fraction-.5))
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
			var candidate:=mark+back*minf(80.,rank*16.*interval)+back.orthogonal()*lateral*interval
			if u.aerial or map.passable(mark,candidate,u.swim,u.clearance): mark=candidate
		u.goals.append(mark)
	elif g.spear:
		g.spear.goals(b,g,u,i)
	elif g.mode == b.COLUMN:
		for j in g.line.size():
			var dir := g.line[maxi(0, j - 1)].direction_to(g.line[mini(last, j + 1)])
			# All files reach the exit of the ordered corridor. Pack the
			# final ranks tightly instead of cutting off a whole bend.
			var depth:=minf(30.,(i/g.columns)*6.*interval) if j==last else 0.
			if j==last and last>0: depth=minf(depth,g.line[last-1].distance_to(g.line[last])*.25)
			var spread:=side
			if j==last and i/g.columns>5: spread+=(1. if i%2 else -1.)*6.*(i/g.columns-5)
			u.goals.append(g.line[j] + dir.orthogonal() * spread - dir * depth)
	else:
		u.goals.append(g.line[last] + Vector2.RIGHT.rotated(i * 2.4) * sqrt(i) * 12 * interval)
	if (u.model.k >= 4 or u.defence) and g.mode==b.ADVANCE:
		var rear := 92 if u.model.k==5 else 190
		if u.defence: rear=88 if u.model.id==Catalog.SAM else 42
		var d := u.goals[-1].distance_to(g.entry)
		u.goals[-1] = u.goals[-1].move_toward(g.entry,minf(rear,d*.45))
	for j in u.goals.size():
		var goal := u.goals[j].clampf(2, map.extent-2)
		if u.aerial: u.goals[j]=goal
		elif j==u.goals.size()-1:
			# A minor repartition can flip map.landing to the next hex.
			# Keep the original raw mark as the anchor so a real advance
			# made in small increments still clears the tolerance. Explicit
			# orders, even short corrections, always pick a fresh position.
			if same_front:
				if preserve and u.formation_mark.distance_squared_to(goal)<=3.*3. and u.pos.distance_squared_to(previous)<=12.*12. and map.passable(previous,previous,u.swim,u.clearance):
					u.goals[j]=previous
					if u.pos==previous: u.leg=u.goals.size()
					continue
				u.formation_mark=goal
			u.goals[j]=map.landing(goal,u.swim,g.id*31+u.slot if u.slot>=0 else u.id,u.clearance)
			if same_front or (g.mode==b.MOVE and not g.retreat and not u.people.foot and not u.rider):
				u.goals[j]=parking(b,g,u,u.goals[j],batch)
			if u.id==g.shelter_squad and g.shelter_id>=0 and g.mode==b.MOVE:
				var gate:=Garrison.door(b,u,g.shelter_id)
				if gate.is_finite(): u.goals[j]=gate
		else:
			u.goals[j]=goal if u.aerial else map.safe_point(goal,u.swim,u.clearance)
	# Keep the final front and its width intact. The AI may fan traffic
	# around an intermediate flag; fresh replacements use the same lane.
	if g.plan_via.is_finite() and g.mode==b.ADVANCE and not u.aerial and not u.ride and u.leg==0:
		var goal:=u.goals[-1]
		var axis:=u.pos.direction_to(goal)
		var via:=g.plan_via
		if (via-u.pos).dot(axis)<15. or (goal-via).dot(axis)<15.: return
		var middle:=g.line[0].lerp(g.line[-1],.5)
		var across:=axis.orthogonal()
		var lane:=via+across*clampf((goal-middle).dot(across)*.42,-24.,24.)
		var bend:=map.landing(lane.clampf(2.,map.extent-2.),u.swim,u.id,u.clearance)
		if bend.is_finite() and bend.distance_squared_to(lane)<22.*22.:
			u.goals.insert(0,bend)

# One unloaded, firing tank can continue at a rolling pace during a
# reload instead of driving out of support range of the dismounted
# section. A direct order, an incoming round or a lost track releases it.
static func rolling_cover(b,g:Group,u:Squad) -> bool:
	if u.role!=2 or u.rider or u.defence or u.aerial or g.mode!=b.ADVANCE or g.tempo==Group.Tempo.PRESSURE: return false
	if g.spear or g.release_until>=b.time or u.avoid_until>=b.time or u.hp<u.model.hp*.55: return false
	if u.sight_tick<b.time-2 or u.sight_slot<0 or not u.locked or u.incoming>=b.time-6: return false
	var v:Squad=u.locked.get_ref()
	if not v or v.hp<=0. or v.seen<b.time or not v.people.foot or v.embarked(): return false
	var gap:=u.pos.distance_to(v.pos)
	if gap<98. or not b.weapons.can_engage(b,u,v,u.model.weapons[u.sight_slot],gap): return false
	var axis:=u.pos.direction_to(u.goals[u.leg])
	if axis.dot(u.pos.direction_to(v.pos))<.48: return false
	var cover:=false
	for ally:Squad in g.units:
		if ally==u or ally.hp<=0. or ally.state or ally.staging: continue
		if ally.role==2 and ally.id<u.id and ally.in_body: return false
		if not ally.people.foot or ally.ride or ally.riding_car() or not ally.engagement: continue
		if ally.engagement.mode!=Squad.Engagement.CLOSE or ally.engagement.slot<0: continue
		var behind:=u.pos-ally.pos
		if behind.dot(axis)>37. and behind.length_squared()<170.*170. and absf(behind.cross(axis))<66.:
			cover=true
	return cover

static func move(b,u:Squad,g:Group,roster_index:=-1):
	var map:Terrain=b.map
	var time:int=b.time
	var rolling:=u.moving
	u.before = u.prev
	u.prev = u.pos
	u.moving = false
	if u.ride or time<=u.crash_until or u.staging: return
	if u.rider and b.transport.collecting(u):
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
	if u.state==Rotation.WAITING or u.state==Rotation.WORKING: return
	if u.state==Rotation.FRONT and time<u.avoid_until and not g.retreat:
		var cell:=map.index(u.pos)
		var drift:float=b.environment.mobility(cell,u.people.foot,u.tracked)
		drift*=minf(1.,u.speed[map.tiles[cell]])
		var rate:float=u.model.speed*drift
		if u.brush_until>=time: rate*=.6
		if rate<=0.: return
		# Leave a short neutral interval between an automatic withdrawal
		# and resuming a push. Explicit orders and retreats always override it.
		u.settle_until=time+roundi(GroundPace.policy.rejoin)
		if u.people.foot:
			rate=GroundPace.accelerate(u,rate,rate,u.pos.distance_to(u.avoid))
			var next:=u.pos.move_toward(u.avoid,rate*DT)
			if next!=u.pos and map.passable(u.pos,next,u.swim,u.clearance):
				u.face=(next-u.pos).angle()
				u.pos=next
				u.moving=true
		else:
			rate/=u.crew_delay()
			var cap:float=b.traffic.safe_speed(u,u.avoid,rate,DT)
			Drive.advance(u,map,u.avoid,cap,DT,true,1.,u.pos.distance_to(u.avoid),b.traffic)
		if u.moving: u.route.clear()
		return
	var request:=u.march_speed if u.state==Rotation.FRONT and not g.retreat and not u.resume_order and g.release_until<time else INF
	var speed_limit:=2.75 if time<=u.yield_until else INF
	if g.spear and u.state==Rotation.FRONT:
		request=minf(request,g.spear.limit(b,g,u))
	elif u.state==Rotation.FRONT and g.mode==b.COLUMN and u.leg==0 and g.units.size()>g.columns and not u.goals.is_empty():
		# The main advance loop already knows the live column order.
		# Individual moves from drills still resolve it on demand.
		var row := (roster_index if roster_index>=0 else g.units.find(u))-g.columns
		if row>=0:
			var ahead := g.units[row]
			if ahead.state==Rotation.FRONT and not ahead.ride and ahead.garrison<0 and ahead.leg==u.leg:
				# Follow the file continuously. A binary 8-unit gate made a
				# faster follower brake to zero whenever it caught up.
				var headroom:=u.pos.distance_to(u.goals[0])-ahead.pos.distance_to(u.goals[0])
				if headroom<=3.:
					if u.column_wait<0: u.column_wait=time
					if time-u.column_wait<[50,30,10][g.tempo]:
						request=minf(request,GroundPace.file_speed(headroom,ahead))
				else:
					u.column_wait=-1
					request=minf(request,GroundPace.file_speed(headroom,ahead))
	if u.leg >= u.goals.size() or time < u.retry:
		return
	if request<=0. and not rolling: return
	var tactical:bool=u.state==Rotation.FRONT and not g.retreat and not u.resume_order and (g.mode==b.ADVANCE or g.mode==b.COLUMN)
	var action:=u.engagement if tactical and g.mode==b.ADVANCE else null
	if action and action.mode in [Squad.Engagement.FIRE,Squad.Engagement.SUPPORT]: return
	var detour:=action!=null and not action.marks.is_empty()
	if tactical and time<=u.settle_until: return
	var braking:=0
	if tactical and time<=u.fire_window.x:
		if u.sight_tick<time-1 or u.sight_id!=u.fire_window.z or u.sight_slot!=u.fire_window.w:
			u.fire_window=FirePace.EMPTY
		else:
			braking=u.fire_window.y
			if braking==FirePace.STOP and g.mode==b.ADVANCE:
				if (g.tempo!=Group.Tempo.PRESSURE and u.intent_pace!=2) or u.role>=4 or u.defence: return
				braking=FirePace.SLOW
	# For a fire-first advance, steady the vehicle over the last part of
	# the reload, then move between shots. Never stop a column this way.
	if tactical and g.mode==b.ADVANCE and g.tempo==Group.Tempo.CAREFUL and not u.people.foot and u.role<4 and not u.defence:
		var slot:=u.sight_slot
		if u.sight_tick==time-1 and slot>=0 and slot<u.cooldown.size() and u.cooldown[slot]<=.6 and u.can_fire(u.model.weapons[slot]):
			return
	var site:=u.fire_site if tactical and not u.people.foot else null
	if site and site.arrived>=0: return
	if tactical and g.mode==b.ADVANCE and u.covering_ally>=0: return
	var cruise:=1.
	if tactical and u.engaged_until>=time and (g.mode==b.ADVANCE or (g.mode==b.COLUMN and g.tempo==Group.Tempo.CAREFUL)):
		if u.people.foot:
			# The squad's centre walks at a continuous pace. Individual
			# riflemen still bound, take cover or steady their own weapon.
			cruise=GroundPace.foot_pace(u.pace)
		else:
			cruise=u.approach_speed*CONTACT_SPEED[u.pace]
		if u.role<4 and not u.defence:
			cruise=minf(1.,cruise*float(Group.Policy.rows[g.tempo][0]))
	# Apply the squad decision before traffic, terrain and safety limits.
	# An exposed leader can ease off without waiting for the whole group.
	if tactical:
		# The group's fire-first pace already allows the vehicle to settle.
		# Do not compound both reductions throughout a long exchange.
		if u.intent_pace==0 and u.sight_tick>=time-1 and g.tempo!=Group.Tempo.CAREFUL:
			cruise=minf(cruise,.77)
		if u.intent_shape==0 and u.intent_lead>.15 and g.release_until<time:
			cruise*=clampf(1.-.65*u.intent_lead,.60,1.)
		elif u.intent_shape==0 and u.intent_lead<-.18:
			cruise=lerpf(cruise,1.,.55)
	if tactical and u.pace==1 and u.response>=time and u.role>=4: return
	if not u.people.foot and tactical:
		# Keep a clear firing lane on contact. Only a visible, engageable
		# enemy directly ahead limits travel. Passing and egress stay free.
		speed_limit=minf(speed_limit,GroundPace.lane(u,time,g.mode==b.COLUMN))
		if not site and rolling_cover(b,g,u): request=minf(request,1.60)
		if speed_limit<=0.: return
	if action and action.low: cruise=minf(cruise,.72)
	cruise=GroundPace.throttle(u,cruise)
	# Carry unused travel time through bends and closely spaced hand-drawn points.
	var remaining := DT
	while remaining>.00001 and u.leg<u.goals.size():
		if not detour and u.route.is_empty():
			if u.rejoin_point.is_finite() and not u.rejoin_idle: Cohesion.forget(u)
			u.route = Progress.route(b,u)
			if u.route.is_empty() and u.rider and not u.freight and map.budget>0:
				u.route=b.transport.drop_route(b,g,u)
			if u.route.is_empty():
				u.retry = time + (1 if map.budget == 0 else (6 if u.route_attempt<=3 else 30))
				return
			u.waypoint = 0
		var dest := action.marks[0] if detour else (site.point if site else u.route[u.waypoint])
		var ground_cell:=map.index(u.pos)
		var speed := float(u.model.speed)*u.speed[map.tiles[ground_cell]]
		speed*=b.environment.mobility(ground_cell,u.people.foot,u.tracked)
		if tactical and b.tactics: speed*=PLAN_SPEED[u.pace]
		if braking==FirePace.SLOW: speed*=FirePace.CREEP
		if u.role!=0:
			speed/=u.crew_delay()
			if u.brush_until>=time: speed*=.60 if u.tracked else .42
		var final_mark:bool=site.stop if site else (not detour and u.leg==u.goals.size()-1 and u.waypoint==u.route.size()-1 and (u.rejoin_idle or not u.rejoin_point.is_finite()))
		var to_stop:=u.pos.distance_to(dest) if final_mark else INF
		speed=minf(speed,speed_limit)
		if speed<=0: return
		if u.people.foot:
			speed=GroundPace.accelerate(u,minf(speed*cruise,request),speed,to_stop)
			if speed<=0.: return
			var distance:=u.pos.distance_to(dest)
			if distance>.00001: u.face=(dest-u.pos).angle()
			var next:=u.pos.move_toward(dest,speed*remaining)
			if not map.passable(u.pos,next,u.swim,u.clearance):
				u.route.clear()
				if detour: u.disengage(time+15)
				return
			u.moving=u.moving or next!=u.pos
			u.pos=next
			if u.pos!=dest: return
			remaining-=distance/speed
			if detour:
				action.marks.remove_at(0)
				if action.marks.is_empty():
					u.disengage()
					return
				continue
		else:
			u.back_out=false
			u.lane_guide=Vector2.INF
			if time<=u.parking_back and not site and u.parking_route and u.state==Rotation.FRONT:
				u.back_out=true
			else:
				speed=b.traffic.safe_speed(u,dest,speed,DT,map if not site else null)
			if u.back_out:
				# Check behind with the ordinary traffic grid and keep the
				# vehicle's actual order intact. A blocked shoulder stays put.
				var back:=u.pos-Vector2.from_angle(u.heading)*6.
				var limit:float=b.traffic.safe_speed(u,back,minf(4.5,u.model.speed),DT)
				u.back_out=false
				if limit>0. and Drive.clear_path(u,map,back):
					Drive.advance(u,map,back,limit,remaining,true,1.,6.,b.traffic)
				return
			if not site and u.bypass_mark.is_finite():
				dest=u.bypass_mark
				if speed<=0.:
					# A parked hull can occupy an intermediate file mark.
					# Touch the nearby tangent instead, provided the next
					# leg is clear. Never shortcut the final destination.
					var join:=u.leg+1<u.goals.size() and dest.distance_squared_to(u.goals[u.leg])<7.*7. and map.passable(dest,u.goals[u.leg+1],u.swim,u.clearance)
					u.route=PackedVector2Array([dest]) if join else PackedVector2Array([dest,u.goals[u.leg]])
					u.waypoint=0
				else:
					u.route.insert(u.waypoint,dest)
				to_stop=INF
			if speed<=0.:
				if u.tracked and not u.moving and u.route_attempt>0: u.steer((dest-u.pos).angle(),remaining)
				return
			# This local route already accounts for parked hulls. A second
			# lateral push can steer the vehicle into a building corner.
			var guide:=u.lane_guide
			if (u.parking_route and not site) or guide.is_finite(): u.steering_force=Vector2.ZERO
			var ratio:=minf(cruise,minf(request,u.follow_speed)/speed)
			remaining=Drive.advance(u,map,guide if guide.is_finite() else dest,speed,remaining,false,ratio,to_stop)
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
			if u.rejoin_point.is_finite() and not u.rejoin_idle:
				Cohesion.forget(u)
				continue
			u.leg += 1
