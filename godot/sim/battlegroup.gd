extends RefCounted
# A group owns the roster and its orders even with no live field units.
const Air=preload("res://sim/air_catalog.gd")
const Squad=preload("res://sim/squad.gd")
enum Priority { LOW, NORMAL, HIGH }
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
var order_id:=0
var issued_at:=-1
var shelter_id:=-1
var shelter_squad:=-1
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
var label: String
var units: Array[Squad] = []

var entry: Vector2
var center: Vector2
var mode := 0
var line := PackedVector2Array()
var size := 0
var path := Curve2D.new()
var org := 1.0
var retreat := false
var low_since:=-1
var besieged_since:=-1
var last_loss:=-10000
var rally:=false
var rearm_at:=-1
var fallback_at:=-1
var fallback_from:=Vector2.ZERO
var guards:={}
var relieved:=false

func covering(u:Squad) -> bool:
	return retreat and guards.has(u.id)

func absorb_loss(tick:int,loss:float):
	last_loss=tick
	# Damage to a handful of survivors must not rout their replacements.
	var strength:=maxi(units.size(),ceili(size*.6))
	org=maxf(0.,org-.82*loss/(maxf(maximum,80.)*maxi(1,strength)))

var next_gun := 0
var supporting := true
var cut := false
var isolation:=0.
var replenish := true
var feed := true
var columns := 3
const Spearhead=preload("res://sim/spearhead.gd")
var spear:Spearhead
var roster := []
var maximum := 0
var history := []
var alive := true

# The roster index is stable for the lifetime of this group. An unoccupied
# slot is either unpaid (vacancies) or paid (arrivals), never both.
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
	if arrival:
		assert(arrivals.front()==arrival and arrival.sku==u.model.sku)
		arrivals.pop_front()
		if arrival.replacement: record(tick,0,1)
	units.append(u)

func lose(u:Squad):
	assert(u.group==id and units.has(u))
	guards.erase(u.id)
	units.erase(u)
	vacancies.append(Slot.new(u.roster_slot,u.model.sku,true))

# Preserve the original frontage policy even when two identical models
# are funded in reverse slot order. A direct exercise spawn has no ticket.
func open_slot(model:int,nominal:=false) -> int:
	var busy:=PackedByteArray()
	busy.resize(roster.size())
	if nominal:
		for ticket in arrivals+vacancies:
			if ticket.index>=0 and ticket.index<busy.size(): busy[ticket.index]=1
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
	history.append([mode_id,route.duplicate(),spear])
