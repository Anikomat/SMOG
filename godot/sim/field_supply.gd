extends RefCounted
## Ground logistics, once per simulation second. Cargo is credited only when
## a recipient actually consumes a delivered lot. No combat orders are edited.
const Ammo=preload("res://sim/ballistics.gd")
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const Hex=preload("res://sim/hex_grid.gd")
const EDGE:=10.
const UNLOAD:=52.
const REAR_OFFSET:=36.
const RECHECK:=35
const RELEASE_INTERVAL:=25 # five simulation seconds per group
const DELIVERY_REWARD:=2.
const LOSS_PENALTY:=5.
static var packed_cost:=preload("res://sim/compute.gd").enabled and ClassDB.class_has_method(&"SmogKernel",&"freight_cost")
static var packed_exits:=preload("res://sim/compute.gd").enabled and ClassDB.class_has_method(&"SmogKernel",&"retry_exits")

# One immutable survey per route selection. Reuse the same point column
# and tile tables for every alternative. No scan outlives enemy movement.
class RouteCost:
	var speed:=PackedFloat64Array()
	var weather:=PackedFloat64Array()
	var contacts:PackedVector2Array

	func _init(b,t:Squad,points:PackedVector2Array):
		contacts=points
		for i in t.speed.size():
			speed.append(t.model.speed*t.speed[i])
			weather.append(b.environment.climate.speed(i,false,t.tracked))

	func sample(b,t:Squad,path:PackedVector2Array) -> PackedFloat64Array:
		var map:Terrain=b.map
		return ClassDB.class_call_static(&"SmogKernel",&"freight_cost",t.pos,path,contacts,map.width,
			map.pitch,map.tiles,map.debris,map.hex.width,Hex.PERIOD,b.front.linked[t.team],speed,weather,.74 if t.tracked else 1.)

static func depth(b,t) -> float:
	return t.pos.x if t.team==0 else b.map.extent-t.pos.x

static func linked(b,team:int,p:Vector2) -> bool:
	return b.front.linked[team][b.front.cell(p)]!=0

static func spend(b,g,amount:float,fee:=0.):
	g.stock=maxf(0.,g.stock-amount)
	b.rotation.effort+=amount
	if fee>0.:
		b.money[g.account]=maxf(0.,b.money[g.account]-fee)
		g.spent+=fee
	var left:=amount
	while left>.00001 and not g.deliveries.is_empty():
		var lot:Array=g.deliveries.front()
		var used:=minf(left,lot[1])
		var source=lot[0].get_ref()
		if source:
			source.delivered+=used
			if b.monitor: b.monitor.service(source,used,fee*used/amount)
		lot[1]-=used
		left-=used
		if lot[1]<.00001: g.deliveries.pop_front()

static func serve(b,g,u):
	var prior:float=u.people.effective(u)
	if u.at_rounds<u.model.at_capacity and g.stock>=Ammo.AT_SUPPLY:
		u.at_rounds+=1
		spend(b,g,Ammo.AT_SUPPLY)
	if u.people.foot and u.man_rounds<u.model.manpads.rounds and g.stock>=Ammo.AT_SUPPLY:
		u.man_rounds+=1
		spend(b,g,Ammo.AT_SUPPLY)
	var refill:=minf(g.stock,minf(6.,100.-u.ammo))
	if refill>.00001:
		u.ammo+=refill
		spend(b,g,refill)
	if g.replenish and not b.deathmatch and g.stock>=1. and b.time-u.last_hit>=25 and b.time-u.last_clash>=25:
		if u.people.alive<u.model.seats:
			if b.time%10==0 and b.money[g.account]>=u.model.wage:
				u.people.replace_one(b,u)
				spend(b,g,1.,u.model.wage)
		elif u.hp<u.model.hp-.001:
			if u.people.foot:
				u.people.health.fill(u.people.max_hp)
				u.hp=u.model.hp
				spend(b,g,1.)
			else:
				var cost:float=u.model.equipment*b.rules.repair_fraction/u.model.hp
				var gain:=minf(u.model.hp-u.hp,minf(.04*u.model.hp,b.money[g.account]/cost))
				if gain>.00001:
					u.hp+=gain
					spend(b,g,1.,gain*cost)
		elif u.panels<u.model.reactive:
			u.panels+=1
			spend(b,g,1.)
	g.record(b.time,0.,maxf(0.,u.people.effective(u)-prior))

# Score the actual drivable polyline. Exposure is expensive even on a fast
# road. A wounded vehicle is less willing to accept risk for the same load.
static func score(b,t,path:PackedVector2Array,contacts,load_units:float,learned:bool,nearby:int,cost:RouteCost=null) -> float:
	if cost and not learned:
		var values:=cost.sample(b,t,path)
		if values.size()==2: return route_value(t,load_units,values[0],values[1])
	var seconds:=0.
	var exposure:=0.
	var nearest:=300.
	var unsafe_time:=0.
	var open_time:=0.
	var bends:=0.
	var direction:=Vector2.from_angle(t.heading)
	var a:Vector2=t.pos
	for p in path:
		var length:=a.distance_to(p)
		var axis:=a.direction_to(p)
		bends+=1.-direction.dot(axis)
		direction=axis
		var steps:=maxi(1,ceili(length/14.))
		var duration:=0.
		for i in steps:
			var q:=a.lerp(p,(i+.5)/steps)
			var cell:int=b.map.index(q)
			var velocity:float=t.model.speed*t.speed[b.map.tiles[cell]]*b.environment.mobility(cell,false,t.tracked)
			var dt:=length/steps/maxf(.1,velocity)
			seconds+=dt
			duration+=dt
			if not linked(b,t.team,q):
				exposure+=dt*4.
				unsafe_time+=dt
		for contact:Vector2 in contacts:
			var near:=Geometry2D.get_closest_point_to_segment(contact,a,p)
			var gap:=contact.distance_to(near)
			nearest=minf(nearest,gap)
			if learned and gap<220. and b.map.clear(contact,near,true):
				open_time+=duration*(1.-gap/220.)
			if gap<105.: exposure+=minf(12.,length/7.)*pow(1.-gap/105.,2)*12.
		a=p
	var base:=route_value(t,load_units,seconds,exposure)
	if not learned: return base
	var x:=PackedFloat32Array([minf(2.,seconds/50.),minf(2.,exposure/50.),nearest/200.,
		minf(2.,unsafe_time/10.),minf(2.,open_time/25.),minf(2.,bends/3.),
		t.hp/t.model.hp,t.cargo/t.model.cargo,load_units/t.model.cargo,
		float(t.tracked),1./3.,base/5.])
	if b.rotation.freight_policy.wide:
		x[0]=log(1.+seconds/50.)
		x[5]=log(1.+bends)
		x[10]=nearby/3.
	return base+b.rotation.freight_policy.value(x)

static func route_value(t,load_units:float,seconds:float,exposure:float) -> float:
	var survival:=exp(-exposure/(36.*maxf(.3,t.hp/t.model.hp)))
	var useful:=DELIVERY_REWARD*load_units*survival/15.
	return useful/maxf(1.,seconds+3.)-LOSS_PENALTY*(1.-survival)

# A group's centre or rear offset may be inside a closed courtyard or on
# the wrong bank. Try other linked unloading positions within service range.
static func alternate_stop(b,t,target:Vector2) -> PackedVector2Array:
	for i in 8:
		if b.map.budget<=0: break
		var dir:=Vector2.from_angle((i*3+t.id)%8*PI/4.)
		var p:Vector2=b.map.safe_point((target+dir*UNLOAD*.74).clampf(3.,b.map.extent-3.),t.swim,t.clearance)
		if p.distance_to(target)>UNLOAD or not linked(b,t.team,p): continue
		var path:PackedVector2Array=b.map.route(t.pos,p,t.swim,t.clearance)
		if not path.is_empty(): return path
	return PackedVector2Array()

# A stranded truck may retry dozens of exits every tick. Only geometry
# is stable: keep the landing, supply-cell and graph endpoint columns
# in search order. Connectivity, costs, occupancy and risk stay live.
class ExitSurvey:
	var start:Vector2
	var bank:Vector2
	var swim:bool
	var pad:float
	var epoch:int
	var revision:int
	var layout:Terrain.Structures
	var origin:int
	var stops:=PackedVector2Array()
	var cells:=PackedInt32Array()
	var anchors:=PackedInt32Array()

	func _init(map:Terrain,t:Squad,end:Vector2):
		start=t.pos
		bank=end
		swim=t.swim
		pad=t.clearance
		epoch=map.routing_epoch
		layout=map.structures
		revision=map.structures.revision
		origin=map.anchor(start,swim)

	func current(map:Terrain,t:Squad,end:Vector2) -> bool:
		return start==t.pos and bank==end and swim==t.swim and pad==t.clearance and epoch==map.routing_epoch and layout==map.structures and revision==map.structures.revision

	# No new path can launch when both queues are full. A truck farther
	# than one hex from the gate cannot use the direct segment either.
	# Allow only a cached origin with an endpoint near the correct bank.
	# This check is conservative: landing offsets use a cell or one of
	# its neighbours. Do not restrict custom sparse swim graphs.
	func may_exit(map:Terrain,ends:PackedInt32Array) -> bool:
		if absf(start.x-bank.x)<=Hex.DX+EDGE: return true
		if ends.is_empty(): return false
		var w:=map.hex.width
		if swim and map.amphibious.get_point_count()!=w*map.hex.rows: return true
		var left:=bank.x<map.extent*.5
		# Width is ceil(extent / DX) + 1. The staggered hex centre may
		# round by a column and a land anchor by one additional column.
		var margin:=ceili(EDGE/Hex.DX)+1
		for finish in ends:
			var x:=finish%w
			if (x<=margin if left else x>=w-margin-2): return true
		return false

	func extend(map:Terrain,point:Vector2):
		var p:=map.safe_point(point,swim,pad)
		var valid:=absf(p.x-bank.x)<=EDGE-3.
		cells.append(map.hex.cell(p) if valid else -1)
		# The normal planner checks the supply cell before route() snaps
		# the destination a second time. Preserve that distinction.
		var dest:=map.safe_point(p,swim,pad) if valid else p
		stops.append(dest)
		if valid and start.distance_squared_to(dest)<=Hex.DX*Hex.DX and map.ground_segment(start,dest,swim):
			anchors.append(-2)
		else:
			anchors.append(map.anchor(dest,swim) if valid else -1)

	func route(map:Terrain,i:int) -> PackedVector2Array:
		var base:=PackedVector2Array([stops[i]]) if anchors[i]==-2 else map.anchored_route(start,stops[i],swim,origin,anchors[i])
		return map.refine_route(start,base,swim,pad)

static func plan(b,g,t,back:bool,target:Vector2):
	var contacts:=PackedVector2Array()
	var cost:RouteCost
	var surveyed:=false
	var best:=-INF
	var chosen:=PackedVector2Array()
	var end:=Vector2(3. if t.team==0 else b.map.extent-3.,t.pos.y) if back else target
	var width:=clampf(t.pos.distance_to(end)*.42,48.,152.)
	# Evaluate the whole choice set under one policy. The fitted model was
	# validated with one threat in reach of the detours. Keep all contacts
	# in the deterministic exposure calculation even on wider routes.
	var nearby:=0
	var side:Vector2=t.pos.direction_to(end).orthogonal()
	var load_units:=minf(t.model.cargo if back else t.cargo,maxf(1.,g.stock_limit-g.stock))
	var map:Terrain=b.map
	var survey:ExitSurvey=t.exit_survey if back and map.native else null
	if back and map.native and (not survey or not survey.current(map,t,end)):
		survey=ExitSurvey.new(map,t,end)
		t.exit_survey=survey
	var connected:PackedByteArray=b.front.linked[t.team]
	var attempts:=2*ceili(map.extent/width)+3 if back else 5
	var filtered:=PackedInt32Array()
	if survey and packed_exits and map.budget<=0 and (
			not map.dry_graph or map.deferred_corridors.size()>=Terrain.ROUTES_PER_STEP):
		var ends:PackedInt32Array=map.corridor_ends.get(survey.origin*2+int(t.swim),PackedInt32Array())
		if not survey.may_exit(map,ends):
			t.next_route_check=b.time+(1 if t.goals.is_empty() else 5)
			return
		if survey.cells.size()==attempts:
			filtered=ClassDB.class_call_static(&"SmogKernel",&"retry_exits",survey.cells,survey.anchors,connected,ends)
	for attempt in (attempts if filtered.is_empty() else filtered[0]):
		var i:=attempt if filtered.is_empty() else filtered[attempt+1]
		if i>=5 and not chosen.is_empty(): break
		var offset:=float((i+1)/2)*(1. if i%2 else -1.)
		var p:=end
		if survey:
			if i==survey.cells.size():
				p.y=clampf(p.y+offset*width,3.,map.extent-3.)
				survey.extend(map,p)
			var cell:=survey.cells[i]
			if cell<0 or not connected[cell]: continue
		else:
			if back: p.y=clampf(p.y+offset*width,3.,map.extent-3.)
			p=map.safe_point(p,t.swim,t.clearance)
			if not linked(b,t.team,p) or (back and absf(p.x-end.x)>EDGE-3.): continue
			if not back and p.distance_to(target)>UNLOAD: break
		var path:=PackedVector2Array()
		if survey:
			path=survey.route(map,i)
		elif not back and offset!=0.:
			var via:Vector2=(t.pos.lerp(p,.5)+side*width*offset).clampf(2.,b.map.extent-2.)
			via=b.map.safe_point(via,t.swim,t.clearance)
			path=b.map.route(t.pos,via,t.swim,t.clearance)
			if path.is_empty(): continue
			var rest:PackedVector2Array=b.map.route(via,p,t.swim,t.clearance)
			if rest.is_empty(): continue
			path.append_array(rest)
		else:
			path=b.map.route(t.pos,p,t.swim,t.clearance)
		if path.is_empty(): continue
		# Retries often exhaust the route budget without finding a path.
		# Route queries don't move units or change visibility, so defer the
		# full survey until the first path that actually needs a score.
		if not surveyed:
			surveyed=true
			var team:int=t.team
			var tick:int=b.time
			for v:Squad in b.living:
				if v.team!=team and v.seen>=tick and v.hp>0 and not v.embarked() and v.model.directRange>0:
					contacts.append(v.pos)
			if b.rotation.freight_policy:
				for point:Vector2 in contacts:
					if point.distance_to(Geometry2D.get_closest_point_to_segment(point,t.pos,end))<=300.+2.*width:
						nearby+=1
						if nearby>2: break
		var learn:bool=nearby==1 or (nearby==2 and b.rotation.freight_policy.wide)
		if not learn and not cost and packed_cost and map.native:
			cost=RouteCost.new(b,t,contacts)
		var value:=score(b,t,path,contacts,load_units,learn,nearby,cost)
		if value>best:
			best=value
			chosen=path
		if offset==0. and contacts.is_empty() and value>0.: break
	if not back and chosen.is_empty():
		chosen=alternate_stop(b,t,target)
	t.next_route_check=b.time+RECHECK
	if chosen.is_empty():
		t.next_route_check=b.time+(1 if b.map.budget<=0 and t.goals.is_empty() else 5)
		return
	t.exit_survey=null
	if t.goals.is_empty() or t.goals[-1].distance_to(chosen[-1])>55.:
		t.march_since=-1
		t.route_attempt=0
	t.goals=PackedVector2Array([chosen[-1]])
	t.route=chosen
	t.leg=0
	t.waypoint=0
	t.retry=0

static func drop(b,t):
	if t.rider:
		var walker=t.rider.get_ref()
		if walker: b.transport.release(b,walker,t,false)

static func travel(b,g,t,back:bool,target:Vector2):
	var next:int=b.Rotation.OUTBOUND if back else b.Rotation.RETURNING
	if not t.freight or t.state!=next:
		if back: drop(b,t)
		b.Defilade.reset(t)
		t.freight=true
		t.state=next
		t.goals.clear()
		t.route.clear()
		t.leg=0
		t.next_route_check=0
		t.march_since=-1
		t.route_attempt=0
		b.rotation.decisions+=1
	t.saved_order=g.order_id
	var finished:bool=not t.goals.is_empty() and t.leg>=t.goals.size()
	if finished or b.time>=t.next_route_check or (not back and t.delivery_point.distance_to(target)>UNLOAD):
		t.delivery_point=target
		plan(b,g,t,back,target)

# The once-per-second logistics phase runs after ordinary routing. Let
# an empty queue retry on the next tick with a renewed pathfinding budget.
static func retry_route(b,g,t):
	if t.state==b.Rotation.WORKING or not t.goals.is_empty() or b.time<t.next_route_check: return
	if g.feed and not g.cut and not g.retreat and t.delivery_point.is_finite():
		plan(b,g,t,t.state==b.Rotation.OUTBOUND,t.delivery_point)

static func release(b,g,t):
	if not t.freight: return
	t.exit_survey=null
	drop(b,t)
	t.freight=false
	t.state=b.Rotation.FRONT
	t.delivery_point=Vector2.INF
	b.assign(g,t,g.units.find(t))

static func shuttle(b,g,t,front:Vector2):
	var connected:=linked(b,t.team,t.pos)
	var rear:=depth(b,t)<=EDGE and connected
	if not front.is_finite() or g.retreat or not g.feed or g.cut:
		release(b,g,t)
		return
	if rear: t.cargo=t.model.cargo
	# A hit is sufficient evidence to break off a delivery even if the
	# shooter is hidden. Do not send a wounded truck back into the same lane.
	if not rear and b.time-t.last_hit<40:
		travel(b,g,t,true,front)
		return
	var target:=front.move_toward(Vector2(0. if t.team==0 else b.map.extent,front.y),REAR_OFFSET)
	if not linked(b,t.team,target): target=front
	# Once the body is clear of the gate, do not treat the loading bay
	# as a distribution stop just because both radii still overlap.
	var close:bool=t.pos.distance_to(target)<=UNLOAD and connected and (not rear or absf(front.x-t.pos.x)<=UNLOAD)
	if close and t.cargo>0. and (rear or not t.freight or t.state!=b.Rotation.OUTBOUND):
		drop(b,t)
		var amount:=minf(t.cargo,g.stock_limit-g.stock)
		if amount>.00001:
			g.stock+=amount
			t.cargo-=amount
			g.deliveries.append([weakref(t),amount])
			if t.state==b.Rotation.RETURNING:
				b.rotation.completed+=1
				b.rotation.returned_by_team[t.team]+=1
	if (t.cargo<1. or (t.state==b.Rotation.OUTBOUND and t.freight)) and not rear:
		travel(b,g,t,true,target)
	elif not close:
		travel(b,g,t,false,target)
	else:
		# Park at the distribution point. A new combat order moves the
		# destination with the vanguard, never through the vanguard.
		t.freight=true
		t.state=b.Rotation.WORKING
		t.goals.clear()
		t.route.clear()
		t.leg=0

# Only physical shortages can call vehicles back. A truck on the road
# already covers its load, even when it has not reached the clients yet.
static func shortage(b,g,u:Squad) -> float:
	var need:=maxf(0.,100.-u.ammo)+Ammo.AT_SUPPLY*maxi(0,u.model.at_capacity-u.at_rounds)
	if u.people.foot: need+=Ammo.AT_SUPPLY*maxi(0,u.model.manpads.rounds-u.man_rounds)
	if g.replenish and not b.deathmatch:
		if u.people.alive<u.model.seats and b.money[g.account]>=u.model.wage:
			need+=u.model.seats-u.people.alive
		if u.hp<u.model.hp-.001 and (u.people.foot or b.money[g.account]>0.):
			need+=1. if u.people.foot else ceil((1.-u.hp/u.model.hp)/.04)
		if u.panels<u.model.reactive: need+=u.model.reactive-u.panels
	return need

# Try the original exit first. Never materialise inside another vehicle,
# through a closed street or on a disconnected bank. A blocked queue waits.
static func entry(b,t:Squad) -> Vector2:
	var x:float=3. if t.team==0 else b.map.extent-3.
	for i in 9:
		var p:=Vector2(x,t.pos.y+float((i+1)/2)*(8. if i%2 else -8.))
		if p.y<2. or p.y>b.map.extent-2.: continue
		if not linked(b,t.team,p) or not b.map.passable(p,p,t.swim,t.clearance): continue
		var occupied:=false
		for u:Squad in b.living:
			if u.altitude>3. or u.hp<=0. or u.embarked(): continue
			if u.pos.distance_squared_to(p)<16.:
				occupied=true
				break
			if u.people.foot:
				for j in u.people.pos.size():
					if u.people.health[j]>0. and u.people.pos[j].distance_squared_to(p)<4.:
						occupied=true
						break
				if occupied: break
		if not occupied: return p
	return Vector2.INF

static func stand_down(b,g,t:Squad):
	if t.rider or b.rotation.clients.has(t.id): return
	if depth(b,t)<=EDGE and linked(b,t.team,t.pos):
		# No disappearing under fire. A damaged vehicle retains its crew,
		# cargo and HP. Reloading happens only on the next dispatch.
		if b.time-t.last_hit<40 or t.engaged_until>=b.time: return
		b.park_truck(g,t)
	else:
		travel(b,g,t,true,t.pos)

static func delivering(b,g,t:Squad,front:Vector2,need:float) -> bool:
	if t.rider: return true
	if t.cargo<1.: return false
	if t.state==b.Rotation.RETURNING or need>.00001: return true
	# A newly deployed load at the distribution point can unload now.
	# A moving formation may use the first loaded truck as a lift.
	if t.freight or g.stock>=g.stock_limit: return false
	return t.pos.distance_to(front)<=UNLOAD or (g.mode!=b.HOLD and g.stock==0.)

static func dispatch(b,g,trucks:Array,clients:Array,front:Vector2):
	if g.retreat or g.cut or not g.feed:
		for t in trucks: release(b,g,t)
		return
	var active:=front.is_finite()
	var need:float=-g.stock
	if active:
		var body_needs_supply:=false
		var remote_need:=.00001
		var remote:=front
		for u:Squad in clients:
			var missing:=shortage(b,g,u)
			need+=missing
			if u.in_body:
				if missing>.00001: body_needs_supply=true
			elif missing>remote_need:
				remote_need=missing
				remote=u.pos
		# A larger wave may take over the badge while fully supplied.
		# Keep the delivery with a real customer if only the detached
		# element needs stock, rather than unloading at an idle gate.
		if not body_needs_supply and need>.00001 and remote.distance_to(front)>UNLOAD:
			front=remote
	# Complete the first load carried in by a deployed convoy, as well
	# as any delivery already en route, before calling up another truck.
	var gates:=[]
	for t:Squad in trucks:
		if depth(b,t)<=EDGE and linked(b,t.team,t.pos):
			gates.append(t)
		elif active and delivering(b,g,t,front,need):
			var load_before:=t.cargo
			shuttle(b,g,t,front)
			need-=load_before-t.cargo
			if t.state==b.Rotation.RETURNING: need-=t.cargo
		else:
			stand_down(b,g,t)
	for t:Squad in gates:
		if active and (need>.00001 or t.rider or (t.freight and t.state==b.Rotation.RETURNING)):
			shuttle(b,g,t,front)
			need-=t.model.cargo
		else:
			stand_down(b,g,t)
	if not active or need<=.00001 or g.parked.is_empty() or b.time<g.next_truck_release: return
	for t:Squad in g.parked:
		var p:=entry(b,t)
		if not p.is_finite(): continue
		b.recall_truck(g,t,p)
		b.rotation.trucks[t.id]=t
		g.next_truck_release=b.time+RELEASE_INTERVAL
		trucks.append(t)
		shuttle(b,g,t,front)
		break

static func step(b,g):
	var trucks:=[]
	var clients:=[]
	var center:=Vector2.ZERO
	var body:=Vector2.ZERO
	var members:=0
	var limit:=0.
	for u in g.units:
		if u.staging or u.hp<=0 or u.aerial: continue
		if u.role==5:
			trucks.append(u)
			limit+=u.model.cargo
		elif not u.state and not u.ride and not u.riding_car() and not u.isolated and linked(b,g.team,u.pos):
			clients.append(u)
			center+=u.pos
			if u.in_body:
				body+=u.pos
				members+=1
	for t:Squad in g.parked: limit+=t.model.cargo
	g.stock_limit=maxf(limit,g.stock)
	var front:=center/clients.size() if not clients.is_empty() else Vector2.INF
	# New arrivals and laggards remain eligible for stock but cannot
	# drag the convoy back to the gate. Joined is historical, in_body live.
	if members: front=body/members
	if limit>0.: dispatch(b,g,trucks,clients,front)
	if not g.feed or g.cut or g.retreat or g.stock<=0.: return
	for t in trucks:
		if t.state==b.Rotation.WORKING and not t.isolated and not g.parked.has(t): clients.append(t)
	if clients.is_empty(): return
	for i in clients.size():
		if g.stock<.00001: break
		serve(b,g,clients[(i+g.supply_cursor)%clients.size()])
	g.supply_cursor=(g.supply_cursor+1)%clients.size()
