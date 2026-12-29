extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Rewards=preload("res://tests/role_ledger.gd")
const Neural=preload("res://sim/neural_policy.gd")
const Baseline=preload("res://tests/rotation_baseline.gd")
var brain:=Neural.new()
var linear:=PackedFloat32Array()
var terrain:={}
var mode:=""
var data:=[]

func play(seed_id:int,policy:String) -> Dictionary:
	var b:=Battle.new(seed_id,terrain)
	b.tactics=null # Freeze the original rotation benchmark.
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id*203
	b.pilot=[false,false]
	b.money=[float(18+seed_id%90),46.]
	b.income=.25
	var g:=b.groups[0]
	var red:=b.groups[1]
	var quiet:=seed_id%4==0
	var control:=Baseline.new()
	if policy=="linear": control.blue=linear
	elif policy=="rules": control.blue=PackedFloat32Array(Baseline.BASE)
	b.rotation=control
	b.rotation.net=brain
	b.rotation.available=true
	brain.rng.seed=seed_id+731
	brain.samples.clear()
	brain.calls=0
	var pool:=[[0,6,7],[1,8,9],[2,10,11],[3,12,13],[4,14,15],[5,16,17]]
	g.size=8
	g.org=rng.randf_range(.6,1)
	red.size=6
	for j in g.size:
		var k:int=j if j<6 else j-6
		var model:int=pool[k][rng.randi_range(0,2)]
		var p:=Vector2(rng.randf_range(85,117),42+(j*27)%171)
		if k==4: p=Vector2(32,69)
		if k==5: p=Vector2(rng.randf_range(33,72),130)
		if k==3: p.x=124
		if quiet: p=Vector2(52+j%3*12,90+j*9)
		var u:=b.spawn(g,model,p)
		if k==5:
			u.cargo=u.model.cargo*rng.randf_range(.06,.7)
		else: u.ammo=rng.randf_range(4,80)
		for hit in rng.randi_range(0,2):
			u.people.hit(b,u,rng.randf_range(13,25),p+Vector2(hit*3,1))
	var meter:=Rewards.new()
	b.monitor=meter
	var front:=0.0
	var samples:=0
	var start:=90 if quiet else 0
	for tick in 180+start:
		if tick==start:
			for j in red.size:
				b.spawn(red,[0,6,0,2,1,7][j],Vector2(rng.randf_range(178,213),49+j*26))
			b.issue(red,Battle.ADVANCE,PackedVector2Array([Vector2(115,40),Vector2(115,190)]))
			b.issue(g,Battle.ADVANCE,PackedVector2Array([Vector2(119,40),Vector2(119,190)]))
		if seed_id%7==1 and tick in [35,80]:
			for gate in b.data.entries[0]:
				b.front.zones[b.front.cell(Vector2(gate[0],gate[1]))]=2 if tick==35 else 0
		b.step()
		if tick%5==4:
			meter.measure(b,g)
			if tick<start: continue
			for u in g.units:
				if u.state==0 and u.model.k<4 and u.pos.x>78: front+=u.people.effective(u)
			samples+=1
	if brain.collecting: data.append_array(meter.returns_for(brain.samples))
	var by_role:=[]
	for k in 6: by_role.append(meter.totals[k]/maxi(1,meter.steps[k]))
	return {"seed":seed_id,"policy":policy,"calls":brain.calls,"score":meter.shared.reduce(func(a,x):return a+x,0.0),
		"roles":by_role,"front":front/samples,"casualties":g.casualties,"cost":g.spent,"returns":b.rotation.returned_by_team[0],
		"ammo":meter.delivered,"repair":meter.repaired,"assists":meter.assisted,"shell":meter.shell_damage}

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=5 or not brain.load_model(args[0]):
		printerr("Expected model, output, first seed, count, train/eval")
		quit(1)
		return
	var grid:=PackedByteArray()
	grid.resize(900)
	var h:=PackedInt32Array()
	h.resize(900)
	terrain={"extent":240,"grid":grid,"elevation":h,"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],
		"points":[[120,55,-1],[120,120,-1],[120,185,-1]]}
	mode=args[4]
	if mode=="eval":
		linear=Baseline.linear_weights()
		if linear.is_empty():
			printerr("Missing linear baseline")
			quit(1)
			return
	brain.collecting=mode=="train"
	var rows:=[]
	for i in int(args[3]):
		for policy in (["net"] if mode!="eval" else ["rules","linear","net"]):
			rows.append(play(int(args[2])+i,policy))
	var f:=FileAccess.open(args[1],FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows":rows,"data":data}, "",false,true))
	f.close()
	quit()
