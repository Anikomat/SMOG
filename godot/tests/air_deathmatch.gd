extends SceneTree
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const Air=Battle.Airspace
const C=Air.Catalog
const Jet=Air.Jet
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	failures+=1
	printerr("FAIL ",label)

func session() -> Session:
	var cells:=PackedByteArray()
	cells.resize(200*200)
	var s:=Session.new({"seed":4817,"extent":1600,"grid":cells,"elevation":[],"points":[[800,800,-1]]})
	s._battle.pilot=[false,false]
	s._battle.money=[10000.,10000.]
	return s

func enter(b:Battle):
	b.disable_point(0)
	check(b.deathmatch,"last point starts deathmatch")

func purchase(b:Battle,t:int,kind:int) -> Air.Flight:
	var id:=b.air.buy(b,t,kind,false)
	return b.air.flights[id]

func down(b:Battle,p:Jet):
	p.launch(Vector2(350.,210.),Vector2(780.,400.),b.time,1600.,b.DT)
	b.air.lose(b,p)

func procurement():
	var s:=session()
	var b:=s._battle
	var air:=b.air
	for t in 2:
		var f:=purchase(b,t,C.FIGHTER)
		for i in 3: down(b,f.aircraft[i])
		check(air.replace(b,t,f.id),"paid replacement")
		f.aircraft[0].service=b.DT
		air.advance_queue(b)
		check(f.aircraft[0].state==Jet.READY and f.aircraft[0].pending_cost==0,"delivered before transition")
		check(air.replace(b,t,f.id) and air.replace(b,t,f.id),"two pending replacements")
	for t in 2:
		var survivor:Jet=air.crews[t][0].aircraft[3]
		survivor.hp*=.41
		survivor.rounds=0
		survivor.fuel=1.
		survivor.turnaround()
		survivor.service=.1
		b.economy.plans[t]={"floor":100}
	# Both teams enter simultaneously. Keep the live sortie queue and
	# remove only orders for aircraft that have not been delivered.
	enter(b)
	air.enter_deathmatch(b)
	b.pilot=[true,true]
	b.time=120
	air.advance_queue(b)
	for t in 2:
		var f:Air.Flight=air.crews[t][0]
		var survivor:=f.aircraft[3]
		var paid:=C.spare(survivor.model)
		check(not f.replenish and f.replace_at<0 and f.alive()==2,"freeze dead slots")
		check(f.aircraft[1].state==Jet.LOST and f.aircraft[2].state==Jet.LOST and f.aircraft[1].hp==0.,"cancel pending")
		check(air.stats[t].lost==3 and air.stats[t].refits==1 and f.replaced==1,"retain history")
		check(f.refill_cost==paid and air.stats[t].refill_paid==paid and air.stats[t].spent==survivor.model.price+paid,"net ledger")
		check(b.money[t]==10000.-air.stats[t].spent,"refund exactly once")
		check(survivor.state==Jet.READY and survivor.hp==survivor.model.hp*.41 and survivor.rounds==survivor.model.ordnance and survivor.fuel==survivor.model.fuel,"refuel without repair")
		var funds:float=b.money[t]
		check(air.buy(b,t,C.FIGHTER)<0 and not air.replace(b,t,f.id),"manual lock")
		b.economy.decide(b,t)
		air.director.procure(b,air,t)
		air.replenish(b)
		check(air.director.reserve(b,t)==0 and b.economy.current(b,t).is_empty() and b.economy.replacement(b,b.groups[t])<0,"no budget reservation")
		check(funds==b.money[t] and air.crews[t].size()==1 and f.alive()==2,"no AI procurement")
	s._apply(["air_buy",C.FIGHTER,1])
	s._apply(["air_replace",0])
	s._apply(["air_auto",0])
	s._apply(["air_priority",0,2])
	var frame:=s._snapshot(false)
	check(frame.deathmatch and frame.air.crews.size()==1 and not frame.air.crews[0].auto and frame.air.crews[0].priority==1,"stale buttons blocked")

func existing_queue():
	var b:=session()._battle
	var a:=b.air
	for t in 2:
		for i in 2:
			var f:=purchase(b,t,C.FIGHTER)
			a.assign(b,t,f.id,C.CAP,-1)
	a.advance_queue(b)
	check(a.queue[0].size()==1 and a.queue[1].size()==1,"serialized runway")
	enter(b)
	for tick in 70:
		b.time+=1
		a.advance_queue(b)
	for t in 2:
		check(a.stats[t].launched==2*C.FORMATION and a.queue[t].is_empty(),"existing formations still launch")
		var f:Air.Flight=a.crews[t][0]
		a.lose(b,f.aircraft[0])
		check(f.replace_at<0 and f.alive()==C.FORMATION-1,"new death final")

func combat(t:int):
	var b:=session()._battle
	var a:=b.air
	var f:=purchase(b,t,C.STRIKER)
	var target:=b.spawn(b.groups[1-t],2,Vector2(900,730))
	var sector:=a.region(target.pos)
	var p:=f.aircraft[0]
	for i in range(1,C.FORMATION): down(b,f.aircraft[i])
	p.hp*=.38
	p.flares=0
	p.missiles=0
	p.bombs=0
	p.rounds=0
	p.turnaround()
	p.service=b.DT
	enter(b)
	b.pilot[t]=true
	target.seen=-1
	a.collect(b)
	a.advance_queue(b)
	check(p.flares==p.model.flares and p.missiles==p.model.missiles and p.bombs==p.model.bombs,"flight stores")
	check(a.clashes[t].is_empty(),"no free detection")
	target.seen=500
	a.collect(b)
	a.director.decide(b,a,t)
	check(f.task==C.CAS and f.sector==sector,"AI sends surviving crew to known sector")
	for i in 260:
		b.time+=1
		b.weapons.prepare(b)
		a.step(b)
		if a.stats[t].returned>0: break
	check(a.stats[t].strikes>0 and f.sorties>0,"damaged aircraft can attack")
	check(a.stats[t].returned>0 and p.state==Jet.SERVICE,"returns normally")
	p.service=b.DT
	a.assign(b,t,f.id,C.NONE,-1)
	a.advance_queue(b)
	check(p.hp==p.model.hp*.38 and p.state==Jet.READY and f.alive()==1,"damage persists across sorties")
	check(a.assign(b,t,f.id,C.CAS,sector),"manual retask")
	p.launch(Vector2(150.,245.),target.pos,b.time,1600.,b.DT)
	p.hp-=1.
	a.fly(b,f,p)
	check(p.leaving() or p.state==Jet.SERVICE,"fresh hit forces withdrawal")
	print("AIR survivor ",t," shots ",a.stats[t].strikes," returned ",a.stats[t].returned)

func ui_checks():
	var ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	current_scene=ui
	await process_frame
	await RenderingServer.frame_post_draw
	ui.set_process(false)
	var b:Battle=ui.session._battle
	var f:=purchase(b,0,C.FIGHTER)
	down(b,f.aircraft[0])
	for i in b.points.size(): b.disable_point(i)
	ui.frame=ui.session._snapshot(false)
	ui.air_panel.toggle(ui,true)
	await process_frame
	await RenderingServer.frame_post_draw
	var buttons:Array=ui.buttons.map(func(item): return item[1])
	for key in ["jet_buy","jet_auto","jet_priority","jet_fill"]:
		check(key not in buttons,"remove "+key)
		ui.air_panel.act(ui,key,0)
	check(ui.pending.is_empty(),"stale clicks do not enqueue")
	check("jet_task" in buttons and "jet_recall" in buttons,"preserve tasking")
	check("card" not in buttons and buttons.count("tab")==4,"helicopter purchases locked, category tabs intact")
	ui.air_panel.act(ui,"jet_task",C.CAP)
	check(not ui.pending.is_empty() and ui.pending[-1][0]=="air_assign","live crew task")
	if "--capture" in OS.get_cmdline_user_args():
		check(preload("res://tests/capture.gd").save(root,"air_deathmatch","locked"),"capture")
	ui.act("tab",2)
	await process_frame
	await RenderingServer.frame_post_draw
	buttons=ui.buttons.map(func(item): return item[1])
	check(not ui.air_mode and "card" not in buttons and "jet_buy" not in buttons,"leaving air cannot reopen purchases")
	if "--capture" in OS.get_cmdline_user_args():
		check(preload("res://tests/capture.gd").save(root,"air_deathmatch","survivors"),"ground survivors capture")
	finish()

func finish():
	print("AIR DEATHMATCH ",checks," failures ",failures)
	quit(int(failures>0))

func _init():
	procurement()
	existing_queue()
	for t in 2: combat(t)
	if DisplayServer.get_name()=="headless": finish()
	else: call_deferred("ui_checks")
