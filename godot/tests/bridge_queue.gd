extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
var checks:=0
var errors:=0
var closest:=INF
var overlap:=0

func check(ok:bool,detail:String):
	checks+=1
	if ok: return
	errors+=1
	if errors<10: printerr("FAIL ",detail)

func field() -> Battle:
	closest=INF
	overlap=0
	var grid:=PackedByteArray()
	grid.resize(40*40)
	grid.fill(1)
	for y in 40:
		for x in range(16,23):
			grid[y*40+x]=6 if y in [19,20] else 5
	var b:=Battle.new(471,{"extent":320,"grid":grid,"elevation":[],"points":[[244,160,-1]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	return b

func car(b:Battle,model:int,x:float,to:float) -> Squad:
	var u:=b.spawn(b.groups[0],model,Vector2(x,160))
	u.swim=false
	u.goals=PackedVector2Array([Vector2(to,160)])
	u.route=u.goals.duplicate()
	if x>to: u.heading=PI
	return u

func step(b:Battle):
	b.time+=1
	b.map.budget=32
	for u in b.living: b.move(u,b.groups[0])
	b.spacing.apply(b.living,b.map)
	b.traffic.rebuild(b)
	b.traffic.contacts(b)
	for i in b.living.size():
		var u:=b.living[i]
		u.orient(b.time)
		check(b.map.tiles[b.map.index(u.pos)]!=5,"no water shortcut")
		for j in i:
			var gap:=u.pos.distance_to(b.living[j].pos)-b.traffic.radii[i]-b.traffic.radii[j]
			closest=minf(closest,gap)
			if gap<-.001: overlap+=1

func crossing(scene:int):
	var b:=field()
	var lead:=car(b,2,153,276)
	if scene==0:
		for i in 5: car(b,[3,1,8,2,3][i],145.-8.*i,265.-11.*i)
		lead.crash_until=23
	elif scene==1:
		lead.goals.clear()
		lead.route.clear()
		car(b,3,98,254)
	else:
		lead.pos=Vector2(111,160)
		lead.prev=lead.pos
		lead.before=lead.pos
		car(b,1,205,69)
	b.traffic.rebuild(b)
	for tick in 280: step(b)
	print("BRIDGE ",scene," gap ",closest," overlap ",overlap," crashes ",b.discipline.crashes[0])
	check(not overlap and not b.discipline.crashes[0],"no overlaps or crashes "+str(scene))
	for u in b.living:
		if not u.goals.is_empty():
			check(u.leg==1 and u.pos==u.goals[0],"exact arrival "+str([scene,u.id,u.pos,u.goals]))
		else: check(u.pos==Vector2(153,160),"stationary vehicle not shoved")

func parking():
	var b:=field()
	var g:=b.groups[0]
	var u:=car(b,3,190,244)
	var line:=PackedVector2Array([Vector2(244,150),Vector2(244,170)])
	b.issue(g,b.ADVANCE,line)
	for t in 100: step(b)
	var parked:=u.pos
	check(u.leg==1 and u.pos==u.goals[0],"initial parking")
	for t in 28:
		if t%7==0:
			g.path.clear_points()
			for p in line: g.path.add_point(p+Vector2.RIGHT*(2. if t%14==0 else -2.))
			b.assign(g,u,0)
		step(b)
		check(not u.moving and u.pos==parked,"no repartition jitter")
	line[0].x-=2.
	line[1].x-=2.
	b.issue(g,b.ADVANCE,line)
	check(u.leg==0 and u.goals[0]!=parked,"explicit short adjustment")
	for t in 100: step(b)
	check(u.leg==1 and u.pos==u.goals[0],"reach adjusted parking")

func occupied_bend():
	var b:=field()
	var truck:=car(b,5,153.,153.)
	truck.goals.clear()
	truck.route.clear()
	var u:=car(b,2,148.8,225.)
	u.goals.insert(0,truck.pos)
	u.route=PackedVector2Array([truck.pos])
	b.traffic.rebuild(b)
	for t in 180:
		b.Progress.track(b,b.groups[0],u)
		step(b)
	check(u.leg==2 and u.pos==Vector2(225,160),"replan around occupied intermediate mark")
	check(not overlap and truck.pos==Vector2(153,160),"no clipping through parked truck")

func _init():
	for scene in 3: crossing(scene)
	parking()
	occupied_bend()
	print("BRIDGE QUEUE ",checks," checks ",errors," failures")
	quit(int(errors>0))
