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
var queue: Array = []
var entry: Vector2
var center: Vector2
var mode := 0
var line := PackedVector2Array()
var size := 0
var path := Curve2D.new()
var org := 1.0
var retreat := false
var next_gun := 0
var supporting := true
var cut := false
var isolation:=0.
var replenish := true
var feed := true
var losses := []
var replacements:=[]
var columns := 3
var roster := []
var maximum := 0
var history := []
var alive := true

# A replacement takes the free slot of the original SKU. Other squads
# keep their frontage even if the order of arrival changes.
func take_slot(model:int) -> int:
	var busy:=PackedByteArray()
	busy.resize(roster.size())
	for v in units:
		if v.slot>=0 and v.slot<busy.size(): busy[v.slot]=1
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
	history.append([mode_id,route.duplicate()])
