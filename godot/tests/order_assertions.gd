extends RefCounted
const Battle=preload("res://sim/battle.gd")
const Arenas=preload("res://tests/arenas.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("ORDER CHECK FAILED ",label)

func check_slow_progress():
	var b:=Battle.new(5356,Arenas.arena(5356,0))
	b.map.tiles.fill(0)
	b.pilot=[false,false]
	var g=b.groups[0]
	g.size=2
	var u=b.spawn(g,0,Vector2(80,94))
	var truck=b.spawn(g,5,Vector2(62,105))
	g.mode=b.ADVANCE
	b.time=100+posmod(-u.id,5)
	var p:Vector2=u.pos
	var goal:=p+Vector2(70,0)
	u.goals=PackedVector2Array([goal])
	u.route=PackedVector2Array([p+Vector2(0,8),p+Vector2(-10,8),goal])
	b.Progress.track(b,g,u)
	b.time+=30
	u.pos=p+Vector2(0,4)
	b.Progress.track(b,g,u)
	check(u.route.size()==3 and not u.route_attempt,"walk across the slope before closing on the goal")
	b.time+=30
	u.pos=p+Vector2(-1,8)
	u.waypoint=1
	b.Progress.track(b,g,u)
	check(u.route.size()==3 and not u.route_attempt,"preserve the bend on a slow walk")
	b.time+=30
	u.pos=p+Vector2(-1.01,8.01)
	b.Progress.track(b,g,u)
	check(u.route.is_empty() and u.route_attempt==1 and u.retry==0,"a genuine jam still clears the route")
	u.waypoint=0
	u.route=PackedVector2Array([u.pos+Vector2(0.,15.),goal])
	b.time+=30
	u.pos+=Vector2(-2.,0.)
	b.Progress.track(b,g,u)
	check(u.route.is_empty() and u.route_attempt==2,"sideways drift does not count as forward movement")
	b.time+=posmod(-truck.id-b.time,5)
	p=truck.pos
	truck.goals=PackedVector2Array([goal])
	truck.route=PackedVector2Array([p+Vector2(0.,18.),goal])
	b.Progress.track(b,g,truck)
	b.time+=30
	truck.pos+=Vector2(0.,2.)
	b.Progress.track(b,g,truck)
	check(truck.route.size()==2 and truck.route_attempt==0,"slow convoy remains on a clear segment")
	b.time+=30
	truck.pos+=Vector2(0.,2.)
	truck.shunt_left=-1.
	b.Progress.track(b,g,truck)
	check(truck.route.is_empty() and truck.route_attempt==1 and truck.shunt_left==0.,"wheels shunting in a tight turn still recover")
	var armour=b.spawn(g,2,Vector2(42,95))
	armour.goals=PackedVector2Array([goal])
	armour.route_attempt=1
	b.map.budget=10
	var direct:PackedVector2Array=b.map.route(armour.pos,goal,armour.swim,armour.clearance)
	var fresh:PackedVector2Array=b.Progress.route(b,armour)
	check(armour.tracked and not fresh.is_empty() and direct==fresh,"first pivot reconnects to the valid corridor")

func check_execution():
	var b:=Battle.new(5261,Arenas.arena(5261,0))
	b.map.tiles.fill(0)
	b.pilot=[false,false]
	var g:=b.groups[0]
	g.center=Vector2(40,122)
	g.size=4
	var team=b.spawn(g,0,g.center)
	var head=b.spawn(g,1,Vector2(53,131))
	var tail=b.spawn(g,1,Vector2(54,138))
	var heli=b.spawn(g,b.Catalog.HIND,Vector2(52,107))
	var goal:=Vector2(281,130)
	b.time=75
	team.avoid_until=b.time+48
	team.avoid=g.entry
	b.issue_many([0],b.MOVE,PackedVector2Array([goal]))
	b.Progress.track(b,g,team)
	check(team.avoid_until<0 and team.resume_order and g.line[-1]==goal and team.goals[-1]==b.map.landing(goal,team.swim,team.id,team.clearance),"a new move replaces evasive action immediately")
	var last:PackedVector2Array=team.goals.duplicate()
	var last_pos:Vector2=team.pos
	b.map.budget=24
	b.move(team,g)
	check(team.pos.distance_to(goal)<last_pos.distance_to(goal),"moves towards the new rally point")
	b.issue_many([0],b.ADVANCE,PackedVector2Array([goal]))
	check(g.line.size()==2 and g.line[0].distance_to(g.line[1])>30.,"point advance produces a frontage")
	check(not team.resume_order and team.force_move_until<0,"old move priority is not inherited")
	var durations:=[]
	for tempo in 3:
		g.tempo=tempo
		b.time+=100
		b.issue_many([0],b.ADVANCE,PackedVector2Array([goal]))
		var original:=g.line.duplicate()
		var first:=b.time
		var until:=-1
		for n in 105:
			b.time+=1
			team.avoid_until=b.time+20
			team.engaged_until=b.time+8
			team.concealment=b.Defilade.DOWN
			b.Progress.track(b,g,team)
			if team.resume_order:
				until=team.force_move_until
				break
		durations.append(b.time-first)
		check(team.resume_order and team.concealment==0 and team.avoid_until<0 and until>b.time,"stale shelter yields to the order")
		check(team.leg==0 and g.line==original and team.goals!=last,"no shortcut or stale destination")
		b.time=until
		b.Progress.track(b,g,team)
		check(not team.resume_order,"protection becomes available again")
	check(durations[0]>durations[1] and durations[1]>durations[2],"tempo controls contact patience")
	b.Progress.track(b,g,heli)
	heli.contact_until=b.time+100
	for n in 25:
		b.time+=1
		b.Progress.track(b,g,heli)
	check(heli.resume_order,"an attack helicopter cannot hover indefinitely on a temporary contact")
	g.columns=1
	b.issue_many([0],b.COLUMN,PackedVector2Array([goal]))
	check(g.line.size()==2 and g.line[-1]==goal and head.goals[-1]!=tail.goals[-1],"tap corridor retains spacing")
	head.pos=Vector2(50,140)
	tail.pos=Vector2(63,140)
	var start:Vector2=tail.pos
	for tick in 28:
		b.time+=1
		b.map.budget=24
		tail.orient(b.time)
		b.Progress.track(b,g,tail)
		b.move(tail,g)
		if tick==2: check(tail.pos==start,"followers initially respect the queue")
	check(tail.pos.distance_to(start)>2.,"a stopped lead cannot permanently hold the rear")
	b.withdraw(g,g.entry)
	b.issue_many([0],b.MOVE,PackedVector2Array([goal]))
	b.Progress.track(b,g,tail)
	check(not tail.resume_order and not g.pending.is_empty() and g.retreat,"reorganization keeps the latest pending order")
	b.resume(g)
	check(not g.retreat and g.line[-1]==goal and tail.column_wait<0,"recovered units start a fresh movement")
	b.issue(g,b.HOLD,PackedVector2Array([g.center]))
	b.Progress.track(b,g,tail)
	check(tail.goals.is_empty() and not tail.resume_order,"halt cannot be undone by an expired detour")
	for u in [team,head]:
		var finish:=Vector2(111,121)
		u.pos=finish-Vector2(4,0)
		u.goals=PackedVector2Array([finish])
		u.leg=0
		u.route_attempt=6
		check(b.Progress.route(b,u)==u.goals,"no new elbow at a clear short stop")
	var second:=b.create(0,"test",0)
	second.size=10
	b.issue_many([0,second.id],b.MOVE,PackedVector2Array([goal]))
	check(second.line[-1].distance_to(goal)<=32. and g.line[-1]!=second.line[-1],"multiple groups rally near the requested location")

func run(bundle=null)->bool:
	check_execution()
	check_slow_progress()
	var b:=Battle.new(451,Arenas.arena(451,0))
	if bundle!=null and not b.install_bundle(bundle): return false
	b.map.tiles.fill(0)
	b.time=25
	b.pilot=[false,false]
	var a=b.groups[0]
	var e=b.groups[1]
	a.size=4
	var inf=b.spawn(a,0,Vector2(50,100))
	var ifv=b.spawn(a,1,Vector2(45,112))
	var gun=b.spawn(a,4,Vector2(37,110))
	var truck=b.spawn(a,5,Vector2(46,106))
	var line:=PackedVector2Array([Vector2(104,100),Vector2(104,260),Vector2(310,260)])
	b.issue(a,b.COLUMN,line)
	var last:Vector2=gun.goals[-1]
	check(gun.goals.size()==line.size() and last.distance_to(line[-1])<=32,"support clears the last bend")
	check(truck.goals[-1].x<inf.goals[-1].x,"truck behind lead")
	for u in a.units:
		var orders=u.goals.duplicate()
		u.next_plan=0
		b.tactics.squad(b,a,u)
		check(u.goals==orders and a.line==line,"local routes preserve player path")
		check(u.posture.size()==11,"doctrine called")
		if not u.route.is_empty(): check(u.route[-1]==u.goals[0],"lane rejoins original waypoint")
	var narrow:float=inf.posture[0]
	var buddy:float=ifv.posture[3]
	b.issue(a,b.ADVANCE,PackedVector2Array([Vector2(260,50),Vector2(260,150)]))
	for u in a.units:
		u.next_plan=0
		u.contact=Vector2(83,100)
		u.contact_until=b.time+5
		b.tactics.squad(b,a,u)
	check(inf.posture[0]>narrow,"contact broadens infantry front")
	check(ifv.posture[3]>buddy,"mech support in contact")
	check(gun.posture[5]>inf.posture[5],"rear priority")
	for j in inf.people.offset.size():
		for i in j: check(inf.people.offset[j].distance_to(inf.people.offset[i])>3.5,"soldier spacing")
	var target=b.spawn(e,5,Vector2(74,100))
	var w=gun.model.weapons[0]
	var order=b.weapons.shells.size()
	b.weapons.barrage(b,gun,w)
	check(b.weapons.shells.size()==order,"no blind automatic bombardment")
	var x=b.spawn(e,5,Vector2(275,100))
	x.seen=b.time+5
	for t in 5:
		gun.orient(b.time)
		b.weapons.barrage(b,gun,w)
		if b.weapons.shells.size()>order: break
		b.time+=1
	check(b.weapons.shells.size()==order+1 and gun.contact==x.pos,"friendly spotting")
	x.seen=-1
	gun.cooldown[0]=0
	b.zone=Vector3(280,180,10)
	for t in 16:
		b.time+=1
		gun.orient(b.time)
		b.weapons.barrage(b,gun,w)
		if b.weapons.shells.size()>order+1: break
	check(b.weapons.shells.size()==order+2,"ordered bombardment can use coordinates")
	b.zone=Vector3.ZERO
	var team=b.spawn(a,7,Vector2(44,100))
	team.at_rounds=1
	team.people.reload_at.fill(0)
	target.seen=b.time+1
	b.weapons.resolve(b)
	check(team.at_rounds==1,"save last missile against truck")
	var tank=b.spawn(e,2,Vector2(105,100))
	tank.seen=b.time+2
	team.people.reload_at.fill(0)
	b.weapons.resolve(b)
	check(team.at_rounds==0,"use last missile against heavy armour")
	var logs=b.rotation
	truck.engaged_until=b.time+6
	check(logs.station(b,a,inf)==logs.GATE,"under-fire supply truck excluded")
	print("ORDER checks ",checks," failures ",failures)
	return failures==0
