extends RefCounted
## Training-only. Keep drivers on the real collision, steering and damage
## paths while varying only the approach orders and the seeded deployment.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const TRAIN:=48613
const HOLDOUT:=204709
const MEMBERS:=5
const TICKS:=90
const FLAG:=Vector2(285,250)
const ARRIVAL:=75
const SETTLE:=75
const WINDOW:=25
const JAM_WAIT:=5
const EXTRA_GAP:=3.
const REFERENCE:={"accel":2.847,"bound":.644,"brake":2.405,"cautious":.347,
	"deadband":.063,"follow":1.273,"memory":1.411,"rejoin":4.69,"release":1.57}
var b:Battle
var waits:=PackedInt32Array()
var tops:=PackedFloat32Array()
var starts:=PackedFloat32Array()
var near:=0
var overlap:=0
var blocked:=0
var penalty:=0.
var reversals:=0
var creeping:=0
var reached:=0
var flags:=0
var anchor:=PackedVector2Array()
var directions:=PackedVector2Array()
var was_moving:=PackedByteArray()
var restarts:=PackedInt32Array()

func _init():
	var cells:=PackedByteArray()
	cells.resize(90*90)
	cells.fill(1)
	b=Battle.new(9807,{"extent":720,"grid":cells,"elevation":[],"points":[[285,250,-1]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.groups[0].mode=Battle.ADVANCE
	waits.resize(MEMBERS*MEMBERS)
	tops.resize(MEMBERS)
	starts.resize(MEMBERS)
	anchor.resize(MEMBERS)
	directions.resize(MEMBERS)
	was_moving.resize(MEMBERS)
	restarts.resize(MEMBERS)

func reform(shift:float):
	var g:=b.groups[0]
	var midpoint:=FLAG+Vector2.RIGHT*shift
	var across:=Vector2.DOWN*36.
	g.line=PackedVector2Array([midpoint-across,midpoint+across])
	g.path.clear_points()
	for mark in g.line: g.path.add_point(mark)
	# Repartition one active order. Do not issue new player orders.
	for i in MEMBERS: b.assign(g,g.units[i],i)

func deploy(rng:RandomNumberGenerator,scene:int):
	b.living.clear()
	b.groups[0].units.clear()
	b.groups[0].line.clear()
	b.groups[0].size=MEMBERS
	b.time=0
	b.seq=0
	b.rng.seed=rng.randi()
	waits.fill(0)
	directions.fill(Vector2.ZERO)
	was_moving.fill(0)
	restarts.fill(0)
	var gap:=rng.randf_range(4.,8.)
	var width:=rng.randf_range(3.4,6.)
	for i in MEMBERS:
		var model:int=2 if i==0 else [1,2,3,8,9][rng.randi_range(0,4)]
		var entry:=Vector2(220-gap*i,250+rng.randf_range(-.75,.75))
		var end:=Vector2(568,250.)
		if scene==1:
			# Alternating files converge on one exit.
			entry+=Vector2(0.,width if i%2 else -width)
		if scene==2:
			# Staggered approaches to an occupied intersection.
			entry=Vector2(220-gap*(i/2),250.)
			if i%2:
				entry=Vector2(270.,200-gap*(i/2))
				end=Vector2(270.,600.)
		if scene==3:
			model=[1,2,3,1,2][i]
			end=FLAG+Vector2.DOWN*((i-2)*14.4)
			entry=end-Vector2.RIGHT*rng.randf_range(68.,76.)
		var u:=b.spawn(b.groups[0],model,entry)
		u.goals=PackedVector2Array([end])
		u.route=u.goals.duplicate()
		u.heading=u.pos.direction_to(end).angle()
		u.face=u.heading
		starts[i]=u.pos.distance_to(end)
		tops[i]=u.model.speed*u.speed[1]
	if scene==3: reform(0.)
	b.traffic.rebuild(b)

func observation(t:int):
	# Keep the last nonzero heading even across stops. Repeated creeping
	# counts only within a 5 s window ending within 4 m of its origin.
	for i in MEMBERS:
		var u:=b.living[i]
		if t%WINDOW==0:
			anchor[i]=u.prev
			restarts[i]=0
		if u.pos.distance_to(FLAG)>Battle.CAPTURE_RADIUS:
			directions[i]=Vector2.ZERO
			was_moving[i]=0
			continue
		var travel:=u.pos-u.prev
		var moving:=travel.length_squared()>.0004
		if moving:
			var dir:=travel.normalized()
			if directions[i].dot(dir)<-.35: reversals+=1
			if not was_moving[i] and directions[i]!=Vector2.ZERO: restarts[i]+=1
			directions[i]=dir
		was_moving[i]=int(moving)
		if t%WINDOW==WINDOW-1 and restarts[i]>=2 and anchor[i].distance_to(u.pos)<2.:
			creeping+=restarts[i]

func measure():
	# Physical radii come from the same index as Traffic.contacts. The
	# course contains only live friendly ground vehicles, one body each.
	var radii:=b.traffic.radii
	for i in MEMBERS:
		var u:=b.living[i]
		var dir:=u.pos.direction_to(u.goals[0])
		var slow:bool=(u.pos-u.prev).dot(dir)<.30*tops[i]*Battle.DT
		var pushing:=slow and u.leg==0 and u.avoid_until<=b.time and u.settle_until<b.time and not u.lane_held and u.hp>0.
		for j in MEMBERS:
			if i==j: continue
			var idx:=i*MEMBERS+j
			var other:=b.living[j]
			var delta:=other.pos-u.pos
			var size:=radii[i]+radii[j]
			var gap:=delta.length()-size
			if i<j and gap<EXTRA_GAP:
				if gap<0.:
					overlap+=1
					penalty+=1.2+2.*pow(gap/size,2.)
				else:
					near+=1
					penalty+=.09*pow(1.-gap/EXTRA_GAP,2.)
			# Charge only an obstructed forward corridor with a measured
			# lack of progress, sustained against the same neighbour.
			if pushing and delta.dot(dir)>0. and gap<2. and absf(delta.cross(dir))<size+.45:
				waits[idx]+=1
				if waits[idx]>JAM_WAIT:
					blocked+=1
					penalty+=minf(1.5,.3+.06*(waits[idx]-JAM_WAIT))
			else:
				waits[idx]=0

func score(seed_value:int,count:int) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var progress:=0.
	var delay:=0.
	var crashes:=0
	near=0
	overlap=0
	blocked=0
	penalty=0.
	reversals=0
	creeping=0
	reached=0
	flags=0
	for trial in count:
		var scene:=trial%4
		deploy(rng,scene)
		var previous:int=b.discipline.crashes[0]
		var brake:=rng.randi_range(15,28)
		var displacement:=rng.randf_range(.85,2.15)
		for t in (ARRIVAL+SETTLE if scene==3 else TICKS):
			b.time=t+1
			b.map.budget=12
			if scene==3 and t>=ARRIVAL and (t-ARRIVAL)%7==0:
				reform(displacement if (t-ARRIVAL)%14==0 else -displacement)
			for i in MEMBERS:
				var u:=b.living[i]
				if scene==0 and i==0 and t>=brake and t<brake+19:
					u.close_tick=t
					u.headway=15.+maxf(0.,float(brake+9-t)*1.3)
				if scene==1 and t%8==0:
					u.engaged_until=t+8
					u.approach_speed=rng.randf_range(.65,1.)
					u.pace=rng.randi_range(0,2)
				b.move(u,b.groups[0])
			b.spacing.apply(b.living,b.map)
			b.traffic.rebuild(b)
			b.traffic.contacts(b)
			for u in b.living: u.orient(b.time)
			measure()
			if scene==3 and t>=ARRIVAL: observation(t-ARRIVAL)
		crashes+=b.discipline.crashes[0]-previous
		for i in MEMBERS:
			var u:=b.living[i]
			var advance:=starts[i]-u.pos.distance_to(u.goals[0])
			var ratio:=clampf(advance/minf(starts[i],tops[i]*TICKS*Battle.DT),-1.,1.)
			if scene==3:
				flags+=1
				if u.pos.distance_to(FLAG)<=Battle.CAPTURE_RADIUS: reached+=1
				else: delay+=100.
			progress+=advance
			# A stationary driver pays 64 even with a perfectly clear lane.
			delay+=64.*pow(1.-ratio,2.)
	var drivers:=count*MEMBERS
	var jitter:=1.4*reversals+1.2*creeping
	return {"cases":count,"near":near,"overlap":overlap,"blocked":blocked,"crashes":crashes,
		"reversals":reversals,"creep_starts":creeping,"reached":reached,"flags":flags,
		"progress_m":progress*2./drivers,"congestion":(penalty+7.*crashes)/drivers,
		"cost":(penalty+7.*crashes+delay+jitter)/drivers}
