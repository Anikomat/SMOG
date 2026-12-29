extends SceneTree
# Seed-paired episodic policy search. Both runs use Battle.step at 5 Hz.
# Only logistics ranks and concurrent rotations can be learned.
const Battle=preload("res://sim/battle.gd")
const Policy=preload("res://tests/rotation_baseline.gd")
const OUT="res://../work/migration/"
var rng:=RandomNumberGenerator.new()
var episodes:=0
var terrain:={}
var generations:=10
var trace:=[]

func arena():
	var grid:=PackedByteArray()
	grid.resize(30*30)
	var h:=PackedInt32Array()
	h.resize(grid.size())
	terrain={"extent":240,"grid":grid,"elevation":h,"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],
		"points":[[120,55,-1],[120,120,-1],[120,185,-1]]}

func run_episode(weights:PackedFloat32Array,seed_id:int,stress:="normal") -> Dictionary:
	episodes+=1
	var b:=Battle.new(seed_id,terrain)
	b.tactics=null # Freeze the original rotation benchmark.
	var rand:=RandomNumberGenerator.new()
	rand.seed=seed_id
	var control:=Policy.new()
	control.blue=weights
	b.rotation=control
	b.pilot=[false,false]
	b.income=.25
	b.money=[float(12+seed_id%62),45.]
	var g:=b.groups[0]
	var enemy:=b.groups[1]
	var kits:=[[0,6,0,1,2,7,5],[0,0,6,2,1,3,16],[6,7,0,0,2,1,17]]
	var kit:Array=kits[seed_id%3]
	g.size=kit.size()
	enemy.size=5
	g.org=rand.randf_range(.55,1.)
	for j in kit.size():
		var p:=Vector2(rand.randf_range(82,117),65+20*j)
		if j==6: p=Vector2(37+seed_id%39,120)
		var u:=b.spawn(g,kit[j],p)
		if j==6:
			u.cargo=rand.randf_range(45,150)
			continue
		u.ammo=rand.randf_range(3,88)
		var hits:=rand.randi_range(0,3)
		for k in hits:
			u.people.hit(b,u,rand.randf_range(14,23),p+Vector2(k-1,1)*3)
	for j in 5:
		b.spawn(enemy,[0,6,0,1,0][j],Vector2(167+seed_id%26,65+j*25))
	b.issue(enemy,Battle.ADVANCE,PackedVector2Array([Vector2(113,50),Vector2(113,185)]))
	b.issue(g,Battle.ADVANCE,PackedVector2Array([Vector2(117,62),Vector2(117,177)]))
	var useful:=0.0
	var strength:=0.0
	var occupancy:=0.0
	var t:=0
	var supply_cut:=0
	var truck=b.living[6]
	for tick in 250:
		# Exercise the real cut and recovery paths via map ownership. Never
		# change a policy's observations or any group's connection flags.
		if stress=="cut" and (tick==20 or tick==120):
			for gate in b.data.entries[0]:
				var cell:=b.front.cell(Vector2(gate[0],gate[1]))
				b.front.zones[cell]=2 if tick==20 else 0
		if stress=="truck" and tick==25 and truck.hp>0:
			var damage:Dictionary=b.data.units[2].weapons[0].duplicate()
			damage.damage=10000
			b.weapons.damage(b,truck,damage)
		b.step()
		if g.cut: supply_cut+=1
		if tick%5!=4: continue
		t+=1
		strength=0
		for u in g.units:
			var power:=u.people.effective(u)
			strength+=power
			if u.state==Policy.FRONT and u.model.k!=5 and u.pos.x>=78:
				useful+=power
		occupancy+=b.owner.count(0)
	# Shared reward: front-line availability, objective retention and net
	# fighting strength. No positive reward for starting service or spending.
	var score:float=useful/t*6.0+occupancy/t*2.0+strength*2.0+g.damage_dealt*.009-g.lost_value*.04-g.spent*.025-b.rotation.waiting_by_team[0]*.02
	score-=.25*g.tk_cost
	var row:={"reward":score,"rotations":b.rotation.returned_by_team[0],"cost":g.spent,"front":useful/t,"casualties":g.casualties}
	if stress!="normal":
		row.cut_ticks=supply_cut
		row.truck_lost=int(truck.hp<=0)
	return row

func verify_installed():
	var loaded:=Policy.linear_weights()
	if loaded.size()!=Policy.BASE.size():
		printerr("Missing installed policy")
		quit(1)
		return
	var report:={}
	for scenario in ["normal","truck","cut"]:
		var sums:=[{},{}]
		var deltas:=[]
		var wins:=0
		var ties:=0
		var count:=64 if scenario=="normal" else 32
		var start:=16300 if scenario=="normal" else 18100
		for seed_id in range(start,start+count):
			var ref:=run_episode(PackedFloat32Array(Policy.BASE),seed_id,scenario)
			var exp:=run_episode(loaded,seed_id,scenario)
			var diff:float=exp.reward-ref.reward
			deltas.append(diff)
			if absf(diff)<.00001: ties+=1
			elif diff>0: wins+=1
			for key in ref:
				sums[0][key]=sums[0].get(key,0.0)+float(ref[key])/count
				sums[1][key]=sums[1].get(key,0.0)+float(exp[key])/count
		report[scenario]={"first_seed":start,"pairs":count,"baseline":sums[0],"trained":sums[1],"higher":wins,"tied":ties,"lower":count-wins-ties,"deltas":deltas}
		print(scenario," ",sums[0]," vs ",sums[1]," higher/tied/lower ",wins,"/",ties,"/",count-wins-ties)
	save_result(OUT+"rotation_stress.json",report)
	quit(0)

func evaluate(w:PackedFloat32Array,start:int,n:int) -> Dictionary:
	var mean:={}
	for i in n:
		var row:=run_episode(w,start+i)
		for key in row: mean[key]=mean.get(key,0.0)+float(row[key])/n
	return mean

func save_result(path:String,result:Dictionary):
	var f:=FileAccess.open(path,FileAccess.WRITE)
	f.store_string(JSON.stringify(result,"  "))
	f.close()

func _init():
	rng.seed=11062
	arena()
	if "--verify" in OS.get_cmdline_user_args():
		verify_installed()
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--generations="): generations=clampi(int(arg.get_slice("=",1)),1,100)
	var base:=PackedFloat32Array(Policy.BASE)
	var winner:=base.duplicate()
	var finalists:=[]
	for gen in generations:
		var start:=2040+gen*10
		var champion:=winner.duplicate()
		var best:float=evaluate(winner,start,10).reward
		var before:=best
		for j in 6:
			var candidate:=winner.duplicate()
			for k in candidate.size():
				candidate[k]+=rng.randfn(0,.20 if k<7 else .09)
			for k in 4: candidate[k]=maxf(.1,candidate[k])
			candidate[4]=minf(0,candidate[4])
			var score:float=evaluate(candidate,start,10).reward
			if score>best:
				best=score
				champion=candidate
		winner=champion
		if gen%2==1 or gen==generations-1:
			finalists.append([gen+1,winner.duplicate()])
		trace.append([gen+1,start,before,best])
		save_result(OUT+"rotation_checkpoint.json",{"version":1,"episodes":episodes,"weights":Array(winner),"training":trace})
		print("generation ",gen+1," episodes ",episodes," reward ",before," -> ",best)
	# Select checkpoints on a fixed development set, never on the test set.
	var development:=[]
	var best_dev:=-INF
	var chosen:=0
	for entry in finalists:
		var dev:=evaluate(entry[1],7300,20)
		development.append([entry[0],dev.reward])
		if dev.reward>best_dev:
			winner=entry[1]
			chosen=entry[0]
			best_dev=dev.reward
		print("development ",entry[0]," mean ",dev.reward)
	var baseline:=evaluate(base,16300,64)
	var heldout:=evaluate(winner,16300,64)
	var report:={"version":1,"opponent":"rules","episodes":episodes,"weights":Array(winner),"training":trace,"development":development,"selected_generation":chosen,"validation_seeds":[16300,16363],"baseline":baseline,"heldout":heldout}
	save_result(OUT+"rotation_report.json",report)
	print("validation ",baseline," vs ",heldout," episodes ",episodes)
	quit(0)
