extends SceneTree
## Combat model regressions for health, detection, and withholding direct fire.
const Battle=preload("res://sim/battle.gd")
const Catalog=preload("res://sim/air_catalog.gd")
const Formation=Battle.Deployment.Formation
const Base:=[100,115,135,90,95,90,100,76,94,123,113,158,113,102,86,103,135,80,88,93,84]
var failed:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if ok: return
	failed+=1
	printerr("FAIL ",what)

func field(extent:int) -> Battle:
	var tiles:=PackedByteArray()
	var heights:=PackedInt32Array()
	tiles.resize((extent/8)**2)
	heights.resize(tiles.size())
	var b:=Battle.new(715,{"extent":extent,"grid":tiles,"elevation":heights,"points":[[220,320,-1]],
		"entries":[[[1,40],[1,240],[1,440]],[[extent-1,40],[extent-1,240],[extent-1,440]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.time=10
	return b

func durability():
	var b:=field(640)
	for era in 3:
		for id in Base.size():
			var m:Dictionary=b.data.units[Battle.Eras.sku(id,era)]
			var prior:float=Base[id] if m.k==0 else roundi(Base[id]*[.94,1.,1.08][era])
			check(m.hp==2*prior,"double health %d/%d"%[id,era])
		for i in Catalog.JETS.size():
			check(is_equal_approx(Catalog.jet(i,era).hp,2*Catalog.JETS[i].hp*[.87,1.,1.09][era]),"jet health")
	var u:=b.spawn(b.groups[0],0,Vector2(80,180))
	check(is_equal_approx(u.people.max_hp,200./6.),"foot health allocated only once")
	var v:=b.spawn(b.groups[1],2,Vector2(160,180))
	b.rules.crew_hit=1.
	b.rng.seed=628
	v.people.hit(b,v,10.,v.pos)
	check(v.people.alive==3 and v.people.health.count(1.)==1,"first crew wound is survivable")
	b.rng.seed=628
	v.people.hit(b,v,10.,v.pos)
	check(v.people.alive==2 and v.people.health.count(0.)==1,"second wound in the same seat")

func missile():
	var b:=field(2400)
	var u:=b.spawn(b.groups[0],1,Vector2(96,640))
	var w:Dictionary=u.model.weapons[1]
	var d:float=w.range*.99
	var v:=b.spawn(b.groups[1],2,u.pos+Vector2.RIGHT*d)
	u.drive_load=Vector3(1.,1.2,.4)
	u.moving=true
	v.seen=b.time+8
	v.cooldown.fill(99.)
	var g=b.weapons
	g.prepare(b)
	var retained:=Battle.Stability.retention(w,Battle.Stability.load_at(u),d)
	var chance:=Battle.Weapons.hit_chance(b.map,v,w,u.pos,v.pos,d,retained,1.)
	check(d*Battle.Pace.METRES>=3900 and chance<0.,"negative moving solution near four kilometres")
	var before:=[b.rng.state,u.at_rounds,u.engaged_until,u.last_clash,u.cooldown[1],g.fired]
	check(g.Geometry.can_reach(b,u,v,w,u.pos,v.pos) and not g.shoot(b,u,v,1),"clear shot deliberately withheld")
	check(before==[b.rng.state,u.at_rounds,u.engaged_until,u.last_clash,u.cooldown[1],g.fired],"no RNG, reload, expenditure or fake engagement")
	check(not g.sight_point(b,u,v,w).is_finite(),"do not lock a poor solution")
	var near:=b.spawn(b.groups[1],1,u.pos+Vector2(430,90))
	near.seen=b.time+3
	near.cooldown.fill(99.)
	u.locked=weakref(v)
	u.sight_tick=b.time-1
	u.sight_slot=1
	u.search_at=b.time+4
	g.resolve(b)
	check(u.locked!=null and u.locked.get_ref()==near,"switch off stale distant lock during movement")
	u.drive_load=Vector3.ZERO
	u.moving=false
	u.gun_yaw=0.
	u.gun_from=0.
	u.cooldown.fill(0.)
	check(g.sight_point(b,u,v,w).is_finite() and g.shoot(b,u,v,1),"stationary guided shot remains usable")
	print("MOVING TRACK ",d*Battle.Pace.METRES," m signed ",chance)

func woodland():
	var b:=field(1440)
	var u:=b.spawn(b.groups[0],0,Vector2(64,128))
	var v:=b.spawn(b.groups[1],5,u.pos+Vector2.RIGHT*u.model.sight*.8)
	var g=b.weapons
	var k:=b.map.index(v.pos)
	var w:Dictionary=u.model.weapons[0]
	var clear:=Battle.Weapons.hit_chance(b.map,v,w,u.pos,v.pos,146.,1.)
	b.map.tiles[k]=2
	var wood:=Battle.Weapons.hit_chance(b.map,v,w,u.pos,v.pos,146.,1.)
	b.map.atomic_visibility=.58
	var dust:=Battle.Weapons.hit_chance(b.map,v,w,u.pos,v.pos,146.,1.)
	check(clear>wood and wood<clear*.65 and dust<wood*.6,"forest and dust both lower accuracy")
	b.map.atomic_visibility=1.
	b.time+=posmod(-u.id-b.time,3)
	for method in 3:
		if method==1:
			for i in 48: b.spawn(b.groups[1],5,Vector2(1000+i%4*80,40+(i/4)*85))
		g.parallel=method>0
		g.native=method==2 and Battle.Weapons.Compute.enabled
		for scene in 4:
			b.map.tiles[k]=2 if scene in [1,2] else 0
			b.map.obscurity[k]=3 if scene==2 else 0
			b.map.visibility=.6 if scene==3 else 1.
			for target in b.living: target.seen=-1
			g.prepare(b)
			if method>0: check(g.noticed.size()>=12,"split observation active")
			g.observe_ground(b)
			check((v.seen>=b.time)==(scene in [0,2]),"range filter %d %d"%[method,scene])
	var runner:=u.people
	var point:Vector2=runner.pos[0]+Vector2.RIGHT*w.range*.99
	runner.prev[0]=runner.pos[0]-Vector2.RIGHT*u.model.step_speed
	v.pos=point
	v.prev=point
	b.map.tiles[b.map.index(point)]=2
	check(not g.viable(b,u,v,w,runner.pos[0],point,0),"running individual holds long shot through trees")
	check(g.viable(b,u,v,w,runner.pos[0],runner.pos[0]+Vector2.RIGHT*30.,0),"close defense remains viable")

func procurement():
	var b:=field(640)
	var trial:=Formation.new()
	var base:=Formation.new()
	base.battery_weight=[0.,0.]
	var old:=0
	var now:=0
	for s in 2:
		var g:=b.groups[s]
		for j in 18: b.spawn(g,2 if j<16 else 5,Vector2(50+s*340,60+18*j))
		var roster:=[0,0,16,0,0,2]
		check(trial.supported_guns(b,s,roster)==1,"one gun only for a sixteen-unit frontline")
		check(trial.supported_guns(b,s,[0,0,12,0,0,6])==0,"trucks do not count as frontline")
		g.units[0].staging=true
		check(trial.supported_guns(b,s,roster)==0,"incoming units cannot screen")
		g.units[0].staging=false
		g.retreat=true
		check(trial.supported_guns(b,s,roster)==0,"retreat cancels purchase priority")
		g.retreat=false
		g.units[16].cargo=0.
		g.units[17].cargo=0.
		check(trial.supported_guns(b,s,roster)==0,"no cargo left for the battery")
		g.units[16].cargo=50.
		trial.prepare(b)
		var shortfall:=trial.gun_price-1
		check(shortfall>=trial.min_price and trial.select(b,s,shortfall,roster,roster,0,.1,0)==-1,"brief hold within a single funding window")
		b.time+=trial.SAVE_TICKS
		check(trial.select(b,s,shortfall,roster,roster,0,.1,0)>=0,"hold expires even with no additional cash")
	for budget in range(480,1700,80):
		for s in 2:
			for roles in [[0,0,0,0,0,0],[3,3,2,1,0,1],[4,6,7,1,0,2],[4,4,5,1,4,2]]:
				trial.last[s]=4
				base.last[s]=4
				var first:=base.select(b,s,budget,roles,[1,1,1,0,0,0],3,.1,0)
				var next:=trial.select(b,s,budget,roles,[1,1,1,0,0,0],3,.1,0)
				if roles[0]<4 or roles[4]>0:
					check(next==first,"opening or sufficient artillery")
				else:
					old+=int(base.guns[first]>0)
					now+=int(trial.guns[next]>0)
	check(now>old,"increased battery purchases after a frontline forms")
	print("BATTERY CHOICES ",old," -> ",now)

func supply_relay():
	var b:=field(800)
	var home:=b.groups[0]
	var host:=b.create(0,"support",0)
	var rot=b.rotation
	rot.available=false
	b.front.linked[0].fill(1)
	var mid:=Vector2(460,220)
	var gun:=b.spawn(home,14,mid)
	var second:=b.spawn(home,14,mid+Vector2.DOWN*12)
	var original:=b.spawn(home,5,mid+Vector2.LEFT*8)
	var spare:=b.spawn(host,5,mid+Vector2.RIGHT*20)
	var enemy:=b.spawn(b.groups[1],5,mid+Vector2.DOWN)
	var weak:=b.spawn(host,5,mid+Vector2.DOWN*3)
	weak.cargo=16.
	gun.ammo=0.
	second.ammo=0.
	rot.step(b)
	check(rot.station(b,home,gun)==original.id,"prefer own transport when close")
	rot.request(b,home,gun,original.id)
	var deadline:=gun.service_deadline
	original.cargo=0.
	b.time+=5
	rot.step(b)
	check(gun.station==spare.id and gun.service_deadline==deadline,"redirect to an available ally within deadline")
	check(rot.station(b,home,second)==rot.GATE,"do not race for the same borrowed truck")
	var before:=spare.cargo
	for j in 3:
		b.time+=5
		rot.step(b)
	check(gun.ammo>0. and is_equal_approx(gun.ammo,before-spare.cargo),"borrowed supplies transferred exactly once")
	check(enemy.cargo==enemy.model.cargo and weak.cargo==16.,"reject enemies and scarce cargo")
	spare.cargo=20.
	b.time+=5
	rot.step(b)
	check(spare.cargo>=18.,"host keeps a reserve")
	b.time+=5
	rot.step(b)
	check(gun.station==rot.GATE and gun.state==rot.OUTBOUND,"exhausted alternatives fall back to the gate")
	spare.cargo=150.
	b.time=gun.started+60
	rot.step(b)
	check(gun.station==rot.GATE,"avoid oscillating back to a failed rendezvous")
	weak.cargo=150.
	b.time+=60
	rot.step(b)
	check(gun.station==weak.id,"newly available support can intercept a long gate trip")
	gun.ammo=80.
	weak.cargo=0.
	b.time+=5
	rot.step(b)
	check(gun.state==rot.RETURNING and not rot.tried.has(gun.id),"return to combat after sufficient partial service")

func _init():
	durability()
	missile()
	woodland()
	procurement()
	supply_relay()
	print("FIRE SOLUTION ",checks," checks ",failed," failures")
	quit(int(failed>0))
