extends "study.gd"
## One A order, both teams use the live combat code. The AFTER-action
## observer records actual releases, never tells the units where to move.
const MAPS:=["open","north","south","street","mixed","near","empty","wall"]
class Combat extends Count:
	var against_foot:={}
	var armor_shot:={}
	var first_distance:={}
	var first_position:={}
	var tank_shots:=0
	var tank_long:=0
	var tank_steady:=0
	func shot(b,u,v,slot,person,retained,chance,hit):
		super.shot(b,u,v,slot,person,retained,chance,hit)
		if u.team!=side: return
		var range_m:=roundi(u.pos.distance_to(v.pos)*2.)
		if not first_distance.has(u.id):
			first_distance[u.id]=range_m
			first_position[u.id]=u.pos
		if person>=0:
			if v.people.foot: against_foot[u.id]=true
			if u.model.weapons[slot].anti_tank and not v.people.foot: armor_shot[u.id]=true
		if u.role==2:
			tank_shots+=1
			if range_m>500: tank_long+=1
			if not u.moving: tank_steady+=1

func field(layout:int,side:int):
	var scene=arena(0,side)
	if layout in [1,2,4]:
		for x in range(45,68):
			for y in range(54,58):
				var k:=(119-x if side else x)+120*(119-y if layout==2 else y)
				scene.grid[k]=2
	if layout in [3,7]:
		for i in range(3):
			var p:=mirror(Vector2(451+47*i,452+((i%2)*5)),side)
			scene.environment.objects.append({"kind":"house","at":[p.x,p.y],"size":[23,19,10]})
		if layout==7:
			for y in [476,497,518]:
				var q:=mirror(Vector2(483,y),side)
				scene.environment.objects.append({"kind":"house","at":[q.x,q.y],"size":[18,19,10]})
	return scene

func execute(layout:int,side:int,seed_id:int,tempo:int,pack:int,seconds:int,trace:bool):
	var b=B.new(seed_id,field(layout,side))
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var g=b.groups[side]
	var e=b.groups[1-side]
	var dest:=mirror(PIN,side)
	var start:=Vector2(412,480) if pack in [0,3] else Vector2(126,480)
	if layout==5: start=Vector2(552,480)
	var force:Array=[[2,0,6,0],[2,1,0,1,6,1,0],[2,0,6,0],[0,6,0]][pack]
	var enemy:Array=[0,6,0,6,0,6]
	if layout==4: enemy=[1,0,2,6,0,1]
	if layout==6: enemy=[]
	add(b,g,force,start,side,true,rng)
	if enemy.size(): add(b,e,enemy,PIN,side,false,rng)
	g.tempo=tempo
	g.car_lift=pack==2
	var troops:Array=g.units.duplicate()
	var walkers:=troops.filter(func(u):return u.people.foot)
	var tanks:=troops.filter(func(u):return u.role==2)
	var c:=Combat.new()
	c.side=side
	b.weapons.recorder=c
	if pack==1:
		var vehicles:=troops.filter(func(u):return u.role==1)
		for i in vehicles.size():
			var u=walkers[i]
			var car=vehicles[i]
			u.ride=weakref(car)
			car.rider=weakref(u)
			b.transport.sync(u,car)
			u.ride_origin=car.pos
			u.ride_check=85
	var line:=PackedVector2Array([dest+Vector2(0,-62),dest+Vector2(0,62)])
	Commands.apply(b,["order",[side],b.ADVANCE,line],side)
	var order:int=g.order_id
	var initial:=0
	var drops:={}
	var use_cover:={}
	var from_cover:={}
	var arrived:={}
	var covered:={}
	var steps_open:=0
	var steps_idle:=0
	var cap:=-1
	var resumes:={}
	var log_rows:=[]
	for u in walkers:
		initial+=u.people.alive
		covered[u.id]=0.
	for step in seconds*5:
		c.observe(b.time,walkers)
		b.step()
		if cap<0 and b.owner[0]==side: cap=b.time
		for u in walkers:
			if u.hp<=0 or u.riding_car() or u.embarked(): continue
			if c.carried.has(u.id) and not drops.has(u.id): drops[u.id]=roundi(u.pos.distance_to(dest)*2.)
			var delta:float=u.pos.distance_to(u.prev)
			if b.map.sheltered(u.pos):
				if not c.first.has(u.id): covered[u.id]+=delta
				if covered[u.id]>=4.: use_cover[u.id]=1
			if c.first.has(u.id) and use_cover.has(u.id): from_cover[u.id]=1
			if b.sectors.contains(0,u.badge_position()-dest): arrived[u.id]=1
			if u.seen>=b.time and b.time-u.last_clash<=15 and not c.first.has(u.id):
				steps_open+=1
				if not u.moving and not u.prone and u.garrison<0: steps_idle+=1
		for tank in tanks:
			if tank.hp>0 and c.first_position.has(tank.id) and tank.pos.distance_to(dest)+30.<c.first_position[tank.id].distance_to(dest):
				resumes[tank.id]=true
		if trace and (step%25==0 or step<10):
			var row:=[b.time/5.,g.mode,e.units.size()]
			for u in troops:
				var state:="dead" if u.hp<=0 else ("in" if (u.riding_car() or u.embarked()) else ("room" if u.garrison>=0 else ("hide" if u.concealment else ("go" if u.moving else "wait"))))
				var local=u.get("engagement")
				if local: state+="/"+str(local.get("mode"))
				row.append([roundi(u.pos.x),roundi(u.pos.y),state,u.people.alive,roundi(u.hp),c.first.get(u.id,-1)])
			log_rows.append(row)
		if b.winner>=0: break
	var alive:=0
	var covered_metres:=0.
	for u in walkers:
		alive+=u.people.alive
		covered_metres+=2.*covered[u.id]
	var data={"layout":MAPS[layout],"seed":seed_id,"side":side,"pack":pack,"tempo":tempo,"t":seconds,
		"inf":walkers.size(),"allies":initial,"alive":alive,"drops":drops.values(),"rescues":b.transport.rescues[side],
		"fires":c.targets.size(),"hits":c.hits.size(),"soft":c.against_foot.size(),"anti":c.armor_shot.size(),
		"first":walkers.map(func(u):return int(c.first.get(u.id,-1))),"distance":c.first_distance.values(),
		"covered":use_cover.size(),"covered_m":roundi(covered_metres),"then_fire":from_cover.size(),
		"exposed":steps_open,"idle":steps_idle,"tank":c.tank_shots,"tank_long":c.tank_long,"steady":c.tank_steady,
		"resumed":resumes.size(),"arrived":arrived.size(),"own":int(b.owner[0]==side),"capture":cap*.2 if cap>=0 else -1.,
		"redirect":int(g.order_id!=order),"foes":e.units.size()}
	if trace:
		for row in log_rows: print(row)
	print("DATA ",JSON.stringify(data))

func run_job(a:PackedStringArray):
	for seed_id in range(int(a[1]),int(a[1])+int(a[2])):
		for layout in a[4]:
			for side in a[5]:
				for mode in a[6]:
					if not collection_lease.active(): return
					execute(int(layout),int(side),seed_id,int(mode),int(a[0]),int(a[3]),a.has("--trace"))
