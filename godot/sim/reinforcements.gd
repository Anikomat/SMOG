extends RefCounted

# The treasury, roster, arrivals and returned service crews have separate
# lifetimes. A paid loss becomes a real entry in the normal gate queue.
const Group=preload("res://sim/battlegroup.gd")
const Rotation=preload("res://sim/rotation.gd")
const DISCOUNT:=.8
const WINDOW:=25
const MAX_BUYS:=3
const DEADLINES:=[125,75,0]
const PRIORITIES:=["低","普通","优先"]
const TEMPOS:=["稳进","协同","强攻"]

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
	var floor_rank:=[-1,-1]
	for rank in [Group.Priority.HIGH,Group.Priority.NORMAL,Group.Priority.LOW]:
		for wave in MAX_BUYS:
			for g in claimants:
				if g.priority!=rank or g.vacancies.is_empty() or floor_rank[g.team]>rank: continue
				var index:int=b.economy.replacement(b,g)
				if index<0 or b.money[g.team]<price(b,g.vacancies[index].sku):
					floor_rank[g.team]=rank
					continue
				var sku:int=g.vacancies[index].sku
				var fee:=price(b,sku)
				b.money[g.team]-=fee
				b.replacements_paid[g.team]+=fee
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
		var origin:Vector2=b.transport.near_entry(b,g,model,at_gate)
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

static func stage(b,g,u):
	if u.staging or g.tempo==Group.Tempo.PRESSURE or g.release_until>=b.time or g.retreat or g.rally: return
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
	if g.retreat or g.rally or g.cut or b.time>=g.next_wave or g.release_until>=b.time:
		release(b,g)
		return
	# Let a fresh purchase clear the gate. Replacements join returning
	# repair crews in smaller packets instead of trickling in one by one.
	var pending:bool=g.replenish and not g.vacancies.is_empty()
	var fresh:bool=g.fresh_count()>0
	var contacts:=false
	var main:=0
	for u in g.units:
		if u.hp<=0: continue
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
			funded=b.money[g.team]+arrival*180.*b.income/300.>=price(b,g.vacancies[0].sku)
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

# Bound how far an unengaged advance can outrun its main body. A quorum
# rather than the slowest vehicle controls the limit. Waiting has a timeout.
func pace(b,g):
	if b.time%5 and not g.gathering: return
	g.gathering=false
	var attack:bool=g.mode==b.ADVANCE and not g.retreat and not g.cut and not g.line.is_empty()
	var careful:bool=g.tempo==Group.Tempo.CAREFUL
	var form:bool=attack and g.tempo!=Group.Tempo.PRESSURE and g.release_until<b.time and g.size>=3
	var moving:=[]
	var distances:=PackedFloat32Array()
	var axis:=Vector2.ZERO
	if form: axis=g.entry.direction_to(g.line[g.line.size()/2].lerp(g.line[0],.5) if g.line.size()==2 else g.path.sample_baked(g.path.get_baked_length()*.5))
	for u in g.units:
		u.regroup=false
		if not form or u.staging or u.state!=Rotation.FRONT or u.hp<=0 or u.aerial or u.defence or u.role>=4 or u.ride or u.garrison>=0: continue
		moving.append(u)
		distances.append(u.pos.dot(axis))
	if moving.is_empty(): return
	distances.sort()
	var limit:=distances[floori((distances.size()-1)*(.35 if careful else .55))]+(37. if careful else 62.)
	var lacking:bool=g.replenish and g.vacancies.size()+g.staged+g.arrivals.size()>=g.size*(.4 if careful else .62)
	for u in moving:
		if u.engaged_until>=b.time or u.leg>=u.goals.size() or u.avoid_until>=b.time or u.rider and b.transport.collecting(u): continue
		if not lacking and u.pos.dot(axis)<=limit:
			u.wait_since=-1
			continue
		if u.wait_since<0: u.wait_since=b.time
		if b.time-u.wait_since>=(110 if careful else 65): continue
		u.regroup=true
		g.gathering=true
