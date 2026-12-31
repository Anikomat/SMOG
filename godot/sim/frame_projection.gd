extends RefCounted
## One instance per frame. Only confirmed poses survive into the next
## presentation interval. Nothing in the result points back into the battle.
const Battle=preload("res://sim/battle.gd")
var b:Battle
var confirmed:={}
var _fading:Dictionary
var observed:Dictionary
var service_paid:=0.
var number:=0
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

func build(battle:Battle,advanced:bool,last_seen:Dictionary) -> Dictionary:
	b=battle
	_fading=last_seen
	observed=contacts(b)
	project_groups()
	var shots := []
	if advanced:
		for q in b.weapons.shots:
			if q[3] == 0 or q[4]:
				shots.append(q.duplicate())
	var defcon:=b.escalation.snapshot()
	defcon.merge(b.support.snapshot(b))
	return {"defcon":defcon,"ranges":b.ranges.snapshot(),"deathmatch":b.deathmatch,"deathmatch_at":b.deathmatch_at,"staging":staging,
		"survivors":Battle.Deathmatch.survivors(b) if b.deathmatch else {},
		"intent":intent,"tracks":tracks,"hiding":hiding,"launchers":launchers,
		"lingering":lingering,"indoor":indoor,"passengers":passengers,"environment":b.environment.snapshot(),"turns":turns,
		"observers":observers,"screening":screening,"ledger":ledger(),
		"protection":protection,"sights":sights,"drive":drive,"braking":braking,
		"site_marks":site_marks,"site_slots":site_slots,"air":b.air.snapshot(b),"special":special,
		"ammunition":ammunition,"crews":crews,"members":members,"squads":squads,
		"equipment":equipment,"states":states,"reloads":reloads,
		"headcounts":headcounts,"prices":prices,"starts":starts,"history":history,
		"motion":motion,"actions":actions,"carriages":carriages,"zones":b.front.zones.duplicate(),
		"groups":groups,"pos":positions,"prev":previous,"sight":sight,
		"heat":b.heat,"sprites":sprites,"hp":health,
		"start_hour":b.environment.start_hour,"start_weather":b.start_weather,"target":b.victory_target,
		"point_ids":b.point_ids.duplicate(),"point_masks":b.point_masks.duplicate(),"income":b.income,
		"owner":b.owner.duplicate(),
		"occupation":b.occupation.duplicate(),"presence":b.presence.duplicate(),"points":b.points.duplicate(),
		"time_limit":b.time_limit,"opening":b.starting_cash,"money":b.money[0],"scores":b.scores.duplicate(),
		"pilot":b.pilot[0],"zone":b.zone,"tick":b.time,
		"winner":b.winner,"shots":shots,"ms":0.0}

# Use contiguous slices, with an independent projection per job. Workers
# read the same finished tick and last-known poses. No bucket is shared for
# writing. Merge in group order, regardless of which job completed first.
func project_groups():
	var split:bool=b.parallel and b.living.size()>=160 and b.groups.size()>=6
	var parts:=[]
	var ranges:Array[Vector2i]=[]
	var span:=maxi(24,b.living.size()/8)
	var load_count:=0
	for i in b.groups.size():
		if split and (parts.is_empty() or load_count>=span):
			var part=get_script().new()
			part.b=b
			part.observed=observed
			part._fading=_fading
			part.number=number
			parts.append(part)
			ranges.append(Vector2i(i,i))
			load_count=0
		var g:Battle.Group=b.groups[i]
		if not g.team:
			number+=1
			service_paid+=g.spent
		if split:
			ranges[-1].y=i+1
			load_count+=g.units.size()
		elif g.alive:
			append_group(g)
	if not split: return
	# Many simultaneous packed-array writers spend more time contending
	# for allocations. Leave spare workers for the map and renderer.
	var job:=WorkerThreadPool.add_group_task(_project.bind(parts,ranges),parts.size(),2,true,"Battle snapshots")
	WorkerThreadPool.wait_for_group_task_completion(job)
	for part in parts: _merge(part)

func _project(i:int,parts:Array,ranges:Array[Vector2i]):
	var part=parts[i]
	for j in range(ranges[i].x,ranges[i].y):
		var g:Battle.Group=b.groups[j]
		if not g.team: part.number+=1
		if g.alive: part.append_group(g)

func _merge(part):
	var base:=positions.size()
	for info:Dictionary in part.groups:
		info.first+=base
		info.end+=base
		if info.anchor_row>=0: info.anchor_row+=base
	for house:Dictionary in part.indoor.values(): house.row+=base
	for echo:Dictionary in part.confirmed.values():
		if echo.tick==b.time and echo.has("house"): echo.house.row+=base
	groups.append_array(part.groups)
	positions.append_array(part.positions)
	previous.append_array(part.previous)
	history.append_array(part.history)
	sight.append_array(part.sight)
	motion.append_array(part.motion)
	actions.append_array(part.actions)
	sprites.append_array(part.sprites)
	health.append_array(part.health)
	members.append_array(part.members)
	equipment.append_array(part.equipment)
	states.append_array(part.states)
	reloads.append_array(part.reloads)
	squads.append_array(part.squads)
	headcounts.append_array(part.headcounts)
	prices.append_array(part.prices)
	confirmed.merge(part.confirmed)
	carriages.merge(part.carriages)
	crews.merge(part.crews)
	turns.merge(part.turns)
	observers.merge(part.observers)
	screening.merge(part.screening)
	ammunition.merge(part.ammunition)
	protection.merge(part.protection)
	sights.merge(part.sights)
	drive.merge(part.drive)
	indoor.merge(part.indoor)
	lingering.merge(part.lingering)
	passengers.merge(part.passengers)
	intent.merge(part.intent)
	hiding.merge(part.hiding)
	launchers.merge(part.launchers)
	staging.merge(part.staging)
	for row:int in part.starts: starts[row+base]=part.starts[row]
	for row:int in part.special: special[row+base]=part.special[row]
	for row:int in part.braking: braking[row+base]=part.braking[row]
	for row:int in part.site_marks: site_marks[row+base]=part.site_marks[row]
	for row:int in part.site_slots: site_slots[row+base]=part.site_slots[row]
	for row:int in part.tracks: tracks[row+base]=part.tracks[row]

func ledger() -> Dictionary:
	var plan:=b.economy.current(b,0)
	return {"discipline":b.discipline.report(0),"land":b.land_paid[0],"air":b.air.stats[0].spent,"rebuild":b.replacements_paid[0],
		"service":maxf(0.,service_paid-b.replacements_paid[0]),"policy":not plan.is_empty(),
		"share":plan.get("air",0.),"reserve":plan.get("service",0),"floor":plan.get("floor",0),
		"save":plan.get("save",0),"waiting":b.economy.consecutive[0]>0,"quality":plan.get("quality",0.)}

func append_group(g:Battle.Group):
	var deployed := PackedInt32Array()
	var queued := PackedInt32Array()
	if not g.team:
		deployed.resize(b.data.units.size())
		queued.resize(b.data.units.size())
		for ticket in g.arrivals: queued[ticket.sku]+=1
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
	var course:=Vector2.ZERO
	var vanguard:=PackedInt32Array()
	var reserves:=PackedInt32Array()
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
			confirmed[u.id]=echo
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
			if not echo.rows.is_empty(): reserves.append(positions.size())
			append_echo(u.id,echo)
			continue
		if not g.team:
			if u.staging: staging[u.id]=true
			# Count each deployed team once, including its embarked squads.
			# A temporary firing position does not complete the order.
			if g.mode!=b.HOLD and not g.retreat and not u.staging and u.state==Battle.Rotation.FRONT and not u.goals.is_empty():
				progress.y+=1
				if u.leg<u.goals.size() and not u.embarked() and u.role<5: course+=u.pos.direction_to(u.goals[u.leg])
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
				if u.can_watch_air(g.retreat and not g.covering(u)) and u.man_ready<=b.time: aa_ready+=1
			if people.foot and not u.embarked(): observers[u.id]=u.pos
			ammunition[u.id]=Vector3i(floori(u.ammo),u.at_rounds,int(u.isolated))
			if u.state==0 and (not g.retreat or g.covering(u)):
				if u.covering_ally>=0: screening[u.id]=u.covering_ally
				if u.waypoint<u.route.size():
					var next:Vector2=u.route[u.waypoint]
					if u.bend==next or (u.parking_route and u.waypoint+1<u.route.size()): turns[u.id]=next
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
		var cost:=0. if g.team or b.deathmatch else Battle.Rotation.quote(b,u)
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
		var row:=positions.size()
		var weapons:=append_rows(g,u,sku,id,cost)
		if positions.size()>row:
			# One vote per squad, using a real body. A ten-man squad cannot
			# outweigh ten tanks just because it publishes ten sprite rows.
			if people.foot:
				for j in range(row+1,positions.size()):
					if positions[j].distance_squared_to(u.pos)<positions[row].distance_squared_to(u.pos): row=j
			if g.team or (not u.staging and u.state==0 and u.role<5 and not u.aerial and not g.covering(u)):
				vanguard.append(row)
			else: reserves.append(row)
		total+=weapons.x
		ready+=weapons.y
	if g.team and count==0: return
	# Enemy badges are a projection of visible rows only. Never send their
	# rally point, queue, posture, economy, losses or hidden group centroid.
	var direction:=anchor-prior
	if not g.team:
		if g.retreat:
			var fallback:Vector2=g.line[-1] if not g.line.is_empty() else g.entry
			direction=fallback-(anchor/float(front_count) if front_count else g.center)
		elif not course.is_zero_approx(): direction=course
	var info:={"id":g.id,"team":g.team,"first":first,"end":positions.size(),
		"anchor_row":badge_row(positions,reserves if vanguard.is_empty() else vanguard,direction),
		"role":roles.find(roles.max()) if count else 6,"count":count,"front":front_count,
		"before":before/front_count if front_count else g.center,
		"prior":prior/front_count if front_count else g.center,
		"center":anchor/front_count if front_count else g.center,
		"people":present,"housed":housed}
	groups.append(info)
	if g.team:
		# Public route field is always empty for contacts, including stale poses.
		info.line=PackedVector2Array()
		return
	if g.spear:
		info.spear=g.spear.serial
		info.tip=g.spear.leader==g.id
		info.leg=0
		for v in g.units:
			if v.state==0 and not v.staging and not v.ride and not v.goals.is_empty():
				info.leg=maxi(info.leg,mini(v.leg,g.line.size()-1))
	info.merge({"mounted":mounted,"carried":carried,"label":g.label,"entry":g.entry,
		"mode":g.mode,"line":g.line.duplicate(),
		"objective":g.objective if b.pilot[0] and g.plan_order==g.order_id else -1,
		"deployed":deployed,"pending":queued,"size":g.size,"org":g.org,"seats":seats,
		"backlog":backlog,"power":power,"service_marks":service_marks,
		"quote":quote,"casualties":g.casualties,"spent":g.spent,"regen":g.restored/g.lost if g.lost>.0001 else -1.0,
		"columns":g.columns,"trapped":trapped,"cut":g.cut,"maximum":g.maximum,"feed":g.feed,
		"replenish":g.replenish,"roster":g.roster.duplicate(),"support":g.supporting,
		"queued":g.arrivals.size(),"retreat":g.retreat,"rally":g.rally,"guards":g.guards.size(),"ready":ready,"total":total})
	var lift:=Battle.Deployment.Formation.capacity(b.data,g.roster)
	info.merge({"number":number,"assembling":backlog[0]-front_count,"rotating":count-backlog[0],
		"staged":g.staged,"fresh":g.fresh_count(),"gathering":g.gathering,"wave_eta":maxi(0,g.next_wave-b.time),
		"priority":g.priority,"tempo":g.tempo,"losses":g.vacancies.size(),"debt":Battle.Reinforcements.debt(b,g),
		"deferred":-1 if g.pending.is_empty() else g.pending[0],
		"deferred_line":PackedVector2Array() if g.pending.is_empty() else g.pending[1].duplicate(),
		"progress":progress,"engaged":engaged,"evading":evading,"aa_ready":aa_ready,"lift":lift})

func append_rows(g:Battle.Group,u:Battle.Squad,sku:int,id:int,cost:float) -> Vector2i:
	var people:=u.people
	var total:=0
	var ready:=0
	var begin:=positions.size()
	var vision:=true
	var tick:=b.time
	var team:=g.team
	var scale:=u.health_scale()
	for j in (people.health.size() if people.foot else 1):
		if people.foot and people.health[j]<=0: continue
		var slot:=people.active[j] if people.foot else 0
		if not team:
			var lock:=-2147483648
			if people.foot:
				if j==people.health.size()-1 and u.man_hold>=tick: lock=u.air_target
				elif people.selected_ticks[j]>=tick-2: lock=people.selected_ids[j]
			elif u.sight_tick==tick and not (u.role==4 and u.sight_slot==0):
				lock=u.sight_id
			if lock!=-2147483648 and observed.has(lock): tracks[positions.size()]=observed[lock]
			if not people.foot and u.sight_tick==tick and u.sight_slot>=0 and u.sight_slot<u.cooldown.size(): slot=u.sight_slot
			var wait:Vector4i=people.fire_windows[j] if people.foot else u.fire_window
			if wait.y and wait.x>=tick and wait.w==slot and u.state==0 and u.avoid_until<=tick and not g.retreat:
				braking[positions.size()]=Vector2i(wait.y,wait.x-tick)
			var site:=u.fire_site
			if site and site.member==(j if people.foot else -1) and u.state==0 and u.avoid_until<=tick and not g.retreat:
				# Only a friendly waypoint and action. Do not copy the target,
				# an object reference, enemy state or an unobserved position.
				var phase:=1 if not site.stop else (2 if site.arrived<0 else 3)
				var pending:=site.slot==slot and site.wait_from>=0 and tick-site.wait_from<3 and (site.arrived<0 or tick<=site.arrived)
				site_slots[positions.size()]=site.slot
				site_marks[positions.size()]=Vector4(site.point.x,site.point.y,phase,float(pending))
		# Only retain starts visible in one of the two interpolation intervals.
		var onset:int=people.motion_start[j] if people.foot else u.motion_start
		if onset>=tick-1: starts[positions.size()]=onset
		var code:=id
		if id>=Battle.Catalog.BASE:
			code=1
			special[positions.size()]=Vector3(u.last_alt,u.old_alt,u.altitude)
		# Enemy rows suppress reloads and never publish weapon readiness.
		var remain:=0.0
		if people.foot:
			var w:Dictionary=u.model.weapons[slot]
			code=6 if w.kind=="mg" else (7 if w.kind in ["rocket","missile"] else 0)
			history.append(Vector3(people.before[j].x,people.before[j].y,people.last_face[j]))
			positions.append(people.pos[j])
			previous.append(people.prev[j])
			motion.append(Vector3(people.old_face[j],people.facing[j],people.walked[j]+(u.id+j)*.73))
			actions.append(Vector4(float(people.planted(j,tick)),float(u.contact_until>=tick),0.,people.last_shot[j]))
			health.append(people.health[j]*scale/people.max_hp)
			if not team:
				var channel:int=u.model.kits[j].find(float(slot))
				remain=maxf(0,(people.reload_at[j*2+maxi(0,channel)]-tick)*Battle.DT)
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
			health.append(u.hp*scale/u.model.hp)
			if not team:
				for k in u.cooldown.size():
					total+=1
					if u.cooldown[k]<=0 and u.can_fire(u.model.weapons[k]): ready+=1
				if not u.cooldown.is_empty(): remain=maxf(0,u.cooldown[slot]) if u.can_fire(u.model.weapons[slot]) else -1.
		sight.append(u.model.sight*b.map.visibility if vision else 0)
		vision=false
		sprites.append((team*18+code)*32)
		members.append(j if people.foot else -1)
		squads.append(u.id)
		equipment.append(sku*8+slot)
		reloads.append(-1. if team else remain)
		states.append(0 if team else u.state)
		headcounts.append(people.alive)
		prices.append(cost)
	if team and u.seen==tick:
		var pose:={"at":u.pos,"tick":u.seen,"heads":people.alive,"rows":[]}
		for k in range(begin,positions.size()):
			pose.rows.append([positions[k],motion[k].y,actions[k].z,sprites[k],members[k],equipment[k],health[k],u.altitude if special.has(k) else -1.])
		if u.model.k==4: pose.lift=u.carriage.z
		if indoor.has(u.id): pose.house=indoor[u.id].duplicate()
		confirmed[u.id]=pose
	return Vector2i(total,ready)

func append_echo(unit_id:int,echo:Dictionary):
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
		squads.append(unit_id)
		reloads.append(-1.)
		states.append(0)
		headcounts.append(echo.heads)
		prices.append(0.)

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
static func badge_row(points:PackedVector2Array,rows:PackedInt32Array,course:=Vector2.ZERO) -> int:
	if rows.is_empty(): return -1
	if rows.size()==1: return rows[0]
	var center:=Vector2.ZERO
	for j in rows: center+=points[j]
	center/=rows.size()
	# Use a leading percentile along the order. One isolated scout must
	# not pull the marker beyond the screen of a regular formation.
	var axis:=course.normalized()
	if not axis.is_zero_approx():
		var ranks:=PackedFloat32Array()
		for j in rows: ranks.append(axis.dot(points[j]-center))
		ranks.sort()
		center+=axis*ranks[roundi(.82*(ranks.size()-1))]
	var nearest:=-1
	var distance:=INF
	for j in rows:
		var offset:=points[j]-center
		var projected:=axis.dot(offset)
		var d:=offset.length_squared()+2.*projected*projected
		if d<distance:
			distance=d
			nearest=j
	return nearest

static func intention(b:Battle,g:Battle.Group,u:Battle.Squad) -> Vector2:
	if u.staging or u.ride or u.garrison>=0 or u.regroup or u.state in [Battle.Rotation.WAITING,Battle.Rotation.WORKING]: return Vector2.INF
	if u.house_goal>=0: return u.house_gate
	if u.state==0 and u.avoid_until>b.time and not g.retreat: return u.avoid
	if u.fire_site: return u.fire_site.point
	if u.waypoint<u.route.size(): return u.route[u.waypoint]
	if u.leg<u.goals.size(): return u.goals[u.leg]
	return Vector2.INF

# Use a transient lookup for live contacts. Never pass object references or
# a target's actual ID to the renderer. Contacts in visual fade-out are stale.
static func contacts(b:Battle) -> Dictionary:
	var result:={}
	for v:Battle.Squad in b.living:
		if v.team and v.hp>0. and not v.embarked() and v.seen>=b.time:
			result[v.id]=Vector3(v.pos.x,v.pos.y,v.altitude)
	for f in b.air.crews[1]:
		for p in f.aircraft:
			if p.active and p.hp>0. and p.seen>=b.time and Battle.Catalog.is_inside(p.pos,b.map.extent):
				result[p.id]=Vector3(p.pos.x,p.pos.y,p.altitude)
	return result
