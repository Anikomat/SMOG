extends RefCounted

const Scenario=preload("res://sim/scenario.gd")
const FirePace=preload("res://sim/fire_pace.gd")
const Stability=preload("res://sim/stability.gd")
const Pace=preload("res://sim/pace.gd")
const Spearhead=preload("res://sim/spearhead.gd")
var spear_seq:=0
const Motion=preload("res://sim/unit_motion.gd")
const Progress=preload("res://sim/order_progress.gd")
const Drive=preload("res://sim/drive.gd")
const Squad=preload("res://sim/squad.gd")
const Airspace=preload("res://sim/airspace.gd")
const Eras=preload("res://sim/eras.gd")
const Catalog=preload("res://sim/air_catalog.gd")
var air:Airspace
var economy:Airspace.Director.Economy
const Discipline=preload("res://sim/discipline.gd")
var discipline:=Discipline.new()
const Garrison=preload("res://sim/garrison.gd")
const Infantry=preload("res://sim/infantry_policy.gd")
var quarters:=Garrison.new()
var infantry:=Infantry.new()
const FieldPolicy=preload("res://sim/field_policy.gd")
var field_policy:=FieldPolicy.new()
const SquadCar=preload("res://sim/squad_car.gd")
const Assault=preload("res://sim/assault.gd")
var transport:=preload("res://sim/transport.gd").new()
var traffic:=preload("res://sim/traffic.gd").new()
const Front = preload("res://sim/front.gd")
const Terrain = preload("res://sim/terrain.gd")
const EnvironmentSim=preload("res://sim/battlefield.gd")
var environment:EnvironmentSim
const Ballistics=preload("res://sim/ballistics.gd")
const Defilade=preload("res://sim/defilade.gd")
var defilade:=Defilade.new()
const Weapons = preload("res://sim/weapons.gd")
const Rotation = preload("res://sim/rotation.gd")
var rules:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/personnel.json"))
var rotation:=Rotation.new()
const Tactics=preload("res://sim/tactics.gd")
const Deployment=preload("res://sim/deployment.gd")
var deployment:=[null,null]
var tactics:=Tactics.new()
var monitor # Optional episode statistics, training only.
const DT := Squad.DT
const Maps=preload("res://sim/map_catalog.gd")
const VICTORY_POINTS:=Maps.DEFAULT_TARGET
var victory_target:=VICTORY_POINTS
var time_limit:=Maps.TIME_LIMIT
const Sectors=preload("res://sim/sectors.gd")
var sectors:Sectors
var point_ids:=PackedStringArray()
var point_masks:=PackedByteArray()
const ISOLATED_FIRE:=.90
const ISOLATED_HEALTH:=Squad.ISOLATED_HEALTH
enum { HOLD, MOVE, ADVANCE, COLUMN }
const Group=preload("res://sim/battlegroup.gd")
const Fallback=preload("res://sim/fallback.gd")
const Reinforcements=preload("res://sim/reinforcements.gd")
var reinforcements:=Reinforcements.new()

var data: Dictionary
var front: Front
var spacing = preload("res://sim/spacing.gd").new()
var map: Terrain
var weapons: Weapons
var rng := RandomNumberGenerator.new()
var groups: Array[Group] = []
var living: Array[Squad] = []
const OPENING_DEFAULT:=2160
const OPENING_LIMIT:=6000
const OPENING_STEP:=60
var start_weather:="auto"
var starting_cash:=OPENING_DEFAULT
var money := [float(OPENING_DEFAULT),float(OPENING_DEFAULT)]

# Change the original grant, never rewind purchases or add a fresh grant.
func set_starting_cash(request:int) -> int:
	if time!=0: return starting_cash
	var committed:=maxf(0.,starting_cash-minf(money[0],money[1]))
	var target:=clampi(roundi(float(request)/OPENING_STEP)*OPENING_STEP,0,OPENING_LIMIT)
	target=maxi(target,ceili(committed/OPENING_STEP)*OPENING_STEP)
	for side in 2: money[side]+=target-starting_cash
	starting_cash=target
	return target

# Cash payments only. Exercise formations placed before play have no bill.
var land_paid:=[0,0]
var replacements_paid:=[0,0]
var demobilization:=preload("res://sim/demobilization.gd").new()
var scores := [0, 0]
const Loadout=preload("res://sim/loadout.gd")
# Empty array means an unrestricted simulation (opponent, trainer or scenario).
# An empty player sheet still contains 24 explicit -1s and admits no purchases.
var loadouts:=[[],[]]
var pilot := [false, true]
var income := 1.0
var heat := 0.0
const Readiness=preload("res://sim/escalation.gd")
const Support=preload("res://sim/tactical_support.gd")
var escalation:=Readiness.new()
var readiness_clocks:Array[Readiness]=[]
var ally_support:Support
var support:=Support.new()
var strike:=support.nukes[0]
var time := 0
var seq := 0
var winner := -1
const Deathmatch=preload("res://sim/deathmatch.gd")
var deathmatch:=false
var deathmatch_at:=-1
var points := PackedVector2Array()
const CAPTURE_SECONDS:=10
const Ranges=preload("res://sim/support_ranges.gd")
var ranges:Ranges
var occupation:=PackedInt32Array()
var presence:=PackedByteArray()
var owner := PackedInt32Array()
var budget := 65
var zone := Vector3.ZERO
var versus:=false
var other_zone:=Vector3.ZERO
var other_budget:=65

func fire_zone(account:int) -> Vector3:
	if account>=2: return Vector3.ZERO
	return zone if account==0 else other_zone

func fire_budget(account:int) -> int:
	if account>=2: return 65
	return budget if account==0 else other_budget

var orders: Array = []
var front_us:=0
var timings := PackedInt64Array([0, 0, 0, 0])

func _init(seed_value := 74219, custom := {}):
	if not tactics.load_model():
		push_error("Invalid tactics model")
		tactics=null
	else:
		var planner:=Deployment.new()
		if planner.load_model():
			deployment=[planner,planner]
		else:
			push_warning("No deployment model, using preset formations")
		var policy:=Tactics.Commander.new()
		if policy.load_model():
			tactics.commanders=[policy,policy]
		else:
			push_error("Cannot load group command policy, using previous commander")
		# A local promotion is one atomic, validated bundle. Ignore incomplete files.
		if FileAccess.file_exists("res://assets/validated_ai.json"):
			var bundle=JSON.parse_string(FileAccess.get_file_as_string("res://assets/validated_ai.json"))
			if not install_bundle(bundle): push_warning("Ignoring invalid AI checkpoint")
	rng.seed = seed_value
	data = Scenario.build(custom,rules,DT)
	start_weather=str(data.get("environment",{}).get("weather","auto"))
	map = Terrain.new(data)
	ranges=Ranges.new(map.extent)
	environment=EnvironmentSim.new(map,data,seed_value)
	air=Airspace.new(map.extent,seed_value)
	economy=air.director.economy
	weapons = Weapons.new(map.extent)
	front = Front.new(map)
	map.prepare_corridors()
	victory_target=Maps.target(data)
	for p in data.points:
		var spec:=Maps.rule(p,points.size())
		point_ids.append(spec.id)
		point_masks.append(spec.mask)
		points.append(Vector2(p[0], p[1]))
		owner.append(int(p[2]))
		occupation.append(0)
		presence.append(0)
	sectors=Sectors.new(data,map.world_scale,points,ranges.point)
	for s in 2:
		create(s, "新编第 1 群", 1)
	environment.flush(self)

func install_bundle(cfg) -> bool:
	if not cfg is Dictionary or cfg.get("schema")!="combined1": return false
	var brain:=Tactics.new()
	var planner:=Deployment.new()
	var cmd:=Tactics.Commander.new()
	if not brain.load_config(cfg.get("tactics")) or not cmd.load_layers(cfg.get("mission")): return false
	if not planner.dispatch.load_layers(cfg.get("dispatch")) or not planner.mix.load_layers(cfg.get("mix")): return false
	brain.commanders=[cmd,cmd]
	tactics=brain
	deployment=[planner,planner]
	return true

func configure_versus(allies:bool):
	assert(time==0 and readiness_clocks.is_empty())
	versus=true
	pilot=[false,false]
	readiness_clocks=[escalation,Readiness.new()]
	if not allies: return
	ally_support=Support.new(true)
	readiness_clocks.append(Readiness.new())
	readiness_clocks.append(Readiness.new())
	for side in 2:
		money.append(float(starting_cash))
		land_paid.append(0)
		replacements_paid.append(0)
		create(side,"友军",1,true)

func readiness(team:int,ai:=false) -> Readiness:
	if readiness_clocks.is_empty(): return escalation
	return readiness_clocks[team+2 if ai else team]

func holding(g:Group) -> bool:
	return (ally_support if g.allied_ai else support).holding(g.team,time)

func create(team: int, label: String, gate: int,ai:=false) -> Group:
	var g := Group.new()
	g.id = groups.size()
	g.team = team
	g.allied_ai=ai
	g.label = label
	var p: Array = data.entries[team][gate]
	g.entry = Vector2(p[0], p[1])
	g.center = g.entry
	groups.append(g)
	return g

func own_group(id:int,team:=0) -> Group:
	if id<0 or id>=groups.size(): return null
	var g:=groups[id]
	return g if g.alive and not g.disbanding and g.account==team else null

func valid_pack(ids:Array) -> bool:
	if ids.is_empty() or ids.size()>Group.LIMIT: return false
	for id in ids:
		if not (id is int or id is float) or not is_finite(id) or id<0 or id>=data.units.size() or int(id)!=id: return false
	return true

func cost(ids: Array) -> int:
	var n := 0
	for m in ids:
		n += int(data.units[int(m)].price)
	return n

func buy(g: Group, ids: Array) -> bool:
	if deathmatch or not g or g.size+ids.size()>Group.LIMIT or not valid_pack(ids): return false
	if not g.allied_ai and not Loadout.permits(loadouts[g.team],ids):return false
	var price := cost(ids)
	if not g.alive or g.disbanding or g.cut or money[g.account] < price:
		return false
	money[g.account] -= price
	land_paid[g.account]+=price
	g.expand(ids)
	for j in range(g.arrivals.size()-ids.size(),g.arrivals.size()):
		var ticket:=g.arrivals[j]
		ticket.paid=int(data.units[ticket.sku].price)
	# Frontage needs repartitioning as the roster grows. Adding to a
	# column must not send its leaders back to the first waypoint.
	if g.mode==ADVANCE:
		Motion.assign_all(self,g,true)
	return true

func cancel_ticket(g:Group,ticket:Group.Slot):
	money[g.account]+=ticket.paid
	if ticket.replacement:
		replacements_paid[g.account]-=ticket.paid
		g.spent-=ticket.paid
	else:
		land_paid[g.account]-=ticket.paid
	ticket.paid=0
	# Exercise units can be placed directly without a nominal slot.
	if ticket.index>=0: g.drop_slot(ticket.index)
	else: g.size=maxi(g.roster.size(),g.size-1)

func adjust_roster(g:Group,sku:int,delta:int):
	if deathmatch or not g or not g.alive or g.disbanding or sku<0 or sku>=data.units.size() or not g.roster.has(sku): return
	if delta==1:
		if not g.restore_slot(sku): buy(g,[sku])
		return
	if delta!=-1: return
	# Undo the latest undelivered purchase first. Replacements carry
	# their actual discounted fee, never the catalogue price.
	for queue in [g.arrivals,g.vacancies]:
		for i in range(queue.size()-1,-1,-1):
			var ticket:Group.Slot=queue[i]
			if ticket.sku!=sku: continue
			queue.remove_at(i)
			cancel_ticket(g,ticket)
			if g.mode==ADVANCE: Motion.assign_all(self,g,true)
			return
	var planned:int=g.retiring.get(sku,0)
	if planned<g.roster.count(sku): g.retiring[sku]=planned+1

func spawn(g: Group, m: int, pos: Vector2, ticket:Group.Slot=null) -> Squad:
	if deathmatch: return null
	var u := Squad.new()
	u.id = seq
	seq += 1
	u.group = g.id
	u.slot = g.open_slot(m)
	u.roster_slot = ticket.index if ticket else g.open_slot(m,true)
	u.team = g.team
	u.model = data.units[m]
	u.role=u.model.k
	u.protection=u.model.protection
	u.panels=u.model.reactive
	u.aerial=u.model.id==Catalog.HIND
	u.tracked=u.role!=0 and not u.aerial and u.model.wheel_radius==0.
	u.defence=u.model.id==Catalog.GUN or u.model.id==Catalog.SAM
	if u.aerial or u.defence:
		air.air_units+=1
		if u.aerial:
			u.altitude=108.
			u.old_alt=u.altitude
			u.last_alt=u.altitude
	u.hp = u.model.hp
	u.at_rounds=u.model.at_capacity
	u.cargo = u.model.cargo
	u.swim = u.aerial or data.amphib[int(u.model.k)]
	u.speed = PackedFloat32Array(data.mobility[int(u.model.k)])
	if not u.aerial:
		var peak:=1.
		for factor in u.speed: peak=maxf(peak,factor)
		weapons.ground_step=maxf(weapons.ground_step,peak*u.model.speed*DT+.01)
	u.clearance=Terrain.Structures.FOOT if u.role==0 else Terrain.Structures.HULL
	u.pos = pos.clampf(1.,map.extent-1.) if u.aerial else map.safe_point(pos,false,u.clearance)
	u.prev = u.pos
	u.face = PI * u.team
	u.heading = u.face
	u.turn_from = u.face
	u.turn_before = u.face
	u.gun_before = u.face
	u.gun_from = u.face
	u.gun_yaw = u.face
	u.before = u.pos
	for w in u.model.weapons:
		u.cooldown.append(rng.randf())
		# Each belt advances independently, including shots outside the camera.
		u.round_index.append(u.id*7+u.round_index.size()*3)
	u.next_plan=time+1+(u.id%5)
	u.people.setup(self,u)
	if u.people.foot:
		u.man_rounds=u.model.manpads.rounds
		u.car=SquadCar.new(self,u)
		weapons.ground_step=maxf(weapons.ground_step,Pace.from_kmh(SquadCar.ROAD_KMH)*DT+.01)
	g.admit(u,time,ticket)
	living.append(u)
	if g.shelter_id>=0 and g.shelter_squad<0 and u.people.foot: quarters.direct(self,g)
	assign(g, u, g.units.size() - 1)
	return u

# Losses and parking can both leave an empty field roster. The order
# and all paid slots survive, but no last position or retreat stays active.
func _empty_field(g:Group):
	g.center=g.entry
	if g.disbanding:
		demobilization.finish(g)
		return
	if g.retreat: resume(g)
	g.cut=false
	g.isolation=0.
	g.gathering=false
	g.plan_due=0

var _truck_grid_dirty:=false

func park_truck(g:Group,t:Squad) -> void:
	if t.role!=5 or t.hp<=0. or t.group!=g.id or t.rider or t.ride or not g.units.has(t): return
	Reinforcements.cancel(g,t)
	g.guards.erase(t.id)
	g.units.erase(t)
	g.body_changed=true
	living.erase(t)
	g.parked.append(t)
	_remove_from_grids(t)
	t.reset_truck_pose(t.pos,time)
	t.state=Rotation.FRONT
	if g.units.is_empty(): _empty_field(g)

func _remove_from_grids(t:Squad):
	rotation.trucks.erase(t.id)
	# Tactics can still query the last completed observation grid before
	# the next weapons pass. Retire both pending and confirmed contacts.
	var cell:=Vector2i(t.pos/Weapons.CELL).clampi(0,weapons.side-1)
	var index:=cell.x+cell.y*weapons.side
	var visible:Array=weapons.bins[t.team][index]
	if visible.size()==1 and visible[0]==t:
		weapons.active.erase(visible)
		weapons.occupied[t.team].erase(index)
	visible.erase(t)
	var pending:Array=weapons.pending[t.team][index]
	if pending.size()==1 and pending[0]==t: weapons.noticed.erase(pending)
	pending.erase(t)
	air.clashes[1-t.team].erase(t)
	traffic.stamp=-1
	_truck_grid_dirty=true

static func _earlier_unit(a:Squad,b:Squad) -> bool:
	return a.id<b.id

func recall_truck(g:Group,t:Squad,p:Vector2) -> void:
	if t.group!=g.id or not g.parked.has(t): return
	g.parked.erase(t)
	t.reset_truck_pose(p,time)
	t.state=Rotation.FRONT
	t.saved_order=g.order_id
	t.fire_window=FirePace.EMPTY
	Motion.GroundPace.reset(t)
	Motion.Intent.reset(t)
	Defilade.reset(t)
	# Restore spawn order even when multiple trucks return in reverse.
	g.units.insert(g.units.bsearch_custom(t,_earlier_unit),t)
	g.body_changed=true
	living.insert(living.bsearch_custom(t,_earlier_unit),t)
	traffic.stamp=-1
	_truck_grid_dirty=true

func command(id: int, mode: int, line: PackedVector2Array):
	if id>=0 and id<groups.size(): orders.append([id, mode, line.duplicate()])

# An ordered withdrawal keeps its covering guard. All order sources use the same one-item
# buffer, and an internal fallback move never enters tactical undo history.
func issue(g:Group,mode:int,line:PackedVector2Array,remember:=true,plan:Spearhead=null,via:=Vector2.INF,halted:=false):
	if not g or not g.alive or g.disbanding or line.is_empty() or mode<HOLD or mode>COLUMN: return
	for point in line:
		if not point.is_finite(): return
	if g.retreat:
		g.pending=[mode,line.duplicate(),plan,halted]
		return
	if remember: g.remember(g.mode,g.line)
	activate(g,mode,line,plan,via)
	g.halted=mode==HOLD and halted

func withdraw(g:Group,goal:Vector2):
	if g.retreat: return
	g.remember(g.mode,g.line)
	g.pending.clear()
	g.retreat=true
	activate(g,MOVE,PackedVector2Array([goal]))
	Fallback.start(self,g)

func resume(g:Group):
	Fallback.finish(g)
	g.retreat=false
	var next:=g.pending
	g.pending=[]
	if next.is_empty():
		activate(g,HOLD,PackedVector2Array([g.center]))
	else:
		activate(g,next[0],next[1],next[2])
		g.halted=g.mode==HOLD and next[3]

func undo(g:Group):
	if not g.pending.is_empty():
		g.pending.clear()
	elif not g.history.is_empty():
		var last:Array=g.history.pop_back()
		issue(g,last[0],last[1] if last[1].size() else PackedVector2Array([g.center]),false,last[2],Vector2.INF,last[3])

func activate(g:Group,mode:int,line:PackedVector2Array,plan:Spearhead=null,via:=Vector2.INF):
	g.halted=false
	g.spear=plan
	g.plan_screen=Vector2.INF
	g.plan_via=via
	g.gathering=false
	g.order_id+=1
	g.issued_at=time
	if g.units.size()>=3 and mode!=HOLD: _orders_changed=true
	g.mode=mode
	g.line=line.duplicate()
	quarters.direct(self,g)
	g.path.clear_points()
	if mode == ADVANCE:
		for p in line:
			g.path.add_point(p)
	Motion.assign_all(self,g)
	if mode==HOLD:
		for u in g.units:
			if not u.joined: Reinforcements.join_line(self,g,u)

func assign(g:Group,u:Squad,i:int):
	Motion.assign(self,g,u,i)

func move(u:Squad,g:Group):
	Motion.move(self,u,g)

func strategy(s: int,ai:=false):
	var account:=s+2 if ai else s
	if deathmatch:
		Deathmatch.hunt(self,s,ai)
		return
	if ai or pilot[s]: demobilization.review(self,account)
	if not ai: economy.decide(self,s)
	# Each command phase gets a fresh per-side observation. Issuing an
	# order changes reservations, never the opponents already observed.
	var pressure:=PackedFloat32Array()
	var reserved:={}
	var board:Tactics.Commander.Board
	if tactics and tactics.enabled[s] and tactics.commanders[s] and not points.is_empty():
		var commander:Tactics.Commander=tactics.commanders[s]
		if commander.coordinate:
			board=Tactics.Commander.Board.new(self,s,account,commander.weights)
			pressure=board.pressure
	var front_count := 0
	var selected: Group
	for g in groups:
		if g.account != account or not g.alive:
			continue
		if g.size == 0:
			selected = g
			continue
		# A parked fleet cannot reserve a tactical objective on its own.
		if g.units.is_empty() and g.arrivals.is_empty() and not g.parked.is_empty(): continue
		if g.retreat:
			continue
		if points.is_empty() or point_masks.count(0)==points.size(): continue
		if tactics and tactics.enabled[s]:
			tactics.command(self,g,reserved,pressure,board)
			front_count+=1
			continue
		var goals:=PackedInt32Array()
		for i in points.size():
			if scoring_point(s,i) and owner[i]!=s: goals.append(i)
		if goals.is_empty():
			for i in points.size():
				if point_masks[i]: goals.append(i)
		var goal:=goals[(front_count*2+2)%goals.size()]
		front_count+=1
		if g.mode!=HOLD and owner[goal]!=s: continue
		var target := points[goal]
		if front_count%3==0:
			var gap := self.front.weakest(self,g)
			if gap.is_finite(): target=gap
		if g.id % 3 == 2:
			issue(g, COLUMN, PackedVector2Array([g.center.lerp(target, 0.5), target]))
		else:
			issue(g, ADVANCE, PackedVector2Array([target - Vector2(0, 65), target + Vector2(0, 65)]))
	if deployment[s]!=null and tactics and tactics.enabled[s]:
		deployment[s].decide(self,s,selected,ai)
		return
	var kit: Dictionary = data.formations[rng.randi_range(0, 8)]
	var ids:Array=kit.kinds if ai else Loadout.fit(data.units,loadouts[s],kit.kinds,int(money[account]))
	if not ids.is_empty() and cost(ids) <= money[account]:
		if not selected:
			selected = create(s, kit.name, front_count % 3,ai)
		selected.label = kit.name
		buy(selected, ids)

# Anticipate only a burst of long routes after a group order, terrain
# revision or an exhausted search budget. A prediction may miss: steering,
# cover, boarding and the live anchor check always have the final say.
var _orders_changed:=false
var _routing_epoch:=0

# A large order can spill over several steps. For a retry, the previous
# step already gave us the exact anchors and the order in which drivers
# reached the budget. Do not guess again from the whole roster.
func _retry_routes():
	if not parallel or not map.native or not map.dry_graph or map.extent<2200 or map.budget<3: return
	var remaining:=map.budget
	var work:={}
	for key:Vector3i in map.deferred_corridors:
		if map.corridors.has(key): continue
		if map.deferred_corridors[key]:
			work[key]=map.swim_graph if key.z else map.dry_graph
		remaining-=1
		if not remaining: break
	_dispatch_routes(work)

func _prime_routes(wave:Group=null):
	if not (parallel and map.native and map.dry_graph) or map.extent<2200 or map.budget<3: return
	var available:=map.budget-map.dry_graph.pending.size()-map.swim_graph.pending.size()
	if available<3: return
	var work:={}
	for g:Group in ([wave] if wave else groups):
		if not g.alive or not g.size: continue
		for u:Squad in g.units:
			if u.aerial or u.ride or u.staging or u.garrison>=0 or u.house_goal>=0 or not u.route.is_empty(): continue
			if u.leg>=u.goals.size() or u.retry>time or u.route_attempt>0 or time<=u.crash_until: continue
			if u.state==Rotation.WAITING or u.state==Rotation.WORKING or (u.state==Rotation.FRONT and u.avoid_until>time and not g.retreat): continue
			if transport.collecting(u): continue
			var goal:=u.goals[u.leg]
			if u.pos.distance_squared_to(goal)<Terrain.LONG_ROUTE_SQ: continue
			var key:=Vector3i(map.hex.cell(u.pos),map.hex.cell(goal),int(u.swim))
			if work.has(key) or map.corridors.has(key): continue
			var routes:=map.swim_graph if u.swim else map.dry_graph
			if routes.costs[key.x]<=0. or routes.costs[key.y]<=0.: continue
			work[key]=routes
			if work.size()>=available: break
		if work.size()>=available: break
	_dispatch_routes(work)

func _dispatch_routes(work:Dictionary):
	if work.size()<3: return
	for key:Vector3i in work:
		work[key].dispatch(key.x,key.y)

func advance():
	reinforcements.purchase(self)
	if tactics: tactics.begin_step(living,time)
	for g in groups:
		if not g.alive or g.size == 0:
			continue
		reinforcements.admit_wave(self,g)
		if g.units.is_empty():
			continue
		reinforcements.assemble(self,g)
		Assault.plan(self,g)
		quarters.overwatch(self,g)
		if not g.disbanding: transport.plan(self,g)
		reinforcements.pace(self,g)
		quarters.observe_stop(self,g)
		# Staged reinforcements were invisible to the order-time pass.
		# Lift assignments and regrouping are known now. Only scan this wave.
		if g.last_wave==time: _prime_routes(g)
		for index in g.units.size():
			var u:=g.units[index]
			if u.staging:
				move(u,g)
				continue
			if u.car and u.car.step(self,g,u): continue
			if u.freight: Rotation.FieldSupply.retry_route(self,g,u)
			Progress.track(self,g,u)
			if u.people.foot: quarters.prepare(self,g,u)
			if tactics and not u.ride and (not u.rider or not transport.collecting(u)) and u.garrison<0 and u.house_goal<0:
				if u.fire_site or time>=u.next_plan: tactics.squad(self,g,u)
				if u.resume_order:
					u.fire_site=null
					u.covering_ally=-1
				elif u.people.relay: tactics.approach.Relay.prepare(self,g,u)
				elif not u.engagement and tactics.enabled[u.team] and tactics.approach.escort[u.team] and (u.role==1 or u.role==2) and not (u.aerial or u.defence):
					tactics.approach.screen(self,g,u)
			Motion.move(self,u,g,index)
			if u.moving and not u.people.foot and not u.aerial: environment.cross_trees(u)
		Reinforcements.track_body(g,time)

func recover():
	transport.casualties(self)
	for i in range(living.size() - 1, -1, -1):
		var u := living[i]
		if u.hp <= 0:
			if u.garrison>=0: quarters.claims.erase(u.garrison)
			if u.house_goal>=0: quarters.claims.erase(u.house_goal)
			var g := groups[u.group]
			if u.aerial or u.defence: air.air_units-=1
			if u.aerial and u.altitude>3.:
				air.fall(self,u,int(u.model.id),u.model.era)
			elif not u.people.foot:
				environment.wreck(u.pos,int(u.model.id),u.team,u.heading,u.gun_yaw,1.24 if u.aerial else 1.,u.model.era,u.model.nato)
			Reinforcements.cancel(g,u)
			reinforcements.gate_loss(self,g,u)
			g.lose(u)
			if u.id==g.shelter_squad:
				quarters.direct(self,g)
				for j in g.units.size():
					if g.units[j].id==g.shelter_squad: assign(g,g.units[j],j)
			living.remove_at(i)
			if g.units.is_empty(): _empty_field(g)
	for g in groups:
		if not g.alive or g.units.is_empty():
			continue
		if g.body_changed: Reinforcements.track_body(g,time)
		if g.disbanding: demobilization.collect(self,g)
		else: Fallback.update(self,g)
	rotation.step(self)
	# A logistics pass may park many trucks. Rebuild once with this
	# tick's stamp so next tick's yield and bypass timers stay aligned.
	if _truck_grid_dirty:
		traffic.rebuild(self)
		_truck_grid_dirty=false

func scoring_point(team:int,i:int) -> bool:
	return i>=0 and i<point_masks.size() and (point_masks[i] & (1<<team))!=0

func disable_point(i:int):
	if i<0 or i>=point_masks.size() or not point_masks[i]: return
	point_masks[i]=0
	owner[i]=-1
	occupation[i]=0
	presence[i]=0
	for g in groups:
		if g.objective==i:
			if g.plan_order==g.order_id and not g.retreat: issue(g,HOLD,PackedVector2Array([g.center]))
			g.objective=-1
			g.plan_due=0
	if point_masks.count(0)==point_masks.size():
		Deathmatch.begin(self)

func capture():
	if deathmatch: return
	# One world-space badge per group, independent of camera, fog, and
	# screen-space offsets used to keep overlapping labels readable.
	var candidates:=[PackedVector2Array(),PackedVector2Array()]
	for g in groups:
		var pin:=g.capture_position()
		if pin.is_finite(): candidates[g.team].append(pin)
	for i in points.size():
		if not point_masks[i]: continue
		var center:=points[i]
		var mask:=0
		for side in 2:
			for p:Vector2 in candidates[side]:
				if sectors.contains(i,p-center):
					mask|=1<<side
					break
		presence[i]=mask
		if mask==3: continue
		if mask==0 or owner[i]==mask-1:
			occupation[i]-=signi(occupation[i])*(1 if mask==0 else mini(2,absi(occupation[i])))
		else:
			occupation[i]+=1 if mask==1 else -1
			if absi(occupation[i])>=CAPTURE_SECONDS:
				owner[i]=mask-1
				occupation[i]=0
		var s:=owner[i]
		if time%25==0 and s>=0 and scoring_point(s,i) and (mask==0 or mask==s+1):
			scores[s]+=1
	if time%25!=0: return
	for s in 2:
		if (scores[s]>=victory_target or (time_limit>0 and time>=time_limit)) and scores[s]>scores[1-s]:
			winner = s

func report_contact(unit=null):
	if readiness_clocks.is_empty() or unit==null:
		escalation.engage(time)
		return
	var account:int=groups[unit.group].account if unit is Squad else unit.team
	readiness_clocks[account].engage(time)

const Compute=preload("res://sim/compute.gd")
var parallel:=Compute.parallel
var _walkers:Array[Squad]=[]

func _follow(batch:int):
	var start:=batch*6
	for i in range(start,mini(_walkers.size(),start+6)):
		var u:=_walkers[i]
		u.people.follow(self,u)

# Anchor positions, orders and terrain are final for this phase. A job
# owns whole squads including all their mutable member arrays and fire
# sites. Traffic and firing only see the result after the barrier.
func follow_members():
	_walkers.clear()
	for u:Squad in living:
		if u.people.foot and u.garrison<0 and not u.embarked(): _walkers.append(u)
	if parallel and _walkers.size()>=18:
		var task:=WorkerThreadPool.add_group_task(_follow,(_walkers.size()+5)/6,4,true,"Infantry movement")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for u:Squad in _walkers: u.people.follow(self,u)
	_walkers.clear()

# No shared targets are acquired here. A batch updates only hull / turret
# history and suspension state for its own vehicles after all collisions.
func _orient(batch:int):
	for i in range(batch*32,mini(living.size(),batch*32+32)):
		var u:=living[i]
		u.orient(time)
		if not u.people.foot and not u.model.weapons.is_empty(): Stability.update(u,map)

func step():
	if winner >= 0:
		return
	time += 1
	map.budget = Terrain.ROUTES_PER_STEP
	var start := Time.get_ticks_usec()
	environment.step(self)
	quarters.flush(self)
	for o in orders:
		issue(groups[o[0]], o[1], o[2])
	orders.clear()
	for s in 2:
		if not deathmatch: money[s] += (180 + 1080 * heat) * income / 300.0
		if ally_support:
			if not deathmatch: money[s+2]+=(180+1080*heat)*income/300.
			if time%20==1: strategy(s,true)
		if pilot[s] and time % 20 == 1:
			strategy(s)
	heat = maxf(0, heat - 0.003)
	var t1 := Time.get_ticks_usec()
	if _orders_changed or _routing_epoch!=map.routing_epoch:
		_prime_routes()
		_routing_epoch=map.routing_epoch
		_orders_changed=false
	elif not map.deferred_corridors.is_empty():
		_retry_routes()
	map.deferred_corridors.clear()
	advance()
	if map.dry_graph:
		map.dry_graph.finish()
		map.swim_graph.finish()
	spacing.apply(living,map)
	transport.after_move(self)
	follow_members()
	traffic.rebuild(self)
	traffic.contacts(self)
	var poses:=-1
	if parallel and living.size()>=64:
		poses=WorkerThreadPool.add_group_task(_orient,(living.size()+31)/32,4,true,"Vehicle orientation")
	front_us=0
	var reloads:=-1
	if time%5==1:
		# Supply updates isolation and planning deadlines, not cooldowns
		# or observer lists. Both tasks read the finished collision state.
		if poses>=0: reloads=WorkerThreadPool.add_task(weapons.prepare.bind(self),true,"Reload and observation bins")
		var start_front:=Time.get_ticks_usec()
		front.update(self)
		front_us=Time.get_ticks_usec()-start_front
	var t2 := Time.get_ticks_usec()
	if poses<0:
		for i in (living.size()+31)/32: _orient(i)
	# Updating reload timers and building the pending observer lists use
	# positions and visibility, independent of the new traverse angles.
	if reloads>=0: WorkerThreadPool.wait_for_task_completion(reloads)
	else: weapons.prepare(self)
	if poses>=0: WorkerThreadPool.wait_for_group_task_completion(poses)
	weapons.resolve_ready(self)
	air.step(self)
	escalation.step(self)
	support.step(self)
	for i in range(1,readiness_clocks.size()): readiness_clocks[i].step(self)
	if ally_support: ally_support.step(self)
	var t3 := Time.get_ticks_usec()
	recover()
	environment.flush(self)
	if deathmatch: Deathmatch.settle(self)
	elif time % 5 == 0 and winner<0: capture()
	timings[0] = t1 - start
	timings[1] = t2 - t1
	timings[2] = t3 - t2
	timings[3] = Time.get_ticks_usec() - t3

func issue_many(ids: Array, mode: int, line: PackedVector2Array, side:=0):
	var active: Array[Group] = []
	for id in ids:
		var g := own_group(id,side)
		if g and not active.has(g):
			active.append(g)
	if active.is_empty() or line.is_empty():
		return
	if mode==HOLD:
		for g in active: issue(g,HOLD,line,true,null,Vector2.INF,true)
		return
	if line.size()==1 and mode in [ADVANCE,COLUMN] and line[0].is_finite():
		line=Progress.point_order(self,active,mode,line[0])
	if mode==COLUMN:
		var axis:=PackedVector2Array()
		for point in line:
			if not point.is_finite(): return
			var p:=point.clampf(2.,map.extent-2.)
			if not axis.is_empty() and axis[-1].distance_to(p)<2.: axis[-1]=p
			else: axis.append(p)
		spear_seq+=1
		var plan:=Spearhead.new(self,active,axis,spear_seq)
		for g in active: issue(g,mode,axis,true,plan)
		return
	if active.size() == 1:
		issue(active[0], mode, line)
		return
	var path := Curve2D.new()
	for p in line:
		path.add_point(p)
	var length := path.get_baked_length()
	if mode==MOVE:
		var ready:=active.filter(func(g):return not g.retreat)
		if not ready.is_empty():
			quarters.prioritize(self,ready,line[-1])
			active.erase(ready[0])
			active.push_front(ready[0])
	if mode == ADVANCE:
		active.sort_custom(func(a,b):return path.get_closest_offset(a.center) < path.get_closest_offset(b.center))
	for i in active.size():
		var sub := PackedVector2Array()
		if mode == ADVANCE:
			var start := length * i / active.size()
			var width := length / active.size()
			var count := maxi(1,ceili(width / 12))
			for j in count+1:
				sub.append(path.sample_baked(start+width*j/count))
		else:
			var reach:=clampf(7.*sqrt(maxi(active[i].size,1)),15.,32.)
			sub.append(line[-1] + Vector2.RIGHT.rotated(2.4*i)*sqrt(i)*reach)
		issue(active[i],mode,sub)
