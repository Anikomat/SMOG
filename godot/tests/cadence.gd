extends SceneTree
# Force one same-tick order and volley through the production animation
# pipeline. No field variable may feed back into the battle RNG or speed.
const Session=preload("res://sim/session.gd")
const Field=preload("res://view/field.gd")
const Rhythm=Field.Rhythm
const Effects=preload("res://view/effects.gd")
const DT=Session.Battle.DT
var checks:=0
var failures:=0

func check(ok:bool,reason:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(reason)

func _init():
	call_deferred("exercise")

func exercise():
	var sim:=Session.new()
	var b:=sim._battle
	var f:=Field.new()
	root.add_child(f)
	f.setup(sim.terrain,"",sim.scenery)
	f.scale_factor=11.
	var soldier=b.spawn(b.groups[0],0,Vector2(137,375))
	var tank=b.spawn(b.groups[0],2,Vector2(123,372))
	var target=b.spawn(b.groups[1],1,Vector2(172,372))
	var infantry=soldier.people
	f.center=f.project(soldier.pos)
	f.reframe()
	b.time=12
	for u in [soldier,tank]:
		u.moving=true
		u.pos+=Vector2(1.,0.)
		if u.people.foot: u.people.follow(b,u)
		u.orient(b.time)
	var snap:=sim._snapshot(false)
	var n:int=infantry.alive
	check(snap.starts.size()==n+1 and snap.starts[n]==b.time,"first-step markers")
	var first:=0
	var legs:={}
	for t in [0.,.14,.44,1.]:
		f.present(snap,t)
		check(f.hover_count>=n+1,"first squad in frame")
		for j in n:
			var delay:=Rhythm.delay(soldier.id*8+j+1,b.time)
			var phase:=(f.hover_poses[j]>>5)&31
			var walking:=phase>=4 and phase<28
			check(walking==(t>=delay),"legs start with position")
			if t==.14 and walking: first+=1
			if t==1.: legs[phase]=true
			var anchor:Vector2=snap.prev[j].lerp(snap.pos[j],maxf(0.,t-delay)/(1.-delay))
			var pixel:=f.project(anchor)*f.scale_factor+f.ground.position-Vector2(0,.88*f.scale_factor*f.METRE)
			check(f.hover_pixel(j).distance_to(pixel)<.01,"first-step position")
	check(first>0 and first<n and legs.size()>=3,"non-lockstep starts and gait")
	var recorded:=f.hover_points.duplicate()
	for j in n: b.weapons.shoot(b,soldier,target,0,j)
	b.weapons.shoot(b,tank,target,0)
	var attack:=sim._snapshot(true)
	var rng:int=b.rng.state
	var fx:=Effects.new()
	fx.queue_shots(attack,DT)
	check(fx.events.size()==n+1,"one volley per actor")
	var earliest:=DT
	var latest:=0.
	for shot in fx.events:
		var lead:=Rhythm.lead(shot.shooter,b.time)
		check(absf(shot.age+DT-lead)<.00001,"shot and recoil clocks agree")
		earliest=minf(earliest,-shot.age)
		latest=maxf(latest,-shot.age)
	check(latest-earliest>.025 and earliest>=DT-.084 and latest<=DT,"bounded spread within the step")
	var half:=(earliest+latest)*.5
	fx.advance(half)
	f.present(attack,half/DT)
	var shooting:=0
	for shot in fx.events:
		if shot.age<0.: continue
		shooting+=1
		check(f.weapon_origin(shot.shooter,Vector2.INF).is_finite(),"muzzle follows the animated pose")
	check(shooting>0 and shooting<fx.events.size(),"flashes do not all trigger on the same subframe")
	b.time+=1
	for u in [soldier,tank]:
		u.before=u.prev
		u.prev=u.pos
		u.pos+=Vector2(1.,0.)
		if u.people.foot: u.people.follow(b,u)
		u.orient(b.time)
	var following:=sim._snapshot(false)
	f.present(following,0.)
	for j in n+1:
		check(f.hover_pixel(j).distance_to(recorded[j])<.001,"no accumulated position error")
	check(b.rng.state==rng,"visual timing leaves the simulation RNG untouched")
	print("CADENCE checks ",checks," failures ",failures," early feet ",first," leg phases ",legs.size()," early flashes ",shooting," spread ms ",snappedf((latest-earliest)*1000.,.1))
	f.queue_free()
	await process_frame
	quit(int(failures>0))
