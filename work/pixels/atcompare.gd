extends SceneTree
# Inspect the real candidates from the three recorded exercises. This
# observer lives only in the test process. It never supplies an action.
const B=preload("res://sim/battle.gd")
const Drill=preload("res://sim/position_exercise.gd")
const Policy=preload("res://sim/fire_position.gd")

class Observer extends Policy:
	var unit
	var details:={}
	var observe:=false
	var origin:=Vector2.ZERO
	var selected:=-1

	func plan(b,g,u:Squad,contact:bool,focus:Vector2):
		observe=u==unit and details.is_empty()
		super.plan(b,g,u,contact,focus)
		observe=false

	func select(brain,choices:Array,kind:int) -> int:
		var index:=super.select(brain,choices,kind)
		if not observe or index<0: return index
		var records:=[]
		for j in choices.size():
			var x:PackedFloat32Array=choices[j][2]
			var stop:bool=choices[j][1]
			var score:=predict(brain,x)
			var gate:=margin[kind if stop else kind+3]
			records.append({"raw":score,"threshold":gate,"value":score-gate,"stop":stop,
				"features":Array(x),"x":choices[j][0].x,"y":choices[j][0].y})
		details={"selected":index,"options":records}
		selected=index
		return index

	func commit(b,u:Squad,v:Squad,op:Vector3i,choice:Array):
		if observe and selected>=0:
			var w:Dictionary=u.model.weapons[op.y]
			origin=u.pos if op.x<0 else u.people.pos[op.x]
			details.merge({"tick":b.time,"origin":[origin.x,origin.y],"member":op.x,"slot":op.y,
				"model":u.model.name,"weapon":w.name,"mount":B.Stability.NAME[w.mount]})
		super.commit(b,u,v,op,choice)

var tracking
var slot:=0
var seat:=-1
var clock0:=0
var rounds:=[]
var failures:=0

func shot(b,u,_target,i:int,j:int,retained:float,chance:float,hit:bool):
	if u!=tracking or j!=seat or i!=slot: return
	rounds.append([b.time-clock0,snappedf(retained,.0001),snappedf(chance,.0001),hit])

func run(case:Dictionary,on:bool) -> Dictionary:
	var b:=B.new(74219)
	var ai:=Observer.new()
	b.tactics.positions=ai
	Drill.setup(b,int(case.start)-1,Vector2(case.origin[0],case.origin[1]))
	clock0=b.time
	rounds=[]
	tracking=null
	for u in b.groups[0].units:
		if u.id==int(case.unit): tracking=u
	if not tracking:
		failures+=1
		return {}
	ai.unit=tracking
	seat=0 if tracking.people.foot else -1
	slot=int(case.slot)
	var start:Vector2=tracking.pos if seat<0 else tracking.people.pos[seat]
	ai.enabled[0]=on
	b.weapons.recorder=self
	var marks:=[]
	var path:=[]
	for t in 17:
		b.step()
		var site=tracking.fire_site
		if site: marks.append([b.time,site.member,site.slot,site.stop,site.arrived])
		var p:Vector2=tracking.pos if seat<0 else tracking.people.pos[seat]
		path.append([b.time,snappedf(p.x,.01),snappedf(p.y,.01),tracking.hp])
	b.weapons.recorder=null
	if rounds.is_empty() or on==marks.is_empty() or on==ai.details.is_empty():
		failures+=1
	if on and not ai.details.is_empty():
		var choice:int=ai.details.selected
		if ai.details.options[choice].value<=0. or ai.details.tick!=case.start: failures+=1
		for row in ai.details.options:
			if row.value>ai.details.options[choice].value: failures+=1
		if ai.details.slot!=slot or ai.details.member!=seat: failures+=1
		if ai.details.options[choice].stop!=(case.key!=2): failures+=1
	return {"start":[start.x,start.y],"marks":marks,"samples":path,"shots":rounds,"decision":ai.details}

func _init():
	var results:=[]
	for case in JSON.parse_string(FileAccess.get_file_as_string("res://../work/pixels/atcases.json")):
		failures=0
		var off:=run(case,false)
		var on:=run(case,true)
		if not failures: print("VALID ",JSON.stringify([case,off.shots,on.shots,on.marks.size()]))
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		var f:=FileAccess.open(args[0],FileAccess.WRITE)
		f.store_string(JSON.stringify({"pairs":results,"features":Policy.FEATURES}))
		f.close()
	print("DECISIONS ",results.size()," comparisons ",failures," failures")
	quit(int(failures>0))
