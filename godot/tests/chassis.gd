extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const Eras=Battle.Eras
var failed:=0
var checks:=0
var arcs:=0
var backing:=0
var slides:=0
var furthest:=0.
var turns:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failed+=1
		if failed<=12: printerr("FAIL ",what)

func course():
	var grid:=PackedByteArray()
	grid.resize(80*80)
	var b:=Battle.new(129,{"extent":640,"grid":grid,"elevation":[]})
	b.pilot=[false,false]
	b.map.budget=64
	return b

func inspect(u:Squad):
	var yaw:=angle_difference(u.turn_from,u.heading)
	var delta:=u.pos-u.prev
	var dist:=delta.length()
	var axis:=Vector2.from_angle(u.turn_from+yaw*.5)
	var slip:=absf(delta.cross(axis))
	var radius:float=u.model.wheel_radius
	furthest=maxf(furthest,slip)
	slides+=int(slip>.0004)
	check(slip<.0004,"lateral motion "+str([u.model.name,slip,yaw,delta,u.heading]))
	check(absf(yaw)<=u.model.hull_step/u.crew_delay()+.00001,"angular budget")
	if dist>.002 and delta.dot(axis)<0.: backing+=1
	if absf(yaw)<.0001: return
	turns+=1
	if dist>.0001: arcs+=1
	if dist>.0001 or radius>0.:
		check(dist+.0002>=2.*maxf(Battle.Drive.TRACK_RADIUS,radius)*absf(sin(.5*yaw)),"minimum radius "+str([u.model.name,dist,yaw]))

func drive(b,u:Squad,dest:Vector2,ticks:int,evade:=false):
	var g=b.groups[0]
	u.goals=PackedVector2Array([dest])
	u.route.clear()
	u.leg=0
	u.waypoint=0
	if evade:
		u.avoid=dest
		u.avoid_until=b.time+ticks+1
	var total:=0.
	for i in ticks:
		b.time+=1
		b.map.budget=64
		b.move(u,g)
		u.orient(b.time)
		inspect(u)
		total+=u.pos.distance_to(u.prev)
		check(b.map.tiles[b.map.index(u.pos)]!=5,"dry course")
		if u.pos.distance_to(dest)<.001: break
	u.avoid_until=0
	check(u.pos.distance_to(dest)<.001,"arrival "+str([u.model.name,u.pos,dest,"yaw",u.heading,"route",u.route,total]))
	return total

func individual():
	var b=course()
	for era in 3:
		for id in [1,2,3,4,5,8,9,10,11,12,13,14,15,16,17,19,20]:
			var u:Squad=b.spawn(b.groups[0],Eras.sku(id,era),Vector2(125,120))
			var on_tracks:bool=id not in [3,5,8,17,20] or (id==20 and era==Eras.LATE)
			check(u.tracked==on_tracks and (u.model.wheel_radius==0.)==on_tracks,"terrain and steering use same chassis "+u.model.name)
			for goal in [Vector2(229,156),Vector2(224,86),Vector2(47,89),Vector2(46,90),Vector2(45,89)]:
				drive(b,u,goal,360)
			var old:=u.travel
			drive(b,u,u.pos-Vector2.from_angle(u.heading+.26)*10.,120,true)
			check(u.travel<old,"reverse animation")
			b.groups[0].units.clear()
			b.living.clear()

func platoon():
	var b=course()
	var g=b.groups[0]
	var jams:=0
	for i in 18:
		var u:Squad=b.spawn(g,[2,8,5,1,3,17][i%6],Vector2(92-(i/6)*10,295+(i%6)*4))
		u.goals=PackedVector2Array([Vector2(285+i*3,250+(i%6)*24)])
		u.route=u.goals.duplicate()
	for i in 410:
		b.time+=1
		b.map.budget=64
		for u in g.units: b.move(u,g)
		b.spacing.apply(b.living,b.map)
		for u in g.units:
			if u.steering_force.length_squared()>.001: jams+=1
			u.orient(b.time)
			inspect(u)
	check(jams>10,"crowded column steered around allies")
	for u in g.units: check(u.leg==1 and u.pos.distance_to(u.goals[0])<.001,"column arrival "+u.model.name)

func crossings():
	# The 8-wide bridge forces a real bend at the river. No early
	# completion, lateral correction or water shortcut is permissible.
	var grid:=PackedByteArray()
	grid.resize(30*30)
	for y in 30:
		for x in range(12,17): grid[x+y*30]=6 if y==20 else 5
	var b:=Battle.new(751,{"extent":240,"grid":grid,"elevation":[]})
	b.pilot=[false,false]
	var g=b.groups[0]
	for id in [1,2,3,4,5,8,9,10,11,12,13,14,15,16,17,19,20]:
		var start:=Vector2(40,48)
		var end:=Vector2(195,48)
		var u:=b.spawn(g,id,start)
		u.swim=false
		drive(b,u,end,780)
		drive(b,u,start,780)
		g.units.clear()
		b.living.clear()

func _init():
	individual()
	crossings()
	platoon()
	print("DRIVE arcs ",arcs," backing ",backing," turns ",turns," slip ",furthest," slides ",slides," checks ",checks," failures ",failed)
	quit(int(failed>0))
