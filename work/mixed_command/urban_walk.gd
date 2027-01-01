extends "res://tests/assault.gd"
## Isolate route planning and movement for two observed orders. Each
## run advances only the indicated squad, without combat or transport.
func _init():
	var b:=B.new(870912,B.Maps.load_map(B.Maps.folder("moscow"),true,false))
	b.configure_versus(false)
	var g:=b.groups[0]
	g.car_lift=false
	g.size=0
	var cases:=[
		[Vector2(4409.020996,2030.533691),Vector2(1558.511475,1358.120117),6],
		[Vector2(4485.130859,3918.165771),Vector2(2351.162842,935.348938),0]
	]
	for job in cases:
		var a:Vector2=job[0]
		var goal:Vector2=job[1]
		g.line.clear()
		g.mode=b.HOLD
		var u:=add(b,0,job[2],a)
		g.mode=b.ADVANCE
		u.pos=a
		u.prev=u.pos
		u.goals=PackedVector2Array([goal])
		u.leg=0
		u.staging=false
		u.car=null
		g.line=u.goals.duplicate()
		var first:=-1
		var middle:=0.
		var elapsed:=0
		var dist:=0.
		for t in 36000:
			elapsed=t+1
			b.time+=1
			b.map.budget=B.Terrain.ROUTES_PER_STEP
			var last:=u.pos
			B.Progress.track(b,g,u)
			B.Motion.move(b,u,g)
			if u.pos!=last:
				if first<0: first=t
				check(b.map.passable(last,u.pos,u.swim,u.clearance),"safe walk")
				dist+=u.pos.distance_to(last)*2.
			if t==839: middle=u.pos.distance_to(a)*2.
			if u.leg>=u.goals.size() or (t>=839 and first<0): break
		check(middle>0.,"the stalled section advanced within the original 168 seconds")
		check(u.leg>=u.goals.size() and u.pos.is_equal_approx(goal),"reached the original endpoint")
		print("WALK ",job[2]," elapsed ",elapsed/5.," initial move ",first/5. if first>=0 else -1.," by 168s ",middle," m, total ",dist," gap ",u.pos.distance_to(goal)*2.," failures ",failures)
	quit(int(failures>0))
