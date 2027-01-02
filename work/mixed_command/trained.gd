extends "participation.gd"
## Optional diagnostic. Count actual policy calls without modifying a
## score or injecting any random choices into normal AI matches.
class Counter extends "res://sim/infantry_policy.gd":
	var orders:=0
	var kept:=0
	var posts:=0
	var accepted:=0
	var lanes:=0

	func stay(group:int,x:PackedFloat32Array) -> bool:
		var decision:=super.stay(group,x)
		orders+=1
		kept+=int(decision)
		return decision

	func post(group:int,x:PackedFloat32Array) -> float:
		var score:=super.post(group,x)
		posts+=1
		accepted+=int(score>=0.)
		return score

	func entry(x:PackedFloat32Array) -> float:
		lanes+=1
		return super.entry(x)

class FieldCounter extends "res://sim/field_policy.gd":
	var choices:={"gate":[0,0],"mission":[0,0],"window":[0,0]}
	func select(b,head:String,group:int,team:int,ids:Array,rows:Array,prior:PackedFloat32Array) -> int:
		var pick:=super.select(b,head,group,team,ids,rows,prior)
		choices[head][0]+=1
		choices[head][1]+=int(pick!=0)
		return pick

var report:Counter
var opening:FieldCounter

func configure(b):
	report=Counter.new()
	opening=FieldCounter.new()
	if report.weights.is_empty() or opening.weights.is_empty():
		push_error("The trained infantry policy did not load")
		quit(1)
	b.infantry=report
	b.field_policy=opening

func run_match(key:String,config:Dictionary,seed_id:int,limit:int,cut:int):
	super.run_match(key,config,seed_id,limit,cut)
	print("FIELD_CALLS ",key," ",seed_id," ",JSON.stringify(opening.choices))
	print("CALLS ",key," ",seed_id," ",[report.orders,report.kept,report.posts,report.accepted,report.lanes])
