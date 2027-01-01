extends RefCounted
const Ballistics=preload("res://sim/ballistics.gd")
const FieldSupply=preload("res://sim/field_supply.gd")
const FreightPolicy=preload("res://sim/freight_policy.gd")
var freight_policy:FreightPolicy
const Neural=preload("res://sim/neural_policy.gd")
var net:=Neural.new()
var available:=false

enum { FRONT, OUTBOUND, WAITING, WORKING, RETURNING }
const GATE := -1
# Same candidate order as in training. The network chooses admissions and capacity.
const RANK := [1.3,1.0,.8,.36,-.22,-.14,-.48]
var weights:=PackedFloat32Array(RANK)
var decisions:=0
var completed:=0
var blocked:=0
var returned_by_team:=[0,0]
var waiting_by_team:=[0,0]
var effort:=0.0
var queues:={}
var trucks:={}
# Current clients include units still driving to their rendezvous.
var clients:={}
var tried:={}

func _init():
	if FileAccess.file_exists(FreightPolicy.FILE):
		var policy:=FreightPolicy.new()
		if policy.load_config(JSON.parse_string(FileAccess.get_file_as_string(FreightPolicy.FILE))):
			freight_policy=policy
		else: push_warning("Ignoring invalid freight policy")
	available=net.load_model()
	if not available:
		push_error("Cannot load rotation model: "+Neural.PATH)

static func observe(u,station:Vector2) -> PackedFloat32Array:
	return PackedFloat32Array([1.0-u.hp/u.model.hp,1.0-float(u.people.alive)/u.model.seats,
		1.0-u.ammo_level()*.01,1.0-u.people.effective(u),minf(1,station.distance_to(u.pos)/300.0),float(u.model.k==5),1.0])

static func priority(obs:PackedFloat32Array,w:PackedFloat32Array) -> float:
	var value:=0.0
	for i in obs.size(): value+=obs[i]*w[i]
	return value

static func quote(b,u) -> float:
	var cost:float=(u.model.seats-u.people.alive)*u.model.wage
	if u.model.k!=0:
		cost+=(1.0-u.hp/u.model.hp)*u.model.equipment*b.rules.repair_fraction
	return cost

static func minimum_stock(u) -> float:
	return Ballistics.AT_SUPPLY if u.at_rounds<u.model.at_capacity or (u.people.foot and u.man_rounds<u.model.manpads.rounds) else 1.

func spare_truck(b,u,limit:float) -> int:
	# A gun may borrow a spare service bay, never a truck already promised
	# to another unit. Leave the host at least one service load in reserve.
	var failures:Array=tried.get(u.id,[])
	if failures.size()>=4: return -1
	var best:=minf(limit,750.*750.)
	var result:=-1
	for id in trucks:
		var t=trucks[id]
		if t.team!=u.team or t.group==u.group or clients.has(id) or failures.has(id): continue
		if t.state!=FRONT or t.staging or t.isolated or t.avoid_until>=b.time or t.engaged_until>=b.time: continue
		var host=b.groups[t.group]
		if host.account!=b.groups[u.group].account or not host.feed or host.cut or host.retreat or t.cargo<maxf(18.,66.-u.ammo)+18.: continue
		var d:float=u.pos.distance_squared_to(t.pos)
		if d>=best or not b.front.linked[u.team][b.front.cell(t.pos)]: continue
		# Reject water and cliff crossings. Ordinary street obstacles are
		# handled by the movement planner on the way to the rendezvous.
		if not b.map.ground_segment(u.pos,t.pos,u.swim): continue
		best=d
		result=id
	return result

static func field_ready(u) -> bool:
	return u.ammo>=66. and u.hp>=u.model.hp*.76 and u.people.alive==u.model.seats

func divert(b,g,u) -> bool:
	var limit:float=u.pos.distance_squared_to(g.entry) if b.front.linked[g.team][b.front.cell(g.entry)] else INF
	var other:=spare_truck(b,u,limit)
	if other<0: return false
	clients[other]=true
	u.station=other
	u.state=OUTBOUND
	u.progress=0
	# The existing deadline still caps all field diversions.
	dispatch(b,u,trucks[other].pos)
	return true

func station(b,g,u) -> int:
	var best:float=u.pos.distance_squared_to(g.entry)
	var choice:=GATE
	if not b.front.linked[g.team][b.front.cell(g.entry)]: best=INF
	if u.model.k!=5:
		for t in g.units:
			if t.model.k!=5 or t.hp<=0 or t.state!=FRONT or t.cargo<maxf(5.,minimum_stock(u)) or t.engaged_until>=b.time or t.avoid_until>=b.time: continue
			if not b.front.linked[g.team][b.front.cell(t.pos)]: continue
			var d:float=t.pos.distance_squared_to(u.pos)
			if d<best:
				best=d
				choice=t.id
	if u.role==4:
		# Prefer the home truck unless a neighbour is significantly nearer.
		var nearby:=spare_truck(b,u,best*(.49 if choice>=0 else 1.))
		if nearby>=0: return nearby
	return choice if is_finite(best) else -2

static func dispatch(b,u,dest:Vector2):
	u.disengage()
	# Time each leg independently. A moving truck can update its rendezvous
	# without extending a stalled request indefinitely.
	if u.service_deadline<0:
		var minimum:=1800 if u.state==RETURNING else 1200
		var direct_ticks:float=u.pos.distance_to(dest)/maxf(.01,u.model.speed*b.DT)
		u.service_deadline=b.time+maxi(minimum,ceili(direct_ticks*1.8)+150)
	var end:=dest.clampf(1,b.map.extent-1)
	preload("res://sim/cohesion.gd").forget(u)
	u.goals=PackedVector2Array([end if u.aerial else b.map.dry(end)])
	u.leg=0
	u.route.clear()
	u.retry=0
	u.waypoint=0

func request(b,g,u,id:int):
	if u.ride: return
	if id>=0:
		if u.role==4 and trucks[id].group!=u.group and clients.has(id): return
		clients[id]=true
	if u.garrison>=0: b.quarters.leave(b,u)
	if u.house_goal>=0: b.quarters.cancel(b,u)
	b.Defilade.reset(u)
	u.state=OUTBOUND
	u.station=id
	u.started=b.time
	u.service_deadline=-1
	u.saved=u.pos
	u.saved_leg=u.leg
	u.saved_order=g.order_id
	u.depart_strength=u.people.effective(u)
	u.engaged_until=-1
	u.avoid_until=-1
	u.progress=0
	dispatch(b,u,g.entry if id==GATE else trucks[id].pos)
	decisions+=1

func send_back(b,g,u):
	tried.erase(u.id)
	u.state=RETURNING
	u.service_deadline=-1
	u.station=GATE
	u.progress=0
	var dest:Vector2=u.saved
	if g.order_id!=u.saved_order:
		u.saved_order=g.order_id
		u.saved_leg=0
		dest=g.center
	if g.mode!=b.HOLD and not g.line.is_empty():
		u.state=FRONT
		b.assign(g,u,g.units.find(u))
		u.state=RETURNING
		if not u.goals.is_empty():
			var j:=mini(u.saved_leg,u.goals.size()-1) if g.order_id==u.saved_order else 0
			dest=u.goals[j]
	dispatch(b,u,dest)
	if g.feed and not g.cut and g.mode!=b.HOLD and g.units.size()>1 and u.pos.distance_to(dest)>28.: b.Reinforcements.stage(b,g,u)

func resume(b,g,u):
	g.record(b.time,0,maxf(0,u.people.effective(u)-u.depart_strength))
	u.state=FRONT
	u.retry_service=b.time+40
	b.assign(g,u,g.units.find(u))
	if g.order_id==u.saved_order and g.mode==b.COLUMN:
		u.leg=mini(u.saved_leg,u.goals.size())
	completed+=1
	returned_by_team[g.team]+=1

func select(b,g,n:int,away:int,deficit:float):
	if not available: return
	var ceiling:=maxi(1,ceili(n*b.rules.rotate_limit))
	# This scheduler now admits only helicopters. Ground troops are served
	# by FieldSupply and keep their original orders, even with empty weapons.
	if away>=ceiling: return
	var candidates:=eligible(b,g,weights)
	if not candidates.is_empty():
		net.decide(b,g,candidates,n,away,deficit,ceiling)

func eligible(b,g,w:PackedFloat32Array) -> Array:
	var candidates:=[]
	for u in g.units:
		if not u.aerial: continue
		if u.staging or u.state!=FRONT or u.ride or u.hp<=0 or u.retry_service>b.time: continue
		var needs_ammo:bool=u.ammo_level()<=42.
		var damage:bool=u.people.alive<u.model.seats or u.hp<u.model.hp*.76
		if not needs_ammo and not (g.replenish and not b.deathmatch and damage): continue
		var missiles_empty:bool=u.model.at_capacity>0 and u.at_rounds==0
		if u.engaged_until>=b.time and u.ammo>=10 and not missiles_empty:
			if u.hp>u.model.hp*.45 and u.people.alive*2>=u.model.seats: continue
		if not needs_ammo and b.money[g.account]<minf(quote(b,u),u.model.wage): continue
		if not needs_ammo and u.people.alive<u.model.seats and b.money[g.account]<u.model.wage: continue
		var id:=station(b,g,u)
		if id< GATE: continue
		var obs:=observe(u,g.entry if id==GATE else trucks[id].pos)
		var score:=priority(obs,w)
		candidates.append([score,u,id])
	candidates.sort_custom(func(a,c): return a[0]>c[0])
	return candidates

func step(b):
	if b.time%5!=0: return
	queues.clear()
	trucks.clear()
	clients.clear()
	var expired:=tried.keys()
	for u in b.living:
		if u.model.k==5 and u.hp>0: trucks[u.id]=u
		if u.station>=0 and u.state!=FRONT: clients[u.station]=true
		if u.state in [OUTBOUND,WAITING,WORKING] and not expired.is_empty(): expired.erase(u.id)
	for id in expired: tried.erase(id)
	for g in b.groups:
		if not g.alive or g.disbanding: continue
		g.prune(b.time-int(b.rules.window_ticks))
		if g.units.is_empty(): continue
		FieldSupply.step(b,g)
		if g.units.is_empty(): continue # The last carrier may have left the map.
		var away:=0
		var deficit:=0.0
		for u in g.units:
			if u.hp<=0 or u.freight: continue
			deficit+=1.0-u.people.effective(u)
			if u.state==FRONT: continue
			away+=1
			if u.state==RETURNING:
				if g.order_id!=u.saved_order:
					# A later group order supersedes the old rendezvous.
					send_back(b,g,u)
				if u.staging: continue
				if u.pos.distance_to(u.goals[-1])<=10 or b.time>u.service_deadline:
					resume(b,g,u)
				continue
			if not g.feed or g.cut or g.retreat or (u.service_deadline>=0 and b.time>u.service_deadline) or (not u.aerial and not b.front.linked[g.team][b.front.cell(u.pos)]):
				send_back(b,g,u)
				continue
			# Check occasionally en route to a distant gate. Never redirect
			# a gun away from a working or still-available rendezvous.
			if u.role==4 and u.station==GATE and u.state==OUTBOUND and (b.time-u.started)%60==0 and u.pos.distance_squared_to(g.entry)>125.*125.:
				if divert(b,g,u): continue
			var truck=trucks.get(u.station)
			var borrowed:bool=truck!=null and truck.group!=g.id
			var unavailable:bool=not truck or truck.state!=FRONT or truck.cargo<minimum_stock(u) or truck.avoid_until>=b.time or not b.front.linked[g.team][b.front.cell(truck.pos)]
			if borrowed and (truck.cargo<19. or truck.isolated or truck.engaged_until>=b.time or b.groups[truck.group].retreat or b.groups[truck.group].cut or not b.groups[truck.group].feed): unavailable=true
			if u.station!=GATE and unavailable:
				if u.role==4:
					# Do not make a long trip just for a partial top-up.
					if field_ready(u):
						send_back(b,g,u)
						continue
					if not tried.has(u.id): tried[u.id]=[]
					tried[u.id].append(u.station)
					if divert(b,g,u): continue
				u.station=GATE
				truck=null
				u.state=OUTBOUND
				# A distant gate warrants one fresh deadline, subsequent
				# diversions must finish inside the same service trip.
				if u.role!=4 or tried[u.id].size()==1: u.service_deadline=-1
				dispatch(b,u,g.entry)
			if not truck and not b.front.linked[g.team][b.front.cell(g.entry)]:
				send_back(b,g,u)
				continue
			var dest:Vector2=truck.pos if truck else g.entry
			var radius:float=b.rules.truck_radius if truck else b.rules.gate_radius
			if u.pos.distance_to(dest)>radius:
				if truck and u.role==4 and u.state==WORKING and field_ready(u):
					send_back(b,g,u)
					continue
				if u.state!=OUTBOUND or u.goals[-1].distance_to(dest)>12: dispatch(b,u,dest)
				u.state=OUTBOUND
				continue
			if u.state==OUTBOUND:
				u.state=WAITING
				u.arrival=b.time
				u.goals.clear()
				u.route.clear()
			var key:=Vector3i(g.account,u.station,0 if truck else int(dest.y))
			if not queues.has(key): queues[key]=[]
			queues[key].append(u)
		if g.feed and not g.cut and not g.retreat:
			select(b,g,g.units.size(),away,deficit/g.units.size())
	var admitted:=[]
	for key in queues:
		var line:Array=queues[key]
		line.sort_custom(func(a,c): return prior(b,a,c))
		var capacity:int=b.rules.gate_slots if key.y==GATE else b.rules.truck_slots
		for i in line.size():
			var u=line[i]
			if i>=capacity:
				u.state=WAITING
				blocked+=1
				waiting_by_team[u.team]+=1
				continue
			admitted.append(u)
	admitted.sort_custom(func(a,c):return prior(b,a,c))
	for u in admitted:
		service(b,b.groups[u.group],u,trucks.get(u.station))

static func prior(b,a,c) -> bool:
	var left:int=b.groups[a.group].priority
	var right:int=b.groups[c.group].priority
	if left!=right: return left>right
	if a.arrival!=c.arrival: return a.arrival<c.arrival
	return a.id<c.id

func service(b,g,u,t):
	u.state=WORKING
	u.progress+=1
	if u.progress<2: return
	if t and (t.cargo<1 or t.state!=FRONT): return
	var budget:float=minf(6*t.model.transfer,t.cargo) if t else 18.
	if t and t.group!=u.group:
		if t.cargo<19.: return
		budget=minf(budget,t.cargo-18.)
	var supply:=0.
	if u.at_rounds<u.model.at_capacity and budget>=Ballistics.AT_SUPPLY:
		u.at_rounds+=1
		supply=Ballistics.AT_SUPPLY
	if u.people.foot and u.man_rounds<u.model.manpads.rounds and budget-supply>=Ballistics.AT_SUPPLY:
		u.man_rounds+=1
		supply+=Ballistics.AT_SUPPLY
	var standard:=minf(100.-u.ammo,budget-supply)
	u.ammo+=standard
	supply+=standard
	if t: t.cargo-=supply
	if b.monitor and t: b.monitor.service(t,supply,0.0)
	if u.model.k==5: u.cargo=minf(u.model.cargo,u.cargo+25)
	var replenish:bool=g.replenish and not b.deathmatch
	if replenish:
		var fee:=0.0
		var supplies:bool=not t or t.cargo>=(1. if t.group==u.group else 19.)
		if u.people.alive<u.model.seats:
			if u.progress%2==0 and b.money[g.account]>=u.model.wage and supplies:
				fee=u.model.wage
				u.people.replace_one(b,u)
		elif u.model.k==0:
			# Surviving wounded are treated in place after missing seats are filled.
			u.people.health.fill(u.people.max_hp)
			u.hp=u.model.hp
		elif u.hp<u.model.hp-.001:
			var recovery:=minf(u.model.hp-u.hp,(5*t.model.repair if t else 10))
			var unit_cost:float=u.model.equipment*b.rules.repair_fraction/u.model.hp
			recovery=minf(recovery,b.money[g.account]/unit_cost)
			if recovery>0 and supplies:
				fee=recovery*unit_cost
				u.hp+=recovery
		if fee>0:
			if b.monitor and t: b.monitor.service(t,0.0,fee)
			b.money[g.account]=maxf(0,b.money[g.account]-fee)
			g.spent+=fee
			if t: t.cargo-=1
	effort+=supply
	var done:bool=(not u.people.foot or u.man_rounds==u.model.manpads.rounds) and u.at_rounds==u.model.at_capacity and u.ammo>=99.99 and (u.model.k!=5 or u.cargo>=u.model.cargo)
	if done and replenish and quote(b,u)<.001: u.panels=u.model.reactive
	if done and (not replenish or (quote(b,u)<.001 and u.hp>=u.model.hp-.001) or u.progress>=25):
		send_back(b,g,u)
