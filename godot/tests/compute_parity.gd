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

func reference_contacts(grid) -> PackedInt32Array:
	# Use the script's original iteration order including border copies.
	var pairs:=PackedInt32Array([0])
	for idx in grid.hulls:
		var path:Vector2=grid.motions[idx]
		if path.length_squared()<.0001: continue
		var p:Vector2=grid.points[idx]
		var reach:=maxf(6.,path.length()+3.)
		var seen:={}
		for y in range(floori((p.y-reach)/grid.CELL),floori((p.y+reach)/grid.CELL)+1):
			for x in range(floori((p.x-reach)/grid.CELL),floori((p.x+reach)/grid.CELL)+1):
				var list=grid.bins.get(x+y*grid.STRIDE)
				if list==null: continue
				for j:int in list:
					if j==idx or seen.has(j) or p.distance_squared_to(grid.points[j])>reach*reach: continue
					seen[j]=true
					pairs.append(idx)
					pairs.append(j)
	return pairs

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
		for u:Battle.Squad in b.living:
			if u.people.foot: continue
			u.prev=u.pos-Vector2.from_angle(u.id*.61)*float((u.id+3*i)%18)
		var grid:=b.traffic
		grid.rebuild(b)
		reference.rebuild(b)
		check(grid._packed==(i!=2 and i!=3),"grid path %d"%i)
		check(grid.count==reference.count,"body count %d"%i)
		for column in ["points","motions","_identity","radii","seats","owners"]:
			check(grid[column].slice(0,grid.count)==reference[column].slice(0,reference.count),"body %s %d"%[column,i])
		check(grid.floors.slice(0,grid.count)==reference.floors.slice(0,grid.count),"body height %d"%i)
		if grid._packed:
			var expected:=reference_contacts(reference)
			var pairs:=grid.hull_pairs()
			check(pairs==expected and pairs.size()>1,"moving contact order %d (%d/%d)"%[i,pairs.size(),expected.size()])
			check(grid._bins.is_empty(),"dense collision pass skipped the script grid")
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

func pressure_tests():
	var b:=toggled("freight",Compute.enabled,false,2201)._battle
	Profile.deploy(b,96)
	b.time=100
	for i in b.living.size():
		var u:Battle.Squad=b.living[i]
		u.seen=b.time-1 if i%7==2 else b.time
		u.pos=b.points[(i/2)%b.points.size()]+Vector2([3.,104.,105.,106.][(i/5)%4],0.)
		if i%13==4: u.hp=0.
	var pressure:=PackedFloat32Array()
	for side in 2:
		Battle.Tactics.Commander.point_pressure(b,side,pressure)
		for i in b.points.size():
			var expected:=0.
			for v:Battle.Squad in b.living:
				if v.team!=side and v.seen>=b.time and v.hp>0. and v.model.k<4 and b.points[i].distance_squared_to(v.pos)<105*105:
					expected+=.25
			check(pressure[i]==minf(1.,expected),"pressure scope and boundary %d/%d"%[side,i])
	b.time+=1
	Battle.Tactics.Commander.point_pressure(b,0,pressure)
	check(pressure.count(0.)==b.points.size(),"expired observations excluded")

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
	var hits:=0
	var neighbors:=0
	var stale:=0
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
		var first:=b.traffic.trace_live(u,v,seat,a,p,za,zb,false)
		var hit:=b.traffic.intercept(b,u,v,seat,a,p,za,zb,false)
		check(first==hit,"physical intercept %s"%i)
		if hit.y>=0.:
			hits+=1
			if i%29==0:
				# A second impact can pass a body that died in this tick.
				var body:Battle.Squad=b.traffic.owners[int(hit.y)]
				var hp:=body.hp
				body.hp=0.
				var next:=b.traffic.trace_live(u,v,seat,a,p,za,zb,false)
				check(next.y!=first.y and b.traffic.intercept(b,u,v,seat,a,p,za,zb,false)==next,"stale blocker %s"%i)
				body.hp=hp
				stale+=1
		var axis:=Vector2.from_angle(i*.37)
		var reach:=float([7.,15.,24.,39.5][i%4])
		b.traffic.native=false
		var order:=b.traffic.forward_bodies(u,axis,reach)
		b.traffic.native=true
		check(order==b.traffic.forward_bodies(u,axis,reach),"traffic broad phase order %s"%i)
		if order.size(): neighbors+=1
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
	check(hits>0 and neighbors>0 and stale>0,"projectiles, stale bodies and traffic exercised")
	print("PARITY intercepts ",hits," stale rechecks ",stale," yielding candidates ",neighbors)
	print("PARITY bodies blocked ",blocked," selected ",selected," errors ",errors)

func supply_link_tests():
	var rows:=[]
	for i in 47: rows.append(PackedInt64Array([(i+1)%47,(i+46)%47]))
	var packed:=Compute.rows(rows)
	var before:=packed.duplicate()
	check(Compute.patch_links(packed,rows,PackedInt32Array())==packed,"empty route update")
	for t in 64:
		var changed:=PackedInt32Array()
		for j in (47 if t%9==0 else 1+t%6):
			var i:=(46-13*j+t*7)%47
			if i<0: i+=47
			var links:=PackedInt64Array()
			for k in (i+t)%7: links.append((i+3*k+1)%47)
			rows[i]=links
			changed.append(i)
		var original:=changed.duplicate()
		var fresh:=Compute.patch_links(packed,rows,changed)
		check(packed==before and original==changed,"published graph and patch untouched %d"%t)
		check(fresh==Compute.rows(rows),"all packed offsets and connections %d"%t)
		packed=fresh
		before=packed.duplicate()

func city_vote_tests(f):
	# A large irregular line, open flanks, inland water and guarded cells.
	# Generate exactly the old candidate set. The fast scan reads all hexes.
	var original:PackedByteArray=f.zones.duplicate()
	var seeded:=RandomNumberGenerator.new()
	seeded.seed=45903
	var guarded:={}
	for i in f.zones.size():
		if i%39==0: guarded[i]=true
		if i%f.width>f.width*.55 or not f.dry[i]: continue
		if seeded.randf()<.29: f.zones[i]=1+int(seeded.randi()%2)
	var start:PackedByteArray=f.zones.duplicate()
	var t0:=Time.get_ticks_usec()
	var candidates:={}
	for i in f.zones.size():
		if not f.zones[i]: continue
		candidates[i]=true
		for n in f.neighbors[i]: candidates[n]=true
	f.close_gaps(candidates,guarded)
	var t1:=Time.get_ticks_usec()
	var expected:PackedByteArray=f.zones
	var inferred:Dictionary=f.inferred
	f.zones=start
	f.inferred={}
	var t2:=Time.get_ticks_usec()
	f.restore_gaps(guarded)
	var t3:=Time.get_ticks_usec()
	check(f.inferred.size()>500 and f.inferred==inferred and f.zones==expected,"full-front restore matches ordinary neighbourhood votes")
	print("PARITY city votes ",candidates.size()," candidates, ",inferred.size()," changes, script %.2f ms, native %.2f ms"%[(t1-t0)*.001,(t3-t2)*.001])
	f.zones=original
	f.inferred.clear()

func city_route_tests():
	# Check a real bridge cut and successive terrain edits. A row-count
	# match alone would miss an exchanged neighbour or a stale connection.
	var b:=toggled("moscow",true,true,870912)._battle
	var f:=b.front
	city_vote_tests(f)
	var env:=b.environment
	var p:=env.props
	var deck:=-1
	for i in p.kind.size():
		if p.kind[i]==env.Props.BRIDGE:
			deck=i
			break
	check(deck>=0,"bridge to remove")
	if deck<0: return
	for i in [-1,2,3,7]:
		var previous:=f._links
		var stamp:=hash(previous)
		if i<0: env.damage(deck,p.full[deck]*2.,false)
		else: env.nuclear_crater(b,b.points[i],b.ranges.core,b.ranges.edge)
		var patch:=b.map.patch_routes(env.topology)
		env.topology.clear()
		var at:=Time.get_ticks_usec()
		f.refresh_routes(b.map,patch)
		var updated:=Time.get_ticks_usec()
		var rebuilt:=Compute.rows(f.supply_links)
		var end:=Time.get_ticks_usec()
		check(patch.size()>0 and patch.size()<f.supply_links.size()/10,"localized map edit")
		check(hash(previous)==stamp and rebuilt==f._links,"city link order and prefix sums %d"%i)
		check(f.previous_zones.is_empty(),"supply masks invalidated after map edit")
		f.update(b)
		check(f.previous_zones==f.zones,"supply recomputed after map edit")
		print("PARITY city edit ",i," changed ",patch.size(),"/",f.supply_links.size()," patch incl. graph queries %.2f ms, full pack %.2f ms"%[(updated-at)*.001,(end-updated)*.001])

func ranked_tests():
	var b:=toggled("freight",true,false,812)._battle
	Profile.deploy(b,360)
	var vehicles:=[]
	var squads:=[]
	for u in b.living:
		if u.team==0 and not u.aerial and not u.people.foot and not u.model.weapons.is_empty():
			vehicles.append(u)
		if u.team==1 and u.people.foot: squads.append(u)
	check(vehicles.size()>20 and squads.size()>12,"combined shortlist setup")
	if squads.size()<12 or vehicles.is_empty(): return
	var gun=b.weapons
	var group=gun.table.aim_rows[1]
	group.setup(squads,b.map.routing_epoch)
	b.traffic.rebuild(b)
	var probed:=0
	var selected:=0
	var blocked:=0
	# Switch from pure infantry to a mixed roster. Hull confirmations
	# must agree with the live arc, terrain and friendly-fire tests.
	var deferred:=0
	var vetoes:=0
	var stale:=0
	var hull_clear:=0
	var hull_blocked:=0
	for k in 512:
		if k==256:
			for enemy:Battle.Squad in b.living:
				if enemy.team==1 and not enemy.aerial and not enemy.people.foot: squads.append(enemy)
			group.setup(squads,b.map.routing_epoch)
		var u:Battle.Squad=vehicles[k%vehicles.size()]
		var cap:=(6 if k%2==0 else 12)
		var urgent:=cap==12
		var stride:=2*cap+1
		var ranks:=PackedFloat64Array()
		ranks.resize(1+4*stride)
		gun.direct_slots.clear()
		for i in u.model.weapons.size():
			var w:Dictionary=u.model.weapons[i]
			if w.indirect or w.get("air_only",false): continue
			gun.direct_slots.append(i)
			ranks[1+i*stride]=cap
			for j in cap: ranks[2+i*stride+j*2]=(k+i+j*3)%squads.size()
		if gun.direct_slots.is_empty(): continue
		var v:Battle.Squad=squads[k%squads.size()]
		u.gun_yaw=(v.pos-u.pos).angle()+(.12 if k%3==1 else 0.)
		var results:PackedInt32Array=gun.table.sight(b,gun,u,ranks,urgent,cap)
		if results.size()<4*cap:
			check(false,"shortlist shape")
			return
		for i in gun.direct_slots:
			var w:Dictionary=u.model.weapons[i]
			for j in cap:
				var seat:=results[i*cap+j]
				if seat==-2:
					deferred+=1
					continue
				v=squads[int(ranks[2+i*stride+j*2])]
				u.blocked_tick=-1
				if seat<gun.table.CLEAR_HULL:
					# A stale first blocker must force a live search without
					# charging any of the speculative vetoes in the batch.
					if stale<12:
						var body:int=results[-4-seat+2]
						var ally:Battle.Squad=b.traffic.owners[body]
						var hp:=ally.hp
						ally.hp=0.
						var fallback:int=gun.checked_seat(b,u,v,results,seat)
						check(fallback==gun.table.LIVE and u.blocked_tick<0,"stale shortlist veto")
						ally.hp=hp
						stale+=1
					seat=gun.checked_seat(b,u,v,results,seat)
					vetoes+=1
				var veto:=u.blocked_tick
				if not v.people.foot:
					u.blocked_tick=-1
					b.traffic.native=false
					var clear:=Battle.Weapons.Geometry.can_reach(b,u,v,w,u.pos,v.pos)
					b.traffic.native=true
					check(seat==(gun.table.CLEAR_HULL if clear else gun.table.OCCLUDED) and u.blocked_tick==veto,"vehicle arc or safety %s/%s/%s"%[k,i,j])
					if clear: hull_clear+=1
					else: hull_blocked+=1
					continue
				if seat==gun.table.CLEAR_HULL:
					check(false,"unexpected vehicle flag on infantry")
					continue
				var limited:bool=not urgent and u.pos.distance_squared_to(v.pos)>gun.CLOSE*gun.CLOSE
				var seed_id:int=u.id+v.id+(b.time/3 if limited else 0)
				u.blocked_tick=-1
				b.traffic.native=false
				var aim:Vector2=gun.member_target(b,u.pos,v,w,seed_id,u.altitude,u.gun_yaw,maxf(.001,u.model.ring_step),u,-1,2 if limited else 10)
				b.traffic.native=true
				var sample:Vector2=v.people.pos[seat] if seat>=0 else Vector2.INF
				check(sample==aim and u.blocked_tick==veto,"batch agrees and never skips a live safety veto %s/%s/%s"%[k,i,j])
				probed+=1
				if seat>=0: selected+=1
				else: blocked+=1
		if k%32==31:
			b.time+=7
			b.traffic.rebuild(b)
	check(hull_clear>0 and hull_blocked>0,"visible and blocked hulls")
	check(vetoes>0 and stale>0,"friendly vetoes and stale blockers")
	check(selected>0 and blocked>0 and deferred>0,"accepted, occluded and deferred samples")
	gun.direct_slots.clear()
	gun.direct_slots.append(0)
	gun.table.offsets[squads[0].id]=0
	gun.table.records[1].resize(gun.table.TARGET)
	squads[0].people.health[0]=0.
	gun.table.refresh(squads[0],true)
	check(group.rows[2]>0 and group.health[group.rows[1]+1]==0.,"updated infantry roster")
	gun.table.refresh(squads[0])
	check(group.rows[2]==0,"casualties invalidate the individual snapshot")
	b.map.routing_epoch+=1
	check(gun.table.sight(b,gun,vehicles[0],PackedFloat64Array(),false,6).is_empty(),"topology invalidates cached positions")
	print("PARITY hulls clear ",hull_clear," occluded ",hull_blocked)
	print("PARITY batch ",probed," seen ",selected," occluded ",blocked," deferred ",deferred," vetoes ",vetoes," stale ",stale)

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

func spacing_tests():
	var a:=toggled("freight",true,false,105)._battle
	var b:=toggled("freight",true,false,105)._battle
	for field:Battle in [a,b]: Profile.deploy(field,640,true)
	a.spacing.native=false
	var center:=Vector2.ONE*a.map.extent*.5
	var reference:=0
	var packed:=0
	var shifted:=0
	var rng:=RandomNumberGenerator.new()
	rng.seed=719
	for step in 32:
		var first:=center if step%4!=0 else Vector2.ONE*2.
		if step%4==2: first=Vector2.ONE*(b.map.extent-200.)
		for i in a.living.size():
			var pos:=first+Vector2((i/32)*9,(i%32)*6)+Vector2(rng.randf(),rng.randf())
			var prev:=pos-Vector2(rng.randf_range(-1.,1.),rng.randf_range(-1.,1.))
			if step==31 and i in [2,4]: pos=first
			for field:Battle in [a,b]:
				var u:Battle.Squad=field.living[i]
				u.pos=pos
				u.prev=prev
				u.moving=(i+step)%5!=0 or i in [2,4]
				u.house_goal=1 if i%23==0 else -1
				u.garrison=0 if i%71==0 else -1
				u.boarding=i%29==0
				u.steering_force=Vector2.ONE
				u.goals=PackedVector2Array([pos+Vector2(0,step%3*6)])
				u.leg=i%2
				u.people.nearby=PackedVector2Array([Vector2.ONE])
		var t0:=Time.get_ticks_usec()
		a.spacing.apply(a.living,a.map)
		var t1:=Time.get_ticks_usec()
		var success:bool=b.spacing._packed(b.living,b.map)
		var t2:=Time.get_ticks_usec()
		check(success==(step<31),"spacing path at step %d"%step)
		if not success:
			b.spacing.apply(b.living,b.map)
		else:
			reference+=t1-t0
			packed+=t2-t1
		for i in a.living.size():
			var u:Battle.Squad=a.living[i]
			var v:Battle.Squad=b.living[i]
			if u.people.foot and step%3==0 and u.pos!=u.goals[0]: shifted+=1
			check(u.pos==v.pos and u.steering_force==v.steering_force and u.people.nearby==v.people.nearby,
				"spacing step %d unit %d pos %s/%s force %s/%s contacts %s/%s"%[step,i,u.pos,v.pos,u.steering_force,v.steering_force,u.people.nearby,v.people.nearby])
	check(shifted>0,"exercise pedestrian displacement")
	print("PARITY spacing 640 units, 31 steps script %.2f ms, packed %.2f ms, shifted %d"%[reference*.001,packed*.001,shifted])

func parking_tests():
	# Bulk orders, previously parked allies and incoming replacements must
	# choose the same stops as a sequence of independent single assignments.
	var one:=toggled("freight",Compute.enabled,false,73215)._battle
	var many:=toggled("freight",Compute.enabled,false,73215)._battle
	for b:Battle in [one,many]:
		Profile.deploy(b,640,true)
		for v:Battle.Squad in b.living:
			if v.id%19==0: v.staging=true
			if v.id%23==0: v.state=Battle.Rotation.WAITING
			if v.id%29==0: v.goals.clear()
			if v.id%31==0: v.leg=v.goals.size()
	var single_us:=0
	var batch_us:=0
	var center:=Vector2.ONE*one.map.extent*.5
	for order in 4:
		var goal:=center+Vector2(18*order-36,9*order-18)
		for i in [0,2,4,3,1,8,9]:
			for b:Battle in [one,many]:
				var g:Battle.Group=b.groups[i]
				g.line=PackedVector2Array([goal-Vector2(23,38),goal+Vector2(23,38)])
				g.path.clear_points()
				for p in g.line: g.path.add_point(p)
				g.mode=Battle.MOVE if order==1 else Battle.ADVANCE
				if order!=3: g.order_id+=1
			var a:Battle.Group=one.groups[i]
			var z:Battle.Group=many.groups[i]
			var start:=Time.get_ticks_usec()
			for j in a.units.size(): one.assign(a,a.units[j],j)
			single_us+=Time.get_ticks_usec()-start
			start=Time.get_ticks_usec()
			Battle.Motion.assign_all(many,z)
			batch_us+=Time.get_ticks_usec()-start
			for j in a.units.size():
				var u:Battle.Squad=a.units[j]
				var v:Battle.Squad=z.units[j]
				check(u.goals==v.goals and u.leg==v.leg and u.formation_mark==v.formation_mark,"bulk parking %d/%d/%d"%[order,i,j])
	print("PARITY parking 28 group orders, single %.2f ms, batch %.2f ms"%[single_us*.001,batch_us*.001])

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
		# Worker deliveries include the vision mask, unlike the startup snapshot.
		expected=serial._snapshot(step,true)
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
	parking_tests()
	queue_tests()
	pressure_tests()
	if Compute.enabled:
		spacing_tests()
		network_tests()
		body_tests()
		supply_link_tests()
		city_route_tests()
		ranked_tests()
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
