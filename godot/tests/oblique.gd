extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Arena=preload("res://tests/arenas.gd")
const P:=Vector2(191.,187.)
var checks:=0
var failures:=0
var parity:=0

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<9: printerr("FAIL ",why)

func block(yaw:float):
	var data:=Arena.arena(8653,0)
	data.grid.fill(0)
	data.environment={"objects":[{"kind":"house","at":[P.x,P.y],"size":[54.,8.,21.],"yaw":yaw}]}
	var b:=Battle.new(156,data)
	b.pilot=[false,false]
	var map=b.map
	var objects=b.environment.props
	var walls=map.structures
	var axis:=Vector2.from_angle(yaw)
	var normal:=Vector2(-axis.y,axis.x)
	var clear:=P+normal*8.
	var end:=P+axis*25.
	check(walls.first(end,end).y==0. and walls.first(clear,clear).y<0.,"solid end, empty corner")
	check(absf(objects.distance(clear,0)-4.)<.002 and objects.distance(end,0)==0.,"distance to actual wall")
	check(not map.passable(P-axis*36.,P+axis*36.,false) and map.passable(clear-axis*36.,clear+axis*36.,false,1.3),"sidewalk follows wall")
	var path:PackedVector2Array=walls.detour(map,P-normal*16.,P+normal*16.,false,1.1)
	check(path.size()>=3,"turn around real corners")
	var start:=P-normal*16.
	for p in path:
		check(map.passable(start,p,false,1.1),"safe detour")
		start=p
	var exit_at:Vector2=walls.outside(map,end,false,1.2)
	check(exit_at.distance_to(end)<4. and walls.first(exit_at,exit_at,1.2).y<0.,"nearest exit")
	check(walls.first(P-normal*20.,P+normal*20.,0.,4.,4.).y==0. and walls.first(P-normal*20.,P+normal*20.,0.,65.,65.).y<0.,"window and roof heights")
	var rng:=RandomNumberGenerator.new()
	rng.seed=28415
	var native:bool=walls.native
	for i in 2000:
		var a:=P+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.,70.)
		var z:=P+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(0.,70.)
		var pad:=rng.randf_range(0.,1.55)
		var top:=rng.randf_range(0.,60.)
		var arc:=rng.randf_range(0.,12.)
		walls.native=false
		var ref:Vector2=walls.first(a,z,pad,top,2.,-1,-1,arc)
		walls.native=native
		if native:
			var hit:Vector2=walls.first(a,z,pad,top,2.,-1,-1,arc)
			check(ref==hit,"native/script ray mismatch "+str([yaw,i,ref,hit]))
			parity+=1
		var off:=a-P
		var inside:=absf(axis.dot(off))<=27.+pad and absf(normal.dot(off))<=4.+pad
		check(inside==(walls.first(a,a,pad).y==0.),"oriented point test")
	var g=b.groups[0]
	g.roster.append(0)
	g.size+=1
	var u:=b.spawn(g,0,P+normal*9.)
	u.house_goal=0
	b.quarters.enter(b,u)
	for p:Vector2 in u.people.pos: check(walls.contains(0,p) and objects.distance(p,0)==0.,"soldier inside facade")
	b.environment.damage(0,objects.full[0]*2.,false)
	b.environment.flush(b)
	check(walls.first(end,end).y<0. and map.passable(P-axis*36.,P+axis*36.,false),"demolition frees complete rotated lot")

func _init():
	for angle in [-71.,-42.,-10.,8.,27.,45.,83.,121.]: block(deg_to_rad(angle))
	print("OBLIQUE checks ",checks," native parity ",parity," failures ",failures)
	quit(int(failures>0))
