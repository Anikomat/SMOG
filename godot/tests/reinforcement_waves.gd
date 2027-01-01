extends SceneTree
# Same treasury, roster and route. Timed destruction is a test fixture, never
# a game event. Count the tick each unit was actually permitted to depart.
const S=preload("res://sim/session.gd")
const Arena=preload("res://tests/arenas.gd")
const R=S.Battle.Reinforcements
const Kit=S.Battle.Deployment.Formation
var checks:=0
var failures:=0

func check(ok:bool,note:String):
	checks+=1
	if not ok:
		printerr("REINFORCEMENT WAVES failure ",note)
		failures+=1

func trial(tempo:int):
	var raw:=Arena.arena(5115,0)
	raw.grid.fill(0)
	var s:=S.new(raw)
	var b=s._battle
	b.pilot=[false,false]
	b.income=0.
	b.set_starting_cash(3000)
	var g=b.groups[0]
	# This fixture destroys the entire physical roster twice. Auto-parking
	# keeps a paid truck off-map and alive, as tested by truck_reserve.
	g.feed=false
	var roster:=Kit.pack(b.data,4,1)
	var price:=b.cost(roster)
	var repl:=0
	for item in roster: repl+=R.price(b,item)
	s._apply(["tempo",[g.id],tempo])
	s._apply(["order",[g.id],b.ADVANCE,PackedVector2Array([Vector2(302,99),Vector2(302,284)])])
	s._apply(["buy",g.id,roster,"东路支队"])
	var order=g.order_id
	var allowed:={}
	var released:=[{},{}]
	var boundary:=[{},{}]
	var moved:={}
	var snapshot:Dictionary
	for i in 450:
		if i==200:
			for u in g.units: u.hp=0.
			b.recover()
			check(g.units.is_empty() and g.losses.size()==roster.size() and g.alive,"temporary zero strength")
			check(b.money[0]==3000-price,"no hidden fees")
		b.step()
		var phase:=int(i>=200)
		var tick:int=b.time-phase*200
		for u in g.units:
			if u.staging:
				if allowed.has(u.id): check(false,"no double staging after release")
				continue
			if not allowed.has(u.id):
				allowed[u.id]=true
				released[phase][tick]=released[phase].get(tick,0)+1
			if u.pos.x>68. and not moved.has(u.id):
				moved[u.id]=true
				boundary[phase][tick]=boundary[phase].get(tick,0)+1
		if b.time%25==0:
			snapshot=s._snapshot(false)
			var info=snapshot.groups[0]
			check(info.front+info.incoming+info.losses==roster.size(),"every slot accounted for")
			check(info.front+info.incoming==g.units.size()+g.arrivals.size() and info.losses==g.vacancies.size(),"live and paid exactly once")
			check(info.incoming>=info.queued+info.assembling,"gate and assembly are inbound")
			for u in g.units:
				check(info.strength[u.roster_slot]!=0,"each survivor retains its own slot")
	check(g.order_id==order and g.label=="东路支队" and g.roster==roster,"identity after reformation")
	check(b.replacements_paid[0]==repl and g.spent==repl and b.money[0]==3000-price-repl and repl<price,"exact cost of full rebuild")
	check(allowed.size()==2*roster.size() and g.units.size()==roster.size(),"all replacements dispatched")
	check(not boundary[0].is_empty() and not boundary[1].is_empty(),"both waves move toward order")
	print("REINFORCEMENT WAVES ",R.TEMPOS[tempo]," departure ",released," crossing ",boundary," paid ",price,"/",repl," lifts ",b.transport.pickups[0])
	return released

func _init():
	var hold=trial(0)
	var normal=trial(1)
	var rush=trial(2)
	check(hold[0]=={30:12} and normal[0]=={30:12} and rush[0]=={5:2,10:2,15:2,20:2,25:2,30:2},"opening cadence")
	check(hold[1].values()[0]>=6 and normal[1].values()[0]>=3 and rush[1].values()[0]==2,"wave sizes")
	check(hold[1].values().min()>1 and normal[1].values().min()>1,"last slot joins the preceding batch")
	check(hold[1].keys()[0]>normal[1].keys()[0] and normal[1].keys()[0]>rush[1].keys()[0],"trade readiness for speed")
	print("REINFORCEMENT WAVES checks ",checks," failures ",failures)
	quit(int(failures>0))
