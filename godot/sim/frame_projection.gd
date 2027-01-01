extends RefCounted
## One instance per frame. Only confirmed poses survive into the next
## presentation interval. Nothing in the result points back into the battle.
const Battle=preload("res://sim/battle.gd")
var side:=0
var b:Battle
var confirmed:={}
# A LAN host projects the guest's ownership every tick, but a front
# normally changes only every fifth tick. Compare the actual cells so a
# mid-tick edit or a replacement front cannot leave stale colours.
class GuestZones:
	var source:=PackedByteArray()
	var reversed:=PackedByteArray()

	func project(cells:PackedByteArray) -> PackedByteArray:
		if source!=cells:
			source=cells.duplicate()
			reversed=cells.duplicate()
			for i in reversed.size():
				if reversed[i]: reversed[i]=3-reversed[i]
		return reversed.duplicate()

var guest_zones:GuestZones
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
var approach:={}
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
var cars:={}
var intent:={}
var tracks:={}
var hiding:={}
var launchers:={}
var staging:={}

func build(battle:Battle,advanced:bool,last_seen:Dictionary,viewer:=0) -> Dictionary:
	side=viewer
	b=battle
	_fading=last_seen
	observed=contacts(b,side)
	project_groups()
	var shots := []
	if advanced:
		for q in b.weapons.shots:
			if q[3] == side or q[4]:
				shots.append(q.duplicate())
				shots[-1][3]^=side
	var defcon:=b.readiness(side).snapshot()
	defcon.merge(b.support.snapshot(b,side))
	if b.ally_support:
		var extra:=b.ally_support.snapshot(b,side)
		for key in ["stands","batteries","blizzards","nukes"]:
			defcon[key].append_array(extra[key])
		defcon.ally_level=b.readiness(side,true).level
	var frame:={"defcon":defcon,"ranges":b.ranges.snapshot(),"deathmatch":b.deathmatch,"deathmatch_at":b.deathmatch_at,"staging":staging,
		"survivors":Battle.Deathmatch.survivors(b,side) if b.deathmatch else {},
		"intent":intent,"tracks":tracks,"hiding":hiding,"launchers":launchers,
		"lingering":lingering,"indoor":indoor,"passengers":passengers,"cars":cars,"environment":b.environment.snapshot(),"turns":turns,
		"observers":observers,"screening":screening,"approach":approach,"ledger":ledger(),
		"protection":protection,"sights":sights,"drive":drive,"braking":braking,
		"site_marks":site_marks,"site_slots":site_slots,"air":b.air.snapshot(b,side),"special":special,
		"ammunition":ammunition,"crews":crews,"members":members,"squads":squads,
		"equipment":equipment,"states":states,"reloads":reloads,
		"headcounts":headcounts,"prices":prices,"starts":starts,"history":history,
		"motion":motion,"actions":actions,"carriages":carriages,"zones":zones(),
		"groups":groups,"pos":positions,"prev":previous,"sight":sight,
		"heat":b.heat,"sprites":sprites,"hp":health,
		"start_hour":b.environment.start_hour,"start_weather":b.start_weather,"target":b.victory_target,
		"point_ids":b.point_ids.duplicate(),"point_masks":b.point_masks.duplicate(),"income":b.income,
		"owner":b.owner.duplicate(),
		"occupation":b.occupation.duplicate(),"presence":b.presence.duplicate(),"points":b.points.duplicate(),
		"time_limit":b.time_limit,"opening":b.starting_cash,"money":b.money[side],"scores":b.scores.duplicate(),
		"pilot":b.pilot[side],"zone":b.fire_zone(side),"tick":b.time,
		"winner":b.winner,"shots":shots,"ms":0.0}
	if side: reverse_ownership(frame)
	if b.versus:
		# A private enemy readiness clock and a hidden garrison on its
		# own flag are not public warnings. Keep the announced effects,
		# control progress, friendly presence and contested markers.
		for i in frame.presence.size():
			if frame.presence[i]==2: frame.presence[i]=0
		for key in ["nukes","batteries","stands","blizzards"]:
			for skill in defcon[key]:
				if skill.team==1: skill.ready=false
		var remains:Dictionary=frame.environment.remains.duplicate()
		remains.rows=[]
		for row in frame.environment.remains.rows:
			if row.team!=side and not row.spotted: continue
			var copy:Dictionary=row.duplicate()
			copy.team^=side
			copy.witnessed=true
			remains.rows.append(copy)
		frame.environment.remains=remains
	return frame

func zones() -> PackedByteArray:
	if not side: return b.front.zones.duplicate()
	if not guest_zones: guest_zones=GuestZones.new()
	return guest_zones.project(b.front.zones)

# Coordinates and IDs stay in world space. HUD index 0 always means us.
static func reverse_ownership(frame:Dictionary):
	frame.scores.reverse()
	if frame.winner in [0,1]: frame.winner=1-frame.winner
	for i in frame.owner.size():
		if frame.owner[i]>=0: frame.owner[i]=1-frame.owner[i]
		frame.occupation[i]*=-1
		for mask in [frame.presence,frame.point_masks]:
			if mask[i] in [1,2]: mask[i]=3-mask[i]
	var marks:Dictionary=frame.environment.marks.duplicate(true)
	for h in marks.hulks: h.team^=1
	frame.environment.marks=marks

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
			part.side=side
			part.observed=observed
			part._fading=_fading
			part.number=number
			parts.append(part)
			ranges.append(Vector2i(i,i))
			load_count=0
		var g:Battle.Group=b.groups[i]
		if g.account==side:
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
		if g.account==side: part.number+=1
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
	approach.merge(part.approach)
	ammunition.merge(part.ammunition)
	protection.merge(part.protection)
	sights.merge(part.sights)
	drive.merge(part.drive)
	indoor.merge(part.indoor)
	lingering.merge(part.lingering)
	passengers.merge(part.passengers)
	cars.merge(part.cars)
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
	var plan:=b.economy.current(b,side)
	return {"discipline":b.discipline.report(side),"land":b.land_paid[side],"air":b.air.stats[side].spent,"rebuild":b.replacements_paid[side],
		"returned":b.demobilization.returned[side],"disbanded":b.demobilization.completed[side],
		"service":maxf(0.,service_paid-b.replacements_paid[side]),"policy":not plan.is_empty(),
		"share":plan.get("air",0.),"reserve":plan.get("service",0),"floor":plan.get("floor",0),
		"save":plan.get("save",0),"waiting":b.economy.consecutive[side]>0,"quality":plan.get("quality",0.)}

func append_group(g:Battle.Group):
	var deployed := PackedInt32Array()
	var queued := PackedInt32Array()
	if g.team==side:
		deployed.resize(b.data.units.size())
		queued.resize(b.data.units.size())
		for ticket in g.arrivals: queued[ticket.sku]+=1
	var first:=positions.size()
	var count := 0
	var front_count:=0
	var carried:={}
	var mounted:=0
	var shuttles:=0
	var assigned_cars:=0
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
	var bearer:Battle.Squad=g.badge_unit() if g.team==side else null
	var pin:=-1
	var vanguard:=PackedInt32Array()
	var reserves:=PackedInt32Array()
	var ready := 0
	var total := 0
	var freight:=Vector3i.ZERO
	# Off-map crews still occupy roster slots. Like passengers, they have
	# no sprite rows, so the roster needs their headcount by SKU only.
	if g.team==side:
		for truck:Battle.Squad in g.parked:
			var sku:=int(truck.model.sku)
			deployed[sku]+=1
			carried[sku]=carried.get(sku,0)+truck.people.alive
			present+=truck.people.alive
			seats+=truck.people.health.size()
	for u:Battle.Squad in g.units:
		if g.team!=side and (u.embarked() or u.visible_until < b.time):
			continue
		count += 1
		roles[u.model.k]+=1
		var people:=u.people
		if g.team!=side and u.seen<b.time:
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
		if g.team==side:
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
			elif u.engagement and u.engagement.low and u.moving:
				hiding[u.id]=Battle.Defilade.LOW
			var dest:=intention(b,g,u)
			if dest.is_finite() and dest.distance_squared_to(u.pos)>.1: intent[u.id]=dest
			if people.foot:
				launchers[u.id]=Vector3i(u.man_rounds,int(people.health[-1]>0),roundi(100*u.air_lock/u.model.manpads.acquire))
				if u.can_watch_air(g.retreat and not g.covering(u)) and u.man_ready<=b.time: aa_ready+=1
			if people.foot and not u.embarked(): observers[u.id]=u.pos
			ammunition[u.id]=Vector3i(floori(u.ammo),u.at_rounds,int(u.isolated))
			if u.state==0 and (not g.retreat or g.covering(u)):
				if people.foot and u.engagement and not u.ride and not u.riding_car() and not u.concealment:
					approach_status(u)
				if u.covering_ally>=0: screening[u.id]=u.covering_ally
				if u.engagement and u.engagement.partner:
					var buddy=u.engagement.partner.get_ref()
					if buddy and buddy.hp>0.: screening[u.id]=buddy.id
				if u.engagement and not u.engagement.marks.is_empty():
					turns[u.id]=u.engagement.marks[0]
				elif u.waypoint<u.route.size():
					var next:Vector2=u.route[u.waypoint]
					if u.bend==next or (u.parking_route and u.waypoint+1<u.route.size()): turns[u.id]=next
		if g.team==side and not people.foot:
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
		if u.car and (g.team==side or (u.riding_car() and u.seen>=b.time)):
			var car=u.car
			assigned_cars+=1
			cars[u.id]=car.snapshot(u.model.nato,g.team^side,people.alive)
			# Unlike APC passengers, exposed riders still have their own rows.
			if u.riding_car(): mounted+=1
			if car.mode in [car.TO_GATE,car.RETURN]: shuttles+=1
		if g.team==side and not people.foot: protection[u.id]=[u.panels,u.last_face,u.last_pen,u.last_plate,u.last_hit]
		var cost:=0. if g.team!=side or b.deathmatch else Battle.Rotation.quote(b,u)
		if g.team!=side or (u.in_body and u.state==0 and not u.staging and not u.embarked()):
			anchor+=u.pos
			prior+=u.prev
			before+=u.before
			front_count+=1
		if g.team==side and u.joined:
			if u.isolated: trapped+=1
			power+=people.effective(u)
		backlog[u.state]+=1
		if u.freight:
			if u.state==Battle.Rotation.OUTBOUND: freight.x+=1
			elif u.state==Battle.Rotation.RETURNING: freight.y+=1
			else: freight.z+=1
		if g.team==side and (u.state or u.model.k==5):
			service_marks.append(Vector4(u.pos.x,u.pos.y,u.state,u.cargo if u.model.k==5 else -1))
		quote+=cost
		present+=people.alive
		seats+=people.health.size()
		if g.team==side: deployed[sku]+=1
		if u.embarked():
			mounted+=1
			carried[sku]=carried.get(sku,0)+people.alive
			var carrier=u.ride.get_ref()
			if carrier: passengers[carrier.id]=Vector2i(sku,people.alive)
			continue
		if u.garrison>=0:
			housed+=1
			indoor[u.id]={"house":u.garrison,"temporary":u.team==side and u.house_cover_until>=0,"pos":u.pos,"heads":people.alive,"at":u.at_rounds if u.team==side else -1,"team":u.team^side,"group":g.id,"row":positions.size(),"stage":b.environment.props.stage[u.garrison]}
		var row:=positions.size()
		var weapons:=append_rows(g,u,sku,id,cost)
		if positions.size()>row:
			if u==bearer:
				pin=row
				if people.foot:
					var member:=u.badge_member()
					while pin+1<positions.size() and members[pin]!=member: pin+=1
			elif not bearer:
				# Contacts use only observed bodies. Noncombat groups still
				# get a visible badge without contributing capture presence.
				if people.foot:
					for j in range(row+1,positions.size()):
						if positions[j].distance_squared_to(u.pos)<positions[row].distance_squared_to(u.pos): row=j
				if g.team!=side: vanguard.append(row)
				else: reserves.append(row)
		total+=weapons.x
		ready+=weapons.y
	if g.team!=side and count==0: return
	# Enemy badges are a projection of visible rows only. Never send their
	# rally point, queue, posture, economy, losses or hidden group centroid.
	if pin<0:
		pin=Battle.Group.badge_row(positions,reserves if vanguard.is_empty() else vanguard,anchor-prior)
	var info:={"id":g.id,"team":g.team^side,"first":first,"end":positions.size(),
		"anchor_row":pin,
		"role":roles.find(roles.max()) if count else 6,"count":count,"front":front_count,
		"before":before/front_count if front_count else g.center,
		"prior":prior/front_count if front_count else g.center,
		"center":anchor/front_count if front_count else g.center,
		"people":present,"housed":housed}
	groups.append(info)
	if g.team==side and g.allied_ai: info.ally=true
	if g.team!=side:
		# Public route field is always empty for contacts, including stale poses.
		info.line=PackedVector2Array()
		return
	var strength:=g.strength_slots()
	info.strength=strength
	info.disbanding=g.disbanding
	info.refund=g.refund_total
	info.estimate=b.demobilization.estimate(g)
	info.cancel_paid=b.demobilization.pending(g)
	info.funded=g.funded_ratio()
	info.readiness=g.readiness_factor()
	info.disband_review=b.demobilization.warning(b,g)
	info.front=strength.count(Battle.Group.Strength.FIELD)
	info.incoming=strength.count(Battle.Group.Strength.INBOUND)
	if g.spear:
		info.spear=g.spear.serial
		info.tip=g.spear.leader==g.id
		info.leg=0
		for v in g.units:
			if v.state==0 and not v.staging and not v.ride and not v.goals.is_empty():
				info.leg=maxi(info.leg,mini(v.leg,g.line.size()-1))
	info.merge({"mounted":mounted,"carried":carried,"label":g.label,"entry":g.entry,
		"mode":g.mode,"line":g.line.duplicate(),
		"objective":g.objective if b.pilot[side] and g.plan_order==g.order_id else -1,
		"deployed":deployed,"pending":queued,"size":g.size,"seats":seats,
		"backlog":backlog,"power":power,"service_marks":service_marks,
		"stock":g.stock,"stock_limit":g.stock_limit,"freight":freight,"parked":g.parked.size(),
		"quote":quote,"casualties":g.casualties,"spent":g.spent,"regen":g.restored/g.lost if g.lost>.0001 else -1.0,
		"columns":g.columns,"trapped":trapped,"cut":g.cut,"feed":g.feed,
		"car_lift":g.car_lift,"assigned_cars":assigned_cars,"shuttles":shuttles,"replenish":g.replenish,"roster":g.roster.duplicate(),"retiring":g.retiring.duplicate(),"support":g.supporting,
		"queued":g.arrivals.size(),"retreat":g.retreat,"guards":g.guards.size(),"ready":ready,"total":total})
	var lift:=Battle.Deployment.Formation.capacity(b.data,g.roster)
	info.merge({"number":number,"assembling":g.staged,"rotating":count-backlog[0],
		"staged":g.staged,"fresh":g.fresh_count(),"gathering":g.gathering,"wave_eta":maxi(0,g.next_wave-b.time),
		"priority":g.priority,"tempo":g.tempo,"density":g.density,"losses":strength.count(Battle.Group.Strength.EMPTY),"debt":Battle.Reinforcements.debt(b,g),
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
	var team:=g.team^side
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
			actions.append(Vector4(float(people.planted(j,tick)),float(u.contact_until>=tick),u.stance_tick,people.last_shot[j]))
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
		# Freeze the last confirmed ground posture as well as the position.
		if row[4]>=0: actions.append(Vector4(0.,0.,1. if row[2]>0 else 0.,-100.))
		else: actions.append(Vector4(row[2],row[2],row[2],-100.))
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

# Approximate shortfall for the planned weapon. Range is measured from
# squad centre for display only. Never publish the target ID, location
# or even an updated distance after the observation expires.
func approach_status(u:Battle.Squad):
	var task:=u.engagement
	if task.slot<0 or not task.target or u.garrison>=0 or u.house_goal>=0: return
	var v:Battle.Squad=task.target.get_ref()
	if not Battle.Assault.observed(v,b.time): return
	var w:Dictionary=u.model.weapons[task.slot]
	if not u.can_fire(w): return
	var gap:=maxf(0.,u.pos.distance_to(v.pos)-float(w.range))
	approach[u.id]=Vector2i(task.mode,ceili(gap*Battle.Pace.METRES/5.)*5)

# Pick from the rows we actually publish, so hidden enemies and embarked
# passengers cannot move a marker. Prefer the line over the service queue.
static func intention(b:Battle,g:Battle.Group,u:Battle.Squad) -> Vector2:
	if u.staging or u.ride or u.garrison>=0 or u.state in [Battle.Rotation.WAITING,Battle.Rotation.WORKING]: return Vector2.INF
	if u.house_goal>=0: return u.house_gate
	if u.state==0 and u.avoid_until>b.time and not g.retreat: return u.avoid
	if u.engagement and not u.engagement.marks.is_empty(): return u.engagement.marks[0]
	if u.fire_site: return u.fire_site.point
	if u.waypoint<u.route.size(): return u.route[u.waypoint]
	if u.leg<u.goals.size(): return u.goals[u.leg]
	return Vector2.INF

# Use a transient lookup for live contacts. Never pass object references or
# a target's actual ID to the renderer. Contacts in visual fade-out are stale.
static func contacts(b:Battle,side:=0) -> Dictionary:
	var result:={}
	for v:Battle.Squad in b.living:
		if v.team!=side and v.hp>0. and not v.embarked() and v.seen>=b.time:
			result[v.id]=Vector3(v.pos.x,v.pos.y,v.altitude)
	for f in b.air.crews[1-side]:
		for p in f.aircraft:
			if p.active and p.hp>0. and p.seen>=b.time and Battle.Catalog.is_inside(p.pos,b.map.extent):
				result[p.id]=Vector3(p.pos.x,p.pos.y,p.altitude)
	return result
