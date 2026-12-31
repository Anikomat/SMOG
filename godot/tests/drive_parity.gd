extends SceneTree
## Compare the native first-leg controller to the complete script controller.
const Battle=preload("res://sim/battle.gd")
const Drive=Battle.Drive
const Squad=Battle.Squad
const Maps=Battle.Maps

func _init():
	if not Drive.native:
		print("DRIVE parity skipped (no native controller)")
		quit(int("--require-native" in OS.get_cmdline_user_args()))
		return
	var b:=Battle.new(482,Maps.load_map(Maps.folder("freight"),true,false))
	var rng:=RandomNumberGenerator.new()
	rng.seed=18722
	var errors:=0
	var checks:=0
	var timings:=[0,0]
	for sku in [2,3,5,8]:
		var car:=b.spawn(b.groups[0],sku,Vector2.ONE*80.)
		for i in 6000:
			var pos:=Vector2.ONE*rng.randf_range(2.,100. if i%2 else b.map.extent-2.)
			var yaw:=rng.randf_range(-PI,PI)
			var axis:=Vector2.from_angle(yaw)
			var target:=pos+Vector2.from_angle(yaw+rng.randf_range(-1.,1.)*(PI if i%3 else .3))*rng.randf_range(.01,51.)
			var travel:=axis*rng.randf_range(-.4,2.5)
			var force:=Vector2(rng.randf(),-rng.randf()) if i%2 else Vector2.ZERO
			var speed:=rng.randf_range(.1,20.)
			var ratio:=rng.randf_range(.5,1.)
			var stop:=pos.distance_to(target) if i%4 else INF
			var seconds:=Squad.DT*(.25 if i%7==0 else 1.)
			var states:=[]
			for mode in 2:
				car.pos=pos
				car.prev=pos
				car.before=pos-travel
				car.heading=yaw
				car.face=yaw
				car.drive_yaw=INF
				car.turn_left=0.
				car.turn_step=0.
				car.shunt_left=0.
				car.shunt_dest=Vector2.ZERO
				car.moving=false
				car.route_attempt=int(i%13==0)
				car.route=PackedVector2Array([target])
				car.steering_force=force
				var start:=Time.get_ticks_usec()
				var remaining:=Drive.advance_script(car,b.map,target,speed,seconds,false,ratio,stop) if mode==0 else Drive.advance(car,b.map,target,speed,seconds,false,ratio,stop)
				timings[mode]+=Time.get_ticks_usec()-start
				states.append([remaining,car.pos,car.drive_yaw,car.turn_left,car.turn_step,car.face,car.moving,car.shunt_left,car.shunt_dest,car.route_attempt,car.route])
			checks+=1
			if states[0]!=states[1]:
				errors+=1
				if errors<=6:
					for k in states[0].size():
						if states[0][k]!=states[1][k]: printerr("sku ",sku," i ",i," field ",k," ",states[0][k]," vs ",states[1][k])
	print("DRIVE parity ",checks," errors ",errors," script/native us ",timings)
	quit(int(errors>0))
