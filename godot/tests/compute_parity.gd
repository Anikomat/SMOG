extends SceneTree
## Compare accelerated kernels and parallel phases to the serial script path.
## No separate approximations of the weapon or terrain rules in this test.
const Profile=preload("res://tests/sim_profile.gd")
const Session=Profile.Session
const Battle=Profile.Battle
const Maps=Profile.Maps
const Compute=preload("res://sim/compute.gd")
var errors:=0
var comparisons:=0
var rand:=RandomNumberGenerator.new()

func check(ok:bool,message:String):
	comparisons+=1
	if ok: return
	errors+=1
	if errors<=10: printerr("FAIL ",message)

func toggled(key:String,native:bool,parallel:bool,seed_value:int) -> Session:
	var initial:=Compute.enabled
	var threaded:=Compute.parallel
	Compute.enabled=native
	Compute.parallel=parallel
	var config:=Maps.load_map(Maps.folder(key),true,false)
	config.seed=seed_value
	var session:=Session.new(config)
	Compute.enabled=initial
	Compute.parallel=threaded
	return session

func ray_sample(m:Battle.Terrain,a:Vector2,z:Vector2,ha:float,hb:float,i:int,origin:int,target:int) -> Array:
	var pad:float=[0.,.26,1.05,1.6][i%4]
	var arc:=0. if i%3 else float(i%225)
	var start:=m.altitude(a)+ha
	var end:=m.altitude(z)+hb
	return [m.clear(a,z,true,origin,target,ha,hb),m.air_clear(a,maxf(ha,5.),z,hb,origin,target),
		m.foliage(a,z),m.obstruction(a,z,start,end,origin,target,arc),
		m.structures.first(a,z,pad,start,end,origin,target,arc),
		m.structures.first(a,z,pad),m.passable(a,z,i%2==0,pad),m.ground_segment(a,z,i%2==0)]

func ray_tests(key:String,n:int):
	var b:=toggled(key,true,false,4157)._battle
	var m:=b.map
	var ids:=m.structures.boxes.keys()
	if key=="four_lakes":
		var from:=Vector2(523,1042)
		var goal:=Vector2(3472,1670)
		m.budget=8
		m.hex_route(from,goal,false)
		var cache_key:=Vector3i(m.anchor(from,false),m.anchor(goal,false),0)
		var shared:PackedVector2Array=m.corridors[cache_key].duplicate()
		for j in 7: m.hex_route(from,goal+Vector2(j%4,0),false)
		check(shared==m.corridors[cache_key],"private endpoints polluted the shared path")
	var smoke:=PackedByteArray()
	smoke.resize(m.tiles.size())
	var cells:=PackedInt32Array()
	for i in m.tiles.size()/15:
		var k:=rand.randi_range(0,smoke.size()-1)
		smoke[k]=rand.randi_range(1,20)
		cells.append(k)
	for i in n:
		if i==n/3: m.put_smoke(smoke,cells)
		if i==2*n/3: m.put_smoke(PackedByteArray())
		var a:=Vector2(rand.randf(),rand.randf())*m.extent
		var angle:=PI*.25*(i/4%8) if i%4==0 else rand.randf_range(-PI,PI)
		var length:=float(i%12)*5. if i%5==0 else rand.randf_range(.01,730.)
		if i%3==0: a=a.snapped(Vector2.ONE*m.pitch)
		var origin:=-1
		var target:=-1
		if not ids.is_empty() and i%6==0:
			var id:int=ids[rand.randi_range(0,ids.size()-1)]
			var rect:Rect2=m.structures.boxes[id]
			a=rect.get_center() if i%12 else rect.position
			m.structures.set_closed(id,i%24!=0)
			if i%7==0: origin=id
			if i%11==0: target=id
		var z:=a+Vector2.from_angle(angle)*length
		if i%7: z=z.clampf(1.,m.extent-1.)
		var ha:float=[1.48,1.85,2.38,3.25,41.][i%5]
		var hb:=rand.randf_range(1.,28.) if i%4==2 else 1.85
		m.native=false
		m.structures.native=false
		var reference:=ray_sample(m,a,z,ha,hb,i,origin,target)
		m.native=true
		m.structures.native=true
		var actual:=ray_sample(m,a,z,ha,hb,i,origin,target)
		if actual!=reference:
			check(false,"%s ray %d %s %s ref %s actual %s"%[key,i,a,z,reference,actual])
		else: comparisons+=1
	print("PARITY ",key," rays ",n," errors ",errors)

func grid_tests():
	var b:=toggled("four_lakes",true,false,951)._battle
	Profile.deploy(b,240)
	var roster:=b.living
	var reference:=preload("res://sim/traffic.gd").new()
	reference.native=false
	var probe:Battle.Squad
	for u:Battle.Squad in roster:
		if not u.aerial and not u.people.foot:
			probe=u
			break
	# Exercise padded edges, a body outside the padded field, falling below
	# the dense threshold, and re-entering the fast path on the next tick.
	for i in 6:
		b.living=roster.slice(0,48) if i==3 else roster
		probe.pos=[Vector2.ZERO,Vector2.ONE*b.map.extent,Vector2(-70,12),Vector2.ZERO,Vector2(24,48),Vector2(71.5,48.5)][i]
		var grid:=b.traffic
		grid.rebuild(b)
		reference.rebuild(b)
		check(grid._packed==(i!=2 and i!=3),"grid path %d"%i)
		check(grid.count==reference.count,"body count %d"%i)
		check(grid.floors.slice(0,grid.count)==reference.floors.slice(0,grid.count),"body height %d"%i)
		var cells:=0
		var matches:=true
		for key in reference.bins:
			if reference.bins[key].is_empty(): continue
			cells+=1
			if not grid.bins.has(key) or PackedInt32Array(grid.bins[key])!=PackedInt32Array(reference.bins[key]): matches=false
		var populated:=0
		for bucket in grid.bins.values():
			if not bucket.is_empty(): populated+=1
		check(cells==populated and matches,"ordered traffic cells %d"%i)

func body_tests():
	var b:=toggled("plains",true,false,3281)._battle
	Profile.deploy(b,240)
	b.traffic.rebuild(b)
	check(b.traffic.prepare_safety(b),"dense friendly fire index")
	var blue:=[]
	var red:=[]
	for u in b.living:
		if not u.team and not u.aerial and not u.model.weapons.is_empty(): blue.append(u)
		elif u.team and u.people.foot: red.append(u)
	var blocked:=0
	var selected:=0
	for i in 3000:
		var u:Battle.Squad=blue[rand.randi()%blue.size()]
		var v:Battle.Squad=red[rand.randi()%red.size()]
		var seat:int=i%u.people.pos.size() if u.people.foot else -1
		var a:=u.pos if seat<0 else u.people.pos[seat]
		var p:=v.people.pos[i%v.people.pos.size()]
		var za:=b.map.altitude(a)+1.48
		var zb:=b.map.altitude(p)+1.48
		var fan:=rand.randf_range(0.,b.traffic.SAFETY_FAN)
		if i%5==0: p=Vector2(a.x,p.y)
		if i%7==0: p=Vector2(p.x,a.y)
		var expected:=b.traffic.intercept(b,u,v,seat,a,p,za,zb,true,fan).y>=0.
		if expected: blocked+=1
		check(b.traffic.risky(b,u,v,seat,a,p,za,zb,fan)==expected,"friendly body %s"%i)
		if i==1500:
			# A previously indexed body disappears within this same fire phase.
			for j in range(0,blue.size(),4):
				var ally:Battle.Squad=blue[j]
				if ally.people.foot: ally.people.health[0]=0.
				else: ally.hp=0.
		var w:Dictionary=u.model.weapons[i%u.model.weapons.size()]
		if w.indirect: continue
		var bearing:float=[INF,(p-a).angle(),rand.randf_range(-PI,PI)][i%3]
		var turn:=0. if i%2 else .55
		var limit:=2 if i%3 else 10
		u.blocked_tick=-1
		b.weapons.native=false
		b.traffic.native=false
		var ref:=b.weapons.member_target(b,a,v,w,i,0.,bearing,turn,u,seat,limit)
		var veto:=u.blocked_tick
		u.blocked_tick=-1
		b.weapons.native=true
		b.traffic.native=true
		var actual:=b.weapons.member_target(b,a,v,w,i,0.,bearing,turn,u,seat,limit)
		check(ref==actual and veto==u.blocked_tick,"individual fire %s"%i)
		if actual.is_finite(): selected+=1
	check(blocked>0 and selected>0,"friendly vetoes and acquired targets exercised")
	print("PARITY bodies blocked ",blocked," selected ",selected," errors ",errors)

func network_tests():
	var brain:=Battle.Tactics.new()
	brain.load_model()
	var models:=[brain.networks[0],brain.networks[1],brain.doctrine.weights,brain.approach.layers,brain.positions.layers,brain.siting.layers,brain.fire_pace.layers]
	for layers:Array in models:
		if layers.size()!=6: continue
		var x:=PackedFloat32Array()
		x.resize(layers[0].size()/layers[1].size())
		var h:=PackedFloat32Array()
		h.resize(layers[1].size())
		var z:=PackedFloat32Array()
		z.resize(layers[3].size())
		var output:=PackedFloat32Array()
		output.resize(layers[5].size())
		for sample in 300:
			for i in x.size(): x[i]=rand.randf_range(-1.75,2.)
			brain.native=false
			var reference:=brain.evaluate(x,layers,h,z,output)
			brain.native=true
			var actual:=brain.evaluate(x,layers,h,z,output)
			check(actual==reference,"network %d %s vs %s"%[sample,reference,actual])
	print("PARITY network errors ",errors)

func battle_tests(key:String,seed_value:int,ticks:int,mixed:bool,native:bool):
	var a:=toggled(key,false,false,seed_value)
	var b:=toggled(key,native,true,seed_value)
	var count:=280 if mixed else 200
	Profile.deploy(a._battle,count,mixed)
	Profile.deploy(b._battle,count,mixed)
	for i in ticks:
		a._battle.step()
		b._battle.step()
		var frame_a:=a._snapshot(true)
		var frame_b:=b._snapshot(true)
		if frame_a!=frame_b:
			for k in frame_a:
				if frame_a[k]!=frame_b[k]:
					check(false,"%s tick %d frame.%s differs"%[key,i+1,k])
			return
		check(a._battle.front.linked==b._battle.front.linked,"supply tick %d"%i)
		check(a._battle.weapons.tested==b._battle.weapons.tested,"tests tick %d"%i)
		check(Profile.digest(a._battle)==Profile.digest(b._battle),"state tick %d"%i)
		check(a._fading==b._fading,"fading tick %d"%i)
		if errors>10: return
	print("PARITY ",key," mixed ",mixed," steps ",ticks," shots ",a._battle.weapons.fired," errors ",errors)

# Keep two requests outstanding, mix zero-time orders and stepped updates,
# then compare the delivered snapshots to synchronous execution. The first
# batch is queued before start() so the input mutation test has no race.
func delivery_commands(index:int,center:Vector2) -> Array:
	var ids:=[0]
	match index%8:
		0: return [Session.Commands.order(ids,Battle.ADVANCE,PackedVector2Array([center+Vector2(-10,-120),center+Vector2(10,120)]))]
		2: return [["priority",ids,2],["tempo",ids,1]]
		3: return [Session.Commands.order(ids,Battle.COLUMN,PackedVector2Array([center+Vector2(-60,-30),center+Vector2(90,45)]))]
		5: return [["halt",ids]]
		6: return [["undo",ids]]
	return []

func queue_tests():
	var serial:=toggled("freight",Compute.enabled,false,73451)
	var worker:=toggled("freight",Compute.enabled,true,73451)
	for s:Session in [serial,worker]: Profile.deploy(s._battle,240)
	var center:=Vector2.ONE*serial._battle.map.extent*.5
	var commands:=delivery_commands(0,center)
	worker.request(commands,true)
	commands[0][1].clear()
	commands[0][3][1]=Vector2.ZERO
	worker.request([],true)
	check(not worker.has_room(),"two queued requests")
	var expected:=serial._snapshot(false)
	var first:=worker.start()
	check(first==expected,"initial delivery")
	var old_hash:=hash(first)
	var delivered:=0
	for i in 24:
		var step:=i%8 not in [2,5]
		for c in delivery_commands(i,center): serial._apply(c)
		if step: serial._battle.step()
		expected=serial._snapshot(step)
		var until:=Time.get_ticks_msec()+10000
		var received:=worker.poll()
		while received.is_empty() and Time.get_ticks_msec()<until:
			OS.delay_usec(200)
			received=worker.poll()
		if received.is_empty():
			check(false,"delivery timeout %d"%i)
			break
		received.ms=0.
		received.erase("stage_ms")
		check(received==expected,"queued delivery %d"%i)
		delivered+=1
		if i+2<24: worker.request(delivery_commands(i+2,center),(i+2)%8 not in [2,5])
	worker.finish()
	check(hash(first)==old_hash,"published startup snapshot is immutable")
	check(not worker.busy and worker.has_room(),"all queued results consumed")
	check(Profile.digest(serial._battle)==Profile.digest(worker._battle),"queued command state")
	print("PARITY deliveries ",delivered," steps ",serial._battle.time," errors ",errors)

func _init():
	rand.seed=984147
	queue_tests()
	if Compute.enabled:
		network_tests()
		body_tests()
		grid_tests()
		for key in ["freight","plains","four_lakes"]: ray_tests(key,3500)
	elif "--require-native" in OS.get_cmdline_user_args():
		check(false,"missing native accelerator")
	else: print("Scripts only, checking parallel phases")
	battle_tests("freight",74219,70,false,Compute.enabled)
	battle_tests("freight",981231,70,true,Compute.enabled)
	battle_tests("plains",3179,40,true,Compute.enabled)
	print("COMPUTE PARITY native ",Compute.enabled," checks ",comparisons," failures ",errors)
	quit(int(errors>0))
