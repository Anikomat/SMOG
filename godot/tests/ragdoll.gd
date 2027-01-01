extends SceneTree
const Doll=preload("res://view/ragdoll.gd")
var checks:=0
var failures:=0
var max_error:=0.
var bound:=0.
var highest:=0.
var hip_height:=0.
var max_steps:=0
var total:=0
var counters:=[0,0,0]

func expect(state:bool,label:String):
	checks+=1
	if not state:
		failures+=1
		if failures<15: printerr("RIG ERROR ",label)

func make(n:int) -> Doll:
	var doll:=Doll.new()
	var angle:=fposmod(n*1.251,TAU)
	var start:=n%Doll.PHASES
	var travel:=Vector2.from_angle(angle)*2.7 if start>=4 and start<28 else Vector2.ZERO
	var normal:=Vector3.UP
	if n>=5*Doll.PHASES: normal=Vector3(.16,-1.,-.25).normalized()*-1.
	doll.start((n/Doll.PHASES)%5,start,angle,travel,Vector2.from_angle(n*2.715),n%4==1,n*25+1,normal)
	if n>=5*Doll.PHASES: doll.walls.append(Rect2(.59,-1.86,1.81,4.))
	return doll

func exercise(n:int,poses:PackedVector3Array):
	var d:=make(n)
	var initial:=d.at(0.).duplicate()
	var early:=d.at(.125)
	var repeated:=d.at(.125)
	expect(early==repeated and early!=initial,"pause "+str(n))
	var q:=d.at(2.6)
	expect(d.sleeping and d.at(15.)==q and q.size()==Doll.JOINTS,"sleep "+str(n))
	highest=maxf(highest,q[2].dot(d.up))
	hip_height=maxf(hip_height,q[0].dot(d.up))
	var peak:=0.
	for j in q.size():
		expect(q[j].is_finite() and q[j].dot(d.up)>=Doll.RADII[j]-.0003,"contact "+str([n,j,q[j]]))
		if n>=5*Doll.PHASES: expect(not d.walls[0].grow(Doll.RADII[j]-.002).has_point(Vector2(q[j].x,q[j].z)),"wall "+str([n,j]))
		bound=maxf(bound,q[j].length())
		if j<15: peak=maxf(peak,q[j].dot(d.up))
	for j in Doll.BONES.size():
		var e:Array=Doll.BONES[j]
		var error:=absf(q[e[0]].distance_to(q[e[1]])-d.lengths[j])
		max_error=maxf(max_error,error)
		expect(error<.058,"stretch "+str([n,j,error]))
	expect(peak<.79 and q[2].dot(d.up)<.56,"grounded "+str([n,peak,q[2]]))
	max_steps=maxi(max_steps,d.step)
	total+=d.step
	if n<5*Doll.PHASES:
		var tilt:=(q[1]-q[0]).cross(q[6]-q[5]).normalized().dot(d.up)
		counters[0 if tilt<-.45 else 1 if tilt>.45 else 2]+=1
		if peak<.46 and q[2].y<.301 and q[0].y<.291 and poses.size()<96*17: poses.append_array(q)
	if n%7==3:
		var other:=make(n)
		var t:=0.
		while t<2.61:
			other.at(t)
			t+=.033
		expect(other.points==q,"frame rate "+str(n))

func bank(write:bool):
	if write:
		var frames:=PackedVector3Array()
		for kit in 5:
			for phase in Doll.PHASES:
				for side in 2:
					var d:=Doll.new()
					var n:=(kit*Doll.PHASES+phase)*2+side
					var direction:=Vector2.RIGHT if side==0 else Vector2.LEFT
					var speed:=Vector2(1.75,0.) if phase>=4 and phase<28 else Vector2.ZERO
					d.start(kit,phase,0.,speed,direction.rotated(.32*sin(n)),n%5==2,n*598+7)
					for frame in Doll.SAMPLES: frames.append_array(d.at(float(frame)/Doll.RATE))
		var f:=FileAccess.open(Doll.TRACK,FileAccess.WRITE)
		f.store_buffer(var_to_bytes(frames))
		f.close()
	for kit in 5:
		for phase in Doll.PHASES:
			for side in 2:
				var d:=Doll.new()
				d.sampled(kit,phase,0.,Vector2.RIGHT if side==0 else Vector2.LEFT,Vector3.UP)
				expect(d.at(0.)==Doll.pose(kit,phase),"overload starts on live pose")
				var early:=d.at(.19).duplicate()
				expect(not d.sleeping and d.at(.19)==early,"paused overload")
				var result:=d.at(3.)
				expect(d.sleeping and result[2].y<.51 and result[9].y>=.093,"settled crowd "+str([kit,phase,side,result[2]]))

func _init():
	var poses:=PackedVector3Array()
	var start:=Time.get_ticks_msec()
	var samples:=6*Doll.PHASES
	for n in samples: exercise(n,poses)
	print(samples," falls in ",Time.get_ticks_msec()-start,"ms, frames ",total/samples," max ",max_steps," bounds ",bound," stretch ",max_error," head ",highest," hip ",hip_height," facing ",counters," poses ",poses.size()/17)
	expect(poses.size()>=48*17,"rest variety")
	if "--bake" in OS.get_cmdline_user_args() and failures==0:
		var out:=FileAccess.open(Doll.BAKED,FileAccess.WRITE)
		out.store_buffer(var_to_bytes(poses))
		out.close()
	expect(mini(counters[0],counters[1])>=32,"varied resting orientation")
	if failures==0: bank("--bake" in OS.get_cmdline_user_args())
	print("RAGDOLL checks ",checks," failures ",failures)
	quit(int(failures>0))
