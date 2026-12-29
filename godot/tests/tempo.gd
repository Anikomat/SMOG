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
		check(is_equal_approx(Pace.elapsed(60.,rate),51.*rate),"clock "+str(rate))
	check(is_equal_approx(Battle.DT,.2),"fixed step")
	check(is_equal_approx(b.data.units[1].weapons[1].cycle,7.2*1.20),"missile cycle")
	check(is_equal_approx(b.data.units[0].weapons[0].cycle,2.*1.20),"rifle cycle")
	var g:=b.groups[0]
	b.map.budget=32
	for spec in [[0,6.2*.45],[6,5.8*.45],[7,4.8*.45],[1,9.],[2,8.2],[18,270.]]:
		var start:=Vector2(34,58)
		var u:=b.spawn(g,spec[0],start)
		u.goals=PackedVector2Array([start+Vector2(400,0)])
		if u.aerial: u.velocity=Vector2(u.model.speed,0.)
		var distance:float=Pace.from_kmh(spec[1]) if u.aerial else spec[1]*.88*u.speed[0]
		for i in 25: b.move(u,g)
		check(absf(u.pos.distance_to(start)-distance*5.)<.001,"5s march "+str(spec[0]))
		print("unit ",spec[0]," distance in 5 sim seconds ",u.pos.distance_to(start))
	check(is_equal_approx(Pace.elapsed(1.,1)*Pace.MARCH,.748),"wall march")
	check(is_equal_approx(Pace.elapsed(1.,1)/Pace.RELOAD,.7083333333),"wall fire")
	print("TEMPO checks ",checks," failures ",failures)
	quit(int(failures>0))