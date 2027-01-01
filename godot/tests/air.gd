extends SceneTree
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const Air=Battle.Airspace
const Jet=Air.Jet
const C=Air.Catalog
const Combat=Air.Combat
var failures:=0
var checks:=0

func check(value:bool,description:String):
	checks+=1
	if not value:
		failures+=1
		printerr("FAIL ",description)

func field(size:=800,seed_value:=71) -> Battle:
	var cells:=PackedByteArray()
	cells.resize((size/8)**2)
	var h:=PackedInt32Array()
	h.resize(cells.size())
	var b:=Battle.new(seed_value,{"extent":size,"grid":cells,"elevation":h,"points":[[size/2,size/2,-1]],"entries":[[[1,40],[1,size/2],[1,size-40]],[[size-1,40],[size-1,size/2],[size-1,size-40]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	return b

func add(b:Battle,t:int,model:int,pos:Vector2):
	var g=b.groups[t]
	g.replenish=false
	g.feed=false
	g.size+=1
	g.roster.append(model)
	return b.spawn(g,model,pos)

func order(b:Battle,t:int,model:int,task:int) -> Air.Flight:
	var id:=b.air.buy(b,t,model)
	check(id>=0 and b.air.assign(b,t,id,task),"flight receives task")
	return b.air.flights[id]

func test_economy():
	var s:=Session.new()
	var b:=s._battle
	b.pilot=[false,false]
	check(b.air.flights.is_empty() and b.living.is_empty(),"no initial forces")
	check(b.data.units.size()==Battle.Eras.TOTAL and Battle.new(1,b.data).data.units.size()==Battle.Eras.TOTAL,"catalogue reload")
	var funds:float=b.money[0]
	check(b.air.buy(b,-1,1)==-1 and b.air.buy(b,1,-1)==-1 and b.air.buy(b,0,C.JETS.size())==-1,"bounds")
	s._apply(["air_buy",C.FIGHTER])
	s._apply(["air_buy",C.STRIKER])
	check(b.money[0]==funds-C.jet(C.FIGHTER,1).price-C.jet(C.STRIKER,1).price and s._snapshot(false).air.crews.size()==2,"unified queue, separate land roster")
	check(not b.air.assign(b,1,0,C.CAP) and not b.air.assign(b,0,1,C.CAP) and not b.air.assign(b,0,0,C.CAS),"illegal orders rejected")
	b.money[0]=0.
	check(b.air.buy(b,0,1)<0 and b.air.crews[0].size()==2,"funds check")
	s._apply(["air_assign",0,C.CAP])
	s._apply(["air_assign",1,C.CAS,4]) # Saved order with an obsolete address.
	b.step()
	var a:Dictionary=s._snapshot(true).air
	check(a.crews[1].task==C.CAS and not a.crews[1].has("sector") and not a.has("side") and not a.has("control"),"legacy order accepted without any map grid")
	check(a.planes.size()==1 and a.crews[0].waiting==C.FORMATION-1 and a.crews[0].aircraft[1].delay>0,"only the lead is visible at first departure")
	check(a.crews[0].aircraft[1].delay<a.crews[0].aircraft[2].delay and a.crews[0].aircraft[2].delay<a.crews[0].aircraft[3].delay,"ordered countdowns")
	b.step()
	check(a.planes[0].pos!=b.air.flights[0].aircraft[0].pos,"presentation snapshot isolated")
	check(b.air.flights[1].launches==0,"strike waits for a confirmed clash")
	s._apply(["air_assign",0,C.NONE])
	check(b.air.flights[0].aircraft[0].active and b.air.flights[0].status()==Jet.RETURN,"recall keeps aircraft in flight")
	for i in 530: b.step()
	check(b.air.stats[0].returned==1 and b.air.flights[0].prepared() and b.air.stats[0].launched==1 and b.air.flights[0].departures.is_empty(),"recall cancels pending slots, active aircraft returns and rearms")
	b.money[0]=1000.
	s._apply(["air_assign",0,C.CAP])
	b.step()
	var p:=b.air.flights[0].aircraft[0]
	b.air.lose(b,p)
	var old:float=b.money[0]
	s._apply(["air_replace",0])
	check(is_equal_approx(b.money[0],old-C.spare(p.model)) and p.state==Jet.SERVICE,"lost aircraft has paid replacement delay")
	check(not b.air.replace(b,0,0),"no double payment")
	s._apply(["air_buy",C.FIGHTER])
	s._apply(["air_assign",2,C.CAP])
	b.step()
	check(b.air.queue[0]==[2] and b.air.flights[2].launches==0,"runway serialization")
	s._apply(["air_assign",2,C.NONE])
	check(b.air.queue[0].is_empty(),"cancel while queued")

func valid_motion(p:Jet,old:Vector2,yaw:float) -> bool:
	# Derive both limits from the same speed, bank and tactical clock
	# used for the distance scale. A redirect cannot teleport or pivot.
	var max_step:float=p.model.dash*Battle.Pace.MAP_PER_MPS*Battle.DT
	var max_turn:float=9.81*tan(deg_to_rad(p.model.turn))*C.AIR_TIME*Battle.DT/(p.model.speed*.70)
	return p.pos.distance_to(old)<=max_step+.001 and absf(angle_difference(yaw,p.heading))<=max_turn+.001

func test_flight():
	var b:=field(4000)
	var flight:=order(b,0,C.FIGHTER,C.CAP)
	var p:=flight.aircraft[0]
	var limited:=true
	var longest:=0
	var swept:=false
	var turned:=false
	var homeward:=false
	var state_ok:=true
	var latest:=-1
	var last:=Jet.READY
	for i in 2050:
		b.step()
		if p.active:
			if not valid_motion(p,p.prev,p.turn_from) or p.velocity.length()<p.model.speed*.69*Battle.Pace.MAP_PER_MPS: limited=false
			if latest!=p.first_tick:
				latest=p.first_tick
				last=Jet.INBOUND
			if p.state==Jet.PATROL and p.pos.x>2000.: swept=true
			if p.state==Jet.EXTEND and absf(p.bank)>.5: turned=true
			if p.state==Jet.RETURN and p.velocity.x<0.: homeward=true
			if p.state<last or p.attacks()!=0: state_ok=false
			last=p.state
			longest=maxi(longest,b.time-p.first_tick)
	print("longest empty sweep ",longest," ticks, launches ",flight.launches," bounded ",limited)
	check(limited and swept and turned and homeward,"bounded airspeed, central sweep and banked egress")
	check(state_ok and longest<375,"no loiter, attack or re-entry on a silent patrol")
	check(flight.launches>=4 and b.air.stats[0].lost==0 and b.air.stats[0].returned>=6,"physical return, service and repeated duty")
	var aim:=Air.lead(Vector2.ZERO,Vector2(100,0),Vector2(0,15),25.,10.)
	check(is_equal_approx(aim.y,75.),"moving interception point")
	var f:=field(2400)
	var intc:=order(f,0,C.INTERCEPTOR,C.INTERCEPT)
	for i in 20: f.step()
	check(intc.launches==0,"no blind scramble")
	var intruder:=order(f,1,C.FIGHTER,C.CAP)
	f.step()
	check(f.air.snapshot(f).planes.is_empty() and f.air.snapshot(f).crews.size()==1,"unseen enemy sortie and offmap roster hidden")
	for i in 420: f.step()
	print("duel ",f.air.stats)
	check(intc.launches>=1 and f.air.stats[0].interceptions>0,"detected track launches interceptors")
	check(f.air.stats[0].air_damage+f.air.stats[1].air_damage>0,"moving missile engages")
	check(intruder.aircraft[0].rounds>=0,"finite magazines")

func test_helicopter():
	var b:=field()
	for y in b.map.width:
		for x in range(31,44): b.map.tiles[x+y*b.map.width]=5
	var u=add(b,0,C.HIND,Vector2(180,400))
	b.issue(b.groups[0],Battle.COLUMN,PackedVector2Array([Vector2(270,395),Vector2(400,400)]))
	for i in 135: b.step()
	print("Hover ",u.pos," target ",u.goals[-1]," speed ",u.velocity.length()," searches ",b.map.searches)
	check(u.pos.distance_to(u.goals[-1])<4. and u.velocity.length()<.1 and b.map.searches==0,"hover, no bridge or A*")
	check(b.owner[0]==-1 and b.presence[0]==0 and Array(b.front.pressure).max()==0 and not u.isolated,"aircraft cannot occupy or supply land")
	var aa=add(b,1,C.GUN,Vector2(500,400))
	u.cooldown.fill(100)
	for i in 60: b.step()
	check(b.air.stats[1].gun>0 and aa.ammo<100. and u.hp<u.model.hp,"mobile flak against rotorcraft")
	var c:=field()
	var sam=add(c,0,C.SAM,Vector2(130,280))
	var tank=add(c,1,2,Vector2(195,280))
	tank.cooldown.fill(80)
	for i in 22: c.step()
	check(sam.at_rounds==6 and tank.hp==tank.model.hp and not sam.out_of_ammo(),"missiles never target armour")
	var h=add(c,1,C.HIND,Vector2(150,280))
	h.cooldown.fill(80)
	for i in 23: c.step()
	check(sam.at_rounds==6,"SAM minimum range")
	h.pos=Vector2(388,280)
	for i in 16:
		c.step()
		if sam.at_rounds<6: break
	check(sam.at_rounds==5 and c.air.combat.rounds.size()==1 and h.hp==h.model.hp,"lock, expenditure, finite time of flight")
	for i in 50: c.step()
	check(c.air.stats[0].sam>0 and c.air.stats[0].air_damage>0,"missile hit")
	var d:=field()
	var heli=add(d,0,C.HIND,Vector2(155,150))
	d.groups[0].feed=true
	heli.at_rounds=0
	var old:Vector2=heli.pos
	d.rotation.request(d,d.groups[0],heli,-1)
	for i in 350: d.step()
	check(heli.at_rounds==4 and heli.pos.distance_to(old)<16. and d.rotation.completed==1,"rotary wing logistics and return")

func test_support():
	var b:=field()
	var f:=order(b,0,C.STRIKER,C.CAS)
	var enemy=add(b,1,2,Vector2(320,245))
	enemy.seen=200
	for i in 24: b.step()
	check(f.launches==0,"unengaged targets do not trigger support")
	var ally=add(b,0,2,Vector2(170,245))
	ally.cooldown.fill(0)
	for i in 180: b.step()
	print("CAS ",b.air.stats[0])
	check(f.launches>0 and b.air.stats[0].strikes>0 and b.air.stats[0].support>0,"autonomous close support deals actual damage")
	var c:=field()
	var foe=add(c,1,2,Vector2(321,231))
	var friend=add(c,0,2,Vector2(323,235))
	var cas:=order(c,0,C.STRIKER,C.CAS)
	for i in 120:
		foe.cooldown.fill(100)
		friend.cooldown.fill(100)
		foe.last_clash=i
		foe.seen=i+6
		c.step()
	check(cas.launches>0 and c.air.stats[0].strikes==0 and c.air.stats[0].aborted>0,"unsafe release aborted")

func test_alerts():
	var b:=field()
	var cap:=order(b,0,C.FIGHTER,C.CAP)
	var strike:=order(b,0,C.STRIKER,C.CAS)
	var target=add(b,1,2,Vector2(345,238))
	target.last_clash=0
	target.seen=2
	b.step()
	check(cap.launches==1 and b.air.queue[0]==[strike.id],"triggered support queues behind patrol")
	# Longer patrol sight can re-establish a real track. End the reported
	# ground clash explicitly so this isolates queue revalidation.
	target.last_clash=-100
	for i in 18: b.step()
	check(strike.launches==0 and b.air.queue[0].is_empty(),"stale request rechecked before launch")
	var p=cap.aircraft[0]
	var old:Vector2=p.pos
	var angle:float=p.heading
	check(b.air.assign(b,0,cap.id,C.CAP) and p.pos==old and p.heading==angle,"repeated mission preserves pose")
	b.step()
	check(valid_motion(p,old,angle),"bounded redirect")
	p.fuel=10.
	b.step()
	check(p.state==Jet.RETURN and p.active and p.pos.x>0.,"return reserve forces physical departure")
	for i in 12: b.step()
	var d:=field()
	var sam=add(d,0,C.SAM,Vector2(120,190))
	var rotor=add(d,1,C.HIND,Vector2(530,215))
	rotor.cooldown.fill(100.)
	d.issue(d.groups[0],Battle.MOVE,PackedVector2Array([Vector2(260,315)]))
	for i in 24: d.step()
	check(sam.moving and sam.at_rounds==6 and sam.air_lock==0.,"stop required to acquire a SAM track")
	rotor.seen=d.time+10
	d.issue(d.groups[0],Battle.HOLD,PackedVector2Array([sam.pos]))
	for i in 25: d.step()
	check(d.air.stats[0].sam>0 and sam.at_rounds<6,"stationary SAM recovers lock")
	var other:=field()
	var f:=order(other,0,C.FIGHTER,C.CAP)
	other.step()
	while not f.departures.is_empty() and other.time<20: other.step()
	for a in f.aircraft: other.air.lose(other,a)
	check(f.alive()==0 and f.task==C.CAP and not other.air.requested(f),"wiped flight keeps task without launching")
	var money:float=other.money[0]
	for i in C.FORMATION: check(other.air.replace(other,0,f.id),"replace slot once")
	check(not other.air.replace(other,0,f.id),"no fifth slot")
	check(f.alive()==C.FORMATION and money-other.money[0]==C.FORMATION*C.spare(f.aircraft[0].model) and not f.prepared(),"full replacement price and turnaround")

func test_director_orders():
	var b:=field(1600)
	var a:=b.air
	b.pilot=[true,true]
	for t in 2:
		b.money[t]=2000.
		for k in [C.FIGHTER,C.INTERCEPTOR,C.STRIKER]:
			check(a.buy(b,t,k,false)>=0,"AI acquires flight")
		a.director.decide(b,a,t,false)
		var cap:Air.Flight=a.crews[t][0]
		var alert:Air.Flight=a.crews[t][1]
		var support:Air.Flight=a.crews[t][2]
		check(cap.task==C.CAP,"AI patrol covers the whole battlefield")
		check(alert.task==C.INTERCEPT,"AI intercept stays on global alert")
		check(support.task==C.CAS and a.director.calls[t]==3,"AI scores each eligible mission once")
		check(a.requested(cap) and not a.requested(alert) and not a.requested(support),"only patrol launches on an empty battlefield")

func test_support_budget():
	var b:=field(1600)
	var a:=b.air
	b.pilot[0]=true
	a.auto_enabled=true
	var id:=a.buy(b,0,C.FIGHTER,false,0)
	var fighter:=a.flights[id]
	fighter.aircraft[0].state=Jet.LOST
	for i in 24: add(b,0,2,Vector2(150,100+i*25))
	b.groups[0].spent=5000
	var gun=add(b,1,C.GUN,Vector2(1300,1300))
	gun.seen=b.time+3
	a.collect(b)
	var price:int=C.jet(C.STRIKER,0).price
	b.money[0]=price+Air.Director.LAND_FLOOR
	check(a.director.offer(b,a,0).get("kind")==C.STRIKER,"first support flight is affordable")
	a.replenish(b)
	a.director.decide(b,a,0)
	check(fighter.replaced==0 and a.crews[0].size()==2 and a.crews[0][1].task==C.CAS,"automatic fighter refits leave funds for first support flight")
	check(b.money[0]==Air.Director.LAND_FLOOR,"support purchase respects cash floor")

func test_global_orders():
	var b:=field(1600)
	var a:=b.air
	var cap:=order(b,0,C.FIGHTER,C.CAP)
	var alert:=order(b,0,C.INTERCEPTOR,C.INTERCEPT)
	var cas:=order(b,0,C.STRIKER,C.CAS)
	check(a.requested(cap) and not a.requested(alert) and not a.requested(cas),"patrol takes off before contact")
	var enemy:=order(b,1,C.FIGHTER,C.CAP)
	a.launch(b,enemy)
	var v:=enemy.aircraft[0]
	var far:=Vector2(1400,1400)
	var near:=Vector2(200,200)
	v.pos=far
	v.seen=-1
	a.collect(b)
	check(not a.requested(alert) and not a.intruder(0,near),"no omniscient scramble")
	v.seen=b.time+1
	a.collect(b)
	check(a.requested(alert) and a.intruder(0,near)==v,"far track calls alert fighters")
	a.launch(b,cap)
	a.launch(b,alert)
	for f in [cap,alert]:
		var interceptor:Jet=f.aircraft[0]
		check(Vector2.from_angle(interceptor.heading).dot(interceptor.pos.direction_to(v.pos))>.65,"intercept bearing leads toward detected track")
		interceptor.pos=near
		a.fly(b,f,interceptor)
		check(interceptor.state==Jet.PURSUE and interceptor.target==v.id,"pursuit across the map")
		interceptor.pos=far
	a.collect(b)
	a.control(b)
	check(a.covered(0,far) and a.stats[0].supremacy>0.,"armed fighters contribute to overall air superiority")
	v.pos=Vector2(-1.,2.)
	for j in range(2,C.FORMATION): enemy.aircraft[j].pos=Vector2(2.,-1.)
	var wing:=enemy.aircraft[1]
	b.time=enemy.departures[0].tick
	a.Ingress.depart(b,a,enemy)
	wing.seen=b.time+2
	a.collect(b)
	check(a.intruder(0,Vector2.ZERO,v.id)==wing,"drop out-of-bounds track and pursue the visible wingman")
	for i in range(1,C.FORMATION): enemy.aircraft[i].pos=Vector2(2.,-1.)
	check(not a.intruder(0,Vector2.ZERO,wing.id),"no pursuit when all aircraft leave")
	var target=add(b,1,2,far)
	target.last_clash=b.time
	target.seen=b.time+3
	a.collect(b)
	check(a.requested(cas) and a.ground_target(0,near,null)==target,"distant fighting triggers global support")
	target.seen=b.time-1
	a.collect(b)
	check(not a.requested(cas),"hidden contact cannot call a strike")
	target.seen=b.time+3
	target.last_clash=-100
	a.collect(b)
	check(not a.requested(cas),"no launch for a quiet target")
	var next=add(b,1,2,near)
	next.last_clash=b.time
	next.seen=b.time+3
	a.collect(b)
	check(a.requested(cas) and a.ground_target(0,far,null)==next,"same order responds at the opposite corner")
	a.launch(b,cas)
	var jet:=cas.aircraft[0]
	jet.pos=Vector2(40,200)
	jet.heading=0.
	a.fly(b,cas,jet)
	check(jet.target==next.id,"support locks a nearby contact")
	next.seen=b.time-1
	target.last_clash=b.time
	a.collect(b)
	a.fly(b,cas,jet)
	check(jet.target==target.id and jet.state==Jet.ATTACK,"inbound support switches to a distant visible engagement")
	var d:=field()
	var standby:=order(d,0,C.INTERCEPTOR,C.INTERCEPT)
	var h=add(d,1,C.HIND,Vector2(770,770))
	h.seen=2
	d.air.runway[0]=4
	d.air.collect(d)
	d.air.advance_queue(d)
	check(d.air.queue[0].has(standby.id),"intercept queued with contact")
	d.time=5
	d.air.collect(d)
	d.air.advance_queue(d)
	check(standby.launches==0 and d.air.queue[0].is_empty(),"expired raid cancels queued launch")

# Lightweight capture sink to verify the strokes submitted by the real
# renderer without needing a GPU, plane reference or a camera node.
class TraceSink:
	var points:=PackedVector2Array()
	var scale_factor:=2.
	var ground:={"position":Vector2(640,40)}
	var volume=null
	var field:
		get: return self
	var map:
		get: return self
	var effects:
		get: return self
	func lift(_pos): return 0.
	func shot_offset(_v,_k): return Vector2(6,-4)
	func screen(p): return Vector2(p.x-p.y,(p.x+p.y)*.5)*scale_factor+ground.position
	func stamp(_ink,_style,_seed,_pos,_zoom): pass
	func pixel_trace(_from,to,_color,_thick): points.append(to)

func test_frozen_burst():
	var b:=field()
	var a:=b.air
	var gun=add(b,0,C.GUN,Vector2(150,230))
	var target=add(b,1,C.HIND,Vector2(320,230))
	gun.cooldown.fill(0.)
	target.altitude=80.
	target.old_alt=76.
	target.velocity=Vector2(0,40)
	target.seen=50
	a.enemies[0].append(target)
	var c:=a.combat
	for i in 15:
		b.time+=1
		gun.orient(b.time)
		c.ground_fire(b,a,gun)
		if not c.flak.is_empty(): break
	check(c.flak.size()==1 and c.rounds.size()==1,"one simulated burst")
	if c.flak.is_empty() or c.rounds.is_empty(): return
	var r=c.rounds[0]
	var snap:=a.snapshot(b)
	var burst:Dictionary=snap.flak[0]
	var rounds:PackedVector4Array=burst.shells
	check(not r.guidance and snap.rounds.is_empty(),"no duplicate homing streak")
	check(rounds.size()==7 and burst.gap>0.,"seven individually released shots")
	var shot:=rounds[0]
	var intercept:=Vector3(shot.x,shot.y,shot.z)
	check(intercept.is_equal_approx(r.dest) and shot.y>target.pos.y and shot.z>8.,"horizontal and vertical lead")
	check(absf(shot.y-target.pos.y-40.*shot.w)<.001,"first shell meets a constant-velocity track")
	var direction:Vector3=r.velocity
	var sink:=TraceSink.new()
	var scene=preload("res://view/air_display.gd")
	var zero:float=burst.tick-scene.Rhythm.lead(burst.key,burst.tick)/b.DT
	scene.draw_flak(sink,sink,burst,zero-.01,2.)
	check(sink.points.is_empty(),"no shot before its muzzle flash")
	var muzzle:Vector2=sink.screen(burst.origin)+sink.shot_offset(null,null)
	var aim:=scene.position(sink,Vector2(shot.x,shot.y),shot.z*Battle.Pace.METRES,false)
	var old_trace:=PackedVector2Array()
	for k in rounds.size():
		var shell:=rounds[k]
		var start:Vector2=burst.origin+burst.drift*burst.gap*k
		var slant:=Vector3(start.x,start.y,0).distance_to(Vector3(shell.x,shell.y,shell.z))
		check(absf(slant-shell.w*direction.length())<.001,"independent flight time")
		if k>0: check(shell!=rounds[k-1],"distinct release direction")
	for age in [.016,.04,.086,.12,.16,.2]:
		sink.points.clear()
		scene.draw_flak(sink,sink,burst,zero+age/b.DT,2.)
		var expected:=muzzle.lerp(aim,age/shot.w)
		check(not sink.points.is_empty() and sink.points[0].distance_to(expected)<.002,"straight screen-space tracer")
		old_trace.append_array(sink.points)
	b.time+=1
	target.prev=target.pos
	target.pos+=Vector2(0,-17)
	target.velocity=Vector2(0,-85)
	target.seen=-1
	gun.pos+=Vector2(20,10)
	check(c.travel(b,a,r) and r.velocity==direction and r.pos.is_equal_approx(r.origin+direction*b.DT),"projectile ignores a sudden reversal")
	target.hp=0.
	c.step(b,a)
	var after:=a.snapshot(b)
	check(after.flak.size()==1 and after.flak[0].shells==rounds,"detached burst survives target removal")
	if not after.flak.is_empty():
		sink.points.clear()
		for age in [.016,.04,.086,.12,.16,.2]: scene.draw_flak(sink,sink,after.flak[0],zero+age/b.DT,2.)
		check(old_trace==sink.points and old_trace.size()>10,"same pixels after shooter moves and target disappears")
	b.time=burst.expires+1
	c.step(b,a)
	check(c.flak.is_empty() and snap.flak.size()==1,"burst expires without mutating old snapshot")

func test_suppression():
	var b:=field(1600,9936)
	b.time=200
	var a:=b.air
	var f:=order(b,0,C.STRIKER,C.CAS)
	var at:=Vector2(45,158)
	var lure=add(b,1,5,Vector2(99,158))
	var gun=add(b,1,C.GUN,Vector2(185,158))
	var sam=add(b,1,C.SAM,Vector2(275,158))
	var tube=add(b,1,0,Vector2(149,158))
	var outside=add(b,1,C.SAM,Vector2(1450,1400))
	lure.last_clash=b.time
	lure.seen=b.time
	gun.seen=b.time
	outside.last_aa_fire=b.time
	a.collect(b)
	check(gun.last_clash<b.time-30 and a.ground_target(0,at,null)==gun,"visible silent flak before closer soft contact")
	outside.seen=b.time
	gun.seen=b.time-1
	a.collect(b)
	check(a.ground_target(0,at,null)==outside,"distant active flak outranks a nearby soft target")
	outside.seen=b.time-1
	gun.seen=b.time
	a.collect(b)
	var p:=f.aircraft[0]
	p.launch(at,gun.pos,b.time,a.extent,b.DT)
	p.altitude=C.STRIKE_RUN
	p.target=lure.id
	check(a.ground_target(0,at,p,b)==gun,"acquired truck yields to threatening battery")
	gun.ammo=0.
	gun.cooldown.fill(600.)
	check(a.ground_target(0,at,p,b)==gun,"no knowledge of defender's ammo or readiness")
	sam.seen=b.time
	sam.last_aa_fire=b.time
	a.collect(b)
	check(a.ground_target(0,at,p,b)==sam,"active missile site outranks a silent gun")
	a.assigned[sam.id]=2
	check(a.ground_target(0,at,p,b)==gun,"second pair spreads across an unassigned battery")
	a.assigned.clear()
	var friend=add(b,0,2,sam.pos+Vector2.DOWN*4.)
	b.traffic.rebuild(b)
	check(a.ground_target(0,at,p,b)==gun,"a friendly at the impact point redirects the pass")
	friend.hp=0.
	b.traffic.rebuild(b)
	p.target=gun.id
	p.state=Jet.ATTACK
	var snap:=a.snapshot(b)
	check(snap.planes.size()==1 and snap.planes[0].get("flak",false) and snap.planes[0].strike==gun.pos,"only the friendly aircraft shares its current AA aim")
	gun.seen=b.time-1
	sam.seen=b.time-1
	tube.seen=b.time
	tube.last_aa_fire=b.time
	a.collect(b)
	check(not a.snapshot(b).planes[0].has("strike"),"a fading battery leaves no targeting overlay")
	check(a.ground_target(0,at,p,b)==tube,"observed shoulder launch before a soft target")
	tube.seen=b.time-1
	a.collect(b)
	check(a.ground_target(0,at,p,b)==lure,"unobserved launchers never draw fire")
	lure.seen=b.time-1
	a.collect(b)
	check(a.ground_target(0,at,p,b)==null,"no fresh contact, no aim")

func test_ingress():
	for t in 2:
		var b:=field(1600,344+t)
		var a:=b.air
		var loc:=Vector2(920. if not t else 680.,845.)
		var f:=order(b,t,C.STRIKER,C.CAS)
		var gun=add(b,1-t,C.GUN,loc)
		gun.seen=500
		a.collect(b)
		a.advance_queue(b)
		check(f.sorties==1 and f.departures.size()==3,"three scheduled wingmen")
		a.launch(b,f)
		check(f.sorties==1 and f.launches==1 and f.departures.size()==3,"duplicate launch cannot steal an active flight")
		if not t:
			var s:=a.snapshot(b)
			check(s.planes.size()==1 and s.crews[0].aircraft[2].approach.length()>.99 and s.crews[0].aircraft[2].gate.is_finite(),"own planned gates are shown before radar observations")
		else: check(a.snapshot(b).crews.is_empty(),"enemy departures stay private")
		var entries:=[f.aircraft[0].pos]
		var last:=b.time
		var headings:=[f.aircraft[0].heading]
		var stagger:=true
		var separate:=true
		var spread:=0.
		for leg in f.departures:
			if leg.tick-last<2: stagger=false
			last=leg.tick
			for home in entries:
				if home.distance_to(leg.gate)<a.extent*.052: separate=false
			entries.append(leg.gate)
			var angle:=leg.gate.direction_to(leg.aim).angle()
			for other:float in headings: spread=maxf(spread,absf(angle_difference(other,angle)))
			headings.append(angle)
		check(stagger and separate and spread>deg_to_rad(24.),"unequal gates, times and headings")
		var n:=f.departures.size()
		var aim:Vector2=f.departures[0].aim
		check(a.assign(b,t,f.id,C.CAS) and f.departures.size()==n,"repeating support does not duplicate scheduled planes")
		check(f.departures[0].aim==aim,"repeating support preserves the scheduled approach")
		a.assign(b,t,f.id,C.NONE)
		b.time=last+1
		a.launch(b,f)
		a.advance_queue(b)
		check(f.sorties==1 and f.departures.is_empty(),"no aircraft at an abandoned gate")

func test_mixed_strike():
	var b:=field(1600)
	var a:=b.air
	var f:=order(b,0,C.STRIKER,C.CAS)
	var p:=f.aircraft[0]
	var at:=Vector2(60,200)
	var gun=add(b,1,C.GUN,Vector2(340,200))
	var truck=add(b,1,5,Vector2(410,200))
	for u in [gun,truck]:
		u.seen=b.time+30
		u.last_clash=b.time
	b.traffic.rebuild(b)
	a.collect(b)
	p.launch(at,gun.pos,b.time,a.extent,b.DT)
	p.altitude=C.STRIKE_RUN
	p.cooldown=0.
	p.lock=1.
	a.combat.attack_ground(b,a,p,gun)
	check(p.missiles==1 and p.bombs==2 and p.next_store>b.time,"first missile leaves the rail")
	if a.combat.rounds.is_empty(): return
	var first:=a.combat.rounds[0].dest
	b.time+=1
	a.combat.attack_ground(b,a,p,gun)
	check(a.combat.rounds.size()==1,"second store has its own firing time")
	gun.seen=-1
	b.time+=1
	a.collect(b)
	check(a.ground_target(0,at,p,b)==truck,"second missile reacquires a visible contact")
	a.combat.attack_ground(b,a,p,truck)
	check(p.missiles==0 and a.combat.rounds[-1].mark==truck.id and a.combat.rounds[0].dest==first,"spent missile cannot retarget")
	b.time+=5
	p.cooldown=0.
	p.lock=1.
	a.combat.attack_ground(b,a,p,truck)
	check(p.bombs==1 and p.rounds==0 and not p.leaving(),"last release group finishes before egress")
	b.time+=Combat.PAIR_GAP
	a.combat.attack_ground(b,a,p,truck)
	check(p.leaving() and p.bombs==0 and a.stats[0].bombs==2 and a.stats[0].missiles==2,"two pairs per aircraft")
	var bomb:=a.combat.rounds[-1]
	var dest:=Combat.ground(bomb.dest)
	var left=add(b,1,5,dest+Vector2.UP*9.)
	var right=add(b,1,5,dest+Vector2.DOWN*9.)
	b.traffic.rebuild(b)
	var before:float=left.hp
	b.time+=1
	check(bomb.bomb and a.combat.travel(b,a,bomb) and bomb.pos.z>bomb.origin.z*(1.-bomb.age/bomb.lifetime),"bomb falls on a curved path")
	for i in 50:
		b.time+=1
		if not a.combat.travel(b,a,bomb): break
	check(left.hp<before and right.hp<before and a.stats[0].support>0.,"one bomb damages multiple neighbours")
	var q:=f.aircraft[1]
	q.launch(at,truck.pos,b.time,a.extent,b.DT)
	q.altitude=C.STRIKE_RUN
	q.cooldown=0.
	q.lock=1.
	a.combat.attack_ground(b,a,q,truck)
	add(b,0,2,truck.pos)
	b.traffic.rebuild(b)
	b.time+=Combat.PAIR_GAP
	a.combat.attack_ground(b,a,q,truck)
	check(q.bombs==1 and q.leaving() and a.stats[0].aborted==1,"friendly entering blast area cancels second drop")

func approaching(p:Jet,ir:bool) -> Combat.Round:
	var r:=Combat.Round.new()
	r.kind=Combat.SAM
	r.infrared=ir
	r.target=p
	r.pos=Combat.locate(p)-Vector3(150,0,80)
	r.velocity=Vector3(240,0,92)
	r.lifetime=5.
	return r

func test_decoys():
	var b:=field()
	var a:=b.air
	var f:=order(b,0,C.STRIKER,C.CAS)
	var p:=f.aircraft[0]
	var at:=Vector2(320,200)
	var to:=Vector2(600,200)
	p.launch(at,to,b.time,a.extent,b.DT)
	var full:=p.flares
	var r:=approaching(p,true)
	a.combat.defend(b,a,r,p)
	a.combat.defend(b,a,r,p)
	a.combat.defend(b,a,approaching(p,true),p)
	var frame:=a.snapshot(b)
	check(p.flares==full-1 and frame.decoys.size()==1 and p.evade_until>b.time,"one flare salvo per cooldown")
	b.time+=1
	a.fly(b,f,p)
	check(absf(p.bank)>.001 and p.altitude<p.old_alt,"actual break turn and descent under threat")
	b.time+=12
	a.combat.step(b,a)
	check(a.combat.decoys.is_empty() and frame.decoys.size()==1,"flare trails expire without mutating the old frame")
	var radar:=approaching(p,false)
	a.combat.defend(b,a,radar,p)
	check(p.evade_until>b.time and radar.guidance and p.flares==full-1,"radar threat prompts manoeuvre without wasting decoys")
	for i in full+1:
		b.time+=12
		a.combat.defend(b,a,approaching(p,true),p)
	check(p.flares==0 and a.stats[0].flares==full and p.evade_until>b.time,"empty dispenser still permits manoeuvre")
	p.refill()
	check(p.flares==full and p.missiles==2 and p.bombs==2,"servicing refills expendables")
	for i in 24:
		p.refill()
		p.launch(at,to,b.time,a.extent,b.DT)
		var incoming:=approaching(p,true)
		a.combat.defend(b,a,incoming,p)
		check(incoming.guidance!=incoming.diverted,"only seduced infrared seekers lose guidance")
	check(a.stats[0].diverted>0 and a.stats[0].diverted<24,"infrared missiles can resist the decoy")

func _init():
	test_mixed_strike()
	test_decoys()
	test_suppression()
	test_ingress()
	test_director_orders()
	test_global_orders()
	test_support_budget()
	test_frozen_burst()
	test_alerts()
	test_economy()
	test_flight()
	test_helicopter()
	test_support()
	print("AIR checks ",checks," failures ",failures)
	quit(1 if failures else 0)
