extends SceneTree
## A line of returning supply vehicles meets armour on a shared road,
## with a second column crossing in front of both.
const Battle=preload("res://sim/battle.gd")
var failures:=0

enum { OPPOSING, CROSS, HEAD_ON, UNLOADING, BOXED }
func run(scene:int,variant:=0,packed:=false):
	var grid:=PackedByteArray()
	grid.resize(40*40)
	grid.fill(1)
	var b:=Battle.new(734,{"extent":320,"grid":grid,"elevation":[],"points":[[244,160,-1]]})
	b.pilot=[false,false]
	var g:=b.groups[0]
	var center:=Vector2(200,200)
	var axes:=[Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]
	var lines:=4 if scene in [CROSS,BOXED] else 2
	var wait:=PackedInt32Array()
	var origin:=PackedVector2Array()
	for k in lines:
		var axis:Vector2=axes[k].rotated(variant*.315 if scene==CROSS else 0.)
		axes[k]=axis
		var offset:=34.+float((variant*(k+1)*3)%9) if scene==CROSS else 34.
		if scene in [HEAD_ON,BOXED]: offset=2.+variant
		for j in 6:
			var start:=center-axis*(offset+6.*j)
			var u:=b.spawn(g,5 if k%2 else 2,start)
			u.heading=axis.angle()
			u.goals=PackedVector2Array([center+axis*(100.-j*7.)])
			u.route=u.goals.duplicate()
			if scene==UNLOADING: u.route.insert(0,center)
			if u.role==5:
				u.freight=true
				u.state=b.Rotation.OUTBOUND
			wait.append(0)
			origin.append(start)
	var n:=b.living.size()
	if scene==UNLOADING:
		var truck:=b.spawn(g,5,center)
		truck.state=b.Rotation.WORKING
		truck.freight=true
	var participants:=b.living.size()
	if packed:
		for i in 40: b.spawn(g,2,Vector2(5+i*9,20))
	b.traffic.rebuild(b)
	if packed and not b.traffic._packed:
		printerr("FAIL missing native traffic grid")
		failures+=1
	var worst:=0
	var overlap:=0
	var done:=0
	var passed:=0
	var steps:=0
	for tick in 360:
		b.time+=1
		b.map.budget=32
		for row in participants:
			var u:=b.living[row]
			b.Progress.track(b,g,u)
			b.move(u,g)
		b.spacing.apply(b.living,b.map)
		b.traffic.rebuild(b)
		b.traffic.contacts(b)
		done=0
		steps+=1
		for i in participants:
			var u:=b.living[i]
			u.orient(b.time)
			for j in i:
				var gap:=b.traffic.radii[i]+b.traffic.radii[j]-.001
				if u.pos.distance_squared_to(b.living[j].pos)<gap*gap: overlap+=1
			if i>=n: continue
			if u.leg==1 and u.pos.distance_to(u.goals[0])<.001:
				done+=1
			elif u.pos.distance_squared_to(origin[i])>4.:
				wait[i]=0
				origin[i]=u.pos
			else:
				wait[i]+=1
				worst=maxi(worst,wait[i])
		if tick==119 or (done==n and tick<119):
			for i in n:
				if (b.living[i].pos-center).dot(axes[i/6])>10.: passed+=1
		if done==n: break
	print("JUNCTION ",scene," variant ",variant," packed ",packed," passed@120 ",passed," arrived ",done,"/",n," ticks ",steps," worst ",worst," overlaps ",overlap," crashes ",b.discipline.crashes[0])
	if "--detail" in OS.get_cmdline_user_args():
		for u in b.living:
			if not u.goals.is_empty() and u.pos.distance_to(u.goals[0])>=.001: print(u.goals,u.leg,u.id," ",u.pos," ",snappedf(u.heading,.01)," ",u.route," ",u.waypoint," ",u.route_attempt)
	if scene==UNLOADING and b.living[n].pos!=center: failures+=1
	if done!=n or overlap or b.discipline.crashes[0] or worst>100 or passed<n/3: failures+=1

func _init():
	for scene in 5: run(scene)
	for i in range(1,12): run(CROSS,i)
	for i in range(1,12): run(BOXED,i)
	for i in range(1,12): run(HEAD_ON,i)
	if Battle.Compute.enabled:
		for scene in 5: run(scene,0,true)
	print("JUNCTION failures ",failures)
	quit(int(failures>0))
