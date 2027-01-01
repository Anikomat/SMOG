extends SceneTree
const Main=preload("res://view/main.gd")
const Battle=Main.Battle
const F=Battle.Deployment.Formation
const Arenas=preload("res://tests/arenas.gd")
var checks:=0
var failures:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func field()->Battle:
	return Battle.new(41,Arenas.arena(41,1))

func test_limits():
	var b:=field()
	var a=b.deployment[0]
	check(a!=null and a==b.deployment[1],"shared policy")
	if not a: return
	check(not Battle.Deployment.new().load_model(Battle.Tactics.Commander.PATH),"reject mission checkpoint")
	var g=b.groups[0]
	a.formation.prepare(b)
	var minimum:int=a.formation.min_price
	b.money[0]=minimum-1.
	b.strategy(0)
	check(b.money[0]==minimum-1. and g.size==0 and a.purchases[0]==0,"unaffordable")
	b.money[0]=minimum
	b.front.linked[0].fill(0)
	b.strategy(0)
	check(g.size==0 and b.money[0]==minimum,"encircled gates blocked")
	var p:=Vector2(0,320)
	b.front.linked[0][b.front.cell(p)]=1
	b.strategy(0)
	check(b.money[0]==0. and g.size==F.SIZE and g.entry==p and g.queue.size()==F.SIZE,"exact affordable route")
	check(g.queue==a.formation.base[a.formation.prices.find(minimum)],"cheapest legal composition")
	b.money[0]=260.
	for i in 2: g.vacancies.append(g.Slot.new(i,11,true))
	b.strategy(0)
	check(b.money[0]==260. and a.purchases[0]==1,"losses funded before purchases")
	g.vacancies.clear()
	b.money[0]=20000.
	for step in 15: b.strategy(0)
	check(a.purchases[0]>10,"multiple groups without army cap")
	check(b.money[0]==20000.+minimum-a.spend[0],"all purchases charged")
	check(a.dispatch.samples.is_empty() and a.mix.samples.is_empty(),"no live training trace")
	for head in [a.dispatch,a.formation]:
		check(head.calls[0]>0 and head.calls[1]==0,"no red decisions in blue-only probe")

func test_information():
	var a:=field()
	var b:=field()
	if not a.deployment[0]: return
	for i in 15:
		var u:=b.spawn(b.groups[1],2,Vector2(45,68+i))
		u.seen=-1
	b.money[1]=15000.
	a.strategy(0)
	b.strategy(0)
	check(a.groups[0].entry==b.groups[0].entry and a.groups[0].roster==b.groups[0].roster,"no hidden armour or enemy balance leak")
	var session=Main.Session.new(Arenas.arena(12,0))
	var live=session._battle
	for i in 25: live.step()
	check(live.groups[0].size==0 and live.deployment[0].purchases[0]==0 and live.deployment[1].purchases[1]>0,"manual blue remains empty")
	session._apply(["pilot",true])
	for i in 25: live.step()
	check(live.deployment[0].purchases[0]>0,"autopilot recruits")
	session._apply(["order",[0],Battle.MOVE,PackedVector2Array([Vector2(160,130)])])
	var before:int=live.deployment[0].purchases[0]
	for i in 45: live.step()
	check(not live.pilot[0] and live.deployment[0].purchases[0]==before,"hand control back")

func test_map(index:int):
	var map:Dictionary={}
	if index>=0: map=JSON.parse_string(FileAccess.get_file_as_string(Main.winter_folder(index)+"/map.json"))
	var b:=Battle.new(74219,map)
	b.pilot=[true,true]
	var a=b.deployment[0]
	if not a: return
	a.log_actions=true
	for tick in 600: b.step()
	for side in 2:
		check(a.purchases[side]>=2 and a.formation.calls[side]==a.purchases[side],"new formations on map "+str(index))
		check(b.tactics.commanders[side].calls[side]>0 and b.money[side]>=0,"command and funds")
		var cost:=0
		for g in b.groups:
			if g.team!=side: continue
			cost+=b.cost(g.roster)
			check(g.size in [F.SIZE,Battle.Group.LIMIT] and g.size==g.roster.size(),"roster")
			check(g.roster.any(func(id): return b.data.units[id].k==5),"logistics")
			var lift:=Battle.Deployment.Formation.capacity(b.data,g.roster)
			check(lift.x>0 and lift.y>=lift.x,"mechanized infantry has enough actual carriers")
		check(cost==a.spend[side],"no uncharged formations")
	# Keep the purchase and budget checks at exactly two minutes. The same
	# edge-to-edge trip is 25% longer on the expanded valley. Give the first
	# ground engagement the same time per distance as the original 1600 map.
	var limit:=maxi(600,ceili(600.*b.map.extent/1600.))
	while b.weapons.fired==0 and b.time<limit and b.winner<0:
		b.step()
	check(b.weapons.fired>0,"contact "+str(index)+" by tick "+str(limit))
	print("map ",index," buys ",a.purchases," expands ",a.expanded," wait ",a.waited," gates ",a.gates," spend ",a.spend," score ",b.scores)

func _init():
	test_limits()
	test_information()
	for i in range(-1,Main.WINTER.size()): test_map(i)
	print("DEPLOYMENT checks ",checks," failures ",failures)
	quit(int(failures>0))
