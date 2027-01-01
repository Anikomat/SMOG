extends SceneTree
## One advance order under fire. Exercise the production decision, route,
## acquisition and firing paths as well as cancellation and information limits.
const B=preload("res://sim/battle.gd")
const A=B.Assault
const Action=B.Squad.Engagement
const Cmd=preload("res://sim/player_commands.gd")
const View=preload("res://sim/frame_projection.gd")
const P:=Vector2(240,400)
const END:=Vector2(620,400)
var failures:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func field(woods:=0,objects:=[],seed_id:=237) -> B:
	var tiles:=PackedByteArray()
	var levels:=PackedInt32Array()
	tiles.resize(10000)
	levels.resize(10000)
	if woods:
		for x in range(31,42):
			for y in range(44,48): tiles[x+100*(y if woods<0 else 99-y)]=2
	var cfg:={"extent":800,"grid":tiles,"elevation":levels,"points":[[620,400,-1]],
		"entries":[[[0,80],[0,400],[0,720]],[[800,80],[800,400],[800,720]]],
		"environment":{"objects":objects,"weather":"clear","spread":false}}
	var b:=B.new(seed_id,cfg)
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	for g in b.groups:
		g.replenish=false
		g.feed=false
		g.car_lift=false
		g.size=0
	return b

func add(b:B,side:int,model:int,p:Vector2) -> B.Squad:
	var g:=b.groups[side]
	g.roster.append(model)
	g.size+=1
	g.center=p
	return b.spawn(g,model,p)

func advance(b:B,team:=0):
	var end:=END if not team else P
	Cmd.apply(b,Cmd.order([team],b.ADVANCE,PackedVector2Array([end+Vector2(0,-36),end+Vector2(0,36)])),team)

func spot(b:B,u:B.Squad):
	u.seen=b.time+3
	b.weapons.add_contact(u)

func lanes():
	for woods in [-1,0,1]:
		var b:=field(woods)
		var g:=b.groups[0]
		var u:=add(b,0,0,P)
		var v:=add(b,1,6,P+Vector2(324,0))
		advance(b)
		var order:=g.order_id
		var goal:=u.goals.duplicate()
		var history:=g.history.size()
		spot(b,v)
		A.plan(b,g)
		check(u.engagement!=null and u.engagement.mode==Action.CLOSE,"out of range starts an approach")
		if not u.engagement: continue
		var path:=u.engagement.marks.duplicate()
		if not woods:
			check(path.is_empty(),"no detour for an empty plain")
			continue
		check(not path.is_empty() and (path[0].y-P.y)*woods>0.,"take the real wooded side "+str(woods))
		if path.is_empty(): continue
		var p:=P
		for q in path:
			check(b.map.passable(p,q,false,u.clearance),"each approach leg is passable")
			p=q
		check(b.map.sheltered(path[0]) and p.distance_to(END)<P.distance_to(END),"protected forward motion")
		check(A.Route.ray(b,u,v,u.model.weapons[u.engagement.slot],p),"fire from the edge, not the back of a wood")
		check(u.goals==goal and g.order_id==order and g.history.size()==history and u.leg==0,"no extra command or consumed leg")
		var f:=View.new().build(b,false,{})
		var other:=View.new().build(b,false,{},1)
		check(f.turns.get(u.id)==path[0] and f.intent.get(u.id)==path[0],"friendly coordination follows the real bend")
		check(f.approach.has(u.id) and f.approach[u.id]==Vector2i(Action.CLOSE,150) and not other.approach.has(u.id),"approximate range shortfall belongs to the friendly inspector")
		check(not other.turns.has(u.id) and not other.intent.has(u.id),"no approach disclosure to opponent")
		var last:=u.engagement.focus
		v.seen=-1
		v.pos=Vector2(650,108)
		b.time+=3
		A.plan(b,g)
		check(u.engagement!=null and u.engagement.marks==path and u.engagement.focus==last,"lost target cannot steer a covered route")
		check(not View.new().build(b,false,{}).approach.has(u.id),"no range readout from a lost contact")
		b.time+=40
		A.plan(b,g)
		check(u.engagement==null and u.goals==goal,"stale observation expires without pursuit")
		v.pos=last
		v.seen=b.time+3
		u.review_at=0
		A.plan(b,g)
		Cmd.apply(b,["release",[0]],0)
		A.plan(b,g)
		check(u.engagement==null and u.goals==goal,"immediate release clears local action")
		g.release_until=-1
		A.plan(b,g)
		Cmd.apply(b,["halt",[0]],0)
		check(not u.engagement and g.halted and u.goals.is_empty(),"halt cancels approach")
		advance(b)
		A.plan(b,g)
		b.issue(g,b.MOVE,PackedVector2Array([Vector2(80,500)]))
		check(not u.engagement and u.goals[-1].x<P.x,"redirect owns the route")
		advance(b)
		A.plan(b,g)
		b.withdraw(g,g.entry)
		check(not u.engagement and g.retreat and g.mode==b.MOVE,"withdrawal overrides the local plan")

func loadouts():
	var b:=field()
	var g:=b.groups[0]
	var u:=add(b,0,0,P)
	var mg:=add(b,0,6,P+Vector2(0,28))
	var at:=add(b,0,7,P-Vector2(0,27))
	var tank:=add(b,1,2,P+Vector2(305,0))
	var soft:=add(b,1,6,P+Vector2(184,25))
	advance(b)
	spot(b,tank)
	spot(b,soft)
	A.plan(b,g)
	check(u.engagement!=null and u.engagement.target.get_ref()==soft,"a rifle squad chooses an effective lane")
	check(mg.engagement!=null and mg.engagement.target.get_ref()==soft,"machine guns do not hunt tanks")
	check(at.engagement!=null and at.engagement.slot==0 and at.engagement.target.get_ref()==tank,"loaded missile crew covers at range")
	var load=b.defilade.ready(u,b.data.units.size())
	check(A.weapon(b,u,tank,load.mask,300.)==1,"launcher considered for a future shot")
	u.at_rounds=0
	check(A.weapon(b,u,tank,b.defilade.ready(u,b.data.units.size()).mask,100.)<0,"none with empty launcher")
	u.at_rounds=2
	u.people.health[4]=0
	check(A.weapon(b,u,tank,b.defilade.ready(u,b.data.units.size()).mask,100.)<0,"none with missing operator")
	check(A.weapon(b,mg,tank,b.defilade.ready(mg,b.data.units.size()).mask,50.)<0,"no spall workaround")
	check(A.weapon(b,at,tank,b.defilade.ready(at,b.data.units.size()).mask,10.)<0,"minimum arming range")
	var ray:float=u.model.weapons[1].range
	u.people.health[4]=5.
	u.people.reload_at[8]=b.time
	tank.pos=P+Vector2(ray-2.,0.)
	u.people.pos[4]=P-Vector2(5,0)
	check(A.operator(b,u,tank,1)==-1,"the squad icon cannot stop a distant gunner")
	u.people.pos[4]=P+Vector2(12,0)
	check(A.operator(b,u,tank,1)==4,"actual muzzle now has a stationary solution")
	u.people.reload_at[8]=b.time+15
	check(A.operator(b,u,tank,1)==-1,"reload cannot issue a false fire stop")

func mount(b:B,foot:B.Squad,car:B.Squad):
	foot.ride=weakref(car)
	car.rider=weakref(foot)
	b.transport.sync(foot,car)
	foot.ride_origin=car.pos
	foot.ride_check=b.time+85

func lifts():
	var b:=field()
	var g:=b.groups[0]
	var car:=add(b,0,1,P)
	var foot:=add(b,0,0,P+Vector2(0,6))
	var v:=add(b,1,6,P+Vector2(356,0))
	advance(b)
	mount(b,foot,car)
	spot(b,v)
	car.contact_until=b.time+8
	car.last_clash=b.time
	A.plan(b,g)
	b.transport.plan(b,g)
	check(foot.embarked() and foot.engagement and foot.engagement.mode==Action.RIDE,"a distant vehicle lock alone does not unload troops")
	car.incoming=b.time
	b.transport.plan(b,g)
	check(not foot.ride and not car.rider and b.transport.drops[0]==1,"incoming fire beats a previously safe lift")
	car.incoming=-100
	mount(b,foot,car)
	v.pos=P+Vector2(200,0)
	A.plan(b,g)
	b.transport.plan(b,g)
	check(not foot.ride and not car.rider,"an effective shot triggers dismount before the gate")
	mount(b,foot,car)
	Cmd.apply(b,["halt",[0]],0)
	b.transport.plan(b,g)
	check(not foot.ride and not foot.engagement,"explicit halt still unloads")
	g.car_lift=true
	advance(b)
	g.lift_risk=P
	g.lift_risk_until=b.time+35
	check(not b.transport.available(b,g,car) and g.risky_pickup(P,b.time) and not g.risky_pickup(END,b.time),"avoid only the reported danger area")
	foot.remount_after=-1
	foot.car.ready=-1
	b.time=5
	foot.car.step(b,g,foot)
	check(not foot.collecting_car() and not foot.riding_car(),"an exposed squad car cannot immediately recollect the squad")
	check(not g.risky_pickup(P,b.time+31),"pickup alert is bounded")
	var tree:=field()
	var team:=tree.groups[0]
	var rider:=add(tree,0,7,P)
	var enemy:=add(tree,1,2,P+Vector2(345,0))
	team.car_lift=true
	advance(tree)
	rider.car.mode=rider.car.MOUNTED
	spot(tree,enemy)
	A.plan(tree,team)
	check(not rider.can_fire(rider.model.weapons[0]) and rider.deploying(),"anticipate a crewed launcher without firing from a car")
	rider.car.step(tree,team,rider)
	check(not rider.riding_car() and rider.can_fire(rider.model.weapons[0]),"squad car releases missile crew")

func flank_contacts():
	# The turret can traverse to a distant, reported flank contact while
	# the squad's assigned objective is straight ahead. Let normal spotting
	# and fire control produce the lock rather than injecting a ride order.
	for model in [5,6,1]:
		var b:=field()
		var g:=b.groups[0]
		var car:=add(b,0,1,P)
		var foot:=add(b,0,0,P+Vector2(0,6))
		var v:=add(b,1,model,P+Vector2(0,340))
		Cmd.apply(b,Cmd.order([0],b.ADVANCE,PackedVector2Array([END])),0)
		var line:=g.line.duplicate()
		var goal:=foot.goals.duplicate()
		mount(b,foot,car)
		if v.people.foot: v.last_shot=b.time
		for i in 4: b.step()
		check(car.sight_id==v.id and car.contact_until>=b.time,"carrier acquired a flank contact")
		if model==1:
			check(not foot.ride,"a vehicle that threatens the hull still forces deployment")
			continue
		check(foot.embarked() and not foot.engagement and g.line==line and foot.goals==goal,"no pursuit and no forced exit for a harmless flank lock")
		var report:=v.seen
		v.seen=b.time-1
		check(b.transport.exit_on_contact(b,foot,car),"a stale track cannot certify a safe ride")
		v.seen=report
		check(not b.transport.exit_on_contact(b,foot,car),"fresh harmless track leaves passengers aboard")
		var near:=add(b,1,0,car.pos+Vector2(40,0))
		spot(b,near)
		b.transport.plan(b,g)
		check(not foot.ride,"nearby contact is checked even between decisions")

func vision():
	var b:=field()
	var tank:=add(b,0,2,P)
	var enemy:=add(b,1,0,P+Vector2(385,0))
	var scout:=add(b,0,12,P+Vector2(145,42))
	b.time=100
	var w:Dictionary=tank.model.weapons[0]
	spot(b,enemy)
	check(not A.Geometry.identifies(b,tank,enemy),"a shared report is not an individual lock")
	check(A.Geometry.identifies(b,scout,enemy),"closer reconnaissance can resolve the same observed squad")
	tank.cooldown.fill(0.)
	var ammo:=tank.ammo
	check(not b.weapons.shoot(b,tank,enemy,0) and tank.ammo==ammo,"no release at a remote silent rifleman")
	enemy.last_shot=b.time
	check(A.Geometry.identifies(b,tank,enemy),"firing restores ordinary optical identification")
	check(b.weapons.can_engage(b,tank,enemy,w,tank.pos.distance_to(enemy.pos)),"normal direct eligibility restored")
	b.time+=16
	check(not A.Geometry.identifies(b,tank,enemy),"the muzzle flash does not last forever")
	enemy.car.mode=enemy.car.MOUNTED
	check(A.Geometry.identifies(b,tank,enemy),"a mounted squad has vehicle exposure")
	enemy.car.mode=enemy.car.ESCORT
	enemy.pos=P+Vector2(195,0)
	enemy.prone=true
	check(not A.Geometry.identifies(b,tank,enemy),"posture affects individual identification")
	enemy.prone=false
	check(A.Geometry.identifies(b,tank,enemy),"standing at the same distance")
	var city:=field(0,[{"kind":"house","at":[351,400],"size":[22,30,12]}])
	var gun:=add(city,0,2,P)
	var target:=add(city,1,0,P+Vector2(195,0))
	target.last_shot=city.time
	spot(city,target)
	check(not A.Geometry.visible(city,gun.pos,gun,target) and not city.weapons.shoot(city,gun,target,0),"a shot never reveals a muzzle through a solid wall")

class Volley:
	var first:={}
	var hits:={}
	var distances:={}
	var failed_range:=false
	func shot(b,u,v,slot,person,_steady,_chance,hit):
		if u.team!=0: return
		if not first.has(u.id):
			first[u.id]=b.time
			distances[u.id]=u.pos.distance_to(v.pos)
		if hit: hits[u.id]=true
		if person>=0 and not v.people.foot:
			var d:float=u.people.pos[person].distance_to(v.pos)
			var w:Dictionary=u.model.weapons[slot]
			if d>w.range or d<w.min: failed_range=true

func actual_advance(reinforced:bool):
	var b:=field(-1)
	var g:=b.groups[0]
	var infantry:=add(b,0,0,P)
	var tank:=add(b,0,2,P+Vector2(-38,45))
	var mg:=add(b,0,6,P+Vector2(7,26))
	for i in 3: add(b,1,[1,0,6][i],P+Vector2(307.,(i-1)*27.))
	# A tank can clear the smaller position before the riflemen get
	# within range. A second line tests actual infantry fire separately.
	if reinforced: add(b,1,0,P+Vector2(335.,-27.))
	var record:=Volley.new()
	b.weapons.recorder=record
	advance(b)
	var marker:=g.order_id
	var goal:=infantry.goals.duplicate()
	var flag:=g.line.duplicate()
	var old_history:=g.history.size()
	var screen:=-1
	var crossed:=-1
	var cleared:=-1
	var released:=false
	var aimed:=false
	var path:=false
	var stable:=true
	var timed_out:=false
	for step in 3260:
		b.step()
		if g.order_id!=marker or g.line!=flag or g.history.size()!=old_history or infantry.goals!=goal: stable=false
		if cleared<0 and b.groups[1].units.is_empty(): cleared=b.time
		if tank.engagement and tank.engagement.mode==Action.SUPPORT:
			if screen<0:
				screen=b.time
				var own:=View.new().build(b,false,{})
				var other:=View.new().build(b,false,{},1)
				check(own.screening.has(tank.id) and not other.screening.has(tank.id),"only allies see the covering relationship")
			if not tank.moving: aimed=true
			if tank.engagement.until<b.time: timed_out=true
		if screen>=0 and tank.pos.x>P.x+40.: released=true
		if infantry.engagement and infantry.engagement.marks.size(): path=true
		if crossed<0 and b.map.sheltered(infantry.pos): crossed=b.time
		if infantry.leg>=goal.size() and tank.leg>=tank.goals.size() and b.owner[0]==0: break
	check(stable,"one unchanged group advance all the way to the objective")
	check(record.first.get(tank.id,100000)<crossed and record.distances.get(tank.id,0.)>infantry.model.directRange,"armor opens at standoff range")
	check(path and crossed>0,"an actual approach through the woods")
	if reinforced:
		check(path and crossed>0 and record.first.get(infantry.id,-1)>crossed,"walked through actual shelter before a live shot")
		check(record.first.has(infantry.id) and record.first.has(mg.id) and not record.failed_range,"two foot squads actually released within their own constraints")
	else:
		check(screen>0 and aimed and released and not timed_out,"tank covers then resumes its advance")
		check(cleared>0 and record.hits.has(tank.id),"the escort clears the smaller position")
		check(infantry.hp>0 and infantry.leg==goal.size() and b.owner[0]==0,"surviving troops finish original leg and capture with the same flag")
	print("ADVANCE reinforced ",reinforced," first ",record.first," cover ",screen," woods ",crossed," goal ",b.time)

func blocked_pair():
	var b:=field(0,[{"kind":"house","at":[290,425],"size":[22,32,12]}])
	var g:=b.groups[0]
	var u:=add(b,0,0,P)
	var a:=add(b,1,0,P+Vector2(86,44))
	var c:=add(b,1,0,P+Vector2(112,52))
	var free:=add(b,1,0,P+Vector2(161,-60))
	b.time=30
	advance(b)
	b.weapons.prepare(b)
	for v in [a,c,free]: spot(b,v)
	A.plan(b,g)
	check(u.engagement and u.engagement.mode==Action.FIRE and u.engagement.target.get_ref()==free,"plan uses the third visible lane")
	if not u.engagement or u.engagement.gunner<0: return
	var w:=u.engagement.slot
	b.weapons.targets[w]=a
	b.weapons.alternate[w]=c
	b.weapons.direct_slots.append(w)
	b.weapons.volley.append(-1)
	b.weapons.orders_ready=true
	b.weapons.reserve_lane(b,u)
	check(b.weapons.alternate[w]==free and b.weapons.volley.is_empty() and not b.weapons.orders_ready,"a stale aim tape cannot authorize a changed muzzle")
	b.weapons.alternate[w]=c
	free.seen=-1
	b.weapons.reserve_lane(b,u)
	check(b.weapons.alternate[w]==c,"no reserve shot after the contact expires")

func controls():
	var b:=field(-1)
	var g:=b.groups[0]
	var u:=add(b,0,0,P)
	var v:=add(b,1,6,P+Vector2(324,0))
	advance(b)
	var line:=g.line.duplicate()
	var order:=g.order_id
	spot(b,v)
	A.plan(b,g)
	var action:=u.engagement
	check(action and not action.marks.is_empty(),"a local lane exists before reconfiguration")
	Cmd.apply(b,["tempo",[0],g.tempo],0)
	check(u.engagement==action,"reapplying the current tempo leaves decisions intact")
	Cmd.apply(b,["tempo",[0],B.Group.Tempo.CAREFUL],0)
	check(not u.engagement and g.line==line and g.order_id==order,"changing tempo releases the old plan without issuing an order")
	A.plan(b,g)
	check(u.engagement and not u.engagement.marks.is_empty(),"new tempo can select cover")
	Cmd.apply(b,["density",[0],B.Group.Density.LOOSE],0)
	check(not u.engagement and g.line==line,"old bends do not survive a frontage change")
	A.plan(b,g)
	b.tactics.enabled[0]=false
	A.plan(b,g)
	check(not u.engagement and not u.deploying(),"tactics switch cancels local decisions")
	b.tactics.enabled[0]=true
	A.plan(b,g)
	Cmd.apply(b,["release",[0]],0)
	check(not u.engagement and g.release_until>b.time,"manual release acts immediately")
	b.time=g.release_until+1
	v.seen=b.time-1
	A.plan(b,g)
	check(not u.engagement,"no fresh plan on the first expired tick")
	spot(b,v)
	u.review_at=0
	A.plan(b,g)
	check(u.engagement!=null,"planning resumes after release and new contact")
	Cmd.apply(b,["disband",0],0)
	check(g.disbanding and not u.engagement and g.retreat and g.mode==b.MOVE,"return to gate revokes the plan")

func road():
	var b:=field()
	var g:=b.groups[0]
	var foot:=add(b,0,0,P)
	var escort:=add(b,0,1,P+Vector2(60,22))
	g.car_lift=true
	advance(b)
	g.car_risk=P
	g.car_risk_order=g.order_id
	g.car_risk_at=10
	g.review_road(15)
	check(g.exposed_car(foot.pos,15) and not g.exposed_car(END,15),"pickup danger is local and not cleared at once")
	escort.incoming=80
	g.review_road(100)
	check(g.exposed_car(foot.pos,100),"crossing under fire cannot certify a pickup")
	escort.pos=P-Vector2(33,0)
	g.review_road(130)
	check(g.exposed_car(foot.pos,130) and not g.exposed_car(foot.pos,765),"a rear vehicle cannot clear the road and an old report expires")
	escort.pos=P+Vector2(55,12)
	g.review_road(150)
	check(not g.exposed_car(foot.pos,150),"a friendly crossing clears a soft lift")
	g.car_risk_order=g.order_id
	advance(b)
	check(not g.exposed_car(foot.pos,160),"new order does not inherit an old route restriction")

func pinned():
	var b:=field()
	var foot:=add(b,0,0,P)
	var car:=add(b,1,1,P+Vector2(325,0))
	b.time=100
	foot.last_hit=b.time
	foot.last_hit_team=1
	foot.last_hit_by=weakref(car)
	check(not b.defilade.outranged(b,foot),"unknown source of damage cannot steer cover")
	spot(b,car)
	check(b.defilade.outranged(b,foot)==car,"stationary crew out of range after a hit")
	b.defilade.update(b,foot)
	check(foot.prone and foot.goals.is_empty(),"stay down on an open hold order without chasing")
	car.pos=P+Vector2(68,0)
	check(not b.defilade.outranged(b,foot),"a useful short-range gun can now reply")
	car.pos=P+Vector2(325,0)
	foot.last_shot=b.time
	check(not b.defilade.outranged(b,foot),"leave a working firing lane alone")
	foot.last_shot=-100
	advance(b)
	check(not b.defilade.outranged(b,foot),"advancing squads retain their approach")

# Compare the dense worker path with the observer loop on identical poses,
# including both sides, several observer types, flashes and low postures.
func dense_observation():
	var b:=field(-1,[{"kind":"house","at":[430,440],"size":[29,42,9]}])
	b.map.visibility=.55
	var gun:=b.weapons
	var native:=gun.native
	for team in 2:
		for i in 42:
			var x:=float(56+64*(i%4)) if not team else float(739-64*(i%4))
			var u:=add(b,team,[2,0,6,12,0,1,0][i%7],Vector2(x,32+(i/4)*68+team*12))
			u.prone=i%4==1
			u.moving=i%4==2
			if i%6==3: u.last_shot=98
	var seen:=0
	for t in [100,101,102,118]:
		b.time=t
		var reference:=[]
		for path in (3 if native else 2):
			gun.native=path==2
			gun.parallel=path!=0
			for u in b.living: u.seen=-1
			gun.prepare(b)
			check(gun.noticed.size()>=12,"dense fixture exercises the worker threshold")
			gun.observe_ground(b)
			var observed:=[]
			for u in b.living:
				if u.seen>=b.time: observed.append(u.id)
			if path==0:
				reference=observed
				seen+=reference.size()
			else: check(observed==reference,"same reports and IDs across observation paths "+str(path))
	check(seen>0 and seen<4*b.living.size(),"both concealed and acquired targets occur")

func screened_lift():
	for tempo in 3:
		var b:=field(0,[{"kind":"house","at":[414,400],"size":[30,96,12]}])
		var g:=b.groups[0]
		var lead:=add(b,0,1,P)
		var rider:=add(b,0,0,P+Vector2(0,6))
		var rear:=add(b,0,1,P-Vector2(38,8))
		var second:=add(b,0,6,rear.pos+Vector2(0,6))
		var missile:=add(b,1,7,P+Vector2(352,0))
		g.tempo=tempo
		g.center=P
		Cmd.apply(b,Cmd.order([0],b.ADVANCE,PackedVector2Array([END])))
		var original:=g.line.duplicate()
		var order:=g.order_id
		check(g.mode==b.ADVANCE and original.size()==2 and original[0].lerp(original[1],.5).distance_to(END)<.1,"single point expands to the original frontage")
		mount(b,rider,lead)
		mount(b,second,rear)
		A.plan(b,g)
		b.transport.plan(b,g)
		check(rider.embarked() and second.embarked(),"no passenger reacts to an unreported team")
		spot(b,missile)
		check(not A.Geometry.visible(b,lead.pos,lead,missile),"known launcher is beyond an obstruction")
		A.plan(b,g)
		b.transport.plan(b,g)
		check(rider.embarked()==(tempo==B.Group.Tempo.PRESSURE),"lead APC deploys early unless pressing")
		check(second.embarked()==(tempo!=B.Group.Tempo.CAREFUL),"rear APC has its own response under cover")
		if tempo==B.Group.Tempo.TOGETHER:
			b.time+=3
			missile.seen=b.time+3
			A.plan(b,g)
			b.transport.plan(b,g)
			check(second.embarked(),"a dismounted screen prevents cascading releases")
			rear.incoming=b.time
			b.transport.plan(b,g)
			check(not second.embarked(),"a real shot overrides the screen")
		check(g.line==original and order==g.order_id,"passenger decisions cannot reshape the frontage")

func specialist():
	# Only the rocket has a meaningful effect on this BMP. The team
	# anticipates exposure before the launcher gets inside its range.
	for tempo in 3:
		for phase in 4:
			var b:=field()
			var g:=b.groups[0]
			var u:=add(b,0,0,P)
			var v:=add(b,1,1,P+Vector2(160 if phase==3 else 269,0))
			b.time=40
			g.tempo=tempo
			advance(b)
			b.weapons.prepare(b)
			spot(b,v)
			A.plan(b,g)
			var task:=u.engagement
			check(task and task.slot>=0 and u.model.weapons[task.slot].anti_tank,"approach based on effective weapon")
			if not task: continue
			if phase==3:
				check(task.mode==Action.FIRE and task.gunner>=0,"reserve a reachable rocket shot")
			else:
				check(task.mode==Action.CLOSE and task.low==(tempo!=B.Group.Tempo.PRESSURE),"anticipate exposure without slowing a direct rush")
				if phase==1: task.marks.append(P+Vector2(40,12))
				if phase==2: u.bound_after=b.time+25
			var prior:=u.site_after
			b.tactics.begin_step(b.living,b.time)
			b.tactics.squad(b,g,u)
			check((u.site_after>prior)==(phase==0),"specialist may seek a site on a straight approach only")

func _init():
	flank_contacts()
	specialist()
	screened_lift()
	controls()
	road()
	pinned()
	dense_observation()
	blocked_pair()
	actual_advance(false)
	actual_advance(true)
	lanes()
	loadouts()
	lifts()
	vision()
	print("ASSAULT checks ",checks," failures ",failures)
	quit(int(failures>0))
