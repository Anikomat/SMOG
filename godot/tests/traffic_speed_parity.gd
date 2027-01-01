extends SceneTree
## Exercise the actual driver decisions against the sparse reference grid.
const Traffic=preload("res://sim/traffic.gd")
const Squad=Traffic.Squad

class Road:
	var extent:=1600
	var width:=200
	var pitch:=8.
	var has_relief:=false
	var planes:=PackedVector4Array()
	var heights:=PackedInt32Array()
	func _init():
		planes.resize(width*width)
		heights.resize(width*width)
	func altitude(_p): return 0.
	func passable(_a,_z,_swim,_r): return true

var map:=Road.new()
var living:Array[Squad]=[]
var time:=42
var fast:=Traffic.new()
var slow:=Traffic.new()
var errors:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	errors+=1
	if errors<=8: printerr("FAIL ",label)

func driver(id:int,p:Vector2) -> Squad:
	var u:=Squad.new()
	u.id=id
	u.team=id%2
	u.role=1+id%3
	u.hp=1.
	u.tracked=u.role==2
	u.model={"wheel_radius":0. if u.tracked else 4.}
	u.pos=p
	u.prev=p-Vector2.RIGHT*(.15*(id%4))
	u.heading=id*.91
	u.goals.append(p+Vector2.from_angle(u.heading)*24.)
	u.route_attempt=id%3
	return u

func layout(pitch:float):
	living.clear()
	for i in 720:
		var p:=Vector2(48,48)+Vector2(i%30,i/30)*pitch
		var u:=driver(i,p)
		living.append(u)
		if i%11==0:
			var foot:=driver(i+1000,p+Vector2(4,1))
			foot.people.foot=true
			for j in 6:
				foot.people.pos.append(foot.pos+Vector2(j,-j))
				foot.people.prev.append(foot.people.pos[j]-Vector2(.2,.3))
				foot.people.health.append(1.)
			living.append(foot)

func compare(u:Squad,dest:Vector2,speed:float,road):
	u.bypass_mark=Vector2.ZERO
	u.yield_until=-1
	var after:=u.bypass_after
	var expected:=slow.safe_speed(u,dest,speed,.2,road)
	var mark:=u.bypass_mark
	var deadline:=u.bypass_after
	var wait:=u.yield_until
	var follow:=u.follow_speed
	u.bypass_after=after
	u.bypass_mark=Vector2.ZERO
	u.yield_until=-1
	var actual:=fast.safe_speed(u,dest,speed,.2,road)
	check(actual==expected and mark==u.bypass_mark and deadline==u.bypass_after and wait==u.yield_until and follow==u.follow_speed,
		"driver %d expected %s got %s"%[u.id,expected,actual])

func parity():
	slow.native=false
	for pitch:float in [32.,15.,7.,4.]:
		layout(pitch)
		fast.rebuild(self)
		slow.rebuild(self)
		check(fast._packed and fast._clearance2.size()==fast.count,"dense index")
		for u in living:
			if u.people.foot:
				u.people.health[1]=0.
				continue
			for speed:float in [0.,1.,8.,26.,36.,88.]:
				u.bypass_after=-1
				compare(u,u.goals[0],speed,map)
				compare(u,u.pos-Vector2.RIGHT*7.,speed,null)
			if u.id%17==1: u.hp=0.
			if u.id%17==2: u.garrison=1
			if u.id%17==3: u.ride=weakref(living[0])
			if u.id%17==4: u.leg=1
			u.heading+=.7
	layout(32.)
	var lead:=living[0]
	var car:=living[-2]
	car.team=lead.team
	car.heading=0.
	fast.rebuild(self)
	slow.rebuild(self)
	car.pos=lead.pos-Vector2(2,0)
	compare(car,lead.pos+Vector2.RIGHT*20.,10.,map)
	check(car.yield_until>time,"second route leg saw stopped vehicle")
	var fresh:=driver(5000,car.pos)
	fresh.heading=0.
	compare(fresh,lead.pos,8.,null)
	check(fresh.yield_until>time,"new driver without a grid row")
	car.ride=weakref(lead)
	living.reverse()
	fast.rebuild(self)
	slow.rebuild(self)
	car.ride=null
	compare(car,lead.pos,8.,null)
	check(car.yield_until>time,"disembarked driver with stale row")
	living.resize(40)
	fast.rebuild(self)
	check(not fast._packed and fast._clearance2.is_empty(),"sparse fallback")

func boundaries():
	layout(32.)
	living.resize(160)
	var foot:=living[1]
	var car:=living[0]
	var center:=Vector2(24,24)
	car.pos=center-Vector2.RIGHT*7.
	foot.people.pos.fill(center)
	foot.people.prev.fill(center)
	fast.rebuild(self)
	slow.rebuild(self)
	check(fast._clearance2[car.traffic_body]==49.,"exact range includes border copies")
	check(fast.forward_bodies(car,Vector2.RIGHT,7.).size()==24,"six seats in four cells")
	compare(car,center,8.,null)
	# Sweep across either side of the gap at arbitrary headings. Each
	# query starts from a new position relative to the frozen pedestrian.
	var rng:=RandomNumberGenerator.new()
	rng.seed=43291
	var stopped:=0
	for i in 4000:
		car.heading=rng.randf_range(-PI,PI)
		var axis:=Vector2.from_angle(car.heading)
		var gap:=.89+.34+.38+rng.randf_range(-.00001,.00001)
		car.pos=center-axis*rng.randf_range(2.,3.)+axis.orthogonal()*gap
		compare(car,car.pos+axis*20.,rng.randf_range(7.,18.),null)
		if car.yield_until>time: stopped+=1
	check(stopped>1000 and stopped<3000,"pedestrian tangent bracket")
	# A driver can be collecting this very squad. Its members must still
	# count when the rider link clears without rebuilding the index.
	car.heading=0.
	car.pos=center-Vector2.RIGHT*2.
	car.rider=weakref(foot)
	compare(car,center,8.,null)
	check(car.yield_until<0,"loading exception")
	car.rider=null
	compare(car,center,8.,null)
	check(car.yield_until>time,"live rider change")
	# More neighbours than the bounded duplicate scan, first occurrence
	# ordering and a parked obstacle with matching bypass side.
	car.pos=center-Vector2.RIGHT*10.
	foot.ride=weakref(car)
	for u in living:
		if u==car or u.people.foot: continue
		u.pos=center+Vector2.DOWN*(u.id%5)*.25
		u.prev=u.pos
		u.team=car.team
		u.leg=1
	fast.rebuild(self)
	slow.rebuild(self)
	compare(car,center+Vector2.RIGHT*20.,8.,map)
	check(car.bypass_mark.is_finite() and car.bypass_after==time+18,"passing side and timer")

func batch(grid) -> int:
	var start:=Time.get_ticks_usec()
	grid.rebuild(self)
	for u in living:
		if u.people.foot: continue
		u.bypass_after=-1
		grid.safe_speed(u,u.goals[0],8.,.2,map)
	return Time.get_ticks_usec()-start

func timing():
	for pitch:float in [32.,12.,5.]:
		layout(pitch)
		batch(fast)
		var samples:=PackedInt32Array()
		for i in 31: samples.append(batch(fast))
		samples.sort()
		print("Traffic rebuild + 720 queries, spacing ",pitch," median us ",samples[15])

func _init():
	if not fast.native:
		printerr("Requires SmogKernel")
		quit(1)
		return
	parity()
	boundaries()
	timing()
	print("Traffic speed parity ",checks," checks, ",errors," errors")
	quit(int(errors!=0))
