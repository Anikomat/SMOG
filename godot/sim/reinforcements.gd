extends RefCounted

# The treasury, roster, arrivals and returned service crews have separate
# lifetimes. A paid loss becomes a real entry in the normal gate queue.
const Group=preload("res://sim/battlegroup.gd")
const Rotation=preload("res://sim/rotation.gd")
const Cohesion=preload("res://sim/cohesion.gd")
const DISCOUNT:=.8
const WINDOW:=25
const MAX_BUYS:=3
const DEADLINES:=[125,75,0]
const PRIORITIES:=["低","普通","优先"]
const TEMPOS:=["歼敌","均衡","直达"]
const DENSITIES:=["密集","标准","分散"]

static func price(b,sku:int) -> int:
	return maxi(1,ceili(float(b.data.units[sku].price)*DISCOUNT))

static func debt(b,g) -> int:
	if b.deathmatch: return 0
	var cost:=0
	for ticket in g.vacancies: cost+=price(b,ticket.sku)
	return cost

static func before(a,c) -> bool:
	if a.priority!=c.priority: return a.priority>c.priority
	if a.last_fill!=c.last_fill: return a.last_fill<c.last_fill
	return a.id<c.id

# A casualty can remove the only member of a wave that saw the attack.
# Keep the location for a short time so the next group does not wait
# on the same patch of ground. This never changes the gate or the bill.
const ENTRY_ALERT:=135
var danger:=[{},{}]

func gate_loss(b,g:Group,u:Group.Squad):
	if b.deathmatch or g.retreat or g.disbanding or u.state or u.aerial or u.role>=4: return
	if not g.allied_ai and not b.pilot[g.team]: return
	if u.pos.distance_squared_to(g.entry)>116.*116.: return
	danger[g.team][g.entry]={"until":b.time+ENTRY_ALERT,"pos":u.pos}

func threatened(b,g:Group) -> bool:
	if not g.allied_ai and not b.pilot[g.team]: return false
	var gates:Dictionary=danger[g.team]
	return gates.has(g.entry) and gates[g.entry].until>b.time

# Stay on the ordinary 19-position entrance strip and let near_entry
# make the final choice for paired infantry, carriers and occupied slots.
func safe_slot(b,g:Group,sku:int,start:Vector2) -> Vector2:
	if not threatened(b,g) or b.data.units[sku].id==b.Catalog.HIND: return start
	var impact:Vector2=danger[g.team][g.entry].pos
	var forward:=Vector2(24. if g.team==0 else -24.,0.)
	var margin:float=b.Terrain.Structures.FOOT if b.data.units[sku].k==0 else b.Terrain.Structures.HULL
	var best:=-INF
	var origin:=start
	for slot in range(-9,10,2):
		var p:=Vector2(start.x,g.entry.y+slot*9.)
		if p.y<1. or p.y>b.map.extent-1. or not b.map.passable(p,p,false,margin): continue
		var score:=minf(85.,p.distance_to(impact))-.25*absf(p.y-start.y)
		if b.map.sheltered(p+forward): score+=22.
		if not b.map.passable(p,p+forward,false,margin): score-=28.
		if score>best:
			best=score
			origin=p
	return origin

func purchase(b):
	if b.deathmatch or b.time%WINDOW: return
	var claimants:=[]
	for g in b.groups:
		if not g.alive or g.size==0 or not g.replenish or g.cut or g.vacancies.is_empty(): continue
		if b.front.linked[g.team][b.front.cell(g.entry)]: claimants.append(g)
	claimants.sort_custom(before)
	# Equal priorities rotate by last paid window. Complete one pass before
	# taking a second slot in the same tier. Never spend a higher claim's
	# savings on low-priority cheap holes in a second group.
	var floor_rank:=[-1,-1,-1,-1]
	for rank in [Group.Priority.HIGH,Group.Priority.NORMAL,Group.Priority.LOW]:
		for wave in MAX_BUYS:
			for g in claimants:
				if g.priority!=rank or g.vacancies.is_empty() or floor_rank[g.account]>rank: continue
				var index:int=b.economy.replacement(b,g)
				if index<0 or b.money[g.account]<price(b,g.vacancies[index].sku):
					floor_rank[g.account]=rank
					continue
				var sku:int=g.vacancies[index].sku
				var fee:=price(b,sku)
				b.money[g.account]-=fee
				b.replacements_paid[g.account]+=fee
				g.spent+=fee
				g.last_fill=b.time
				g.vacancies[index].paid=fee
				g.fund(index)

func admit_wave(b,g:Group):
	if b.deathmatch or b.time%5!=0 or g.arrivals.is_empty(): return
	if not b.front.linked[g.team][b.front.cell(g.entry)]: return
	for j in mini(2, g.arrivals.size()):
		var delta := Vector2(4 if g.team == 0 else -4, ((g.units.size() * 7 + g.id*3) % 19 - 9) * 9)
		var ticket:=g.arrivals[0]
		var model:=ticket.sku
		var at_gate:Vector2=(g.entry+delta).clampf(1,b.map.extent-1)
		var origin:Vector2=b.transport.near_entry(b,g,model,safe_slot(b,g,model,at_gate))
		var arrival:Group.Squad=b.spawn(g,model,origin,ticket)
		if g.mode==b.HOLD: join_line(b,g,arrival)
		stage(b,g,arrival)

# Staged reserves and later arrivals use the same rally point. A HOLD
# command clears march goals, so explicitly route those still at the gate.
static func join_line(b,g:Group,arrival:Group.Squad):
	if arrival.state!=Rotation.FRONT or arrival.embarked(): return
	var anchor:=g.line[-1] if not g.line.is_empty() else g.center
	if anchor.distance_to(g.entry)<=38. or arrival.pos.distance_to(anchor)<=38.: return
	var index:=maxi(0,arrival.slot)
	var at:Vector2=(anchor+Vector2.from_angle(index*2.4)*sqrt(index)*7.).clampf(1.,b.map.extent-1.)
	var goal:Vector2=at if arrival.aerial else b.map.landing(at,arrival.swim,index,arrival.clearance)
	arrival.goals=PackedVector2Array([goal])
	arrival.route.clear()
	arrival.leg=0
	arrival.waypoint=0

# Connected neighbours keep a winding road column together, even when the
# head and tail are far apart. Do not measure distance to the order target.
const LINK:=64.
const KEEP_LINK:=88.
static var native_body:=preload("res://sim/compute.gd").enabled and ClassDB.class_has_method(&"SmogKernel",&"main_body")

static func cluster(g:Group,eligible:Array[Group.Squad]) -> Array[Group.Squad]:
	var points:=PackedVector2Array()
	var flags:=PackedByteArray()
	for u in eligible:
		points.append(u.pos)
		flags.append(int(u.in_body)+2*int(u.joined))
	if points!=g.body_points or flags!=g.body_flags or g.center!=g.body_origin:
		g.body_points=points
		g.body_flags=flags
		g.body_origin=g.center
		g.body_rows=ClassDB.class_call_static(&"SmogKernel",&"main_body",points,flags,g.center,LINK*LINK,KEEP_LINK*KEEP_LINK)
	var chosen:Array[Group.Squad]=[]
	for row in g.body_rows: chosen.append(eligible[row])
	return chosen

static func track_body(g:Group,tick:int):
	var total:=Vector2.ZERO
	var count:=0
	var refresh:bool=g.body_changed or (tick+g.id)%5==0
	g.body_changed=false
	for u in g.units:
		if u.hp<=0 or u.staging: continue
		if not u.joined and (u.state==Rotation.FRONT or u.freight): refresh=true
		if not u.in_body and u.state==Rotation.FRONT and not u.embarked(): refresh=true
		if u.in_body and u.state==Rotation.FRONT and not u.embarked():
			total+=u.pos
			count+=1
	# Follow a formed body every tick. Recheck connectivity once per second
	# per group, and immediately while reinforcements are travelling.
	if count and not refresh:
		g.center=total/count
		return

	var remaining:Array[Group.Squad]=[]
	for u in g.units:
		if u.hp>0 and not u.staging and u.state==Rotation.FRONT and not u.embarked():
			remaining.append(u)
	var best:Array[Group.Squad]=[]
	if native_body and remaining.size()>1:
		best=cluster(g,remaining)
		if not best.is_empty():
			total=Vector2.ZERO
			for u in best: total+=u.pos
			g.center=total/best.size()
			remaining.clear()
	var best_known:=-1
	var best_overlap:=-1
	var best_distance:=INF
	var best_center:=g.center
	while not remaining.is_empty():
		var part:Array[Group.Squad]=[]
		part.append(remaining.pop_back())
		var known:=0
		var overlap:=0
		var k:=0
		total=Vector2.ZERO
		while k<part.size():
			var u:=part[k]
			k+=1
			known+=int(u.joined)
			overlap+=int(u.in_body)
			total+=u.pos
			for j in range(remaining.size()-1,-1,-1):
				var v:=remaining[j]
				var radius:=KEEP_LINK if u.in_body and v.in_body else LINK
				if u.pos.distance_squared_to(v.pos)>radius*radius: continue
				part.append(v)
				remaining[j]=remaining[-1]
				remaining.pop_back()
		# Released reinforcements can outnumber a surviving detachment.
		# Only equal-size components get a preference for the old badge.
		var center:=total/part.size()
		var distance:=center.distance_squared_to(g.center)
		if part.size()!=best.size():
			if part.size()<best.size(): continue
		elif overlap!=best_overlap:
			if overlap<best_overlap: continue
		elif known!=best_known:
			if known<best_known: continue
		elif distance>=best_distance: continue
		best=part
		best_known=known
		best_overlap=overlap
		best_distance=distance
		best_center=center

	g.center=best_center
	for u in g.units: u.in_body=false
	for u in best:
		u.in_body=true
		u.joined=true
	# A supply run cannot bridge two groups. Credit delivery vehicles near
	# the body, and count an embarked squad once at its carrier's position.
	for u in g.units:
		if not u.freight or u.staging or u.hp<=0: continue
		for v in best:
			if u.pos.distance_squared_to(v.pos)<=KEEP_LINK*KEEP_LINK:
				u.in_body=true
				u.joined=true
				break
	for u in g.units:
		if not u.embarked() or u.staging or u.hp<=0: continue
		var carrier:Group.Squad=u.ride.get_ref()
		if carrier and carrier.in_body:
			u.in_body=true
			u.joined=true

static func stage(b,g,u):
	if u.staging or g.tempo==Group.Tempo.PRESSURE or g.release_until>=b.time or g.retreat or b.holding(g): return
	# A replacement truck has a separate dispatch cycle once a field
	# group exists. Do not wait for a combat wave to fill at the gate.
	if u.role==5 and g.feed and not g.cut:
		for v in g.units:
			if v.role!=5 and not v.aerial and v.in_body and not v.staging and not v.state and v.hp>0. and not v.isolated and v.pos.distance_to(g.entry)>Rotation.FieldSupply.UNLOAD+Rotation.FieldSupply.REAR_OFFSET:
				return
	u.staging=true
	if g.staged==0: g.wave_started=b.time
	g.staged+=1
	g.next_wave=g.wave_started+DEADLINES[g.tempo]

static func cancel(g,u):
	if not u.staging: return
	u.staging=false
	g.staged=maxi(0,g.staged-1)
	if g.staged==0:
		g.wave_started=-1
		g.next_wave=-1

static func release(b,g,manual:=false):
	if manual:
		g.release_until=b.time+25
		g.gathering=false
		for u in g.units:
			if u.engagement: u.disengage(g.release_until)
			u.regroup=false
			u.wait_since=-1
			u.march_speed=INF
	if not g.staged: return
	g.waves+=1
	g.wave_size=g.staged
	g.last_wave=b.time
	for u in g.units:
		u.staging=false
	g.staged=0
	g.wave_started=-1
	g.next_wave=-1

func assemble(b,g):
	if g.staged<=0: return
	g.next_wave=g.wave_started+DEADLINES[g.tempo]
	if g.retreat or b.holding(g) or g.cut or b.time>=g.next_wave or g.release_until>=b.time or threatened(b,g):
		release(b,g)
		return
	# Let a fresh purchase clear the gate. Replacements join returning
	# repair crews in smaller packets instead of trickling in one by one.
	var pending:bool=g.replenish and not g.vacancies.is_empty()
	var fresh:bool=g.fresh_count()>0
	var contacts:=false
	var main:=0
	for u in g.units:
		if u.hp<=0 or u.freight: continue
		if u.staging and (u.engaged_until>=b.time or u.response>=b.time): contacts=true
		if u.state in [Rotation.WAITING,Rotation.WORKING,Rotation.OUTBOUND]: pending=true
		elif not u.staging: main+=1
	var threshold:=clampi(ceili(g.size*(.55 if g.tempo==Group.Tempo.CAREFUL else .30)),2,6)
	# Do not send the penultimate batch when exactly one more replacement
	# can leave with it. Never wait past the deadline or while under fire.
	if contacts:
		release(b,g)
		return
	if fresh: return
	var remaining:int=g.arrivals.size()+(g.vacancies.size() if g.replenish else 0)
	if remaining==1 and g.staged>=threshold:
		var arrival:int=5-b.time%5
		var funded:=true
		if g.arrivals.is_empty():
			arrival=WINDOW-b.time%WINDOW
			funded=b.money[g.account]+arrival*180.*b.income/300.>=price(b,g.vacancies[0].sku)
		if funded and b.time+arrival<=g.next_wave: return
	var joining_fight:=false
	if g.staged==1 and main>0 and not pending and g.arrivals.is_empty():
		for u in g.units:
			if not u.staging and maxi(u.last_clash,u.last_shot)>=b.time-55:
				joining_fight=true
				break
	# Losses several seconds apart otherwise reach different purchase
	# windows. Give a lone replacement time to meet the next one.
	var pause:=10
	if joining_fight: pause=80 if g.tempo==Group.Tempo.CAREFUL else 35
	if g.staged>=threshold or (g.arrivals.is_empty() and not pending and (main==0 or b.time-g.wave_started>=pause)):
		release(b,g)

# Sample the available speed, never the last requested throttle. Feeding a
# wait or a turn back into the group's cruise would slow the entire column.
# Different speeds are useful for closing gaps. Only correct longitudinal
# separation, leaving the player's lateral frontage and destinations intact.
func pace(b,g:Group):
	if (b.time+g.id)%5 and b.time!=g.issued_at+1: return
	g.gathering=false
	var attack:bool=g.mode==b.ADVANCE and not g.retreat and not g.cut and not g.line.is_empty()
	var tight:bool=g.density==Group.Density.TIGHT
	var spacing:Array=Group.Policy.rows[3+g.density]
	var form:bool=attack and g.release_until<b.time and g.size>=2
	var moving:Array[Group.Squad]=[]
	var distances:=PackedFloat32Array()
	var speeds:=PackedFloat32Array()
	var pin:=Vector2.INF
	var axis:=Vector2.ZERO
	if form:
		var goal:=g.line[1].lerp(g.line[0],.5) if g.line.size()==2 else g.path.sample_baked(g.path.get_baked_length()*.5)
		axis=g.center.direction_to(goal) if g.center.distance_squared_to(goal)>36.*36. else g.entry.direction_to(goal)
	for u in g.units:
		u.regroup=false
		u.march_speed=INF
		if (not u.in_body and u.joined and u.role<4) or u.split_since>=0:
			pin=Cohesion.sample(b,g,u,pin,LINK)
		if not form or u.staging or u.state!=Rotation.FRONT or u.hp<=0 or u.aerial or u.defence or u.role>=4 or u.ride or u.garrison>=0 or u.house_goal>=0: continue
		if u.leg>=u.goals.size() or u.avoid_until>=b.time or u.rider and b.transport.collecting(u): continue
		moving.append(u)
		if not u.in_body or u.engaged_until>=b.time: continue
		if not u.people.foot:
			var cell:int=b.map.index(u.pos)
			var rate:float=u.model.speed*u.speed[b.map.tiles[cell]]*b.environment.mobility(cell,false,u.tracked)/u.crew_delay()
			if rate>0.: speeds.append(rate)
		if not u.people.foot: distances.append(u.pos.dot(axis))
	if moving.is_empty(): return
	if distances.is_empty():
		for u in moving:
			if u.in_body: distances.append(u.pos.dot(axis))
	if distances.is_empty(): return
	distances.sort()
	var progress:=distances[floori((distances.size()-1)*(.35 if tight else .55))]
	var width:=float(spacing[1])
	var shared:=INF
	if speeds.size()>1:
		speeds.sort()
		# A lone damaged engine must not set the speed for the whole force.
		shared=maxf(speeds[floori((speeds.size()-1)*.25)],speeds[speeds.size()/2]*.72)
	var lacking:bool=g.tempo!=Group.Tempo.PRESSURE and g.replenish and g.vacancies.size()+g.staged+g.arrivals.size()>=g.size*(.4 if tight else .62)
	for u in moving:
		if u.engaged_until>=b.time: continue
		var lead:=(u.pos.dot(axis)-progress)/width
		if not u.people.foot and is_finite(shared) and lead> -1.:
			u.march_speed=shared*clampf(1.+(.28-lead)*.28,.68,1.35)
		if not lacking and (lead<=1. or u.people.foot and not speeds.is_empty()):
			u.wait_since=-1
			continue
		if u.wait_since<0: u.wait_since=b.time
		if b.time-u.wait_since>=int(spacing[2]): continue
		u.march_speed=minf(u.march_speed,u.model.speed*(.55 if lacking else .72))
		u.regroup=true
		g.gathering=true
