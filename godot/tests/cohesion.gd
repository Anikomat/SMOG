extends "res://tests/cruise.gd"
const R=Battle.Reinforcements

func parked(foot:bool):
	var b:=field([2,2,2,0 if foot else 2,4,5])
	var g:=b.groups[0]
	var tail:=g.units[3]
	var gun:=g.units[4]
	var truck:=g.units[5]
	place(tail,Vector2(44,480))
	place(gun,Vector2(20,150))
	place(truck,Vector2(25,800))
	b.issue(g,b.HOLD,PackedVector2Array([g.center]))
	R.track_body(g,0)
	var mark:=g.capture_position()
	var origin:=tail.pos
	var order:=g.order_id
	check(not tail.in_body and tail.joined,"veteran detached")
	for i in 9: tick(b)
	check(tail.goals.is_empty() and tail.pos==origin,"transient split tolerated")
	for i in (740 if foot else 125): tick(b)
	print("RETURN foot ",foot," initial m ",snappedf(origin.distance_to(mark)*2.,.1)," final m ",snappedf(tail.pos.distance_to(mark)*2.,.1))
	check(tail.in_body and tail.pos.distance_to(mark)<R.LINK,"idle element rejoins badge")
	check(tail.pos.distance_to(mark)>16.,"no overlap at the badge")
	check(g.order_id==order and not tail.moving and tail.goals.is_empty(),"settled without another order")
	check(gun.goals.is_empty() and truck.goals.is_empty(),"rear elements undisturbed")
	for i in 3: check(g.units[i].pos==Vector2(165,500+i*10),"main body holds ground")

func exceptions():
	var b:=field([2,2,2,2])
	var g:=b.groups[0]
	var u:=g.units[3]
	place(u,Vector2(170,75))
	R.track_body(g,0)
	u.joined=false
	for i in 20: tick(b)
	check(u.goals.is_empty() and not u.joined,"uncredited reinforcement remains separate")
	u.joined=true
	u.engaged_until=b.time+25
	for i in 20: tick(b)
	check(u.goals.is_empty(),"engaged straggler keeps firing")
	for i in 45: tick(b)
	check(u.rejoin_idle and u.moving,"contact expires and catch-up starts")
	Commands.apply(b,["halt",[0]])
	var stopped:=u.pos
	for i in 35: tick(b)
	check(u.pos==stopped and u.goals.is_empty() and not u.rejoin_point.is_finite(),"halt interrupts rejoin")
	var line:=PackedVector2Array([Vector2(600,180),Vector2(700,300)])
	b.issue(g,b.COLUMN,line)
	var goals:=u.goals.duplicate()
	for i in 24: tick(b)
	check(not u.rejoin_point.is_finite() and u.goals==goals and g.line==line,"explicit corridor takes precedence")
	b.withdraw(g,g.entry)
	var retreat:=u.goals.duplicate()
	for i in 32: tick(b)
	check(not u.rejoin_point.is_finite() and u.goals==retreat,"retreat takes precedence")

func moving_wing():
	var b:=field([2,2,2,3])
	var g:=b.groups[0]
	var u:=g.units[3]
	place(u,Vector2(135,712))
	var line:=PackedVector2Array([Vector2(925,440),Vector2(925,560)])
	b.issue(g,b.ADVANCE,line)
	R.track_body(g,0)
	var goals:=u.goals.duplicate()
	var order:=g.order_id
	var bending:=false
	var caught:=false
	var preserved:=true
	for i in 600:
		tick(b)
		if u.rejoin_point.is_finite(): bending=true
		if u.in_body and i<280: caught=true
		if u.goals!=goals or g.order_id!=order or g.line!=line: preserved=false
	check(bending and caught,"moving detachment catches main body en route")
	check(preserved and u.leg==1 and u.pos==goals[0],"temporary approach never consumes the endpoint")
	g.density=Group.Density.LOOSE
	line=PackedVector2Array([Vector2(940,80),Vector2(940,950)])
	b.issue(g,b.ADVANCE,line)
	for v in g.units:
		place(v,v.goals[0])
		v.leg=1
	R.track_body(g,0)
	var left:=g.units[0].pos
	var right:=g.units[-1].pos
	for i in 65: tick(b)
	check(right.distance_to(left)>250. and g.units[0].pos==left and g.units[-1].pos==right,"completed wide frontage stays wide")
	Commands.apply(b,["halt",[0]])
	for i in 125: tick(b)
	check(g.halted and g.units[0].pos==left and g.units[-1].pos==right,"player stop preserves both wings")
	Commands.apply(b,Commands.order([0],b.MOVE,PackedVector2Array([Vector2(450,500)])))
	check(not g.halted and not u.goals.is_empty(),"new order releases stop")
	Commands.apply(b,["undo",[0]])
	check(g.halted and u.goals.is_empty(),"undo restores player stop")
	b.withdraw(g,g.entry)
	Commands.apply(b,["halt",[0]])
	check(g.retreat and not g.halted,"withdrawal takes precedence")
	b.resume(g)
	check(g.halted and g.mode==b.HOLD,"buffered stop survives withdrawal")

func _init():
	parked(false)
	parked(true)
	exceptions()
	moving_wing()
	print("COHESION failures ",failures)
	quit(int(failures>0))
