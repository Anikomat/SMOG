extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Supply=Battle.Rotation.FieldSupply
const Ledger=preload("res://tests/role_ledger.gd")
var failed:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",what)

func field(house:=false) -> Battle:
	var grid:=PackedByteArray()
	grid.resize(3600)
	var h:=PackedInt32Array()
	h.resize(grid.size())
	var props:=[{"kind":"house","id":"home","at":[120,120],"size":[12,10,7],"variant":9}] if house else []
	var b:=Battle.new(7,{"extent":480,"grid":grid,"elevation":h,"entries":[[[0,30],[0,60],[0,450]],[[480,30],[480,60],[480,450]]],"points":[[240,450,-1]],"environment":{"objects":props,"climate":"temperate","spread":false}})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.income=0
	b.money=[500.,500.]
	b.map.budget=24
	return b

func add(b,g,id:int,p:Vector2):
	g.size+=1
	g.roster.append(id)
	return b.spawn(g,id,p)

func loop_test(side:int,x:float) -> int:
	var b:=field()
	var g=b.groups[side]
	var origin:=Vector2(x if side==0 else 480.-x,300)
	var tank=add(b,g,2,origin)
	var t=add(b,g,5,origin+Vector2.DOWN*12.)
	t.cargo=0.
	tank.ammo=0.
	var loaded:=false
	var stayed:=true
	var rear:=Vector2.INF
	for i in 900:
		b.step()
		if tank.state or tank.pos.distance_to(origin)>1.: stayed=false
		if t.cargo>0. and not loaded:
			loaded=true
			rear=t.pos
		if tank.ammo>0.: break
	print("shuttle ",side," ",x," rear ",rear," time ",b.time*.2," cargo ",t.cargo," reserve ",g.stock," ammo ",tank.ammo," truck ",t.pos)
	check(stayed,"empty tank keeps position")
	check(loaded and absf(rear.y-300.)<25. and absf(rear.y-g.entry.y)>90.,"reload at nearest point on home edge")
	check(tank.ammo>0. and t.delivered==tank.ammo and is_equal_approx(t.cargo+g.stock+tank.ammo,t.model.cargo),"one physical load conserved")
	return b.time

func routing():
	var b:=field()
	var policy=b.rotation.freight_policy
	check(policy!=null,"load trained route ranker")
	if not policy: return
	check(not policy.load_config({"schema":"freight1","w":[]}),"reject partial freight model")
	var g=b.groups[0]
	var t=add(b,g,5,Vector2(320,230))
	var v=add(b,b.groups[1],2,Vector2(160,230))
	t.cargo=0
	g.stock_limit=150
	v.seen=-1
	Supply.plan(b,g,t,true,t.pos)
	check(policy.calls==0,"no neural detour without a sighting")
	check(not t.route.is_empty() and absf(t.goals[-1].y-t.pos.y)<1.,"unseen contacts do not affect routing")
	v.seen=10
	Supply.plan(b,g,t,true,t.pos)
	check(policy.calls>0,"rank visible single-threat alternatives")
	check(not t.route.is_empty() and absf(t.goals[-1].y-t.pos.y)>80.,"avoid observed threat along shortest route")
	print("threat detour ",t.goals)
	t.pos=Vector2(8,245)
	Supply.plan(b,g,t,false,Vector2(320,245))
	var gap:=INF
	var from:Vector2=t.pos
	for p in t.route:
		gap=minf(gap,v.pos.distance_to(Geometry2D.get_closest_point_to_segment(v.pos,from,p)))
		from=p
	check(gap>60.,"loaded truck chooses safe intermediate route")
	var other=add(b,b.groups[1],6,Vector2(201,301))
	other.seen=10
	var before:int=policy.calls
	Supply.plan(b,g,t,false,Vector2(320,245))
	check(policy.calls==before,"multiple nearby threats use deterministic route score")
	t.pos=Vector2(265,245)
	t.last_hit=b.time
	Supply.shuttle(b,g,t,Vector2(299,245))
	check(t.state==Battle.Rotation.OUTBOUND and g.stock==0.,"hit aborts delivery")

func hitch():
	var b:=field()
	var g=b.groups[0]
	var tank=add(b,g,2,Vector2(375,245))
	var t=add(b,g,5,Vector2(24,230))
	var u=add(b,g,0,Vector2(28,230))
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(400,245)]))
	var order:PackedVector2Array=u.goals.duplicate()
	Supply.step(b,g)
	var path:PackedVector2Array=t.route.duplicate()
	b.transport.hitch(b,g)
	check(g.strength_slots()==PackedByteArray([2,2,2]),"shuttle and hitchhiker keep joined credit")
	check(u.embarked() and t.rider.get_ref()==u and path==t.route and t.cargo==t.model.cargo,"passenger uses no cargo or detour")
	for i in 400:
		b.step()
		if not u.ride: break
	check(not u.ride and not t.rider and u.pos.x>130. and u.goals==order and b.transport.drops[0]==1,"drop ahead and resume order")
	check(is_equal_approx(t.cargo+g.stock+t.delivered,t.model.cargo),"passenger did not consume the load")
	print("lift ",u.pos," truck ",t.pos," tick ",b.time)
	check(g.strength_slots()==PackedByteArray([2,2,2]),"drop does not alter joined slots")

func stop():
	var b:=field(true)
	var g=b.groups[0]
	var u=add(b,g,0,Vector2(94,120))
	for i in 15: b.step()
	check(u.house_goal<0 and u.garrison<0,"wait for intent before seeking distant house")
	b.step()
	check(u.house_goal==0,"reserve nearby building after three seconds")
	for i in 220: b.step()
	check(u.garrison==0 and g.strength_slots()==PackedByteArray([2]),"garrison remains on the line")
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(385,120)]))
	b.step()
	check(u.garrison<0 and u.house_goal<0 and b.quarters.claims.is_empty(),"new order exits")
	u.retry=b.time+100
	for i in 30: b.step()
	check(u.garrison<0 and u.house_goal<0 and g.settled_since<0,"traffic pause does not count")

func lethality():
	var b:=field()
	var hits:=[]
	for era in 3:
		for id in [2,10,11]:
			var sku:=Battle.Eras.sku(id,era)
			var a=add(b,b.groups[0],sku,Vector2(40,225))
			var v=add(b,b.groups[1],sku,Vector2(405,225))
			var n:=0
			while v.hp>0. and n<6:
				b.weapons.damage(b,v,a.model.weapons[0],a)
				n+=1
			hits.append(n)
			check(n in [2,3],"peer frontal hits %d/%d"%[era,id])
	print("peer frontal hits at 730 m ",hits)
	for era in 3:
		var gun=add(b,b.groups[0],Battle.Eras.sku(2,era),Vector2(90,150))
		var heavy=add(b,b.groups[1],Battle.Eras.sku(11,era),Vector2(330,150))
		for i in 3: b.weapons.damage(b,heavy,gun.model.weapons[0],gun)
		check(heavy.hp==0.,"peer 125 mm across hull models")
	var car=add(b,b.groups[0],9,Vector2(108,100))
	var foot=add(b,b.groups[1],7,Vector2(190,100))
	var alive:int=foot.people.alive
	b.weapons.damage(b,foot,car.model.weapons[1],car,foot.people.pos[0],.72,0)
	check(foot.people.alive==alive-1 and foot.people.health[0]==0.,"weak autocannon kills exactly one exposed soldier")

func accounting():
	var b:=field()
	var g=b.groups[0]
	var u=add(b,g,0,Vector2(250,140))
	var t=add(b,g,5,Vector2(240,150))
	var ledger:=Ledger.new()
	b.monitor=ledger
	b.time=10
	Supply.step(b,g)
	check(g.stock==150 and ledger.delivered==0.,"unloading itself earns nothing")
	u.ammo=0
	u.at_rounds=0
	u.man_rounds=0
	u.people.hit(b,u,100.,u.pos,0)
	var cash:float=b.money[0]
	g.replenish=false
	Supply.step(b,g)
	check(u.at_rounds==1 and u.man_rounds==1 and u.ammo==6. and u.people.alive==5 and u.state==0,"in-place ammunition only")
	g.replenish=true
	Supply.step(b,g)
	check(u.people.alive==6 and b.money[0]==cash-u.model.wage and ledger.delivered==t.delivered and g.stock+ledger.delivered==150.,"paid replacement, useful freight credited once")
	var old:float=g.stock
	g.feed=false
	Supply.step(b,g)
	check(g.stock==old and u.state==0 and not t.freight,"toggle supply")
	g.feed=true
	u.isolated=true
	Supply.step(b,g)
	check(old==g.stock,"no transfer to isolated unit")

func convoy():
	var b:=field()
	var g=b.groups[0]
	var clients:=[]
	for i in 4:
		var u=add(b,g,2,Vector2(310,190+i*10))
		u.ammo=0.
		clients.append(u)
	var first=add(b,g,5,Vector2(275,201))
	var second=add(b,g,5,Vector2(275,215))
	for i in 14:
		b.time+=5
		b.rotation.step(b)
	check(first.delivered==150. and second.delivered==150. and g.stock==0.,"two trucks support two loads")
	check(clients.all(func(u):return u.state==0 and u.ammo>0.) and first.state==1 and second.state==1,"only carriers leave")
	var before:float=clients[0].ammo
	for i in 5:
		b.time+=5
		b.rotation.step(b)
	check(clients[0].ammo==before and g.stock==0.,"no movement means no new freight")

func new_truck():
	var b:=field()
	var g=b.groups[0]
	var tank=add(b,g,2,Vector2(320,220))
	tank.ammo=0.
	b.step()
	b.money[0]=2000.
	check(b.buy(g,[5,0,0,0,0,0]),"add reinforcements to deployed group")
	for i in 4: b.step()
	var truck=g.units[1]
	check(truck.role==5 and truck.freight and not truck.staging and g.units[2].staging,"truck dispatched before combat wave")
	check(truck.state==b.Rotation.RETURNING and truck.delivery_point.x>250.,"new load routed to existing group")

func blocked_stop():
	var b:=field()
	var g=b.groups[0]
	var t=add(b,g,5,Vector2(5,180))
	var target:=Vector2(295,190)
	b.front.linked[0][b.front.cell(target)]=0
	Supply.plan(b,g,t,false,target)
	check(not t.goals.is_empty() and Supply.linked(b,0,t.goals[0]) and t.goals[0].distance_to(target)<=Supply.UNLOAD,"use alternate linked unloading stop")

func rear_queue(arrivals:int,defending:=false):
	var b:=field()
	var g=b.groups[0]
	var tanks:=[]
	for i in 3:
		var tank=add(b,g,2,Vector2(300,190+i*10))
		tank.in_body=true
		tank.joined=true
		tank.ammo=0.
		tanks.append(tank)
	if defending: b.issue(g,b.HOLD,PackedVector2Array([Vector2(300,200)]))
	var truck=add(b,g,5,Vector2(4,200))
	truck.cargo=0.
	for i in arrivals:
		var fresh=add(b,g,0,Vector2(8,100+i*5))
		fresh.joined=false
		fresh.in_body=false
	b.time=10
	b.map.budget=0
	Supply.step(b,g)
	check(truck.cargo==truck.model.cargo and g.stock==0.,"load at gate without delivering to reinforcement queue")
	b.step()
	check(b.time==11 and truck.state==b.Rotation.RETURNING and not truck.route.is_empty() and truck.delivery_point==Vector2(264,200),"retry after path budget exhaustion and follow main body")
	for i in 440:
		b.step()
		if truck.delivered>0.: break
	# The released infantry can take over the badge. Idle tanks will then
	# rejoin it, while tanks explicitly ordered to hold keep their posts.
	check(tanks[0].in_body==(arrivals<3),"badge follows the larger component")
	if arrivals<3 or defending:
		check(truck.pos.x>200 and truck.delivered>0.,"truck reaches active body despite queued infantry")
	else:
		check(tanks[0].pos.x<290. and truck.delivered>0.,"truck meets rejoining tanks within the same deadline")
	var used:=0.
	for i in tanks.size():
		var tank=tanks[i]
		if defending: check(tank.pos.distance_to(Vector2(300,190+i*10))<1.,"held tank stays at the rally point")
		check(tank.ammo>0. and truck.pos.distance_to(tank.pos)<=Supply.UNLOAD+Supply.REAR_OFFSET,"actual client in service range")
		used+=tank.ammo
	check(is_equal_approx(used,truck.delivered) and is_equal_approx(used+g.stock+truck.cargo,truck.model.cargo),"only useful ammunition credited")

func carrier_selection():
	var model:=Battle.Rotation.FreightPolicy
	var cfg:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(model.FILE))
	var joint:=Battle.Rotation.FreightPolicy.new()
	var wheels:=Battle.Rotation.FreightPolicy.new()
	var tracks:=Battle.Rotation.FreightPolicy.new()
	check(joint.load_config(cfg),"combined freight model")
	if not cfg.has("tracked"): return
	check(tracks.load_config(cfg.tracked),"tracked route checkpoint")
	cfg.erase("tracked")
	check(wheels.load_config(cfg),"single model backward compatibility")
	cfg.tracked=cfg.duplicate()
	cfg.tracked.tracked={}
	check(not joint.load_config(cfg),"reject recursive selectors without replacing live weights")
	var x:=PackedFloat32Array([.78,.12,.6,.13,.22,.09,.94,.63,.3,0.,.33,.15])
	check(joint.value(x)==wheels.value(x),"wheeled carrier scoring")
	x[9]=1.
	check(joint.value(x)==tracks.value(x) and joint.tracked.calls==1,"tracked carrier scoring")
	cfg.erase("tracked")
	check(joint.load_config(cfg) and joint.tracked==null,"clear selector on legacy reload")

func _init():
	carrier_selection()
	new_truck()
	blocked_stop()
	rear_queue(2)
	rear_queue(12)
	rear_queue(12,true)
	accounting()
	convoy()
	routing()
	hitch()
	stop()
	lethality()
	var near:=loop_test(0,160.)
	var far:=loop_test(0,340.)
	check(far>near,"distance controls throughput")
	loop_test(1,260.)
	print("FIELD SUPPLY ",checks," failures ",failed)
	quit(int(failed>0))
