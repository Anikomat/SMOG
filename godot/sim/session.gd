extends RefCounted
const Battle = preload("res://sim/battle.gd")
var _battle: Battle
# UI owns this copy of the terrain. Known damage and visible smoke are
# applied to the copy. The worker has its own simulation arrays.
var data: Dictionary
var terrain: Battle.Terrain
var start_weather:="auto"
# Arrays of last confirmed poses for the six-tick presentation interval.
# Only when a report expires is a pose copied. Neither side can target it.
var _fading:={}

func _init(custom := {}):
	_battle = Battle.new(int(custom.get("seed",74219)),custom)
	data = _battle.data
	start_weather=str(data.get("environment",{}).get("weather","auto"))
	var m:=_battle.map
	if _battle.environment.props.spans.is_empty():
		terrain=Battle.Terrain.new({"extent":m.extent,"source_extent":m.source_extent,"display_source":m})
	else:
		# The worker edits bridge connections in place. Never share that AStar.
		terrain=Battle.Terrain.new(data)
	terrain.structures.copy_layout(m.structures)
	scenery=_battle.environment.props.catalogue
var scenery:Dictionary
var _thread := Thread.new()
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _commands: Array = []
var _step := false
var _stop := false
var _result: Dictionary = {}
var busy := false

func start() -> Dictionary:
	var first := _snapshot(false)
	_thread.start(_loop)
	return first

func finish():
	_lock.lock()
	_stop = true
	_lock.unlock()
	_wake.post()
	if _thread.is_started():
		_thread.wait_to_finish()

func request(commands: Array, step: bool):
	assert(not busy)
	busy = true
	_lock.lock()
	_commands = commands
	_step = step
	_lock.unlock()
	_wake.post()

func poll() -> Dictionary:
	_lock.lock()
	var result := _result
	_result = {}
	_lock.unlock()
	if not result.is_empty():
		busy = false
	return result

func _loop():
	while true:
		_wake.wait()
		_lock.lock()
		var stop := _stop
		var commands := _commands
		var step := _step
		_lock.unlock()
		if stop:
			return
		var start := Time.get_ticks_usec()
		for c in commands:
			_apply(c)
		if step:
			_battle.step()
		var frame := _snapshot(step)
		frame.ms = (Time.get_ticks_usec() - start) / 1000.0
		_lock.lock()
		_result = frame
		_lock.unlock()

func apply_options(options:Dictionary):
	# Same validation as the interactive controls. Only used before threading.
	assert(not _thread.is_started())
	for key in ["opening","rate","weather","hour"]:
		if options.has(key): _apply([key,options[key]])

func _apply(c: Array):
	var b := _battle
	if c.size()<2: return
	# All group actions are player-side and tolerate stale selections.
	if c[0] in ["feed","support","replenish","gate","buy"] and not b.own_group(c[1]): return
	match c[0]:
		"weather":
			if b.time==0:
				start_weather=str(c[1])
				b.environment.climate.reset(start_weather)
				b.map.visibility=b.environment.climate.vision
		"hour":
			if b.time==0:
				b.environment.clock_hour=fposmod(float(c[1]),24.)
				b.environment.start_hour=fposmod(b.environment.clock_hour-b.environment.clock_rate*b.time/18000.,24.)
		"air_buy":
			if b.air.buy(b,0,int(c[1]),true,int(c[2]) if c.size()>2 else 1)<0: b.air.event(b,0,"资金不足，未购入机组")
		"air_assign":
			if b.air.assign(b,0,int(c[1]),int(c[2]),int(c[3])):
				b.pilot[0]=false
			else: b.air.event(b,0,"无法分派，请检查任务与机组")
		"air_auto","air_priority":
			var flight=b.air.find_flight(0,int(c[1]))
			if flight:
				if c[0]=="air_auto": flight.replenish=not flight.replenish
				else: flight.priority=clampi(int(c[2]),0,2)
		"air_replace":
			if not b.air.replace(b,0,int(c[1])): b.air.event(b,0,"无法补机，请检查余额与空位")
		"feed","replenish":
			var own:=b.own_group(c[1])
			var enabled:bool=bool(c[2]) if c.size()>2 else not own.get(c[0])
			own.set(c[0],enabled)
		"priority","tempo","release","columns":
			for id in c[1]:
				var g:=b.own_group(id)
				if not g: continue
				match c[0]:
					"priority": g.priority=clampi(int(c[2]),0,2)
					"tempo":
						g.tempo=clampi(int(c[2]),0,2)
						g.release_until=-1
						if g.tempo==Battle.Group.Tempo.PRESSURE: b.Reinforcements.release(b,g)
					"release": b.Reinforcements.release(b,g,true)
					"columns":
						g.columns=clampi(int(c[2]),1,3)
						if g.mode==Battle.COLUMN:
							for i in g.units.size():
								var unit=g.units[i]
								var leg:int=unit.leg
								b.assign(g,unit,i)
								unit.leg=mini(leg,unit.goals.size())
		"budget": b.budget = c[1]
		"support": b.groups[c[1]].supporting = not b.groups[c[1]].supporting
		"halt", "back", "undo":
			b.pilot[0] = false
			for id in c[1]:
				var g := b.own_group(id)
				if not g: continue
				if c[0] == "halt":
					b.issue(g,Battle.HOLD,PackedVector2Array([g.center]))
				elif c[0] == "back":
					b.issue(g,Battle.MOVE,PackedVector2Array([g.center.move_toward(g.entry,200)]))
				else: b.undo(g)
		"pilot": b.pilot[0] = c[1]
		"rate":
			if b.time==0: b.income=clampf(c[1],0.,5.)
		"opening": b.set_starting_cash(c[1])
		"zone": b.zone = c[1]
		"new":
			if c[1]>=0 and c[1]<b.data.entries[0].size(): b.create(0,"预备群",c[1])
		"gate":
			if c[2]<0 or c[2]>=b.data.entries[0].size(): return
			var p: Array = b.data.entries[0][c[2]]
			var g := b.groups[c[1]]
			g.entry = Vector2(p[0],p[1])
			if g.units.is_empty():
				g.center = g.entry
		"order":
			b.pilot[0] = false
			b.issue_many(c[1], c[2], c[3])
		"fresh":
			if b.valid_pack(c[1]) and c[2]>=0 and c[2]<b.data.entries[0].size() and b.cost(c[1])<=b.money[0]:
				var fresh := b.create(0,c[3],c[2])
				b.buy(fresh,c[1])
		"buy":
			var g := b.groups[c[1]]
			if b.buy(g, c[2]) and c.size() > 3:
				g.label = c[3]

# Own-vehicle sight readout. X is the remaining yaw in degrees. Y counts
# settling ticks (-1 while traversing). Z counts air acquisition ticks,
# with -1 reserved for a launcher waiting for its chassis to stop.
static func sight_state(u:Battle.Squad,tick:int) -> Vector3i:
	var gap:=roundi(rad_to_deg(absf(angle_difference(u.gun_yaw,u.sight_angle))))
	var settle:=-1 if u.steady_at<0 else maxi(0,u.steady_at-tick)
	var acquire:=0
	if u.defence and u.sight_slot==0:
		if u.model.id==Battle.Catalog.SAM and (u.slewing or u.moving):
			acquire=-1
		else:
			acquire=maxi(0,ceili((u.model.aa.acquire*u.crew_delay()-u.air_lock)/Battle.DT))
	return Vector3i(gap,settle,acquire)

# Pick from the rows we actually publish, so hidden enemies and embarked
# passengers cannot move a marker. Prefer the line over the service queue.
static func badge_row(positions:PackedVector2Array,states:PackedByteArray,first:int,last:int) -> int:
	if first>=last: return -1
	var center:=Vector2.ZERO
	var front:=0
	for j in range(first,last):
		if states[j]==0:
			center+=positions[j]
			front+=1
	if front:
		center/=front
	else:
		for j in range(first,last): center+=positions[j]
		center/=last-first
	var nearest:=-1
	var distance:=INF
	for j in range(first,last):
		if front and states[j]!=0: continue
		var d:=positions[j].distance_squared_to(center)
		if d<distance:
			distance=d
			nearest=j
	return nearest

static func intention(b,g,u) -> Vector2:
	if u.staging or u.ride or u.garrison>=0 or u.regroup or u.state in [Battle.Rotation.WAITING,Battle.Rotation.WORKING]: return Vector2.INF
	if u.house_goal>=0: return u.house_gate
	if u.state==0 and u.avoid_until>b.time and not g.retreat: return u.avoid
	if u.fire_site: return u.fire_site.point
	if u.waypoint<u.route.size(): return u.route[u.waypoint]
	if u.leg<u.goals.size(): return u.goals[u.leg]
	return Vector2.INF

# Use a transient lookup for live contacts. Never pass object references or
# a target's actual ID to the renderer. Contacts in visual fade-out are stale.
static func contacts(b) -> Dictionary:
	var result:={}
	for v in b.living:
		if v.team and v.hp>0. and not v.embarked() and v.seen>=b.time:
			result[v.id]=Vector3(v.pos.x,v.pos.y,v.altitude)
	for f in b.air.crews[1]:
		for p in f.aircraft:
			if p.active and p.hp>0. and p.seen>=b.time and Battle.Catalog.is_inside(p.pos,b.map.extent):
				result[p.id]=Vector3(p.pos.x,p.pos.y,p.altitude)
	return result

func _snapshot(advanced: bool) -> Dictionary:
	var b := _battle
	var groups := []
	var positions := PackedVector2Array()
	var previous := PackedVector2Array()
	var history := PackedVector3Array()
	var starts:={}
	var sight := PackedFloat32Array()
	var motion := PackedVector3Array()
	var actions := PackedVector4Array()
	var carriages:={}
	var special:={}
	var sprites := PackedInt32Array()
	var health := PackedFloat32Array()
	var members:=PackedInt32Array()
	var equipment:=PackedInt32Array()
	var states:=PackedByteArray()
	var reloads:=PackedFloat32Array()
	var squads:=PackedInt32Array()
	var headcounts:=PackedInt32Array()
	var prices:=PackedFloat32Array()
	var crews:={}
	var turns:={}
	var observers:={}
	var screening:={}
	var ammunition:={}
	var protection:={}
	var sights:={}
	# Sparse friendly-only motion state. Never publish target IDs or hidden positions.
	var drive:={}
	var braking:={}
	var site_marks:={}
	var site_slots:={}
	var indoor:={}
	var lingering:={}
	var passengers:={}
	var intent:={}
	var tracks:={}
	var hiding:={}
	var launchers:={}
	var staging:={}
	var observed:=contacts(b)
	var fading:={}
	var service_paid:=0.
	# Command IDs are shared by both sides. Friendly numbers count all
	# home rosters, including empty groups, independent of enemy activity.
	var number:=0
	for g:Battle.Group in b.groups:
		if g.team==0:
			number+=1
			service_paid+=g.spent
		if not g.alive:
			continue
		var deployed := PackedInt32Array()
		var queued := PackedInt32Array()
		if not g.team:
			deployed.resize(data.units.size())
			queued.resize(data.units.size())
			for id in g.queue: queued[int(id)]+=1
		var first:=positions.size()
		var count := 0
		var front_count:=0
		var carried:={}
		var mounted:=0
		var housed:=0
		var trapped:=0
		var present:=0
		var seats:=0
		var backlog:=[0,0,0,0,0]
		var service_marks:=PackedVector4Array()
		var power:=0.0
		var quote:=0.0
		var roles := [0,0,0,0,0,0]
		var anchor := Vector2.ZERO
		var prior := Vector2.ZERO
		var before := Vector2.ZERO
		var engaged:=0
		var evading:=0
		var aa_ready:=0
		var progress:=Vector4i.ZERO
		var ready := 0
		var total := 0
		for u:Battle.Squad in g.units:
			if g.team == 1 and (u.embarked() or u.visible_until < b.time):
				continue
			count += 1
			roles[u.model.k]+=1
			var people:=u.people
			if g.team and u.seen<b.time:
				# A skipped snapshot may not have a complete last animation.
				# Use only the center recorded by the spotter in that case.
				var echo:Dictionary=_fading.get(u.id,{})
				if echo.get("tick",-1)!=u.seen:
					var icon:int=1 if u.model.id>=Battle.Catalog.BASE else (0 if people.foot else u.model.id)
					echo={"at":u.last_seen_at,"tick":u.seen,"heads":0,"rows":[[u.last_seen_at,0.,0.,(18+icon)*32,0 if people.foot else -1,int(u.model.sku)*8,1.,u.last_seen_alt if u.model.id>=Battle.Catalog.BASE else -1.]]}
				fading[u.id]=echo
				lingering[u.id]=true
				anchor+=echo.at
				prior+=echo.at
				before+=echo.at
				front_count+=1
				backlog[0]+=1
				present+=echo.heads
				# A hidden gun may change its travel posture. Keep the last
				# reported lift constant over both interpolation intervals.
				if u.model.k==4: carriages[u.id]=Vector3.ONE*float(echo.get("lift",0.))
				if echo.has("house"):
					indoor[u.id]=echo.house.duplicate()
					indoor[u.id].row=positions.size()
					housed+=1
				for row in echo.rows:
					var at:Vector2=row[0]
					positions.append(at)
					previous.append(at)
					history.append(Vector3(at.x,at.y,row[1]))
					motion.append(Vector3(row[1],row[1],0.))
					actions.append(Vector4(row[2],row[2],row[2],-100.))
					sprites.append(row[3])
					members.append(row[4])
					equipment.append(row[5])
					health.append(row[6])
					if row[7]>=0.: special[positions.size()-1]=Vector3.ONE*row[7]
					sight.append(0.)
					squads.append(u.id)
					reloads.append(-1.)
					states.append(0)
					headcounts.append(echo.heads)
					prices.append(0.)
				continue
			if not g.team:
				if u.staging: staging[u.id]=true
				# Count each deployed team once, including its embarked squads.
				# A temporary firing position does not complete the order.
				if g.mode!=b.HOLD and not g.retreat and not u.staging and u.state==Battle.Rotation.FRONT and not u.goals.is_empty():
					progress.y+=1
					if (u.garrison>=0 and u.house_cover_until<0) or u.leg>=u.goals.size(): progress.x+=1
					elif u.route_attempt>0 and not u.ride: progress.z+=1
					elif u.resume_order: progress.w+=1
				if u.engaged_until>=b.time or u.last_clash>=b.time-10: engaged+=1
				if u.concealment:
					hiding[u.id]=u.concealment
					evading+=1
				var dest:=intention(b,g,u)
				if dest.is_finite() and dest.distance_squared_to(u.pos)>.1: intent[u.id]=dest
				if people.foot:
					launchers[u.id]=Vector3i(u.man_rounds,int(people.health[-1]>0),roundi(100*u.air_lock/u.model.manpads.acquire))
					if u.can_watch_air(g.retreat) and u.man_ready<=b.time: aa_ready+=1
				if people.foot and not u.embarked(): observers[u.id]=u.pos
				ammunition[u.id]=Vector3i(floori(u.ammo),u.at_rounds,int(u.isolated))
				if u.state==0 and not g.retreat:
					if u.covering_ally>=0: screening[u.id]=u.covering_ally
					if u.waypoint<u.route.size() and u.bend==u.route[u.waypoint]: turns[u.id]=u.bend
			if not g.team and not people.foot:
				var mask:=0
				for seat in people.health.size():
					if people.health[seat]>0: mask|=1<<seat
				crews[u.id]=mask
				if u.drive_load!=Vector3.ZERO: drive[u.id]=u.drive_load
				if u.sight_tick==b.time:
					# Only expose our own laying error and progress, never a
					# target ID or an enemy position outside current vision.
					sights[u.id]=sight_state(u,b.time)
			var id:=int(u.model.id)
			var sku:=int(u.model.sku)
			if not g.team and not people.foot: protection[u.id]=[u.panels,u.last_face,u.last_pen,u.last_plate,u.last_hit]
			var cost:=Battle.Rotation.quote(b,u)
			if (u.state==0 and not u.staging) or g.team:
				anchor+=u.pos
				prior+=u.prev
				before+=u.before
				front_count+=1
				if u.isolated: trapped+=1
				power+=people.effective(u)
			backlog[u.state]+=1
			if not g.team and (u.state or u.model.k==5):
				service_marks.append(Vector4(u.pos.x,u.pos.y,u.state,u.cargo if u.model.k==5 else -1))
			quote+=cost
			present+=people.alive
			seats+=people.health.size()
			if not g.team: deployed[sku]+=1
			if u.embarked():
				mounted+=1
				carried[sku]=carried.get(sku,0)+people.alive
				var carrier=u.ride.get_ref()
				if carrier: passengers[carrier.id]=Vector2i(sku,people.alive)
				continue
			if u.garrison>=0:
				housed+=1
				indoor[u.id]={"house":u.garrison,"temporary":u.team==0 and u.house_cover_until>=0,"pos":u.pos,"heads":people.alive,"at":u.at_rounds if not u.team else -1,"team":u.team,"group":g.id,"row":positions.size(),"stage":b.environment.props.stage[u.garrison]}
			var begin:=positions.size()
			var vision:=true
			for j in (people.health.size() if people.foot else 1):
				if people.foot and people.health[j]<=0: continue
				var slot:=people.active[j] if people.foot else 0
				if not g.team:
					var lock:=-2147483648
					if people.foot:
						if j==people.health.size()-1 and u.man_hold>=b.time: lock=u.air_target
						elif people.selected_ticks[j]>=b.time-2: lock=people.selected_ids[j]
					elif u.sight_tick==b.time and not (u.role==4 and u.sight_slot==0):
						lock=u.sight_id
					if observed.has(lock): tracks[positions.size()]=observed[lock]
					if not people.foot and u.sight_tick==b.time and u.sight_slot>=0 and u.sight_slot<u.cooldown.size(): slot=u.sight_slot
					var wait:Vector4i=people.fire_windows[j] if people.foot else u.fire_window
					if wait.y and wait.x>=b.time and wait.w==slot and u.state==0 and u.avoid_until<=b.time and not g.retreat:
						braking[positions.size()]=Vector2i(wait.y,wait.x-b.time)
					var site:=u.fire_site
					if site and site.member==(j if people.foot else -1) and u.state==0 and u.avoid_until<=b.time and not g.retreat:
						# Only a friendly waypoint and action. Do not copy the target,
						# an object reference, enemy state or an unobserved position.
						var phase:=1 if not site.stop else (2 if site.arrived<0 else 3)
						var pending:=site.slot==slot and site.wait_from>=0 and b.time-site.wait_from<3 and (site.arrived<0 or b.time<=site.arrived)
						site_slots[positions.size()]=site.slot
						site_marks[positions.size()]=Vector4(site.point.x,site.point.y,phase,float(pending))
				# Only retain starts visible in one of the two interpolation intervals.
				var onset:int=people.motion_start[j] if people.foot else u.motion_start
				if onset>=b.time-1: starts[positions.size()]=onset
				var code:=id
				if id>=Battle.Catalog.BASE:
					code=1
					special[positions.size()]=Vector3(u.last_alt,u.old_alt,u.altitude)
				var remain:=0.0
				if people.foot:
					var w:Dictionary=u.model.weapons[slot]
					code=6 if w.kind=="mg" else (7 if w.kind in ["rocket","missile"] else 0)
					history.append(Vector3(people.before[j].x,people.before[j].y,people.last_face[j]))
					positions.append(people.pos[j])
					previous.append(people.prev[j])
					motion.append(Vector3(people.old_face[j],people.facing[j],people.walked[j]+(u.id+j)*.73))
					actions.append(Vector4(float(people.planted(j,b.time)),float(u.contact_until>=b.time),0.,people.last_shot[j]))
					health.append(people.health[j]*u.health_scale()/people.max_hp)
					var channel:int=u.model.kits[j].find(float(slot))
					remain=maxf(0,(people.reload_at[j*2+maxi(0,channel)]-b.time)*Battle.DT)
					if not u.can_fire(w): remain=-1
					total+=1
					if remain==0: ready+=1
				else:
					history.append(Vector3(u.before.x,u.before.y,u.turn_before))
					positions.append(u.pos)
					previous.append(u.prev)
					motion.append(Vector3(u.turn_from,u.heading,u.travel+u.id*.73))
					if u.model.k==4: carriages[u.id]=u.carriage
					actions.append(Vector4(u.gun_before,u.gun_from,u.gun_yaw,u.last_shot))
					health.append(u.hp*u.health_scale()/u.model.hp)
					for k in u.cooldown.size():
						total+=1
						if u.cooldown[k]<=0 and u.can_fire(u.model.weapons[k]): ready+=1
					if not u.cooldown.is_empty(): remain=maxf(0,u.cooldown[slot]) if u.can_fire(u.model.weapons[slot]) else -1.
				sight.append(u.model.sight*b.map.visibility if vision else 0)
				vision=false
				sprites.append((g.team*18+code)*32)
				members.append(j if people.foot else -1)
				squads.append(u.id)
				equipment.append(sku*8+slot)
				reloads.append(remain)
				states.append(u.state)
				headcounts.append(people.alive)
				prices.append(cost)
			if g.team and u.seen==b.time:
				var pose:={"at":u.pos,"tick":u.seen,"heads":people.alive,"rows":[]}
				for k in range(begin,positions.size()):
					pose.rows.append([positions[k],motion[k].y,actions[k].z,sprites[k],members[k],equipment[k],health[k],u.altitude if special.has(k) else -1.])
				if u.model.k==4: pose.lift=u.carriage.z
				if indoor.has(u.id): pose.house=indoor[u.id].duplicate()
				fading[u.id]=pose
		if g.team == 1 and count == 0:
			continue
		groups.append({"mounted":mounted,"carried":carried,"housed":housed,"anchor_row":badge_row(positions,states,first,positions.size()),"first":first,"end":positions.size(),"role":roles.find(roles.max()) if count else 6,"id":g.id, "label":g.label, "team":g.team, "entry":g.entry,
			"before":before/front_count if front_count else g.center,"prior":prior/front_count if front_count else g.center,"center":anchor / front_count if front_count else g.center, "mode":g.mode, "line":g.line if g.team == 0 else PackedVector2Array(),
			"objective":g.objective if g.team==0 and b.pilot[0] and g.plan_order==g.order_id else -1,"deployed":deployed,"pending":queued,"count":count, "size":g.size if not g.team else count, "org":g.org if not g.team else 1.0,
			"front":front_count,"people":present,"seats":seats,"backlog":backlog,"power":power,"service_marks":service_marks,
			"quote":quote,"casualties":g.casualties,"spent":g.spent,"regen":g.restored/g.lost if g.lost>.0001 else -1.0,
			"columns":g.columns,"trapped":trapped,"cut":g.cut,"maximum":g.maximum,"feed":g.feed,"replenish":g.replenish,"roster":g.roster.duplicate() if not g.team else [],"support":g.supporting,"queued":g.queue.size(), "retreat":g.retreat,"ready":ready,"total":total})
		if not g.team:
			var lift:=Battle.Deployment.Formation.capacity(data,g.roster)
			groups[-1].merge({"number":number,"assembling":backlog[0]-front_count,"rotating":count-backlog[0],
				"staged":g.staged,"fresh":g.queue.size()-g.replacements.size(),"gathering":g.gathering,"wave_eta":maxi(0,g.next_wave-b.time),
				"priority":g.priority,"tempo":g.tempo,"losses":g.losses.size(),"debt":Battle.Reinforcements.debt(b,g),
				"deferred":-1 if g.pending.is_empty() else g.pending[0],
				"deferred_line":PackedVector2Array() if g.pending.is_empty() else g.pending[1].duplicate(),
				"progress":progress,"engaged":engaged,"evading":evading,"aa_ready":aa_ready,"lift":lift})
	_fading=fading
	var shots := []
	if advanced:
		for q in b.weapons.shots:
			if q[3] == 0 or q[4]:
				shots.append(q)
	var plan:=b.economy.current(b,0)
	var ledger:={"discipline":b.discipline.report(0),"land":b.land_paid[0],"air":b.air.stats[0].spent,"rebuild":b.replacements_paid[0],
		"service":maxf(0.,service_paid-b.replacements_paid[0]),"policy":not plan.is_empty(),
		"share":plan.get("air",0.),"reserve":plan.get("service",0),"floor":plan.get("floor",0),
		"save":plan.get("save",0),"waiting":b.economy.consecutive[0]>0,"quality":plan.get("quality",0.)}
	return {"staging":staging,"intent":intent,"tracks":tracks,"hiding":hiding,"launchers":launchers,"lingering":lingering,"indoor":indoor,"passengers":passengers,"environment":b.environment.snapshot(),"turns":turns,"observers":observers,"screening":screening,"ledger":ledger,"protection":protection,"sights":sights,"drive":drive,"braking":braking,"site_marks":site_marks,"site_slots":site_slots,"air":b.air.snapshot(b),"special":special,"ammunition":ammunition,"crews":crews,"members":members,"squads":squads,"equipment":equipment,"states":states,"reloads":reloads,"headcounts":headcounts,"prices":prices,"starts":starts,"history":history,"motion":motion,"actions":actions,"carriages":carriages,"zones":b.front.zones.duplicate(),"groups":groups,"pos":positions,"prev":previous,"sight":sight,"heat":b.heat,"sprites":sprites,"hp":health,
		"start_hour":b.environment.start_hour,"start_weather":start_weather,"target":b.victory_target,"point_ids":b.point_ids,"point_masks":b.point_masks.duplicate(),"income":b.income,
		"owner":b.owner.duplicate(),"occupation":b.occupation.duplicate(),"presence":b.presence.duplicate(),"points":b.points,"opening":b.starting_cash,"money":b.money[0],"scores":b.scores.duplicate(),
		"pilot":b.pilot[0],"zone":b.zone,"tick":b.time,"winner":b.winner,"shots":shots,"ms":0.0}
