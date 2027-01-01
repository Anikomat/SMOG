extends RefCounted
## A group keeps its original ID until the end of the match. Removing it
## from the live roster must not retarget a stale order or an in-flight shot.
const Group=preload("res://sim/battlegroup.gd")
const Squad=preload("res://sim/squad.gd")
const REFUND:=.50
const HORIZON:=150 # 30 s of income at the present heat, decaying as in Battle
const GRACE:=100 # 20 s below half strength with an unfunded backlog
const COOLDOWN:=100
var returned:=[0,0,0,0]
var completed:=[0,0,0,0]
var next_review:=[0,0,0,0]
var last_review:=[-1,-1,-1,-1]
var decisions:=[0,0,0,0]

static func value(u:Squad) -> int:
	return floori(u.model.price*REFUND*clampf(u.people.effective(u),0.,1.))

static func estimate(g:Group) -> int:
	var result:=0
	for u in g.units: result+=value(u)
	for u in g.parked: result+=value(u)
	return result

static func pending(g:Group) -> int:
	var result:=0
	for ticket in g.arrivals: result+=ticket.paid
	return result

func pay(b,g:Group,u:Squad):
	var refund:=value(u)
	returned[g.account]+=refund
	g.refund_total+=refund
	b.money[g.account]+=refund

func finish(g:Group):
	if not g.disbanding or not g.units.is_empty() or not g.parked.is_empty(): return
	completed[g.account]+=1
	g.alive=false
	g.disbanding=false
	g.retreat=false
	g.size=0
	g.roster.clear()
	g.line.clear()
	g.deliveries.clear()
	g.stock=0.
	g.stock_limit=0.
	g.center=g.entry

# Cancelling only recovers the survivors still in play. Cancelled orders,
# vacancies and units already credited at the gate are never recreated.
func keep(b,g:Group):
	if not g.disbanding or not g.alive: return
	g.disbanding=false
	g.retreat=false
	g.replenish=g.prior_replenish
	g.feed=g.prior_feed
	g.short_since=-1
	b.activate(g,b.HOLD,PackedVector2Array([g.center]))
	g.halted=true

static func inside(b,g:Group,p:Vector2) -> bool:
	if not b.sectors.gates.has(g.entry): return p.distance_squared_to(g.entry)<=12.*12.
	return Geometry2D.is_point_in_polygon(p,b.sectors.gates[g.entry])

# Aim inside the actual gate polygon. Its corners can be asymmetric and
# its origin can lie exactly on the map border. Vary the lane per unit.
static func goal(b,g:Group,u:Squad,attempt:=0) -> Vector2:
	var gate:PackedVector2Array=b.sectors.gates.get(g.entry,PackedVector2Array())
	var best:=g.entry.clampf(1.,b.map.extent-1.)
	if gate.size()>=5:
		for j in 9:
			var lane:=posmod(u.id+attempt+j,9)
			var p:Vector2=gate[1].lerp(gate[3],.1+.1*lane)
			p=p.lerp(g.entry,.55 if j<5 else .25).clampf(1.,b.map.extent-1.)
			if u.aerial or b.map.passable(p,p,u.swim,u.clearance): return p
	return best if u.aerial else b.map.safe_point(best,u.swim,u.clearance)

func start(b,g:Group) -> bool:
	if not g or not g.alive or g.disbanding or b.deathmatch or b.winner>=0: return false
	g.disbanding=true
	g.refund_total=0
	g.short_since=-1
	g.prior_feed=g.feed
	g.prior_replenish=g.replenish
	g.replenish=false
	g.feed=false
	g.retreat=true
	g.guards.clear()
	g.fallback_at=-1
	g.pending.clear()
	g.history.clear()
	g.retiring.clear()
	g.objective=-1
	g.plan_due=0
	g.shelter_squad=-1
	g.shelter_id=-1
	for queue in [g.arrivals,g.vacancies]:
		while not queue.is_empty(): b.cancel_ticket(g,queue.pop_back())
	while not g.parked.is_empty():
		var t:Squad=g.parked.pop_back()
		pay(b,g,t)
		if t.roster_slot>=0: g.drop_slot(t.roster_slot)
	# Includes scenario units placed directly, without a purchase ticket.
	g.size=g.units.size()
	if g.units.is_empty():
		finish(g)
		return true
	b.Reinforcements.release(b,g)
	for u in g.units:
		if u.garrison>=0: b.quarters.leave(b,u)
		if u.house_goal>=0: b.quarters.cancel(b,u)
		if u.boarding: b.transport.release(b,u,u.ride.get_ref() if u.ride else null,false)
		if u.car and u.car.mode in [u.car.TO_GATE,u.car.RETURN]:
			u.car.cargo=0
			u.car.change(u.car.ESCORT)
		u.freight=false
		u.delivery_point=Vector2.INF
		u.exit_survey=null
		u.state=b.Rotation.FRONT
		u.station=b.Rotation.GATE
		u.service_deadline=-1
		u.progress=0
		u.man_hold=-1
		b.rotation.tried.erase(u.id)
	b.activate(g,b.MOVE,PackedVector2Array([g.entry]))
	for u in g.units:
		u.goals=PackedVector2Array([goal(b,g,u)])
	return true

# Called after the combat and casualty passes. Boarding pairs have already
# been synchronized or rescued, so a destroyed carrier cannot earn a refund.
func collect(b,g:Group):
	var leaving:Array[Squad]=[]
	for u in g.units:
		if u.hp<=0.: continue
		if inside(b,g,u.pos):
			leaving.append(u)
		elif not u.embarked() and (u.leg>=u.goals.size() or (u.route_attempt>=3 and (b.time+u.id)%25==0)):
			u.goals=PackedVector2Array([goal(b,g,u,b.time/25)])
			u.route.clear()
			u.waypoint=0
			u.leg=0
			u.retry=0
			u.route_attempt=0
	for u in leaving:
		pay(b,g,u)
		g.lose(u)
		b.living.erase(u)
		b._remove_from_grids(u)
		if u.aerial or u.defence: b.air.air_units-=1
		b.air.active[u.team].erase(u)
		b.air.enemies[1-u.team].erase(u)
		b.air.defences[u.team].erase(u)
		b.air.shoulders[u.team].erase(u)
		u.ride=null
		u.rider=null
		u.seen=-1
		u.hp=0. # invalidate outstanding locks without inflicting casualties
	if not leaving.is_empty():
		if g.units.is_empty(): finish(g)
		else: b.Reinforcements.track_body(g,b.time)

static func budget(b,account:int) -> float:
	var hot:=mini(HORIZON,ceili(b.heat/.003))
	var heat_sum:float=hot*b.heat-.003*hot*(hot-1)*.5
	return b.money[account]+(180.*HORIZON+1080.*heat_sum)*b.income/300.

static func needed_here(b,g:Group) -> bool:
	var pin:=g.capture_position()
	if not pin.is_finite(): return false
	var i:int=b.sectors.objective(b.points,b.point_masks,pin)
	return i>=0 and (b.owner[i]!=g.team or b.presence[i]==3)

# Earliest review, not a commitment. Any paid wave or easing of the
# deficit can still clear the warning. Human-controlled groups never show it.
func warning(b,g:Group) -> int:
	if g.short_since<0 or g.disbanding or b.deathmatch or not b.pilot[g.team] or g.allied_ai: return -1
	if not g.replenish or g.retreat or not g.arrivals.is_empty() or g.funded_ratio()>=.5: return -1
	var tick:=maxi(g.short_since+GRACE,next_review[g.account])
	return maxi(0,ceili((tick-b.time)*b.DT))

# One treasury per commander, including LAN allies. Only a persistent,
# unaffordable deficit qualifies. No penalty for deliberately small rosters.
func review(b,account:int):
	if b.deathmatch or b.winner>=0: return
	# Skipping a strategy cycle (e.g. the player took control) breaks
	# the evidence of a sustained deficit, even if funds are low again.
	var missed:bool=b.time-last_review[account]>20
	last_review[account]=b.time
	var due:=0
	var deployed:=0
	var candidates:Array[Group]=[]
	for g in b.groups:
		if not g.alive or g.account!=account or g.disbanding or g.size==0: continue
		if missed: g.short_since=-1
		if fighting(g): deployed+=1
		if g.replenish: due+=b.Reinforcements.debt(b,g)
		if g.retreat or not g.replenish or g.funded_ratio()>=.5 or g.vacancies.is_empty() or not g.arrivals.is_empty() or g.staged or g.units.any(func(u):return not u.joined):
			g.short_since=-1
			continue
		candidates.append(g)
	var gap:=due-budget(b,account)
	var best:=0.
	var selected:Group
	for g in candidates:
		var debt:int=b.Reinforcements.debt(b,g)
		if gap<maxf(1.,debt*.25) or (deployed<=1 and fighting(g)) or needed_here(b,g):
			g.short_since=-1
			continue
		if g.short_since<0: g.short_since=b.time
		if b.time-g.short_since<GRACE: continue
		var score:=minf(gap,debt)*(1.-g.funded_ratio())*(1.35-.35*g.priority)
		if score>best:
			selected=g
			best=score
	if selected and b.time>=next_review[account] and start(b,selected):
		decisions[account]+=1
		next_review[account]=b.time+COOLDOWN

static func fighting(g:Group) -> bool:
	for u in g.units:
		if u.hp>0 and u.role<4 and not u.defence and not u.aerial: return true
	return false
