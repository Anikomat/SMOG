extends RefCounted

const FirePace=preload("res://sim/fire_pace.gd")
const Stability=preload("res://sim/stability.gd")
const Pace=preload("res://sim/pace.gd")
const Traverse=preload("res://sim/traverse.gd")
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
var quarters:=Garrison.new()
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
const Personnel = preload("res://sim/personnel.gd")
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
var point_ids:=PackedStringArray()
var point_masks:=PackedByteArray()
const ISOLATED_FIRE:=.90
const ISOLATED_HEALTH:=Squad.ISOLATED_HEALTH
enum { HOLD, MOVE, ADVANCE, COLUMN }
const Group=preload("res://sim/battlegroup.gd")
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
var scores := [0, 0]
var pilot := [false, true]
var income := 1.0
var heat := 0.0
var time := 0
var seq := 0
var winner := -1
var points := PackedVector2Array()
const CAPTURE_SECONDS:=10
const CAPTURE_RADIUS:=57.
var occupation:=PackedInt32Array()
var presence:=PackedByteArray()
var owner := PackedInt32Array()
var budget := 65
var zone := Vector3.ZERO
var orders: Array = []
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
	data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/scenario.json"))
	# A session passed back as a terrain source already has a tuned catalogue.
	# Rebuild from base stats so reloading cannot multiply pace modifiers.
	var raw:Array=data.units
	data.merge(custom,true)
	if data.has("environment_file") and not data.has("environment"):
		var filename:=str(data.environment_file).simplify_path()
		var cfg=null
		if filename.begins_with("res://assets/") and filename.ends_with(".json") and FileAccess.file_exists(filename):
			cfg=JSON.parse_string(FileAccess.get_file_as_string(filename))
		if cfg is Dictionary: data.environment=cfg
		else: push_warning("Environment unavailable, using map defaults: "+filename)
	if not custom.has("grid") and not custom.has("landscape"):
		var path:="res://assets/lod/landscape.json"
		if FileAccess.file_exists(path): data.landscape=JSON.parse_string(FileAccess.get_file_as_string(path))
	# A raw grid passed by an exercise keeps its authored dimensions.
	if custom.get("battlefield",not custom.has("grid") or custom.has("sourceStarts") or custom.has("scenery")):
		Terrain.expand(data)
	if data.units.size()>Catalog.BASE and data.units[0].has("sku"): data.units=raw
	data.units=data.units.slice(0,Catalog.BASE).duplicate(true)
	for kit in data.formations:
		kit.kinds = kit.kinds.map(func(m):return int(m))
	for model in data.units:
		model.id = int(model.id)
		model.k = int(model.k)
	Ballistics.configure(data)
	Personnel.catalog(data,rules)
	Catalog.register(data)
	Eras.setup(data,Ballistics)
	Catalog.update_defence(data)
	Pace.configure(data.units)
	Traverse.configure(data.units,DT)
	Stability.configure(data.units,DT)
	map = Terrain.new(data)
	environment=EnvironmentSim.new(map,data,seed_value)
	air=Airspace.new(map.extent,seed_value)
	economy=air.director.economy
	weapons = Weapons.new(map.extent)
	front = Front.new(map)
	victory_target=Maps.target(data)
	for p in data.points:
		var spec:=Maps.rule(p,points.size())
		point_ids.append(spec.id)
		point_masks.append(spec.mask)
		points.append(Vector2(p[0], p[1]))
		owner.append(int(p[2]))
		occupation.append(0)
		presence.append(0)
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

func create(team: int, label: String, gate: int) -> Group:
	var g := Group.new()
	g.id = groups.size()
	g.team = team
	g.label = label
	var p: Array = data.entries[team][gate]
	g.entry = Vector2(p[0], p[1])
	g.center = g.entry
	groups.append(g)
	return g

func own_group(id:int,team:=0) -> Group:
	if id<0 or id>=groups.size(): return null
	var g:=groups[id]
	return g if g.alive and g.team==team else null

func valid_pack(ids:Array) -> bool:
	if ids.is_empty(): return false
	for id in ids:
		if not (id is int or id is float) or int(id)!=id or id<0 or id>=data.units.size(): return false
	return true

func cost(ids: Array) -> int:
	var n := 0
	for m in ids:
		n += int(data.units[int(m)].price)
	return n

func buy(g: Group, ids: Array) -> bool:
	if not g or not valid_pack(ids): return false
	var price := cost(ids)
	if not g.alive or g.cut or money[g.team] < price:
		return false
	money[g.team] -= price
	land_paid[g.team]+=price
	g.roster.append_array(ids)
	g.queue.append_array(ids)
	g.size += ids.size()
	# Frontage needs repartitioning as the roster grows. Adding to a
	# column must not send its leaders back to the first waypoint.
	if g.mode==ADVANCE:
		for i in g.units.size():
			assign(g, g.units[i], i)
	return true

func spawn(g: Group, m: int, pos: Vector2) -> Squad:
	var u := Squad.new()
	u.id = seq
	seq += 1
	u.group = g.id
	u.slot = g.take_slot(m)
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
			u.altitude=54.
			u.old_alt=54.
			u.last_alt=54.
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
	if u.people.foot: u.man_rounds=u.model.manpads.rounds
	g.units.append(u)
	living.append(u)
	if g.shelter_id>=0 and g.shelter_squad<0 and u.people.foot: quarters.direct(self,g)
	assign(g, u, g.units.size() - 1)
	return u

func command(id: int, mode: int, line: PackedVector2Array):
	if id>=0 and id<groups.size(): orders.append([id, mode, line.duplicate()])

# Reorganization is authoritative. All order sources use the same one-item
# buffer, and an internal fallback move never enters tactical undo history.
func issue(g:Group,mode:int,line:PackedVector2Array,remember:=true):
	if not g or not g.alive or line.is_empty() or mode<HOLD or mode>COLUMN: return
	for point in line:
		if not point.is_finite(): return
	if g.retreat:
		g.pending=[mode,line.duplicate()]
		return
	if remember: g.remember(g.mode,g.line)
	activate(g,mode,line)

func withdraw(g:Group,goal:Vector2):
	if not g.retreat:
		g.remember(g.mode,g.line)
		g.pending.clear()
		g.retreat=true
	activate(g,MOVE,PackedVector2Array([goal]))

func resume(g:Group):
	g.retreat=false
	var next:=g.pending
	g.pending=[]
	if next.is_empty():
		activate(g,HOLD,PackedVector2Array([g.center]))
	else:
		activate(g,next[0],next[1])

func undo(g:Group):
	if not g.pending.is_empty():
		g.pending.clear()
	elif not g.history.is_empty():
		var last:Array=g.history.pop_back()
		issue(g,last[0],last[1] if last[1].size() else PackedVector2Array([g.center]),false)

func activate(g:Group,mode:int,line:PackedVector2Array):
	g.gathering=false
	g.order_id+=1
	g.issued_at=time
	g.mode=mode
	g.line=line.duplicate()
	quarters.direct(self,g)
	g.path.clear_points()
	if mode == ADVANCE:
		for p in line:
			g.path.add_point(p)
	for i in g.units.size():
		assign(g, g.units[i], i)

func assign(g: Group, u: Squad, i: int):
	if u.state!=Rotation.FRONT: return
	u.regroup=false
	Defilade.reset(u)
	Progress.restart(self,g,u)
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
	if g.mode == HOLD or g.line.is_empty():
		return
	var n := maxi(g.size, 1)
	if u.slot>=0 and g.mode!=ADVANCE: i=u.slot
	var side := (float(i % g.columns) - (g.columns-1)*.5) * 15
	var last := g.line.size() - 1
	if g.mode == ADVANCE:
		var place:=g.position_in_rank(data.units,u,i)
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
	elif g.mode == COLUMN:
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
	if (u.model.k >= 4 or u.defence) and g.mode==ADVANCE:
		var rear := 92 if u.model.k==5 else 190
		if u.defence: rear=88 if u.model.id==Catalog.SAM else 42
		var d := u.goals[-1].distance_to(g.entry)
		u.goals[-1] = u.goals[-1].move_toward(g.entry,minf(rear,d*.45))
	for j in u.goals.size():
		var goal := u.goals[j].clampf(2, map.extent-2)
		if u.aerial: u.goals[j]=goal
		elif j==u.goals.size()-1:
			u.goals[j]=map.landing(goal,u.swim,g.id*31+u.slot if u.slot>=0 else u.id,u.clearance)
			if u.id==g.shelter_squad and g.shelter_id>=0 and g.mode==MOVE:
				var gate:=Garrison.door(self,u,g.shelter_id)
				if gate.is_finite(): u.goals[j]=gate
		else:
			u.goals[j]=goal if u.aerial else map.safe_point(goal,u.swim,u.clearance)

func move(u: Squad, g: Group):
	u.before = u.prev
	u.prev = u.pos
	u.moving = false
	if u.ride or time<=u.crash_until or u.staging: return
	if transport.collecting(u):
		transport.pickup(self,u)
		return
	if u.garrison>=0:
		for seat in u.people.facing.size():
			u.people.last_face[seat]=u.people.old_face[seat]
			u.people.old_face[seat]=u.people.facing[seat]
		return
	if u.house_goal>=0:
		quarters.approach(self,u)
		return
	if u.aerial:
		air.helicopter(self,g,u)
		return
	if u.state in [Rotation.WAITING,Rotation.WORKING]: return
	if u.state==Rotation.FRONT and time<u.avoid_until and not g.retreat:
		var cell:=map.index(u.pos)
		var drift:=environment.mobility(cell,u.people.foot,u.tracked)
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
			Drive.advance(u,map,u.avoid,traffic.safe_speed(u,u.avoid,rate/u.crew_delay(),DT),DT,true)
		if u.moving: u.route.clear()
		return
	if u.regroup and u.state==Rotation.FRONT and not g.retreat: return
	var speed_limit:=2.75 if time<=u.yield_until else INF
	if u.state==Rotation.FRONT and g.mode==COLUMN and u.leg==0 and g.units.size()>g.columns and not u.goals.is_empty():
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
	var tactical:=u.state==Rotation.FRONT and not g.retreat and not u.resume_order and g.mode in [ADVANCE,COLUMN]
	var braking:=0
	if tactical and time<=u.fire_window.x:
		if u.sight_tick<time-1 or u.sight_id!=u.fire_window.z or u.sight_slot!=u.fire_window.w:
			u.fire_window=FirePace.EMPTY
		else:
			braking=u.fire_window.y
			if braking==FirePace.STOP and g.mode==ADVANCE: return
	var site:=u.fire_site if tactical and not u.people.foot else null
	if site and site.arrived>=0: return
	if tactical and g.mode==ADVANCE and u.covering_ally>=0: return
	var cruise:=1.
	if tactical and u.engaged_until>=time and g.mode==ADVANCE:
		if u.people.foot:
			if not tactics or (u.pace==1 and (time+u.id)%10<6) or (u.pace==2 and (time/5+u.id)%2==0): return
		else:
			cruise=u.approach_speed*[1.,.62,.76][u.pace]
	if tactical and u.pace==1 and u.response>=time and u.model.k>=4: return
	if not u.people.foot:
		u.throttle=move_toward(u.throttle,cruise,.14)
		# Keep a clear firing lane on contact. Only a visible, engageable
		# enemy directly ahead limits travel. Passing and egress stay free.
		if tactical and u.close_tick==time-1 and is_finite(u.headway):
			var clearance:=u.headway-(9. if g.mode==COLUMN else 15.)
			if clearance<.35: return
			speed_limit=minf(speed_limit,clearance/.92)
	# Carry unused travel time through bends and closely spaced hand-drawn points.
	var remaining := DT
	while remaining>.00001 and u.leg<u.goals.size():
		if u.route.is_empty():
			u.route = Progress.route(self,u)
			if u.route.is_empty() and u.rider and map.budget>0:
				u.route=transport.drop_route(self,g,u)
			if u.route.is_empty():
				u.retry = time + (1 if map.budget == 0 else (6 if u.route_attempt<=3 else 30))
				return
			u.waypoint = 0
		var dest := site.point if site else u.route[u.waypoint]
		var ground_cell:=map.index(u.pos)
		var speed := float(u.model.speed)*u.speed[map.tiles[ground_cell]]
		speed*=environment.mobility(ground_cell,u.people.foot,u.tracked)
		if tactical and tactics: speed*=[1.,.94,.97][u.pace]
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
			speed=traffic.safe_speed(u,dest,speed,DT)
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


func strategy(s: int):
	economy.decide(self,s)
	var reserved:={}
	var front_count := 0
	var selected: Group
	for g in groups:
		if g.team != s or not g.alive:
			continue
		if g.size == 0:
			selected = g
			continue
		if g.retreat:
			continue
		if points.is_empty() or point_masks.count(0)==points.size(): continue
		if tactics and tactics.enabled[s]:
			tactics.command(self,g,reserved)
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
		deployment[s].decide(self,s,selected)
		return
	var kit: Dictionary = data.formations[rng.randi_range(0, 8)]
	if cost(kit.kinds) <= money[s]:
		if not selected:
			selected = create(s, kit.name, front_count % 3)
		selected.label = kit.name
		buy(selected, kit.kinds)

func advance():
	reinforcements.purchase(self)
	if tactics: tactics.begin_step(living,time)
	for g in groups:
		if not g.alive or g.size == 0:
			continue
		if time % 5 == 0 and front.linked[g.team][front.cell(g.entry)]:
			for j in mini(2, g.queue.size()):
				var delta := Vector2(4 if g.team == 0 else -4, ((g.units.size() * 7 + g.id*3) % 19 - 9) * 9)
				var model:=int(g.queue.pop_front())
				var arrival:=spawn(g,model,transport.near_entry(self,g,model,(g.entry+delta).clampf(1,map.extent-1)))
				if g.mode==HOLD:
					# A held line has no march goals. Send newly purchased
					# elements back to its last order, keeping defenders in place.
					var anchor:=g.line[-1] if not g.line.is_empty() else g.center
					if anchor.distance_to(g.entry)>38.:
						var index:=maxi(0,arrival.slot)
						var at:Vector2=(anchor+Vector2.from_angle(index*2.4)*sqrt(index)*7.).clampf(1.,map.extent-1.)
						arrival.goals.append(at if arrival.aerial else map.landing(at,arrival.swim,index,arrival.clearance))
				Reinforcements.stage(self,g,arrival)
				if not g.replacements.is_empty() and g.replacements[0]==0:
					g.replacements.pop_front()
					g.record(time,0,1)
				for i in g.replacements.size(): g.replacements[i]-=1
		if g.units.is_empty():
			continue
		reinforcements.assemble(self,g)
		transport.plan(self,g)
		reinforcements.pace(self,g)
		var total := Vector2.ZERO
		var org_sum := 0.0
		var fighters := 0
		var active:=0
		for u:Squad in g.units:
			if u.staging:
				move(u,g)
				continue
			Progress.track(self,g,u)
			quarters.prepare(self,g,u)
			if tactics and not u.ride and not transport.collecting(u) and u.garrison<0 and u.house_goal<0:
				tactics.squad(self,g,u)
				if u.resume_order:
					u.fire_site=null
					u.covering_ally=-1
				elif u.people.relay: tactics.approach.Relay.prepare(self,g,u)
				elif tactics.enabled[u.team] and tactics.approach.escort[u.team] and u.role in [1,2] and not (u.aerial or u.defence):
					tactics.approach.screen(self,g,u)
			move(u, g)
			if u.moving and not u.people.foot and not u.aerial: environment.cross_trees(u)
			if u.state!=Rotation.FRONT: continue
			if u.model.org>0:
				org_sum+=u.model.org*(.5+.5*u.people.effective(u))
				fighters+=1
			if u.embarked(): continue
			active+=1
			total += u.pos
		g.maximum = roundi(org_sum/maxi(1,fighters)/2)*2
		if active: g.center = total / active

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
				environment.wreck(u.pos,int(u.model.id),u.team,u.heading,u.gun_yaw,1.24 if u.aerial else 1.,u.model.era)
			g.losses.append(int(u.model.sku))
			Reinforcements.cancel(g,u)
			g.units.erase(u)
			if u.id==g.shelter_squad:
				quarters.direct(self,g)
				for j in g.units.size():
					if g.units[j].id==g.shelter_squad: assign(g,g.units[j],j)
			living.remove_at(i)
			if g.units.is_empty():
				g.center=g.entry
				g.cut=false
				g.isolation=0.
				g.gathering=false
				g.plan_due=0
	for g in groups:
		if not g.alive or g.units.is_empty():
			continue
		var resilience:=.22 if g.cut else clampf(1.0-(g.lost-g.restored)/maxi(1,g.size),.3,1)
		g.org = minf(1, g.org + (0.003 if g.retreat else 0.0006)*resilience)
		if g.org <= .2 and g.cut:
			# Only trapped ground elements surrender. A paid reinforcement
			# or a returning crew at the rear is not inside this pocket.
			for u in g.units:
				if u.isolated and not (u.aerial or u.staging) and u.state==Rotation.FRONT: u.hp=0
			g.cut=false
			withdraw(g,g.entry)
			continue
		if g.org <= 0.2 and not g.retreat:
			withdraw(g,g.center.move_toward(g.entry,148))
		elif g.org >= 0.60 and g.retreat:
			resume(g)
	rotation.step(self)

func scoring_point(team:int,i:int) -> bool:
	return i>=0 and i<point_masks.size() and (point_masks[i] & (1<<team))!=0

func disable_point(i:int):
	if i<0 or i>=point_masks.size(): return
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
		winner=2 if scores[0]==scores[1] else int(scores[1]>scores[0])

func capture():
	for i in points.size():
		if not point_masks[i]: continue
		var mask:=0
		for u in living:
			if u.hp<=0 or u.staging or u.embarked() or u.state!=Rotation.FRONT or u.model.k>=4 or u.aerial or u.defence or groups[u.group].retreat: continue
			if u.pos.distance_squared_to(points[i])<=CAPTURE_RADIUS*CAPTURE_RADIUS:
				mask|=1<<u.team
				if mask==3: break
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
		if (scores[s]>=victory_target or time>=Maps.TIME_LIMIT) and scores[s]>scores[1-s]:
			winner = s

func step():
	if winner >= 0:
		return
	time += 1
	map.budget = 24
	var start := Time.get_ticks_usec()
	environment.step(self)
	quarters.flush(self)
	for o in orders:
		issue(groups[o[0]], o[1], o[2])
	orders.clear()
	for s in 2:
		money[s] += (180 + 1080 * heat) * income / 300.0
		if pilot[s] and time % 20 == 1:
			strategy(s)
	heat = maxf(0, heat - 0.003)
	var t1 := Time.get_ticks_usec()
	advance()
	spacing.apply(living,map)
	transport.after_move(self)
	for u:Squad in living:
		if u.people.foot and u.garrison<0 and not u.embarked(): u.people.follow(self,u)
	traffic.rebuild(self)
	traffic.contacts(self)
	if time%5==1: front.update(self)
	var t2 := Time.get_ticks_usec()
	for u:Squad in living:
		u.orient(time)
		if not u.people.foot and not u.cooldown.is_empty(): Stability.update(u,map)
	weapons.resolve(self)
	air.step(self)
	var t3 := Time.get_ticks_usec()
	recover()
	environment.flush(self)
	if time % 5 == 0:
		capture()
	timings[0] = t1 - start
	timings[1] = t2 - t1
	timings[2] = t3 - t2
	timings[3] = Time.get_ticks_usec() - t3

func issue_many(ids: Array, mode: int, line: PackedVector2Array):
	var active: Array[Group] = []
	for id in ids:
		var g := own_group(id)
		if g and not active.has(g):
			active.append(g)
	if active.is_empty() or line.is_empty():
		return
	if line.size()==1 and mode in [ADVANCE,COLUMN] and line[0].is_finite():
		line=Progress.point_order(self,active,mode,line[0])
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
		var lane := (i - (active.size() - 1) * 0.5)
		if mode == ADVANCE:
			var start := length * i / active.size()
			var width := length / active.size()
			var count := maxi(1,ceili(width / 12))
			for j in count+1:
				sub.append(path.sample_baked(start+width*j/count))
		elif mode == COLUMN:
			for j in line.size():
				var direction := line[maxi(0,j-1)].direction_to(line[mini(j+1,line.size()-1)])
				sub.append(line[j] + direction.orthogonal()*lane*37)
		else:
			var reach:=clampf(7.*sqrt(maxi(active[i].size,1)),15.,32.)
			sub.append(line[-1] + Vector2.RIGHT.rotated(2.4*i)*sqrt(i)*reach)
		issue(active[i],mode,sub)
