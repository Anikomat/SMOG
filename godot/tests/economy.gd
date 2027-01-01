extends SceneTree
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const Econ=Battle.Airspace.Director.Economy
const F=Battle.Deployment.Formation
const Era=Battle.Eras
const C=Battle.Catalog
var errors:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if ok: return
	errors+=1
	printerr("FAIL ",what)

func fixed(value:float) -> PackedFloat32Array:
	var w:=PackedFloat32Array()
	w.resize(Econ.SIZE)
	for i in 8: w[404+9*i+8]=value
	return w

func _init():
	var wallet:=Econ.new()
	var cfg:={"schema":Econ.SCHEMA,"label":"test","shape":Econ.WIDTHS,"weights":Array(fixed(0.))}
	check(wallet.install(cfg) and wallet.available,"accept exact shape")
	cfg.weights[14]=NAN
	check(not wallet.install(cfg) and wallet.policy[0][14]==0.,"invalid cannot overwrite")
	cfg.weights.pop_back()
	check(not wallet.install(cfg),"reject short vector")
	check(Econ.infer(fixed(1.),PackedFloat32Array(Array(range(24))))[0]>.75,"decode independent output heads")
	var sim:=Session.new()
	var b:=sim._battle
	var brain:=b.economy
	var loaded:=brain.available
	if "--release" in OS.get_cmdline_user_args():
		var active=JSON.parse_string(FileAccess.get_file_as_string(Battle.Airspace.Director.PATH))
		check(loaded and Econ.valid(active.get("economy",{})) and brain.checkpoint==active.economy.label and brain.policy[0]==PackedFloat32Array(active.economy.weights),"game loads approved economic policy")
		check(brain.policy[0]==brain.policy[1] and brain.policy[1].size()==Econ.SIZE,"same weights on both sides")
	b.pilot=[true,false]
	var before:=brain.observe(b,0)
	b.money[1]=987654.
	var stealth:=b.spawn(b.groups[1],Era.sku(2,2),Vector2(1260,300))
	var jet_id:=b.air.buy(b,1,C.STRIKER,false,2)
	check(brain.observe(b,0)==before,"no hidden roster or funds")
	check(jet_id>=0 and b.air.crews[1][0].alive()==C.FORMATION,"enemy has a hidden flight")
	stealth.seen=20
	var threat:=brain.observe(b,0)
	check(threat[19]>0. and threat!=before,"observed heavy armour affects decisions")
	if loaded:
		var soft:=Econ.infer(brain.policy[0],before)
		var hard:=Econ.infer(brain.policy[0],threat)
		check(soft!=hard,"active network responds to information")
		b.money[0]=250.
		check(Econ.infer(brain.policy[0],brain.observe(b,0))!=hard,"active network responds to cash")
	b.money[0]=2160.
	var costs:=[]
	var plans:=[]
	for value in [-2.,2.]:
		brain.policy[0]=fixed(value)
		brain.decide(b,0)
		var ids:=[0,0,7,1,2,10,18,19,20,5]
		brain.equip(b,0,ids,2500,0)
		costs.append(b.cost(ids))
		plans.append(brain.current(b,0).duplicate(true))
		var min_cost:=b.cost(brain.cheapest(ids))
		for budget in range(min_cost,1200,13):
			brain.equip(b,0,ids,budget,2)
			check(b.cost(ids)<=budget,"land allocation cannot overspend")
	check(costs[1]>costs[0] and plans[1].air>plans[0].air and plans[1].service>plans[0].service,"real ticket and allocation changes")
	check(brain.hold(0,200,180,40) and brain.hold(0,200,180,40) and not brain.hold(0,200,180,40),"savings have a hard deadline")
	check(not brain.hold(0,200,180,0),"no plan strands a side with no army")
	b.pilot[0]=false
	check(brain.current(b,0).is_empty() and b.air.director.reserve(b,0)==0,"manual override releases funds")
	var g:=b.groups[0]
	for sku in [Era.sku(11,2),Era.sku(0,0)]: g.vacancies.append(g.Slot.new(g.vacancies.size(),sku,true))
	b.money[0]=30.
	check(brain.replacement(b,g)==0,"manual group keeps FIFO")
	b.pilot[0]=true
	brain.decide(b,0)
	check(brain.replacement(b,g)==1,"find an affordable replacement")
	var test:=Battle.new()
	test.pilot=[true,false]
	test.economy.policy[0]=fixed(-2.)
	test.deployment[0].formation.prepare(test)
	var cheapest:int=test.deployment[0].formation.min_price
	test.money[0]=float(cheapest)
	test.strategy(0)
	check(test.groups[0].queue.size()==F.SIZE and test.money[0]==0 and cheapest<test.cost(F.pack(test.data,0,Era.MID)),"buy an early pack at its real price")
	test.pilot[0]=false
	var initial:float=test.money[0]
	test.strategy(0)
	check(test.economy.current(test,0).is_empty() and test.money[0]==initial,"no speculative borrowing")
	if loaded:
		var normal:=Session.new()
		normal._apply(["pilot",true])
		for i in 110: normal._battle.step()
		var m:=normal._battle
		check(m.economy.calls[0]==6 and m.economy.calls[1]==6,"time sliced for both sides")
		check(m.economy.plans[0].outputs!=m.economy.plans[1].outputs or m.economy.observations[0]==m.economy.observations[1],"state-sensitive plans")
		check(m.air.stats[0].bought>0 and m.air.stats[1].bought>0,"actual purchases")
		normal._apply(["order",[0],Battle.MOVE,PackedVector2Array([Vector2(360,400)])])
		check(not m.pilot[0] and m.economy.current(m,0).is_empty(),"land order restores player treasury")
	print("ECONOMY checks ",checks," errors ",errors," loaded ",loaded," early pack ",cheapest," price range ",costs)
	quit(int(errors>0))
