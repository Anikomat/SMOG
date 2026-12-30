extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Pace=Battle.Pace
var failures:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func _init():
	var tiles:=PackedByteArray()
	tiles.resize(60*60)
	var b:=Battle.new(3819,{"extent":480,"grid":tiles,"elevation":[]})
	var again:=Battle.new(3819,b.data)
	for i in b.data.units.size():
		var m:Dictionary=b.data.units[i]
		var copy:Dictionary=again.data.units[i]
		check(m.speed==copy.speed and m.weapons.size()==copy.weapons.size(),"reload catalogue "+str(i))
		for j in m.weapons.size():
			check(m.weapons[j].cycle==copy.weapons[j].cycle,"repeated weapon scaling "+str(i))
		if m.has("aa"): check(m.aa.cycle==m.weapons[0].cycle,"air defence "+str(i))
	for rate in [1,2,4,5]:
		check(is_equal_approx(Pace.elapsed(60.,rate),60.*rate),"clock "+str(rate))
	check(is_equal_approx(Battle.DT,.2),"fixed step")
	check(is_equal_approx(b.data.units[1].weapons[1].cycle,7.2*1.20),"missile cycle")
	check(is_equal_approx(b.data.units[0].weapons[0].cycle,2.*1.20),"rifle cycle")
	var g:=b.groups[0]
	b.map.budget=32
	for spec in [[0,5.2],[6,4.8],[7,4.2],[1,65./1.5],[2,60./1.32],[18,270.]]:
		var start:=Vector2(34,58)
		var u:=b.spawn(g,spec[0],start)
		u.goals=PackedVector2Array([start+Vector2(400,0)])
		if u.aerial: u.velocity=Vector2(u.model.speed,0.)
		var distance:float=spec[1]/3.6/2.
		if not u.aerial:
			var previous:=0.
			for i in 25:
				b.move(u,g)
				var stride:=u.pos.distance_to(u.prev)
				if i==0: check(stride>0. and stride<distance*Battle.DT,"accelerate from rest "+str(spec[0]))
				check(stride+.00002>=previous and stride<=distance*Battle.DT+.00002,"speed envelope "+str(spec[0]))
				previous=stride
			start=u.pos
		for i in 25: b.move(u,g)
		check(absf(u.pos.distance_to(start)-distance*5.)<.001,"5s march "+str(spec[0]))
		print("unit ",spec[0]," distance in 5 sim seconds ",u.pos.distance_to(start))
	check(is_equal_approx(Pace.elapsed(1.,1)*Pace.from_kmh(36.),5.),"wall march")
	check(is_equal_approx(Pace.elapsed(1.,1)/Pace.RELOAD,1./1.2),"wall fire")
	metric_bounds()
	print("TEMPO checks ",checks," failures ",failures)
	quit(int(failures>0))

func metric_bounds():
	var tiles:=PackedByteArray()
	tiles.resize(200*200)
	var b:=Battle.new(123,{"extent":1600,"grid":tiles,"elevation":[]})
	var here:=Vector2(50,100)
	var enemy=b.spawn(b.groups[1],5,here+Vector2.RIGHT*100.)
	for probe in [[0,0,400],[1,0,2000],[2,0,2500],[6,0,500],[7,0,2000]]:
		var u=b.spawn(b.groups[0],probe[0],here)
		var w:Dictionary=u.model.weapons[probe[1]]
		var edge:Vector2=here+Vector2.RIGHT*(probe[2]/2.)
		check(b.weapons.Geometry.can_reach(b,u,enemy,w,here,edge,-1,false),"in range "+str(probe))
		check(not b.weapons.Geometry.can_reach(b,u,enemy,w,here,edge+Vector2.RIGHT,-1,false),"out of range "+str(probe))
		check(is_equal_approx(Pace.metres(w.range),probe[2]),"metres "+str(probe))
	var cat:Array=b.data.units
	check(cat[19].aa.range==1010 and cat[20].aa.range==2080 and cat[0].manpads.range==835,"AA metres")
	check(cat[1].sight==560 and cat[4].weapons[0].range==8650,"sight and indirect fire")
	var road:=PackedByteArray()
	road.resize(60*60)
	road.fill(1)
	var road_map:=Battle.new(388,{"extent":480,"grid":road,"elevation":[]})
	road_map.map.budget=32
	for row in [[1,65.],[2,60.],[5,80.]]:
		var start:=Vector2(40,40+row[0]*50)
		var u=road_map.spawn(road_map.groups[0],row[0],start)
		u.goals=PackedVector2Array([start+Vector2(360,0)])
		for i in 25: road_map.move(u,road_map.groups[0])
		start=u.pos
		for i in 50: road_map.move(u,road_map.groups[0])
		var actual:=start.distance_to(u.pos)*2.*.36
		check(absf(actual-row[1])<.05,"road speed "+str(row))
		print("ROAD ",row[0]," measured ",actual," km/h")
