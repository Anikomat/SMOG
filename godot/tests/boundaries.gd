extends SceneTree
const Session=preload("res://sim/session.gd")
const Arenas=preload("res://tests/arenas.gd")
const Commands=Session.Commands
var checks:=0
var errors:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func tickets():
	var s:=Session.new(Arenas.arena(451,0))
	var b:=s._battle
	var g:=b.groups[0]
	b.pilot=[false,false]
	b.money[0]=5000.
	b.front.linked[0].fill(1)
	g.replenish=false
	check(b.buy(g,[2,2]),"purchase")
	b.time=5
	b.advance()
	var old:=[g.units[0].id,g.units[1].id]
	for u in g.units: u.hp=0
	b.recover()
	check(g.vacancies.size()==2 and g.vacancies[0].index==1,"reverse order casualties")
	g.fund(0)
	b.buy(g,[2])
	g.fund(0)
	check(g.fresh_count()==1 and g.arrivals.size()==3 and g.vacancies.is_empty(),"mixed arrivals")
	b.time=10
	b.advance()
	check(g.units[0].slot==0 and g.units[0].roster_slot==1,"first open frontage independent of vacancy")
	check(g.units[1].slot==1 and g.units[1].roster_slot==2,"new slot cannot consume an old identity")
	check(g.restored==1. and g.fresh_count()==0,"count only arrived replacements")
	b.time=15
	b.advance()
	check(g.units[2].roster_slot==0 and g.restored==2. and g.arrivals.is_empty(),"last replacement")
	for u in g.units: check(not old.has(u.id) and u.group==g.id,"new unit identity")
	g.units[0].hp=0
	b.recover()
	check(g.vacancies.size()==1 and g.vacancies[0].index==1,"repeat casualty retains nominal slot")

func contracts():
	var s:=Session.new(Arenas.arena(451,0))
	var b:=s._battle
	var g:=b.groups[0]
	b.pilot=[true,false]
	var path:=PackedVector2Array([Vector2(180,215)])
	var saved:float=b.money[0]
	for invalid in [null,[],["order",null],["gate",0],["buy",0,[NAN]],["buy",1,[0]],
			["air_assign",0],["air_buy","1"],["nuclear",Vector2.INF],["rate",NAN],
			["order",[0],b.MOVE,PackedVector2Array([Vector2.INF])],["order",[1,-1],b.MOVE,path],
			["priority",[0,"bad"],2],["columns",[0]],["halt",[1]],["tempo",[1],2]]:
		s._apply(invalid)
	check(g.order_id==0 and g.priority==1 and b.pilot[0],"no side effects of stale or malformed orders")
	check(b.money[0]==saved and b.income==1. and b.strike.due<0,"no invalid expenditure or activation")
	var ids:=[0]
	var command:=Commands.order(ids,b.MOVE,path)
	ids.clear()
	path.clear()
	s._apply(command)
	check(not b.pilot[0] and g.order_id==1 and g.line.size()==1,"order owns selection and route")
	var other:=b.groups[1]
	var enemy:=b.spawn(other,2,Vector2(200,220))
	enemy.seen=b.time
	enemy.visible_until=b.time
	var frame:=s._snapshot(false)
	var contact:Dictionary=frame.groups[-1]
	check(contact.team==1 and contact.count==1 and contact.line.is_empty(),"contact represents visible rows")
	check(frame.prices[contact.first]==0 and frame.states[contact.first]==0 and frame.reloads[contact.first]<0,"no enemy service data")
	for key in ["entry","mode","roster","queued","spent","objective","priority","casualties","cut","retreat"]:
		check(not contact.has(key),"no private field "+key)
	frame.groups[0].line[0]=Vector2.ZERO
	frame.groups[0].roster.append(19)
	frame.scores[0]=999
	s.data.units[0].price=-9
	check(g.line[0]==Vector2(180,215) and g.roster.is_empty() and b.scores[0]==0,"snapshot isolation")
	check(b.data.units[0].price>0 and b.Scenario.catalog_error(b.data)=="","catalogue isolation")
	check(b.Scenario.catalog_error(s.data)!="","invalid model rejected by catalogue audit")
	b.time+=1
	check(s._snapshot(false).groups.size()==1,"expired contact omitted")

func _init():
	tickets()
	contracts()
	print("BOUNDARIES checks ",checks," failures ",errors)
	quit(int(errors>0))
