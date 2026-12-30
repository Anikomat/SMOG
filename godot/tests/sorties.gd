extends SceneTree
# Actual gameplay clocks, targeting, fog, queues, hit tests and wreck handling.
const Session=preload("res://sim/session.gd")
const Field=preload("res://view/field.gd")
const Battle=Session.Battle
const Air=Battle.Airspace
const Jet=Air.Jet
const C=Air.Catalog
const Combat=Air.Combat
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<20: printerr("FAIL ",label)

func arena(size:=1600,seed_value:=235) -> Session:
	var cells:=PackedByteArray()
	cells.resize((size/8)**2)
	var h:=PackedInt32Array()
	h.resize(cells.size())
	var sim:=Session.new({"seed":seed_value,"extent":size,"grid":cells,"elevation":h,"points":[[size/2,size/2,-1]],
		"entries":[[[1,40],[1,size/2],[1,size-40]],[[size-1,40],[size-1,size/2],[size-1,size-40]]]})
	var b:=sim._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	for g in b.groups:
		g.replenish=false
		g.feed=false
		g.size=0
	return sim

func spawn(b:Battle,t:int,model:int,pos:Vector2) -> Battle.Squad:
	var g=b.groups[t]
	g.size+=1
	g.roster.append(model)
	return b.spawn(g,model,pos)

func task(b:Battle,t:int,kind:int,mission:int,sector:=-1,era:=1) -> Air.Flight:
	var id:=b.air.buy(b,t,kind,true,era)
	check(id>=0 and b.air.assign(b,t,id,mission,sector),"mission accepted")
	return b.air.flights[id]

func test_scout(team:int):
	var sim:=arena(4000)
	var b:=sim._battle
	var gun:=spawn(b,team,4,Vector2(185 if not team else 3815,2000))
	gun.heading=0. if not team else PI
	gun.gun_yaw=gun.heading
	gun.face=gun.heading
	var target:=spawn(b,1-team,2,Vector2(2000,2000))
	# A return leg may now cross a flank. Place the negative control
	# beyond the patrol's deepest reach, including its longer sensor.
	var hidden:=spawn(b,1-team,2,Vector2(3940 if not team else 60,3910))
	var gun_spec:Dictionary=gun.model.weapons[0]
	var f:=task(b,team,C.FIGHTER,C.CAP)
	var fow:=Field.new()
	root.add_child(fow)
	fow.setup(sim.terrain,"",sim.scenery)
	var cell:=Field.Hex.at(target.pos)
	var empty:=Field.Hex.at(Vector2(2000 if not team else 3750,1860))
	check(not b.weapons.select_barrage(b,gun,gun_spec).is_finite(),"gun cannot see the distant target")
	var arrived:=-1
	var shared:=false
	var expired:=false
	var intel_only:=true
	var fired:=false
	var cleared:=false
	var regained:=false
	var enemy_revealed:=false
	var enemy_visible:=false
	for tick in 330:
		if team==1: f.aircraft[0].seen=b.time+5
		b.step()
		var snapshot:=sim._snapshot(false)
		fow.reveal(snapshot)
		if target.seen>=b.time:
			if arrived<0:
				arrived=b.time
				shared=b.weapons.select_barrage(b,gun,gun_spec).is_finite()
				check(b.time>7 and f.aircraft[0].active,"first contact only after moving into range")
				if not team: check(snapshot.squads.has(target.id),"spotted unit published to player")
		elif arrived>0 and b.time>arrived+4:
			expired=true
		if hidden.seen>=b.time: intel_only=false
		if b.weapons.fired or not b.weapons.shells.is_empty(): fired=true
		# Check a nearby empty hex too. Revealing a unit's own cell cannot
		# masquerade as a recon footprint. An enemy pass grants no such area.
		var value:=fow.fog.get_pixelv(empty).r
		if team==0:
			if value>.95: cleared=true
			if cleared and value>.25 and value<.55 and fow.fog.get_pixelv(cell).r<.55: regained=true
		elif team==1:
			if value>.95: enemy_revealed=true
			# A flank approach need not cross the old, fixed rear corridor.
			# Inspect the hex actually flown over on every isolated pass as
			# well as the fixed negative control above.
			for plane in snapshot.air.planes:
				if plane.team!=1 or not C.is_inside(plane.pos,b.map.extent): continue
				if plane.pos.distance_to(target.pos)<1450. or plane.pos.distance_to(hidden.pos)<1450. or plane.pos.distance_to(gun.pos)<160.: continue
				enemy_visible=true
				if fow.fog.get_pixelv(Field.Hex.at(plane.pos)).r>.95: enemy_revealed=true
	print("SCOUT team ",team," first ",arrived," shared ",shared," fired ",fired," expired ",expired," fog ",[cleared,regained])
	check(arrived>0 and shared and fired,"air report reaches the ground battery")
	check(expired and intel_only,"contacts expire, distant enemy remains concealed")
	if not team: check(cleared and regained,"friendly passes reveal hexes and leave only map memory")
	else: check(enemy_visible and not enemy_revealed,"observed enemy flight grants no scouting to the player")
	fow.free()

func test_flight_observers():
	# Isolate the airborne sensor from the dispatch rules. Exercise all nine
	# airframes, including returning, off-map and still-servicing aircraft.
	for era in 3:
		for kind in 3:
			var sim:=arena(2640)
			var b:=sim._battle
			b.map.visibility=1.
			var mission:int=[C.CAP,C.INTERCEPT,C.CAS][kind]
			var f:=task(b,0,kind,mission,4 if mission==C.CAS else -1,era)
			var p:=f.aircraft[0]
			var base:=Vector2(800.,800.)
			var radius:=roundf(C.GROUND_SIGHT[kind]*5.*[.80,1.,1.18][era])
			var near:=spawn(b,1,2,base+Vector2.RIGHT*(radius-.5))
			var far:=spawn(b,1,2,base+Vector2.RIGHT*(radius+.5))
			var edge:=spawn(b,1,2,Vector2(25.,800.))
			b.time=10
			b.weapons.resolve(b)
			b.air.scout(b)
			check(near.seen<b.time and b.air.snapshot(b).planes.is_empty(),"unlaunched crew gives no sight")
			b.air.launch(b,f)
			for i in range(1,C.FORMATION): f.aircraft[i].turnaround()
			p.pos=base
			b.air.scout(b)
			var planes:Array=b.air.snapshot(b).planes
			check(planes.size()==1 and planes[0].sight==radius and near.seen>=b.time and far.seen<b.time,"scouting range matches fog for "+p.model.name)
			p.recall()
			b.time+=4
			b.weapons.resolve(b)
			b.air.scout(b)
			check(near.seen>=b.time and far.seen<b.time,"return leg still observes the ground")
			p.pos=Vector2(-1.,800.)
			b.time+=4
			b.weapons.resolve(b)
			b.air.scout(b)
			check(edge.seen<b.time and b.air.snapshot(b).planes.is_empty(),"off-map flight gives no sight")
			p.pos=base
			p.turnaround()
			b.air.scout(b)
			check(near.seen<b.time and b.air.snapshot(b).planes.is_empty(),"servicing a flight cannot refresh contacts")

func test_obstacles():
	var sim:=arena()
	var b:=sim._battle
	var t:=spawn(b,1,2,Vector2(815,800))
	var f:=task(b,0,C.FIGHTER,C.CAP)
	b.air.launch(b,f)
	var p:=f.aircraft[0]
	p.pos=Vector2(690,800)
	p.altitude=70.
	for i in range(1,C.FORMATION): f.aircraft[i].pos=Vector2(300,500)
	var ridge:=b.map.index(Vector2(760,800))
	b.map.heights[ridge]=150
	b.time=10
	b.weapons.resolve(b)
	b.air.scout(b)
	check(t.seen<10,"ridge blocks a low look")
	b.map.heights[ridge]=0
	b.map.visibility=.10
	b.air.scout(b)
	check(t.seen<10,"weather reduces ground identification range")
	b.map.visibility=1.
	b.air.scout(b)
	check(t.seen>=10,"clear ground contact")
	t.seen=-1
	b.time+=1
	b.air.lose(b,p)
	b.weapons.resolve(b)
	b.air.scout(b)
	check(t.seen<0,"wreck cannot provide vision")
	var old:=b.air.snapshot(b)
	check(old.falls.size()==1 and old.planes.is_empty() and f.departures.size()==C.FORMATION-1,"lost leader is visual only, pending aircraft not rendered")
	var impact:int=b.air.falls[0].end
	for tick in range(b.time+1,impact+4):
		b.time=tick
		b.air.advance_falls(b)
		check(b.environment.hulks.size()==int(tick>=impact),"exactly one terrain impact")
	check(b.air.falls.is_empty() and old.falls.size()==1,"snapshot immutable after smoke expires")
	var foe:=task(b,1,C.FIGHTER,C.CAP)
	b.air.launch(b,foe)
	b.air.lose(b,foe.aircraft[0])
	check(b.air.snapshot(b).falls.is_empty(),"hidden aircraft death does not leak")

func test_salvo():
	var sim:=arena()
	var b:=sim._battle
	var f:=task(b,0,C.STRIKER,C.CAS,4,2)
	var targets:=[]
	for x in [640.,830.,1000.]:
		# A full flight needs targets across the two element lanes.
		for y in [747.,817.]: targets.append(spawn(b,1,2,Vector2(x,y)))
	var fired:=[]
	var inbound:=[]
	for j in C.FORMATION:
		fired.append(0)
		inbound.append(true)
	var clean:=true
	var retasked:=false
	var took_off:=false
	var run_height:=INF
	var max_time:=0
	for i in 340:
		for v in targets:
			v.seen=b.time+10
			v.last_clash=b.time
			v.cooldown.fill(100.)
		b.step()
		if f.launches: took_off=true
		for p in f.aircraft:
			if not p.active: continue
			max_time=maxi(max_time,b.time-p.first_tick)
			if not inbound[p.index] and not p.leaving(): clean=false
			if p.leaving():
				inbound[p.index]=false
				if not retasked and p.attacks()>=2:
					b.air.assign(b,0,f.id,C.CAS,4,false)
					retasked=true
			if p.attacks()>fired[p.index]:
				check(p.old_alt>=C.STRIKE_RUN-.01 and p.old_alt<=C.RELEASE_LIMIT,"weapons released inside strike window")
			run_height=minf(run_height,p.altitude)
			fired[p.index]=maxi(fired[p.index],p.attacks())
			if p.attacks()>2: clean=false
		if took_off and b.air.stats[0].returned==C.FORMATION: break
	var report:Dictionary=b.air.stats[0]
	print("PASS attacks ",fired," missiles ",report.missiles," bombs ",report.bombs," flight ticks ",max_time," returns ",report.returned)
	check(report.missiles>0 and report.bombs>0 and report.strikes==report.missiles+report.bombs,"mixed weapons on a live pass")
	check(report.missiles<=2*C.FORMATION and report.bombs<=2*C.FORMATION,"finite racks in flight")
	check(run_height>=C.STRIKE_RUN-.01 and run_height<=C.RELEASE_LIMIT,"CAS never dives below the run-in")
	check(fired.max()==2 and fired.min()>=1,"two forward opportunities used, third skipped")
	check(clean and retasked and b.air.stats[0].returned==C.FORMATION,"task changes cannot revive an egressing aircraft")

func test_hits():
	var sim:=arena()
	var b:=sim._battle
	var a:=b.air
	var f:=task(b,0,C.FIGHTER,C.CAP)
	var p:=f.aircraft[0]
	var origin:=Vector2(500,790)
	const COUNT:=2000
	for type in [Combat.BURST,Combat.SAM,Combat.AIR,3]:
		var k:int=Combat.SAM if type==3 else type
		var kills:=0
		var returning:=0
		var missed:=0
		var r:=Combat.Round.new()
		r.kind=k
		r.portable=type==3
		r.target=p
		r.team=1
		r.damage=[86.,81.,19.][k]
		r.guidance=k!=Combat.BURST
		for j in COUNT:
			p.refill()
			p.launch(origin,origin+Vector2.RIGHT*500,b.time,a.extent,b.DT)
			r.chance=0.
			a.combat.hit_air(b,a,r)
			if p.hp==p.model.hp and p.active: missed+=1
			r.chance=1.
			a.combat.hit_air(b,a,r)
			if not p.active and p.state==Jet.LOST: kills+=1
			elif p.hp>0. and p.leaving():
				returning+=1
				check(p.hp>=p.model.hp*.6599 and p.hp<=p.model.hp*.7351,"survivable damage does not scale with extra HP")
			a.falls.clear()
			a.combat.effects.clear()
		var rate:=float(kills)/COUNT
		print("HITS ",["AAM","SAM","gun","portable"][type]," ",kills,"/",COUNT," rate ",rate," survivors ",returning)
		check(missed==COUNT,"misses do not deal damage")
		check(absf(rate-[.45,.46,.40,.28][type])<.035 and kills+returning==COUNT,"confirmed hits cause loss or immediate withdrawal")
	var rotor:=spawn(b,0,C.HIND,Vector2(500,800))
	rotor.altitude=65.
	var shot:=Combat.Round.new()
	shot.kind=Combat.BURST
	shot.team=1
	shot.target=rotor
	shot.chance=1.
	shot.damage=19.
	var prior:int=a.stats[1].kills
	for i in 4:
		if rotor.hp>0.: a.combat.hit_air(b,a,shot)
	b.recover()
	check(rotor.hp<=0 and rotor.people.alive==0 and b.groups[0].lost_value>0.,"helicopter casualty and equipment accounting")
	check(a.stats[1].kills==prior+1 and a.falls.size()==1 and not a.falls[0].fixed,"one helicopter kill and descent")

func test_routes():
	var total:=0
	var worst:=0
	var min_sep:=INF
	var edge_gap:=INF
	for size in [800,1000,2000,4000]:
		var sim:=arena(size)
		var b:=sim._battle
		for t in 2:
			for era in 3:
				for mission in [C.CAP,C.CAS,C.INTERCEPT]:
					for lane in [0,1,2]:
						var a:=Air.new(size,42)
						var kind:int=C.FIGHTER if mission==C.CAP else (C.STRIKER if mission==C.CAS else C.INTERCEPTOR)
						b.money[t]=9999.
						var id:=a.buy(b,t,kind,true,era)
						var f:=a.flights[id]
						f.number=lane+1
						var q:=a.side*a.side-1
						var address:int=[0,q/2,q][lane] if mission==C.CAS else -1
						a.assign(b,t,id,mission,address)
						# Deliberately lose the contact after takeoff on CAS/alert.
						b.time=0
						a.launch(b,f)
						var limit:=f.aircraft[0].sortie_until+ceili((size/(f.aircraft[0].model.speed*C.Pace.MAP_PER_MPS*.7)+TAU*f.aircraft[0].model.speed/(9.81*tan(deg_to_rad(f.aircraft[0].model.turn))))/b.DT)
						var continuous:=true
						for tick in range(1,limit):
							b.time=tick
							a.Ingress.depart(b,a,f)
							for p in f.aircraft:
								if not p.active or p.first_tick==b.time: continue
								var old:=p.pos
								var prior:=p.heading
								a.fly(b,f,p)
								var max_step:float=p.model.dash*C.Pace.MAP_PER_MPS*b.DT
								var turn:float=9.81*tan(deg_to_rad(p.model.turn))*C.AIR_TIME*b.DT/(p.model.speed*.70)
								if not p.pos.is_finite() or p.pos.distance_to(old)>max_step+.001 or absf(angle_difference(prior,p.heading))>turn+.001: continuous=false
							if mission==C.CAP and lane==0 and f.aircraft[0].active and f.aircraft[1].active:
								var gap:=f.aircraft[0].pos.distance_to(f.aircraft[1].pos)
								min_sep=minf(min_sep,gap)
								edge_gap=minf(edge_gap,minf(f.aircraft[0].pos.y,size-f.aircraft[1].pos.y))
							if a.stats[t].returned==C.FORMATION: break
						worst=maxi(worst,b.time)
						total+=1
						check(continuous and a.stats[t].returned==C.FORMATION and a.stats[t].lost==0,"departure size %d side %d era %d mission %d lane %d"%[size,t,era,mission,lane])
	print("ROUTES ",total," max ticks ",worst," closest pair ",min_sep," edge ",edge_gap)
	check(min_sep>10. and edge_gap>0.,"mid-map patrols separate without leaving the side of the map")

# Every case is the first launch. Include the slowest-rolling early
# fighter on a short field and right-angle entries from both teams.
func test_first_sweeps():
	var b:=arena(800)._battle
	for team in 2:
		var edges:={}
		for start in [0,1,4,9,14,22,26,42,55,71]:
			b.time=start
			b.air=Air.new(800,74219+start*319)
			b.money[team]=6000.
			var f:=task(b,team,C.FIGHTER,C.CAP,-1,0)
			b.air.launch(b,f)
			var lead:=f.aircraft[0]
			var wing:=f.aircraft[1]
			edges[lead.ingress]=true
			var gap:=INF
			var deepest:=0.
			var inside:=true
			for tick in 450:
				b.time+=1
				b.air.Ingress.depart(b,b.air,f)
				for p in f.aircraft:
					if not p.active or p.first_tick==b.time: continue
					b.air.fly(b,f,p)
					if p.active and not C.is_inside(p.pos,800.): inside=false
				if f.departures.is_empty() and f.aircraft.all(func(q): return not q.active): break
				deepest=maxf(deepest,lead.pos.x if not team else 800.-lead.pos.x)
				if lead.active and wing.active: gap=minf(gap,lead.pos.distance_to(wing.pos))
			check(inside and deepest>=400. and gap>10. and b.air.stats[team].returned==C.FORMATION,"first CAP swept both lanes safely "+str([team,start,inside,deepest,gap,b.air.stats[team].returned]))
		check(edges.size()>=2,"first launch varies across friendly edges")

func test_corridors():
	for team in 2:
		var sim:=arena(1600,438)
		var b:=sim._battle
		var f:=task(b,team,C.FIGHTER,C.CAP)
		var a:=b.air
		var arrival:Array[float]=[]
		var departure:Array[float]=[]
		var angles:Array[float]=[]
		var homeward:Array[float]=[]
		var entry_edges:={}
		var exit_edges:={}
		for n in 8:
			for p in f.aircraft: p.refill()
			a.launch(b,f)
			var lead:=f.aircraft[0]
			arrival.append(lead.pos.y)
			angles.append(rad_to_deg(asin(sin(lead.heading))))
			entry_edges[lead.ingress]=true
			exit_edges[lead.outward]=true
			var rear:=absf(lead.pos.x-1600*team)
			var side:=minf(lead.pos.y,1600.-lead.pos.y)
			check((rear<1. or (rear<1600*.4 and side<1.)) and Vector2.from_angle(lead.heading).dot(lead.ingress)>.31,"inward launch from friendly perimeter")
			var gate:=Vector2.INF
			var fixed:=true
			for k in 480:
				b.time+=1
				a.Ingress.depart(b,a,f)
				for p in f.aircraft:
					if p.active and p.first_tick<b.time: a.fly(b,f,p)
				if lead.exit_gate.is_finite():
					if not gate.is_finite(): gate=lead.exit_gate
					elif gate!=lead.exit_gate: fixed=false
				if f.departures.is_empty() and f.aircraft.all(func(q): return not q.active): break
			check(fixed and gate.is_finite(),"committed egress, no reroll")
			check(lead.state==Jet.SERVICE and not C.is_inside(lead.pos,1600.) and (lead.pos-gate).dot(lead.outward)>0.,"physical crossing before service")
			departure.append(lead.pos.y)
			homeward.append(rad_to_deg(asin(sin(lead.heading))))
		check(entry_edges.size()>=2 and exit_edges.size()>=2,"alternate perimeter edges")
		print("CORRIDORS ",team," ingress y ",arrival," heading ",angles," egress y ",departure," heading ",homeward)
		check(arrival.max()-arrival.min()>350. and angles.min() < -9. and angles.max()>9.,"alternate ingress bearings")
		check(departure.max()-departure.min()>150. and homeward.max()-homeward.min()>12.,"varied outbound legs")

func test_ridge_height():
	check(C.JETS[C.FIGHTER].alt>=5200. and C.JETS[C.INTERCEPTOR].alt>=6800. and C.JETS[C.STRIKER].alt>=2240. and C.STRIKE_RUN>=1240.,"doubled absolute altitude")
	var sim:=arena()
	var map:=sim.terrain
	var crest:=Vector2(794,794)
	map.heights[map.index(crest)]=36
	var air=Field.AirDisplay
	var field:={"map":map,"floor_map":map,"flight_levels":air.FlightLevels.new(map),
		"ground":{"position":Vector2.ZERO},"extent":map.extent,"MODEL_SCALE":Field.MODEL_SCALE}
	var crash:={"start":1,"end":8,"pos":crest,"dest":crest+Vector2(22,10),"fixed":true,"alt":C.STRIKE_RUN}
	for zoom in [.4,1.,3.,7.,14.]:
		field.scale_factor=zoom
		for volume in [true,false]:
			field.volume=volume
			var strike:Vector2=air.position(field,crest,C.STRIKE_RUN,true)
			var patrol:Vector2=air.position(field,crest,C.JETS[C.FIGHTER].alt,true)
			var rotor:Vector2=air.position(field,crest,80.,false)
			var clearance:float=map.project(crest).y*zoom-strike.y
			check(clearance>=air.height(C.STRIKE_RUN,zoom,true)*.81-.51,"clear the ridge at all zoom levels")
			check(patrol.y<strike.y and strike.y<rotor.y,"patrol, support, rotor vertical separation")
			check(strike==air.path_position(field,Vector3(crest.x,crest.y,C.STRIKE_RUN/C.Pace.METRES)),"air effect meets the airframe")
			check(air.fall_screen(field,air.fall_pose(field,crash,1.))==strike,"wreck starts exactly on aircraft")
			check(air.fall_screen(field,air.fall_pose(field,crash,8.))==(map.project(crash.dest)*zoom).round(),"wreck lands on terrain")

func run():
	test_ridge_height()
	test_scout(0)
	test_scout(1)
	test_flight_observers()
	test_obstacles()
	test_salvo()
	test_hits()
	test_routes()
	test_corridors()
	test_first_sweeps()
	print("SORTIES checks ",checks," failures ",failures)
	quit(int(failures>0))

func _init():
	call_deferred("run")
