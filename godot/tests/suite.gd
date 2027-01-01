extends SceneTree
const Battle = preload("res://sim/battle.gd")
var failures := 0

func check(ok: bool, message: String):
	if not ok:
		failures += 1
		printerr("FAIL ", message)

func navigation():
	var tiles := PackedByteArray()
	tiles.resize(30*30)
	for y in 30:
		for x in range(12,17): tiles[x+30*y]=5
	var data := {"extent":240,"grid":tiles,"elevation":[]}
	var river := Battle.Terrain.new(data)
	river.budget=10
	var a := Vector2(40,48)
	var b := Vector2(195,48)
	check(river.route(a,b,false).is_empty(),"dry units cannot cross closed river")
	check(not river.route(a,b,true).is_empty(),"amphibious units can swim")
	for x in range(11,18): tiles[x+30*20]=6
	data.grid=tiles
	var bridge := Battle.Terrain.new(data)
	bridge.budget=10
	var route := bridge.route(a,b,false)
	check(route.size()>1 and route[-1]==b,"narrow bridge detour")
	var prev := a
	for walk in route:
		check(bridge.traversable(prev,walk),"pulled route avoids water")
		prev=walk
	var center := bridge.hex.cell(a)
	var landing := bridge.landing(a,false,7)
	check(bridge.hex.cell(landing)==center and landing!=bridge.landing(a,false,8),"dispersed hex landing")
	var across := bridge.route(a,Vector2(57,172),false)
	check(across.size()==1,"free motion on open ground")
	for n in bridge.land.get_point_connections(center):
		check(bridge.hex.adjacent(center).has(n),"six-neighbor navigation only")

func ammo_effects():
	var fx := preload("res://view/effects.gd").new()
	for spec in [["rifle",10],["mg",5],["hmg",4],["auto",3]]:
		var kind: String=spec[0]
		var every: int=spec[1]
		for start in range(0,every*2,4):
			fx.add([Vector2.ZERO,Vector2(40,0),kind,0,true,[4,.08,.25],start,false])
			var e := fx.events[-1]
			for i in 4:
				check(e.tracer(i)==((start+i+1)%every==0),"belt continuity "+kind)
	fx.add([Vector2.ZERO,Vector2(50,0),"mg",0,true,[6,.058,.19],0,false])
	fx.add([Vector2.ZERO,Vector2(0,25),"mg",0,true,[6,.058,.19],0,false])
	fx.add([Vector2.ZERO,Vector2(50,0),"cannon",0,true,[1,0,.29],0,true])
	fx.add([Vector2.ZERO,Vector2(50,0),"missile",0,true,[1,0,.96],0,false])
	fx.add([Vector2.ZERO,Vector2(180,0),"shell",0,true,[1,0,1.6],0,false])
	var mg := fx.events[-5]
	check(is_equal_approx(mg.flight,2.*fx.events[-4].flight),"world distance determines visual flight")
	check(fx.events[-3].flight<mg.flight and mg.flight<.12 and mg.flight<fx.events[-2].flight,"visual speed ordering")
	check(is_equal_approx(fx.events[-1].flight,1.6),"shell visual sync")
	fx.advance(12.)
	check(fx.events.is_empty(),"effects expire")

func _init():
	ammo_effects()
	navigation()
	var b := Battle.new()
	check(b.living.is_empty() and b.data.units.size() == Battle.Eras.TOTAL and b.data.formations.size() == 9, "catalog")
	b.pilot[1] = false
	var grid := b.front
	for row in [4,5]:
		var id: int = row*grid.width+8
		check(grid.neighbors[id].size()==6,"six neighbors")
		for n in grid.neighbors[id]:
			check(id in grid.neighbors[n] and is_equal_approx(grid.point(n).distance_to(grid.point(id)),grid.DX),"symmetric adjacent hex")
			check(grid.cell(grid.point(id).lerp(grid.point(n),.49))==id,"hex near edge")
			check(grid.cell(grid.point(id).lerp(grid.point(n),.51))==n,"hex across edge")
	var g := b.groups[0]
	check(b.buy(g, [0, 1]) and b.money[0] == 2100, "wallet")
	b.command(0, Battle.ADVANCE, PackedVector2Array([Vector2(120,700), Vector2(120,850)]))
	for i in 5:
		b.step()
	check(g.units.size() == 2 and g.units[0].pos.x <= 10 and g.units[0].goals != g.units[1].goals, "edge & line")
	b.command(0, Battle.COLUMN, PackedVector2Array([Vector2(100,800), Vector2(220,800)]))
	b.step()
	check(g.units[0].goals.size() == 2 and g.mode == Battle.COLUMN, "column")
	var second := b.create(0, "second", 2)
	b.issue_many([0,second.id],Battle.ADVANCE,PackedVector2Array([Vector2(100,600),Vector2(100,1000)]))
	check(g.line[-1].is_equal_approx(second.line[0]) and g.line[0]!=second.line[0], "split frontage")
	b.issue_many([0,second.id],Battle.COLUMN,PackedVector2Array([Vector2(100,600),Vector2(100,1000)]))
	check(g.spear!=null and g.spear==second.spear and g.line==second.line,"shared spearhead")
	var test := Battle.new()
	var walker := test.spawn(test.groups[0],0,Vector2(12,800))
	var origin := walker.pos
	var distance := float(walker.model.speed)*walker.speed[test.map.tiles[test.map.index(origin)]]*Battle.DT
	# Already walking at cruise before crossing two tiny marks in one tick.
	walker.prev=origin-Vector2.RIGHT*distance
	walker.goals=PackedVector2Array([origin,origin+Vector2(.01,0),origin+Vector2(8,0)])
	test.move(walker,test.groups[0])
	check(absf(walker.pos.x-origin.x-distance)<.001,"carry time through short waypoints")
	test.front.update(test)
	var spot := test.front.cell(walker.pos)
	for n in test.front.neighbors[spot]:
		check(test.front.zones[n]==1,"pressure crosses six sides")
	# Keep the cooldown fixture on level ground with no buildings, smoke or cover.
	var tiles:=PackedByteArray()
	tiles.resize(200*200)
	var c := Battle.new(740,{"extent":1600,"grid":tiles,"elevation":[]})
	c.pilot[1] = false
	var p := Vector2(72, 740)
	var u := c.spawn(c.groups[0],1,p)
	var v := c.spawn(c.groups[1],5,p + Vector2(47,0))
	var tank := c.spawn(c.groups[1],2,p + Vector2(40,0))
	# Isolate the three cooldowns from crew losses and the withdrawal AI.
	v.cooldown.fill(100)
	tank.cooldown.fill(100)
	u.cooldown.fill(0)
	var first := u.round_index.duplicate()
	v.seen = 100
	tank.seen = 100
	for tick in 8:
		c.step()
		if not c.weapons.shots.is_empty(): break
	for slot in u.cooldown.size():
		check(u.round_index[slot]==first[slot]+int(u.model.weapons[slot].trace[0]),"each slot advances its own belt")
	check(is_equal_approx(u.ammo,95.4) and u.at_rounds==3 and c.weapons.shots.size() >= 3, "independent slots")
	check(c.weapons.shots.size()>=2 and c.weapons.shots[1][1].distance_to(tank.pos) <= 9.1, "ATGM")
	for i in 8:
		c.step()
	check(is_equal_approx(u.cooldown[1],7.2*Battle.Pace.RELOAD-8*Battle.DT) and is_equal_approx(u.cooldown[2],1.6*Battle.Pace.RELOAD-8*Battle.DT), "independent reload")
	for i in 2: c.step()
	check(u.cooldown[2]>1 and u.cooldown[1]>6 and u.at_rounds==3,"machine gun reloads before ATGM")
	var d := Battle.new(740,{"extent":1600,"grid":tiles,"elevation":[]})
	d.pilot[1] = false
	var cannon := d.spawn(d.groups[0],4,p)
	cannon.cooldown.fill(0)
	d.zone = Vector3(p.x+420,p.y,1)
	d.step()
	check(cannon.ammo == 92 and d.weapons.shells.size() == 1,"barrage")
	for i in 16:
		d.step()
	check(d.weapons.shells.is_empty(), "shell impact")
	for count in ([] if "--functional" in OS.get_cmdline_user_args() else [200, 1000, 2000]):
		bench(count)
	print("FAILURES ", failures)
	quit(1 if failures else 0)

func bench(count: int):
	var session:=preload("res://sim/session.gd").new()
	var b:=session._battle
	b.pilot[1] = false
	for j in count / 20:
		var s := j % 2
		var g := b.create(s, "stress", 1)
		g.size = 20
		var y := 90 + 1400.0 * (j / 2) / (count / 40)
		for i in 20:
			b.spawn(g, int(b.data.formations[(j / 2) % 9].kinds[i]), Vector2(800 + (1 - 2*s) * (20 + (i%5)*29), y + (i / 5)*13))
		b.issue(g, Battle.ADVANCE, PackedVector2Array([Vector2(800,y-55),Vector2(800,y+55)]))
	var samples := []
	var with_frame:=[]
	var sum := Vector4.ZERO
	for i in 40:
		var t := Time.get_ticks_usec()
		b.step()
		if i >= 5:
			samples.append((Time.get_ticks_usec()-t)/1000.0)
			session._snapshot(true)
			with_frame.append((Time.get_ticks_usec()-t)/1000.0)
			sum += Vector4(b.timings[0],b.timings[1],b.timings[2],b.timings[3])
	samples.sort()
	with_frame.sort()
	print(count," simulation + snapshot ms median ",with_frame[17]," p95 ",with_frame[33])
	print(count, " squads / 5Hz ms median ",samples[17]," p95 ",samples[33]," avg phases ",sum/35000," volleys ",b.weapons.fired," remaining ",b.living.size())
