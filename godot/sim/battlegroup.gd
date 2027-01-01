extends RefCounted
# A group owns the roster and its orders even with no live field units.
# One roster slot per vehicle or infantry squad, including pending replacements.
const LIMIT:=24
const Air=preload("res://sim/air_catalog.gd")
const Squad=preload("res://sim/squad.gd")
enum Priority { LOW, NORMAL, HIGH }
const Policy=preload("res://sim/group_policy.gd")
enum Density { TIGHT, NORMAL, LOOSE }
var density:=Density.NORMAL
enum Tempo { CAREFUL, TOGETHER, PRESSURE }
var priority:=Priority.NORMAL
var tempo:=Tempo.TOGETHER
var pending:=[]
var last_fill:=-1
var staged:=0
var wave_started:=-1
var release_until:=-1
var gathering:=false
var waves:=0
var wave_size:=0
var last_wave:=-1
var next_wave:=-1

var sweep:=0
var objective:=-1
var plan_type:=-1
var plan_order:=-1
var plan_due:=0
var plan_screen:=Vector2.INF
var plan_via:=Vector2.INF
var order_id:=0
var issued_at:=-1
var shelter_id:=-1
var shelter_squad:=-1
var settled_since:=-1
var spent:=0.0
var casualties:=0
var damage_dealt:=0.0
var tk_cost:=0.0
var lost_value:=0.0
var changes:=[]
var lost:=0.0
var restored:=0.0

func record(tick:int,loss:float,gain:float):
	if loss<=0 and gain<=0: return
	if changes.is_empty() or changes[-1].x!=tick:
		changes.append(Vector3(tick,0,0))
	changes[-1]+=Vector3(0,loss,gain)
	lost+=loss
	restored+=gain

func prune(start:int):
	while not changes.is_empty() and changes[0].x<=start:
		var v:Vector3=changes.pop_front()
		lost=maxf(0,lost-v.y)
		restored=maxf(0,restored-v.z)

var id: int
var team: int
# Team controls allegiance and sight. Each commander pays for their own group.
var allied_ai:=false
var account:int:
	get: return team+2 if allied_ai else team
var label: String
var units: Array[Squad] = []
# One cached connectivity result per group. Store indices, never owners.
var body_points:=PackedVector2Array()
var body_flags:=PackedByteArray()
var body_origin:=Vector2.INF
var body_rows:=PackedInt32Array()
var body_changed:=true
# The depot owns the same paid trucks while they are outside the map.
# Only units participate in capture, formations, service and elimination.
var parked:Array[Squad]=[]
var next_truck_release:=0

var entry: Vector2
var center: Vector2
var mode := 0
# Explicit player stop, distinct from an idle rally after a withdrawal.
var halted:=false
var line := PackedVector2Array()
var size := 0
var path := Curve2D.new()
var retreat := false
# A return for demobilization has no tactical timeout or queued follow-up.
var disbanding:=false
var refund_total:=0
var short_since:=-1
var prior_feed:=false
var prior_replenish:=false
var last_loss:=-10000
var fallback_at:=-1
var fallback_from:=Vector2.ZERO
var guards:={}
var relieved:=false

func covering(u:Squad) -> bool:
	return retreat and guards.has(u.id)

var next_gun := 0
var supporting := true
var cut := false
var isolation:=0.
var replenish := true
var feed := true
var car_lift:=true
# A nearby transport came under fire. Store the friendly position only.
var lift_risk:=Vector2.INF
var lift_risk_until:=-1
var car_risk:=Vector2.INF
var car_risk_at:=-1000
var car_risk_order:=-1

func risky_pickup(p:Vector2,now:int) -> bool:
	return now<=lift_risk_until and p.distance_squared_to(lift_risk)<95.*95.

# Losing sight of a gun after the lead vehicle is hit cannot make the
# same patch safe for an unarmoured car. Do not track the shooter.
func exposed_car(p:Vector2,now:int) -> bool:
	return risky_pickup(p,now) or (car_risk_order==order_id and now-car_risk_at<=750 and p.distance_squared_to(car_risk)<110.*110.)

# If a friendly vehicle has since crossed the point and proceeded without
# taking fire, soft lifts can resume behind it. Never wait for an absent
# escort and never ask whether an unobserved opponent is still alive.
func review_road(now:int):
	if car_risk_order!=order_id or now-car_risk_at<35 or now-car_risk_at>750 or line.is_empty(): return
	var axis:=car_risk.direction_to((line[0]+line[-1])*.5)
	for u in units:
		if u.role not in [1,2,3] or u.aerial or u.defence or u.hp<=0. or u.state or u.staging: continue
		if now-maxi(u.incoming,u.last_hit)<35: continue
		var step:=u.pos-car_risk
		if step.dot(axis)>24. and absf(step.cross(axis))<85.:
			car_risk_order=-1
			return

var stock:=0.
var stock_limit:=0.
var deliveries:=[]
var supply_cursor:=0
var columns := 3
const Spearhead=preload("res://sim/spearhead.gd")
var spear:Spearhead
var roster := []
var history := []
var alive := true

# Unoccupied slots are either unpaid (vacancies) or paid (arrivals).
# Only an explicit reduction can compact their indices.
class Slot:
	var index:int
	var sku:int
	var replacement:bool
	var paid:=0
	func _init(at:int,model:int,refill:bool):
		index=at
		sku=model
		replacement=refill

var arrivals:Array[Slot]=[]
var vacancies:Array[Slot]=[]
# A reduction of fielded strength waits for the next loss of that exact SKU.
var retiring:Dictionary={}

func restore_slot(sku:int) -> bool:
	if not retiring.has(sku): return false
	retiring[sku]-=1
	if retiring[sku]==0: retiring.erase(sku)
	return true

func drop_slot(index:int):
	# Frontage and roster indices may differ after replacements entered
	# out of order. Move the displaced frontage to the free matching slot.
	for u in units+parked:
		if u.slot==index:
			u.slot=open_slot(roster[index])
			break
	roster.remove_at(index)
	size=roster.size()
	for ticket in arrivals+vacancies:
		if ticket.index>index: ticket.index-=1
	for u in units+parked:
		if u.roster_slot>index: u.roster_slot-=1
		if u.slot>index: u.slot-=1
	body_changed=true
	plan_due=0

# Read-only SKU projections for drills and reporting. Runtime systems use
# the tickets directly, so they never need to renumber an unrelated queue.
var queue:Array:
	get: return arrivals.map(func(ticket): return ticket.sku)
var losses:Array:
	get: return vacancies.map(func(ticket): return ticket.sku)

func expand(models:Array):
	for model in models:
		arrivals.append(Slot.new(roster.size(),model,false))
		roster.append(int(model))
	size=roster.size()

func fund(index:int):
	assert(index>=0 and index<vacancies.size())
	arrivals.append(vacancies.pop_at(index))

func fresh_count() -> int:
	var count:=0
	for ticket in arrivals:
		if not ticket.replacement: count+=1
	return count

func admit(u:Squad,tick:int,arrival:Slot=null):
	assert(u.group==id and u.team==team)
	body_changed=true
	if arrival:
		assert(arrivals.front()==arrival and arrival.sku==u.model.sku)
		arrivals.pop_front()
		u.joined=false
		u.in_body=false
		if arrival.replacement: record(tick,0,1)
	units.append(u)

func lose(u:Squad):
	assert(u.group==id and units.has(u))
	body_changed=true
	guards.erase(u.id)
	units.erase(u)
	if disbanding:
		if u.roster_slot>=0: drop_slot(u.roster_slot)
		else: size=units.size()+parked.size()
	elif u.roster_slot>=0 and restore_slot(u.model.sku):
		drop_slot(u.roster_slot)
	else:
		vacancies.append(Slot.new(u.roster_slot,u.model.sku,true))

enum Strength { EMPTY, INBOUND, FIELD }
# Each ticket and its successor occupy the same roster slot.
# Never index by the temporary position in the firing line.
func strength_slots() -> PackedByteArray:
	var slots:=PackedByteArray()
	slots.resize(size)
	for ticket in arrivals:
		if ticket.index>=0 and ticket.index<size: slots[ticket.index]=Strength.INBOUND
	for u in parked:
		if u.roster_slot>=0 and u.roster_slot<size:
			slots[u.roster_slot]=Strength.FIELD if u.joined else Strength.INBOUND
	for u in units:
		if u.hp<=0 or u.roster_slot<0 or u.roster_slot>=size: continue
		slots[u.roster_slot]=Strength.FIELD if u.joined else Strength.INBOUND
	return slots

# Funded slots include en-route replacements and parked trucks. In contrast
# joined_ratio measures the currently assembled force for tactical decisions.
func funded_ratio() -> float:
	if size<=0: return 0.
	return clampf(1.-float(vacancies.size())/size,0.,1.)

func readiness_factor() -> float:
	return .5+minf(.5,funded_ratio())

func joined_ratio() -> float:
	var count:=0
	for u in parked:
		if u.joined: count+=1
	for u in units:
		if u.joined and u.hp>0: count+=1
	return float(count)/maxi(1,maxi(size,units.size()+parked.size()))

# Preserve the original frontage policy even when two identical models
# are funded in reverse slot order. A direct exercise spawn has no ticket.
func open_slot(model:int,nominal:=false) -> int:
	var busy:=PackedByteArray()
	busy.resize(roster.size())
	if nominal:
		for ticket in arrivals+vacancies:
			if ticket.index>=0 and ticket.index<busy.size(): busy[ticket.index]=1
	for v in parked:
		var index:=v.roster_slot if nominal else v.slot
		if index>=0 and index<busy.size(): busy[index]=1
	for v in units:
		var index:=v.roster_slot if nominal else v.slot
		if index>=0 and index<busy.size(): busy[index]=1
	for i in roster.size():
		if not busy[i] and roster[i]==model: return i
	return -1

static func echelon(m:Dictionary) -> bool:
	return m.k>=4 or m.id in Air.GROUND

func position_in_rank(models:Array,u:Squad,index:int) -> Vector2i:
	var support:=echelon(u.model)
	var n:=0
	var before:=0
	if u.slot>=0 and u.slot<roster.size():
		for i in roster.size():
			if echelon(models[roster[i]])!=support: continue
			if i<u.slot: before+=1
			n+=1
	else:
		# Hand-built exercises may spawn without purchasing a roster.
		for i in units.size():
			if echelon(units[i].model)!=support: continue
			if i<index: before+=1
			n+=1
	return Vector2i(before,maxi(1,n))

func remember(mode_id:int,route:PackedVector2Array):
	if history.size()>=16: history.pop_front()
	history.append([mode_id,route.duplicate(),spear,halted])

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

# Select once per query in world space. Only a live combat element in
# the current body can carry the badge for capture. Green slots alone do
# not make stragglers eligible. This is read-only for threaded projections.
func badge_unit() -> Squad:
	var candidates:Array[Squad]=[]
	var points:=PackedVector2Array()
	var rows:=PackedInt32Array()
	var course:=Vector2.ZERO
	var motion:=Vector2.ZERO
	for u in units:
		if not u.in_body or u.hp<=0 or u.staging or u.embarked() or u.state!=0: continue
		if u.role>=4 or u.aerial or u.defence or covering(u): continue
		var p:=u.badge_position()
		if not p.is_finite(): continue
		rows.append(points.size())
		points.append(p)
		candidates.append(u)
		motion+=u.pos-u.prev
		if u.leg<u.goals.size(): course+=u.pos.direction_to(u.goals[u.leg])
	if candidates.is_empty(): return null
	if retreat: course=(line[-1] if not line.is_empty() else entry)-center
	if course.is_zero_approx(): course=motion
	return candidates[badge_row(points,rows,course)]

func capture_position() -> Vector2:
	if not alive or retreat: return Vector2.INF
	var bearer:=badge_unit()
	return bearer.badge_position() if bearer else Vector2.INF
