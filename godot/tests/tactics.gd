extends SceneTree
const Main=preload("res://view/main.gd")
const Battle=Main.Battle
var failures:=0

func check(ok:bool,why:String):
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func test_foot():
	var grid:=PackedByteArray()
	grid.resize(900)
	var h:=PackedInt32Array()
	h.resize(900)
	for i in range(11,19): grid[i*30+9]=2
	var b:=Battle.new(42,{"extent":240,"grid":grid,"elevation":h,"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],"points":[[120,120,-1]]})
	b.pilot=[false,false]
	var g:=b.groups[0]
	g.size=1
	var u:=b.spawn(g,0,Vector2(82,120))
	g.mode=b.ADVANCE
	u.contact_until=50
	u.contact=Vector2(120,120)
	u.shape=1
	u.people.deploy(b,u,g)
	var covered:=0
	var closest:=INF
	for j in 6:
		var p:=u.pos+u.people.offset[j]
		if grid[b.map.index(p)]==2: covered+=1
		for i in j:
			closest=minf(closest,u.people.offset[j].distance_to(u.people.offset[i]))
	print("covered ",covered," min spacing ",closest)
	check(covered>0 and closest>4,"cover and separation")
	# Give the covering element a real, legally spotted target.
	var enemy:=b.spawn(b.groups[1],0,Vector2(120,120))
	u.goals=PackedVector2Array([Vector2(155,120)])
	u.people.reload_at.fill(0)
	b.tactics.approach.Relay.prepare(b,g,u)
	check(u.people.watch==0,"report alone cannot support a bound")
	enemy.seen=10
	var index:=floori(enemy.pos.x/64.)+floori(enemy.pos.y/64.)*b.weapons.side
	var bucket:Array=b.weapons.bins[1][index]
	bucket.append(enemy)
	b.weapons.active.append(bucket)
	b.tactics.approach.Relay.prepare(b,g,u)
	check(u.people.watch!=0,"usable weapons take over")
	var was:=u.people.pos.duplicate()
	u.pos+=Vector2(1,0)
	u.people.follow(b,u)
	var stopped:=0
	for i in 6:
		if was[i]==u.people.pos[i]: stopped+=1
	check(stopped>0 and stopped<6,"some cover while others move")
	var w:Dictionary=u.model.weapons[0]
	for y in 30: b.map.tiles[13+y*30]=4
	check(not b.weapons.member_target(b,u.pos,enemy,w,0).is_finite(),"occlusion between individual muzzles and targets")
	for y in 30: b.map.tiles[13+y*30]=0
	check(b.weapons.member_target(b,u.pos,enemy,w,0).is_finite(),"clear individual shot")
	u.hold_fire=true
	u.next_plan=8
	enemy.seen=10
	u.people.reload_at.fill(0)
	b.weapons.resolve(b)
	check(u.ammo==100,"fire discipline")
	u.hold_fire=false
	b.weapons.resolve(b)
	check(u.ammo<100,"resume fire")
	check(not Battle.Tactics.new().load_model("res://assets/rotation_net.json"),"reject unrelated model")

func run_map(i:int):
	var config:Dictionary={}
	if i>=0: config=JSON.parse_string(FileAccess.get_file_as_string(Main.winter_folder(i)+"/map.json"))
	var session:=Main.Session.new(config)
	var b:=session._battle
	b.pilot=[true,true]
	for tick in 85: b.step()
	b.income=0
	b.money=[0.,0.]
	check(b.tactics.calls[0]>0 and b.tactics.calls[1]>=2,"both layers active")
	var commander=b.tactics.commanders[0]
	check(commander!=null and commander==b.tactics.commanders[1] and commander.calls.min()>0 and commander.samples.is_empty(),"self-play commander on both teams")
	check(b.tactics.samples.is_empty(),"no training logs in live match")
	for s in 2:
		var group:=b.groups[s]
		check(group.plan_order>0 and group.line.size()==2,"AI draws lines on map "+str(i))
		check(group.center.distance_to(group.entry)>10,"teams move away from entry")
		for p in group.line:
			check(p.is_finite() and b.map.tiles[b.map.index(p)]!=5,"dry order")
	var line:=PackedVector2Array([b.points[0],b.points[1]])
	session._apply(["order",[0],b.COLUMN,line])
	for tick in 21: b.step()
	check(not b.pilot[0] and b.groups[0].line==line and b.groups[0].mode==b.COLUMN,"manual order retained")
	b.pilot[0]=true
	# Longer approach on the wider front, same required combat event.
	for tick in ceili(.4*b.map.extent):
		b.step()
		if b.weapons.fired>0: break
	check(b.weapons.fired>0,"live contact "+str(i))
	print("map ",i," tick ",b.time," squads ",b.living.size()," inference ",b.tactics.calls," volleys ",b.weapons.fired)

func _init():
	test_foot()
	for i in range(-1,Main.WINTER.size()): run_map(i)
	print("TACTICS failures ",failures)
	quit(int(failures>0))
