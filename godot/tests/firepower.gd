extends SceneTree

const Battle=preload("res://sim/battle.gd")
const B=Battle.Ballistics
var failures:=0
var checks:=0

func check(ok:bool,reason:String):
	checks+=1
	if not ok:
		printerr("FAIL ",reason)
		failures+=1

func field(side:=240)->Battle:
	var tiles:=PackedByteArray()
	var height:=PackedInt32Array()
	tiles.resize((side/8)**2)
	height.resize(tiles.size())
	var b:=Battle.new(541,{"extent":side,"grid":tiles,"elevation":height,"entries":[[[0,48],[0,120],[0,206]],[[side,48],[side,120],[side,206]]],"points":[[120,120,-1]]})
	b.pilot=[false,false]
	b.time=10
	return b

func armor():
	var b:=field()
	var p:=Vector2(100,120)
	var u:=b.spawn(b.groups[0],0,p)
	var v:=b.spawn(b.groups[1],2,p+Vector2(24,0))
	var gun:=b.weapons
	for i in [0,2,3]:
		gun.damage(b,v,u.model.weapons[i],u)
	check(v.hp==v.model.hp and v.people.alive==3 and v.response==-1,"small arms cannot penetrate or provoke tank")
	gun.damage(b,v,u.model.weapons[1],u)
	check(v.model.hp==270 and v.model.hp-v.hp>29 and v.model.hp-v.hp<37,"RPG damage")
	var after:=v.hp
	gun.damage(b,v,b.data.units[7].weapons[0],u)
	check(after-v.hp>58,"ATGM damage")
	var truck:=b.spawn(b.groups[1],5,p)
	var tracked:=b.spawn(b.groups[1],16,p)
	gun.damage(b,truck,u.model.weapons[0])
	gun.damage(b,tracked,u.model.weapons[0])
	check(truck.model.hp-truck.hp>10 and tracked.model.hp-tracked.hp<1,"soft and tracked transport")
	var primary:Dictionary=v.model.weapons[0]
	var old:=u.people.health[0]
	for shot in 2: gun.blast_squad(b,u,primary,v,u.people.pos[0],10.,.5,true)
	check(u.people.health[0]==0 and u.hp<u.model.hp-old,"main gun damages adjacent soldiers")
	print("tank HP after RPG ",after," after ATGM ",v.hp)

func magazines():
	for m in [0,7,1]:
		var b:=field()
		var g:=b.groups[0]
		var u:=b.spawn(g,m,Vector2(90,120))
		# Keep all three launchers outside the longest arming distance.
		var v:=b.spawn(b.groups[1],11,u.pos+Vector2.RIGHT*(Battle.Pace.units(B.MIN_METRES[1])+8.))
		v.cooldown.fill(999)
		v.seen=200
		var slot:=0 if m==7 else 1
		var limit:int={0:3,7:5,1:4}[m]
		check(u.at_rounds==limit,"initial load %d"%m)
		u.ammo=0
		for n in limit+2:
			v.hp=v.model.hp
			u.people.reload_at.fill(0)
			u.cooldown.fill(0)
			b.weapons.resolve(b)
			check(b.weapons.shots.size()==int(n<limit),"finite AT-only fire %d %d"%[m,n])
		check(u.at_rounds==0 and u.ammo==0 and not u.can_fire(u.model.weapons[slot]),"AT spent")
		u.ammo=100
		if m==0:
			b.weapons.resolve(b)
			check(b.weapons.shots.is_empty(),"no rifles against heavy armour")
			var foot:=b.spawn(b.groups[1],0,v.pos)
			foot.people.reload_at.fill(999)
			foot.seen=200
			b.weapons.resolve(b)
			check(u.people.active[4]==3 and u.ammo<95 and u.at_rounds==0,"empty RPG switches to AKS")
		var t:=b.spawn(g,5,u.pos)
		g.size=2
		g.replenish=false
		u.engaged_until=-1
		b.rotation.step(b)
		check(u.state==b.Rotation.OUTBOUND and u.station==t.id,"empty AT requests truck")
		var stock:=t.cargo
		b.time+=5
		b.rotation.step(b)
		check(u.at_rounds==0 and t.cargo==stock,"no instant refill")
		for n in limit:
			b.time+=5
			b.rotation.step(b)
			check(u.at_rounds==n+1 and t.cargo==stock-(n+1)*6,"one round per service second")
		check(u.can_fire(u.model.weapons[slot]),"restored AT")
		u.at_rounds=0
		t.cargo=5
		check(b.rotation.station(b,g,u)==b.Rotation.GATE,"insufficient truck reroutes")
		u.ammo=100
		u.progress=1
		b.rotation.service(b,g,u,null)
		check(u.at_rounds==1,"gate replenishes special ammunition")

func artillery():
	var b:=field(480)
	var gun:=b.weapons
	var p:=Vector2(120,120)
	var firing:=b.spawn(b.groups[0],4,Vector2(20,120))
	var w:Dictionary=firing.model.weapons[0]
	check(b.data.units[14].weapons[0].blast<w.blast and w.blast<b.data.units[15].weapons[0].blast,"tiered blast")
	check(B.scatter(100.,w.range,1.,false)<B.scatter(800.,w.range,1.,false) and B.scatter(800.,w.range,1.,false)<B.scatter(800.,w.range,1.,true),"range and movement increase dispersion")
	var ally:=b.spawn(b.groups[0],5,p)
	var center:=b.spawn(b.groups[1],5,p)
	var edge:=b.spawn(b.groups[1],5,p+Vector2(20,0))
	var outside:=b.spawn(b.groups[1],5,p+Vector2(27,0))
	var foot:=b.spawn(b.groups[1],0,p+Vector2(30,0))
	foot.people.pos[0]=p
	foot.people.pos[1]=p+Vector2(13,0)
	foot.people.pos[2]=p+Vector2(28,0)
	gun.impact(b,p,1,w,firing)
	check(foot.people.health[0]>0 and foot.people.health[0]<foot.people.max_hp*.5,"fresh soldier survives the first blast")
	gun.impact(b,p,1,w,firing)
	check(center.hp<edge.hp and edge.hp<edge.model.hp,"blast hits multiple vehicles with falloff")
	check(outside.hp==outside.model.hp and ally.hp<ally.model.hp,"friendly units take blast damage only within radius")
	check(is_equal_approx(b.discipline.loss[0],ally.model.hp-ally.hp) and b.groups[0].tk_cost>0. and b.discipline.cost[1]==0.,"artillery TK billed to the firing group")
	print("soldiers ",foot.people.health," max ",foot.people.max_hp)
	check(foot.people.health[0]==0 and foot.people.health[1]<foot.people.max_hp and is_equal_approx(foot.people.health[2],foot.people.max_hp),"individual blast exposure")
	var total:=0.
	for u in b.groups[1].units: total+=u.model.hp-u.hp
	check(absf(b.groups[0].damage_dealt-total)<.001 and b.groups[1].casualties>=1,"actual damage credited once")
	for m in [14,4,15]:
		var cannon:=b.spawn(b.groups[0],m,Vector2(20,120))
		b.zone=Vector3(cannon.pos.x+cannon.model.weapons[0].min+30.,120,10)
		var count:=gun.shells.size()
		var shot_count:=0
		# Fast-forward the loading cycle only. Laying the next round must
		# still consume simulated time and must not consume extra shells.
		for i in 256:
			b.time+=1
			cannon.orient(b.time)
			cannon.cooldown[0]=0.
			var stock:=cannon.ammo
			var before:=gun.shells.size()
			gun.barrage(b,cannon,cannon.model.weapons[0])
			if gun.shells.size()>before: shot_count+=1
			elif not is_equal_approx(stock,cannon.ammo): check(false,"aiming consumes ammunition")
			if not cannon.can_fire(cannon.model.weapons[0]):
				for j in 3: gun.barrage(b,cannon,cannon.model.weapons[0])
				break
		check(shot_count==int(100/cannon.model.weapons[0].cost) and gun.shells.size()-count==shot_count,"shell reserve %d"%m)
	print("blast loss center ",90-center.hp," edge ",90-edge.hp," outside ",90-outside.hp)

func isolation():
	var b:=field()
	var g:=b.groups[0]
	g.size=2
	var rear:=b.spawn(g,2,Vector2(22,121))
	var pocket:=b.spawn(g,2,Vector2(202,121))
	var enemy:=b.spawn(b.groups[1],2,Vector2(220,40))
	var f:=b.front
	# An enemy-controlled strip separates the pocket from all three gates.
	for i in f.zones.size():
		if absf(f.point(i).x-112)<16.: f.zones[i]=2
	b.front.update(b)
	check(not rear.isolated and pocket.isolated and not g.cut and g.isolation==.5,"partially surrounded")
	check(pocket.people.effective(pocket)<rear.people.effective(rear),"effective strength")
	check(b.Rotation.quote(b,pocket)==0 and pocket.hp==pocket.model.hp,"isolation does not create wounds")
	var w:Dictionary=rear.model.weapons[0]
	var normal_hp:float=enemy.hp
	b.rng.seed=17
	# Hold range and hull aspect fixed when measuring the isolation multiplier.
	var muzzle:Vector2=enemy.pos+Vector2.LEFT*50.
	b.weapons.damage(b,enemy,w,rear,Vector2.INF,1.,-1,muzzle)
	var normal:float=normal_hp-enemy.hp
	b.rng.seed=17
	b.weapons.damage(b,enemy,w,pocket,Vector2.INF,1.,-1,muzzle)
	var reduced:float=normal_hp-normal-enemy.hp
	check(is_equal_approx(reduced/normal,b.ISOLATED_FIRE),"outgoing damage")
	b.rng.seed=17
	b.weapons.damage(b,pocket,w,enemy,Vector2.INF,1.,-1,pocket.pos+Vector2.RIGHT*50.)
	var damage:float=pocket.model.hp-pocket.hp
	check(is_equal_approx(normal/damage,b.ISOLATED_HEALTH),"effective HP")
	var wounded:float=pocket.hp
	f.zones.fill(0)
	f.update(b)
	check(not pocket.isolated and pocket.health_scale()==1. and pocket.hp==wounded,"reconnected without free healing")
	rear.pos=pocket.pos
	for i in f.zones.size():
		if absf(f.point(i).x-112)<16.: f.zones[i]=2
	f.update(b)
	check(g.cut and g.isolation==1. and rear.isolated,"whole group cut")
	print("isolation damage ratio ",reduced/normal," survival ratio ",normal/damage)

func victory():
	var b:=field()
	b.time=25
	b.owner[0]=0
	b.scores=[299,0]
	b.capture()
	check(b.scores[0]==300 and b.winner==-1,"300 does not end match")
	b.scores[0]=998
	b.capture()
	check(b.winner==-1 and b.scores[0]==999,"999 not enough")
	b.capture()
	check(b.winner==0 and b.scores[0]==1000,"1000 wins")
	var red:=field()
	red.time=25
	red.owner[0]=1
	red.scores=[21,999]
	red.capture()
	check(red.winner==1,"red victory")
	var tied:=field()
	tied.time=tied.time_limit
	tied.scores=[800,800]
	tied.capture()
	check(tied.winner==-1,"overtime on tie")
	tied.owner[0]=1
	tied.capture()
	check(tied.winner==1,"time limit intact")

func _init():
	isolation()
	victory()
	armor()
	magazines()
	artillery()
	print("FIREPOWER checks ",checks," failures ",failures)
	quit(int(failures>0))
