extends SceneTree
## Compare the numeric kernel with the reference under mixed road, climate,
## supply and threat conditions, including zero-length links.
const Battle=preload("res://sim/battle.gd")
const Supply=Battle.Rotation.FieldSupply
const Arenas=preload("res://tests/arenas.gd")
var errors:=0

func _init():
	if not Supply.packed_cost:
		print("FREIGHT COST skipped, kernel unavailable")
		quit(int("--require-native" in OS.get_cmdline_user_args()))
		return
	var rng:=RandomNumberGenerator.new()
	rng.seed=83815
	var b:=Battle.new(330,Arenas.arena(64,0))
	var t:=b.spawn(b.groups[0],5,Vector2(32.,32.))
	for i in b.map.tiles.size():
		b.map.tiles[i]=rng.randi_range(0,6)
		b.map.debris[i]=rng.randf()
	for i in b.front.linked[0].size(): b.front.linked[0][i]=rng.randi_range(0,1)
	var worst:=0.
	for n in 500:
		t.tracked=n%2==0
		b.environment.climate.wet=rng.randf()
		b.environment.climate.pack=rng.randf()
		t.pos=Vector2(rng.randf(),rng.randf())*b.map.extent
		var road:=PackedVector2Array([t.pos])
		for i in 1+n%6:
			road.append(Vector2(rng.randf(),rng.randf())*b.map.extent)
		var points:=PackedVector2Array()
		for i in n%31: points.append(Vector2(rng.randf(),rng.randf())*b.map.extent)
		var ref:=Supply.score(b,t,road,points,17.,false,0)
		var cost:=Supply.RouteCost.new(b,t,points)
		var actual:=Supply.score(b,t,road,points,17.,false,0,cost)
		worst=maxf(worst,absf(actual-ref))
		if not is_finite(actual) or absf(actual-ref)>1.e-12:
			if errors<3: printerr("FAIL path ",n," ref ",ref," native ",actual)
			errors+=1
	print("FREIGHT COST paths 500 max error ",worst," failures ",errors)
	quit(int(errors>0))
