extends "res://tests/frontage.gd"
const Board=preload("res://sim/objective_plan.gd")

func scenario(flags:=1,groups:=4,allies:=false) -> Battle:
	var raw:=Arena.arena(103,0)
	raw.grid.fill(0)
	raw.points=[[208,192,-1],[208,320,-1],[208,64,-1]].slice(0,flags)
	var b:=Battle.new(103,raw)
	if allies: b.configure_versus(true)
	b.pilot=[true,false]
	b.income=0.
	b.money.fill(0.)
	b.time=1
	for i in groups:
		var g:=squad(b,0,Vector2(62,116+i*71),5)
		g.replenish=false
		g.feed=false
	return b

func count(b:Battle,goal:int) -> int:
	var n:=0
	for g in b.groups:
		if g.team==0 and g.size and g.objective==goal and not g.plan_screen.is_finite(): n+=1
	return n

func orders():
	var b:=scenario()
	b.strategy(0)
	var p:=b.points[0]
	check(count(b,0)==1,"one healthy holder for an unopposed flag")
	for g in b.groups:
		if g.plan_screen.is_finite():
			check(g.plan_screen.distance_to(p)>b.ranges.point,"reserves cover outside the circle")
	var serial:=b.groups[2].order_id
	b.time+=20
	b.strategy(0)
	check(b.groups[2].order_id==serial,"retained plan is stable")
	var enemy:=squad(b,1,p,7)
	b.time+=50
	b.strategy(0)
	check(count(b,0)==1,"hidden force does not influence command")
	b.time+=65
	for u in enemy.units: u.seen=b.time
	b.strategy(0)
	check(count(b,0)>=2,"a reinforced flag warrants several groups")
	b=scenario(3)
	b.strategy(0)
	check(count(b,0)==1 and count(b,1)==1 and count(b,2)==1,"three empty flags receive three groups")
	b=scenario(1,2)
	for u in b.groups[2].units:
		u.hp=u.model.hp*.21
		u.pos=b.points[0]+Vector2(0.,(u.id-2)*6.)
	b.Reinforcements.track_body(b.groups[2],0)
	b.strategy(0)
	check(count(b,0)==2,"depleted vanguard gets help")
	b=scenario(1,2,true)
	var person:=b.groups[2]
	var manual:=squad(b,0,b.points[0],5)
	manual.account=0
	person.size=3
	for i in 3:
		person.roster.append(2)
		b.spawn(person,2,person.entry+Vector2(10.,i*10.))
	var order:=manual.order_id
	b.pilot[0]=false
	b.strategy(0,true)
	check(person.plan_screen.is_finite() and manual.order_id==order,"computer ally respects the human's occupation and control")

func warnings():
	var b:=scenario()
	b.escalation.level=1
	b.strategy(0)
	for g in b.groups:
		if g.plan_screen.is_finite():
			check(g.plan_screen.distance_to(b.points[0])>b.ranges.edge,"nuclear-ready reserves stay beyond the blast edge")
	var g:=b.groups[2]
	for i in g.units.size():
		g.units[i].pos=b.points[0]+Vector2(-22.,i*6.)
	g.body_changed=true
	b.Reinforcements.track_body(g,b.time)
	check(b.support.request(b,1,"nuclear",b.points[0]),"public warning")
	b.time+=12
	b.strategy(0)
	check(g.mode==b.MOVE and g.line[-1].distance_to(b.points[0])>b.ranges.edge,"active warning overrides a held plan")
	for v in b.groups:
		if v.team==0 and v.size: check(v.plan_screen.is_finite(),"no new rush into an announced strike")
	b.disable_point(0)
	check(b.deathmatch and g.objective==-1,"disabled objective cancels the assignment")

func approaching_warning():
	var raw:=Arena.arena(118,0)
	raw.grid.fill(0)
	raw.points=[[175,190,0],[351,273,1]]
	var b:=Battle.new(118,raw)
	b.time=2
	b.money.fill(0.)
	var g:=squad(b,0,Vector2(24,273),5)
	var p:=b.points[1]
	var start:=g.capture_position()
	var line:=PackedVector2Array([p-Vector2(0.,35.),p+Vector2(0.,35.)])
	b.issue(g,b.ADVANCE,line)
	g.objective=1
	g.plan_order=g.order_id
	g.plan_due=62
	g.plan_type=0
	b.escalation.level=1
	var mark:=b.points[0]+Vector2(12.,-1.)
	check(b.support.request(b,1,"nuclear",mark),"offset warning accepted")
	var board:=Board.new(b,0,0,Board.defaults)
	check(not board.high_alert and board.route_alert(b,g),"missile in flight still intersects an active approach")
	var order:=g.order_id
	b.strategy(0)
	check(g.order_id!=order and g.plan_via.is_finite(),"new warning interrupts a committed route before its deadline")
	if g.plan_via.is_finite():
		check(Geometry2D.get_closest_point_to_segment(mark,start,g.plan_via).distance_to(mark)>b.ranges.edge,"approach stays clear")
		check(Geometry2D.get_closest_point_to_segment(mark,g.plan_via,p).distance_to(mark)>b.ranges.edge,"departure stays clear")
	raw.points=[[195,94,-1]]
	b=Battle.new(118,raw)
	b.money.fill(0.)
	b.time=2
	b.escalation.level=1
	g=squad(b,0,Vector2(195,28),5)
	mark=Vector2(195,48)
	check(b.support.request(b,1,"nuclear",mark),"map-edge warning accepted")
	b.strategy(0)
	check(g.mode==b.MOVE and g.line[-1].distance_to(mark)>b.ranges.edge,"lateral exit near a map edge")

func privacy():
	var raw:=Arena.arena(118,0)
	raw.grid.fill(0)
	raw.points=[[175,190,0],[351,273,1]]
	var b:=Battle.new(118,raw)
	b.configure_versus(false)
	b.time=5
	for s in 2:
		var foe:=1-s
		b.presence[foe]=foe+1
		b.readiness(foe).level=1
		var board:=Board.new(b,s,s,Board.defaults)
		check(not board.high_alert and board.required[foe]==1.,"enemy readiness and unseen garrison are private")
		b.presence[foe]=3
		board=Board.new(b,s,s,Board.defaults)
		check(board.required[foe]>1.,"contested marker justifies assistance")
		b.presence[foe]=0
		b.occupation[s]=2*s-1
		board=Board.new(b,s,s,Board.defaults)
		check(board.required[s]>1.,"visible occupation bar triggers assistance")
		b.occupation[s]=0
		b.readiness(foe).level=5

func covering_routes():
	var b:=scenario(1,0)
	var p:=b.points[0]
	for i in 6:
		var g:=squad(b,0,Vector2(68,140+i*20),5)
		g.replenish=false
		g.feed=false
	b.strategy(0)
	check(count(b,0)==1,"one assignee in a crowded approach")
	for g in b.groups:
		if not g.plan_screen.is_finite(): continue
		var closest:=Geometry2D.get_closest_point_to_segment(p,g.center,g.plan_screen)
		check(closest.distance_to(p)>b.ranges.point,"screen approach avoids the flag")
		for end in g.line: check(end.distance_to(p)>b.ranges.point,"screen wings clear the flag")
	b.escalation.level=1
	b.owner[0]=0
	b.time+=65
	b.strategy(0)
	check(count(b,0)==0,"no need to sit inside a secured flag at high alert")
	b.time=100
	var points:int=b.scores[0]
	b.capture()
	check(b.scores[0]>points,"guarding from outside keeps the score")
	var enemy:=squad(b,1,p,6)
	b.time+=65
	for u in enemy.units: u.seen=b.time
	b.strategy(0)
	check(count(b,0)>=2,"the screen reinforces a threatened flag")

func transits():
	var raw:=Arena.arena(118,0)
	raw.grid.fill(0)
	raw.points=[[136,192,0],[348,192,1]]
	var b:=Battle.new(118,raw)
	b.time=2
	var a:=squad(b,0,Vector2(24,192),5)
	var c:=squad(b,0,Vector2(26,197),5)
	var d:=squad(b,0,Vector2(24,185),5)
	var board:=Board.new(b,0,0,PackedFloat32Array(Board.BASE))
	var target:=b.points[1]
	var line:=PackedVector2Array([target-Vector2(0.,36.),target+Vector2(0.,36.)])
	var first:=board.approach_via(b,a,1,target)
	var right:=board.approach_via(b,c,1,target)
	var left:=board.approach_via(b,d,1,target)
	check(not first.is_finite() and right.is_finite() and left.is_finite(),"one direct lane past friendly flag")
	check((right.y-192.)*(left.y-192.)<0.,"diversions on opposite sides")
	b.issue(c,b.ADVANCE,line)
	var marks:={}
	for u in c.units: marks[u.id]=u.goals[-1]
	b.issue(c,b.ADVANCE,line,true,null,right)
	c.plan_order=c.order_id
	c.objective=1
	for u in c.units:
		check(u.goals.size()==2 and u.goals[0].distance_to(b.points[0])>b.ranges.point,"temporary dogleg avoids centre")
		check(u.goals[-1]==marks[u.id],"lane retains the actual unobstructed slot on the front")
		u.pos+=Vector2(110.,0.)
	c.body_changed=true
	b.Reinforcements.track_body(c,b.time)
	board=Board.new(b,0,0,PackedFloat32Array(Board.BASE))
	check(board.claims[c.id]==1 and board.holder[0]!=c.id,"transiting badge still committed to its destination")
	b.issue(c,b.ADVANCE,line)
	check(not c.plan_via.is_finite() and c.units[0].goals.size()==1,"new manual order clears AI lane")

func trial(coordinate:bool) -> Dictionary:
	var b:=scenario(1,5)
	b.tactics.commanders[0].coordinate=coordinate
	b.time=0
	b.escalation.level=1
	var ledger:=Risk.new()
	var captured:=-1
	var before:=b.living.size()
	for t in 286:
		if t==240: check(b.support.request(b,1,"nuclear",b.points[0]),"scripted point denial")
		b.step()
		if b.time%5==0: ledger.sample(b)
		if b.owner[0]==0 and captured<0: captured=b.time
		if b.winner>=0: break
	var result:Dictionary=ledger.results()[0]
	result.capture_tick=captured
	result.loss=before-b.living.size()
	print("ALLOCATION coordinated ",coordinate," ",JSON.stringify(result))
	return result

func _init():
	check(Board.validate({"schema":"objective-1","weights":[1.,2.]})==PackedFloat32Array(Board.BASE),"invalid policy rejected")
	orders()
	warnings()
	approaching_warning()
	privacy()
	covering_routes()
	transits()
	var old:=trial(false)
	var new:=trial(true)
	check(new.capture_tick>0 and new.capture_tick<=old.capture_tick+45,"capture retained")
	check(new.penalty<old.penalty and new.loss<old.loss and new.peak_badges<old.peak_badges,"reduced crowd and area casualties")
	print("ALLOCATION failures ",failures)
	quit(int(failures>0))
