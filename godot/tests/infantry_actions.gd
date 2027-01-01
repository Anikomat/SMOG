extends "res://tests/assault.gd"
## Tests for individual detection, postures and using buildings on the way
## to an objective. The last case uses the real freight-yard map.
const Rhythm=preload("res://view/rhythm.gd")
const WALL:=Vector2(452.5,385.)

func profile():
	var b:=field()
	var u:=add(b,1,0,P)
	b.time=210
	var base:=A.Geometry.signature(b.map,u,b.time)
	u.moving=true
	var walking:=A.Geometry.signature(b.map,u,b.time)
	u.moving=false
	u.prone=true
	var down:=A.Geometry.signature(b.map,u,b.time)
	u.last_shot=b.time
	var flash:=A.Geometry.signature(b.map,u,b.time)
	for sensor in 4:
		var r1:=A.Geometry.detection_sq(sensor,flash)
		var r2:=A.Geometry.detection_sq(sensor,walking)
		var r3:=A.Geometry.detection_sq(sensor,base)
		var r4:=A.Geometry.detection_sq(sensor,down)
		check(r1>r2 and r2>r3 and r3>r4,"relative visibility by posture, sensor "+str(sensor))
		check(A.Geometry.detection_sq(sensor,down+4)<r4,"terminal woodland still conceals")
	u.prone=false
	u.seen=b.time+3
	u.last_shot=-100
	u.last_clash=b.time
	b.air.collect(b)
	check(not b.air.clashes[0].has(u),"a shot at a passing squad alone does not request air support")
	u.last_shot=b.time
	b.air.collect(b)
	check(b.air.clashes[0].has(u),"observed active firing position requests air support")
	u.seen=b.time-1
	b.air.collect(b)
	check(not b.air.clashes[0].has(u),"an expired firing position is not tracked")

func posture():
	var b:=field()
	var u:=add(b,0,0,P)
	b.time=30
	advance(b)
	var goal:=u.goals.duplicate()
	var order:=b.groups[0].order_id
	b.Defilade.concussion(b,P+Vector2(0,91),24.)
	check(u.duck_until<0,"a distant explosion does not freeze other squads")
	b.Defilade.concussion(b,P+Vector2(0,26),24.)
	var until:=u.duck_until
	check(until>b.time,"nearby blast prompted a reaction")
	b.step()
	var at:=u.pos
	check(u.prone and u.stance_tick==b.time,"start going down on the next decision")
	var positions:=u.people.pos.duplicate()
	while b.time<until-1:
		b.step()
		b.Defilade.concussion(b,P,24.)
	check(u.prone and u.pos==at and u.people.pos==positions,"ground contact does not slide")
	check(u.duck_until==until,"successive nearby impacts cannot renew the same pause")
	while b.time<until+14: b.step()
	check(not u.prone and u.stance_tick<0 and u.pos.distance_to(at)>0.1,"get up and continue walking")
	check(b.groups[0].order_id==order and u.goals==goal,"a short reaction preserves the advance")
	u.prone=true
	u.record_stance(100)
	u.prone=false
	u.record_stance(101)
	check(u.stance_tick==-98,"a reversed transition does not jump straight to the ground")
	var phases:=[]
	for k in 5:
		phases.append(Rhythm.foot_pose(false,false,9.,0.,false,false,0,2.01+k*.14,1.42,2.))
	check(phases==[32,33,34,35,36],"kneel, brace, lower and settle")
	check(Rhythm.foot_pose(false,false,9.,0.,false,false,0,3.,1.42,2.)==37,"prone at rest")
	check(Rhythm.foot_pose(false,false,9.,0.,false,true,0,3.,1.42,2.)==38,"aim prone")
	check(Rhythm.foot_pose(false,false,.05,0.,false,true,0,3.,1.42,2.)==39,"recoil prone")
	for k in 5:
		check(Rhythm.foot_pose(false,false,9.,0.,false,false,0,3.01+k*.15,1.42,-3.)==36-k,"get up "+str(k))
	for k in 12:
		var p:=(k+.1)*1.42/12.
		check(Rhythm.foot_pose(true,false,2.,p,false,false,0,5.,1.42,-3.)==k+4,"walk "+str(k))
		check(Rhythm.foot_pose(true,false,.2,p,false,false,0,5.,1.42)==k+16,"aim walking "+str(k))
	for mode in [b.MOVE,b.COLUMN]:
		b.issue(b.groups[0],mode,PackedVector2Array([END]))
		u.duck_after=-1
		b.Defilade.concussion(b,u.pos,24.)
		check(u.duck_until<=b.time and u.goals.size()>0,"a blast does not override manual travel")
	advance(b)
	u.duck_after=-1
	b.Defilade.concussion(b,u.pos,24.)
	b.step()
	b.issue(b.groups[0],b.MOVE,PackedVector2Array([END]))
	b.step()
	check(not u.prone and u.duck_until<=b.time,"a new order cancels the pause")

func sector():
	var b:=field()
	check(b.Garrison.same_sector(b,END,END+Vector2(6,0)),"an indoor position on the objective can be used")
	check(not b.Garrison.same_sector(b,END,P),"a house outside the sector cannot replace an assigned arrival")
	var city:=field(0,[{"kind":"house","at":[264,400],"size":[14,12,8]}])
	var u:=add(city,0,0,P)
	var g:=city.groups[0]
	var v:=add(city,1,0,P+Vector2(175,0))
	advance(city)
	spot(city,v)
	city.quarters.reserve(city,g,u)
	check(u.house_goal==0 and u.house_cover_until>=0,"an observed target and a clear window can attract an approaching squad")
	if u.house_goal>=0: city.quarters.cancel(city,u)
	u.house_after=-1
	v.seen=-1
	city.quarters.reserve(city,g,u)
	check(u.house_goal<0,"a hidden contact cannot attract an approach")
	u.house_after=-1
	u.goals=PackedVector2Array([Vector2(269,400)])
	u.leg=0
	city.quarters.reserve(city,g,u)
	check(u.house_goal==0 and u.house_cover_until<0,"on the last approach take a post without waiting for the rest of the group")

class Log:
	var shots:=0
	var hits:=0
	var latest:=-1
	func shot(b,u,_v,_w,person,_steady,_chance,hit):
		if u.team!=0 or u.garrison<0 or person<0: return
		shots+=1
		if hit: hits+=1
		latest=b.time

func street():
	var config:=B.Maps.load_map(B.Maps.folder("freight"),true,false)
	var b:=B.new(config.seed,config)
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	b.rng.seed=237
	for g in b.groups:
		g.replenish=false
		g.feed=false
		g.car_lift=false
		g.size=0
		b.issue(g,b.HOLD,PackedVector2Array([g.center]))
	var u:=add(b,0,0,WALL-Vector2(14,0))
	add(b,0,3,WALL-Vector2(5,42))
	add(b,1,0,WALL+Vector2(111,0))
	b.groups[0].center=u.pos
	var logbook:=Log.new()
	b.weapons.recorder=logbook
	var goal:=WALL+Vector2(95,0)
	var line:=PackedVector2Array([goal+Vector2(0,-26),goal+Vector2(0,26)])
	Cmd.apply(b,Cmd.order([0],b.ADVANCE,line))
	var order:=b.groups[0].order_id
	var entry:=-1
	var exit_at:=-1
	for i in 385:
		b.step()
		if u.garrison>=0 and entry<0: entry=b.time
		if entry>0 and u.garrison<0 and exit_at<0: exit_at=b.time
	check(entry>0 and b.quarters.entries[0]==1,"one firing post, no forced exit and return during the volley")
	check(logbook.hits>0 and logbook.shots>0,"actual fire and hit from the building")
	check(exit_at>logbook.latest and exit_at<=entry+125,"timed departure after the actual volley")
	check(u.pos.x>WALL.x and u.garrison<0 and b.groups[0].order_id==order and b.groups[0].line==line,"resumed original order past the building")

func boarding_contact():
	for scenario in ["far","shot","impact","hidden"]:
		var b:=field()
		var g:=b.groups[0]
		var car:=add(b,0,1,P-Vector2(40,0))
		var foot:=add(b,0,0,P)
		var v:=add(b,1,6,P+Vector2(400 if scenario=="far" else 162,0))
		b.time=50
		advance(b)
		b.transport.plan(b,g)
		check(foot.boarding and not foot.embarked() and car.rider,"assigned but still exposed before pickup")
		if scenario=="impact": foot.last_hit=b.time
		if scenario in ["far","shot"]: spot(b,v)
		A.plan(b,g)
		b.transport.plan(b,g)
		if scenario in ["shot","impact"]:
			check(not foot.ride and not car.rider and not foot.boarding,"cancel exposed pickup "+scenario)
			check(foot.remount_after>b.time and foot.leg<foot.goals.size(),"back to the original order with no instant rebooking")
		else:
			check(foot.ride and foot.boarding and not foot.embarked(),"wait only for a safe pickup "+scenario)

func turret_timer():
	var b:=field()
	var g:=b.groups[0]
	var car:=add(b,0,1,P)
	var foot:=add(b,0,0,P+Vector2(0,6))
	var v:=add(b,1,6,P+Vector2(356,0))
	b.time=50
	advance(b)
	mount(b,foot,car)
	spot(b,v)
	A.plan(b,g)
	check(foot.ride_review>=b.time,"passengers approved a mounted approach")
	b.time+=2
	v.seen=b.time-1
	foot.disengage()
	car.contact_until=b.time+8
	car.sight_tick=b.time
	# The main gun's last_shot does not include a secondary weapon.
	car.last_clash=b.time
	check(not b.transport.exit_on_contact(b,foot,car),"own outgoing shot does not make a stale track incoming")
	car.incoming=b.time
	check(b.transport.exit_on_contact(b,foot,car),"simultaneous incoming fire still triggers a drop")
	car.incoming=-100
	advance(b)
	check(foot.ride_review<0,"new order clears approval to continue the old lift")

func blocked_lift():
	for mode in [B.ADVANCE,B.COLUMN]:
		var b:=field()
		var g:=b.groups[0]
		var car:=add(b,0,1,P)
		var u:=add(b,0,0,P+Vector2(0,6))
		Cmd.apply(b,Cmd.order([0],mode,PackedVector2Array([END,END+Vector2(50,40)])))
		var route:=g.line.duplicate()
		var id:=g.order_id
		mount(b,u,car)
		check(u.embarked() and u.leg<u.goals.size(),"blocked lift starts with a real route")
		var p:=car.pos
		car.crash_until=b.time+400
		for tick in 410: b.step()
		check(not u.ride and not car.rider and b.transport.drops[0]==1,"release without a visible opponent")
		check(u.pos.distance_to(p)>13. and u.leg<u.goals.size() and u.house_goal<0,"continue on foot past the stopped hull")
		check(g.order_id==id and g.line==route,"retain the advance or column")

func lift_queues():
	var b:=field()
	var g:=b.groups[0]
	var car:=add(b,0,1,P)
	var u:=add(b,0,0,P+Vector2(0,6))
	advance(b)
	mount(b,u,car)
	for step in [210,420,630]:
		b.time=step
		car.cross_wait=b.time
		b.transport.plan(b,g)
		check(u.embarked() and u.ride_check>b.time,"a reserved crossing is not a failed lift")
	b.time+=6
	car.route_attempt=3
	b.transport.plan(b,g)
	check(u.embarked(),"a queue can start rolling again")
	b.time+=90
	var cell:=b.map.index(car.pos)
	var ground:=b.map.tiles[cell]
	b.map.tiles[cell]=5
	b.transport.plan(b,g)
	check(u.embarked(),"a stranded vehicle cannot discharge passengers into water")
	b.map.tiles[cell]=ground
	b.transport.plan(b,g)
	check(not u.ride and car.failed_lift_order==g.order_id,"after failed detours leave on dry ground")
	var normal:=u.remount_after-b.time
	b.time=u.remount_after+1
	advance(b)
	mount(b,u,car)
	b.transport.release(b,u,car,false)
	check(u.remount_after>=b.time+150 and normal<u.remount_after-b.time,"walk clear of repeated drop-offs at one spot")
	b.time=u.remount_after+1
	car.pos+=Vector2(80,0)
	mount(b,u,car)
	b.transport.release(b,u,car,false)
	check(u.remount_after==b.time+normal,"a useful trip has just the normal remount delay")

func rolling_escort():
	var b:=field()
	var g:=b.groups[0]
	var tank:=add(b,0,2,P+Vector2(68,0))
	var foot:=add(b,0,0,P)
	var v:=add(b,1,6,P+Vector2(260,0))
	b.time=65
	advance(b)
	spot(b,v)
	v.last_shot=b.time
	tank.locked=weakref(v)
	tank.sight_tick=b.time
	tank.sight_slot=0
	tank.sight_id=v.id
	A.commit(b,g,foot,v,Action.CLOSE,15,0)
	check(B.Motion.rolling_cover(b,g,tank),"a single tank with a live sight can cover a trailing foot section")
	var prev:=tank.pos
	b.map.budget=B.Terrain.ROUTES_PER_STEP
	B.Motion.move(b,tank,g)
	check(tank.pos!=prev and tank.pos.distance_to(prev)<=1.60*b.DT+.0001,"a rolling escort advances without racing ahead")
	v.seen=b.time-1
	check(not B.Motion.rolling_cover(b,g,tank),"loss of contact immediately releases rolling cover")
	spot(b,v)
	tank.incoming=b.time
	check(not B.Motion.rolling_cover(b,g,tank),"no rolling restriction when the hull comes under fire")
	tank.incoming=-100
	g.tempo=B.Group.Tempo.PRESSURE
	check(not B.Motion.rolling_cover(b,g,tank),"the direct pace takes precedence")
	g.tempo=B.Group.Tempo.TOGETHER
	foot.disengage()
	check(not B.Motion.rolling_cover(b,g,tank),"a missing partner cannot slow the advance")

func corner():
	var b:=field(0,[{"kind":"house","at":[303,400],"size":[10,10,9]}])
	var g:=b.groups[0]
	var u:=add(b,0,0,P)
	var v:=add(b,1,6,P+Vector2(172,0))
	advance(b)
	var goal:=u.goals.duplicate()
	var order:=g.order_id
	var moves:=g.history.size()
	check(not A.Geometry.visible(b,u.pos,u,v),"no shot through an intervening house")
	A.plan(b,g)
	check(not u.engagement,"a hidden target cannot guide a sidestep")
	spot(b,v)
	u.review_at=b.time
	A.plan(b,g)
	check(u.engagement!=null and u.engagement.marks.size()==1,"nearby corner offers an early firing position")
	if not u.engagement or u.engagement.marks.is_empty(): return
	var step:=u.engagement.marks[0]
	var w:Dictionary=u.model.weapons[u.engagement.slot]
	check(A.Route.reachable(b,u,P,step) and A.Route.ray(b,u,v,w,step),"soldiers can reach the position and see around the corner")
	check(step.distance_to(goal[0])<P.distance_to(goal[0]) and absf(step.y-P.y)>1.,"make forward and lateral progress together")
	check(u.goals==goal and u.leg==0 and g.history.size()==moves and g.order_id==order,"does not consume the order or add an undo step")
	Cmd.apply(b,Cmd.order([0],b.MOVE,PackedVector2Array([P+Vector2(0,50)])))
	check(not u.engagement and g.mode==b.MOVE,"a direct command interrupts the sidestep")

func fragments():
	var b:=field(0,[{"kind":"house","at":[260,400],"size":[12,14,9]}])
	var foot:=add(b,0,0,P)
	var across:=P+Vector2(35,0)
	var open:=P+Vector2(0,35)
	check(b.weapons.fragment(b,foot,open,P,1.)==1.,"no fragment bonus in the open")
	check(b.weapons.fragment(b,foot,across,P,1.)<1.,"a wall screens an infantry position")
	foot.garrison=0
	check(b.weapons.fragment(b,foot,across,Vector2(260,400),1.)==1.,"do not apply the occupied wall twice")
	check(b.weapons.fragment(b,foot,P,P,1.)==1.,"direct blast keeps full power")

func urban_retry():
	# A long approach cut through a house on its first leg. Reuse the
	# coordinates of that late order to exercise the actual city geometry.
	var b:=B.new(870912,B.Maps.load_map(B.Maps.folder("moscow"),true,false))
	b.configure_versus(false)
	var a:=Vector2(4409.020996,2030.533691)
	var goal:=Vector2(1558.511475,1358.120117)
	var u:=add(b,0,6,a)
	u.pos=a
	u.goals=PackedVector2Array([goal])
	u.leg=0
	var m=b.map
	m.budget=24
	var direct:PackedVector2Array=m.route(a,goal,u.swim,u.clearance)
	var key:=Vector3i(m.anchor(a,u.swim),m.anchor(m.safe_point(goal,u.swim,u.clearance),u.swim),int(u.swim))
	check(m.corridors.has(key),"Moscow approach has a connected path")
	if not m.corridors.has(key): return
	var saved:PackedVector2Array=m.corridors[key].duplicate()
	var searches:int=m.searches
	u.route_attempt=2
	m.budget=0
	var route:=B.Progress.route(b,u)
	check(not route.is_empty() and route[-1].is_equal_approx(goal),"a blocked shortcut must not stall a long approach")
	check(not direct.is_empty() or route.size()>1,"recover original bends, never add a straight line through buildings")
	check(m.corridors[key]==saved and m.searches==searches and m.budget==0,"a retry preserves the shared route and consumes no new searches")
	check(u.leg==0 and u.goals==PackedVector2Array([goal]),"retain the original order through a local detour")
	var p:=a
	for q in route:
		check(m.passable(p,q,u.swim,u.clearance),"every recovered link clears terrain and buildings")
		p=q
	m.corridors[key]=PackedVector2Array()
	check(m.foot_bends(a,goal,u.swim,u.clearance).is_empty(),"never invent a crossing for a disconnected approach")
	m.corridors[key]=saved

func _init():
	urban_retry()
	boarding_contact()
	turret_timer()
	fragments()
	corner()
	rolling_escort()
	blocked_lift()
	lift_queues()
	profile()
	posture()
	sector()
	street()
	print("INFANTRY_ACTIONS checks ",checks," failures ",failures)
	quit(int(failures>0))
