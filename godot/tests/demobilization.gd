extends SceneTree
## Purchases, arrivals, losses, orders, direct placements and physical exits.
## A finished group must never be mistaken for a fresh one.
const Battle=preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const FrameProjection=preload("res://sim/frame_projection.gd")
var checks:=0
var failures:=0

func check(ok:bool,note:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",note)

func field(allies:=false,objects:=[]) -> Battle:
	var grid:=PackedByteArray()
	grid.resize(3600)
	var heights:=PackedInt32Array()
	heights.resize(grid.size())
	var b:=Battle.new(71,{"extent":480,"grid":grid,"elevation":heights,"entries":[[[0,30],[0,240],[0,450]],[[480,30],[480,240],[480,450]]],"points":[[240,240,-1]],"environment":{"objects":objects,"climate":"temperate","weather":"clear","spread":false}})
	b.configure_versus(allies)
	b.air.auto_enabled=false
	b.income=0.
	b.money.fill(5000.)
	b.map.budget=24
	return b

func deploy(b,g,models:Array,anchor:=Vector2(220,120)):
	check(b.buy(g,models),"buy "+str(models))
	for i in models.size():
		var u=b.spawn(g,models[i],anchor+Vector2(0,i*8),g.arrivals[0])
		u.joined=true
		u.in_body=true
	b.Reinforcements.track_body(g,b.time)

func run_home(b,g,limit:=1100):
	for i in limit:
		if not g.alive: break
		b.step()
	if g.alive:
		for u in g.units:
			printerr("straggler ",[u.model.name,u.pos,u.goals,u.leg,u.state,u.staging,u.embarked(),u.route_attempt])
	check(not g.alive and g.size==0 and g.units.is_empty() and g.roster.is_empty(),"physical withdrawal completed")

func authorization():
	var b:=field(true)
	check(Commands.allowed(["disband",0],480) and Commands.allowed(["keep_group",1],480),"LAN actions")
	for cmd in [["disband"],["disband",1,0],["disband","1"],["disband",-1],["keep_group",Vector2.ZERO],["keep_group",1.,0]]:
		check(not Commands.allowed(cmd,480),"invalid "+str(cmd))
		Commands.apply(b,cmd)
	Commands.apply(b,["disband",999999])
	Commands.apply(b,["keep_group",999999])
	Commands.apply(b,["disband",1])
	Commands.apply(b,["disband",2])
	Commands.apply(b,["disband",3],1)
	check(b.groups.all(func(g):return g.alive),"foreign accounts protected")
	Commands.apply(b,["disband",1],1)
	var other=b.create(1,"new",1)
	Commands.apply(b,["disband",1],1)
	Commands.apply(b,["keep_group",1],1)
	check(other.id==4 and other.alive and not b.groups[1].alive and b.demobilization.completed==[0,1,0,0],"delete empty and ignore stale commands")
	var frame=FrameProjection.new().build(b,false,{},1)
	check(frame.groups.all(func(i):return i.id!=1) and frame.ledger.disbanded==1,"hidden tombstone and guest ledger")
	check(FrameProjection.new().build(b,false,{}).ledger.disbanded==0,"treasuries isolated")
	var g=b.groups[0]
	var cash=b.money[0]
	check(b.buy(g,[0,1,2,0]),"pre-game purchase")
	Commands.apply(b,["disband",0])
	check(not g.alive and g.arrivals.is_empty() and b.land_paid[0]==0 and b.money[0]==cash and b.demobilization.returned[0]==0,"pending purchases cancelled in full")
	check(not b.buy(g,[0]),"cannot revive retired id")

func cashflow():
	var b:=field()
	var g=b.groups[0]
	deploy(b,g,[0,1,2,0,2])
	var price=b.cost(g.roster)
	g.units[1].hp=0
	g.units[3].hp=0
	b.recover()
	check(g.vacancies.size()==2,"two unfilled slots")
	var fee=b.Reinforcements.price(b,g.vacancies[0].sku)
	g.vacancies[0].paid=fee
	b.money[0]-=fee
	b.replacements_paid[0]+=fee
	g.spent+=fee
	g.fund(0)
	b.adjust_roster(g,2,-1)
	check(b.buy(g,[2,1]),"extra purchase")
	var live=b.demobilization.estimate(g)
	var q=b.demobilization.pending(g)
	check(q==fee+b.cost([2,1]) and g.retiring.has(2),"true refundable fees only")
	var cash=b.money[0]
	var lost=g.casualties
	Commands.apply(b,["disband",0])
	check(g.disbanding and g.retreat and not g.replenish and not g.feed and not g.capture_position().is_finite(),"withdrawal disables capture and replenishment")
	check(b.money[0]==cash+q and b.money[0]==5000.-price and b.land_paid[0]==price and b.replacements_paid[0]==0 and g.spent==0,"no full-price refund of discounted ticket or vacancy")
	check(g.size==3 and g.roster==[0,2,2] and g.units[2].roster_slot==2 and g.retiring.is_empty() and g.arrivals.is_empty() and g.vacancies.is_empty(),"removed empty slots, no pending reductions")
	var view=FrameProjection.new().build(b,false,{})
	var row=view.groups[0]
	check(row.disbanding and row.estimate==live and row.refund==0 and row.cancel_paid==0,"return estimate excludes paid orders")
	for u in g.units: u.seen=b.time+50
	var opposing=FrameProjection.new().build(b,false,{},1)
	check(opposing.groups.any(func(i):return i.id==0 and not i.has("disbanding") and not i.has("estimate") and not i.has("refund") and not i.has("funded")),"no enemy economy disclosure")
	var goal=g.units[0].goals.duplicate()
	var protected_cash=b.money[0]
	for cmd in [["disband",0],["new_bad_order",0],["replenish",0,true],["roster",0,0,1],["gate",0,2],Commands.order([0],b.HOLD,PackedVector2Array([Vector2.ONE]))]:
		Commands.apply(b,cmd)
	b.issue(g,b.MOVE,PackedVector2Array([Vector2.ONE]))
	check(not b.buy(g,[0]) and protected_cash==b.money[0] and g.units[0].goals==goal and not g.replenish and g.entry==Vector2(0,240),"locked roster and route, idempotent order")
	var first=g.units[0]
	var tank=g.units[1]
	var third=g.units[2]
	first.pos=b.demobilization.goal(b,g,first)
	var a=b.demobilization.value(first)
	b.recover()
	check(a>0 and g.size==2 and b.money[0]==protected_cash+a and not b.living.has(first) and first.hp==0 and g.casualties==lost,"only the first exit paid")
	tank.hp*=.4
	var damaged=b.demobilization.value(tank)
	check(damaged>0 and damaged<floori(.5*tank.model.price),"damage lowers refund")
	tank.pos=b.demobilization.goal(b,g,tank)
	third.pos=b.demobilization.goal(b,g,third)
	third.hp=0.
	b.recover()
	check(not g.alive and not g.disbanding and b.living.is_empty() and g.vacancies.is_empty(),"final loss not replaced")
	check(g.refund_total==a+damaged and b.money[0]==protected_cash+a+damaged and a+damaged<live,"last surviving tank paid, dead tank no credit")
	b.recover()
	Commands.apply(b,["disband",0])
	var end=FrameProjection.new().build(b,false,{})
	check(end.ledger.returned==a+damaged and end.ledger.disbanded==1 and b.money[0]==protected_cash+a+damaged,"exactly once in ledger")

func keep_survivors():
	var b:=field()
	var g=b.groups[0]
	deploy(b,g,[2,0,1])
	g.feed=false
	g.units[1].hp=0.
	b.recover()
	check(b.buy(g,[0]),"one arriving unit")
	Commands.apply(b,["disband",0])
	g.units[0].pos=b.demobilization.goal(b,g,g.units[0])
	b.recover()
	var cash=b.money[0]
	Commands.apply(b,["keep_group",0],1)
	check(g.disbanding,"enemy cannot cancel")
	Commands.apply(b,["keep_group",0])
	check(g.alive and not g.disbanding and not g.retreat and g.halted and not g.feed and g.replenish,"halt survivors and restore settings")
	check(g.roster==[1] and g.units.size()==1 and g.vacancies.is_empty() and g.arrivals.is_empty() and g.units[0].roster_slot==0,"only present survivors retained")
	check(b.money[0]==cash and g.size==1 and b.demobilization.completed[0]==0,"cannot reverse settlement")
	var fee=b.demobilization.estimate(g)
	Commands.apply(b,["disband",0])
	run_home(b,g)
	check(b.money[0]==cash+fee and g.refund_total==fee,"restart only pays remaining survivor")
	var h=b.create(0,"last loss",1)
	deploy(b,h,[2])
	Commands.apply(b,["disband",h.id])
	cash=b.money[0]
	h.units[0].hp=0.
	b.recover()
	check(not h.alive and b.money[0]==cash and b.demobilization.completed[0]==2,"last death closes without refund")

func moving_column():
	var b:=field()
	var a=b.groups[0]
	var wing=b.create(0,"wing",0)
	deploy(b,a,[2,1,0,5],Vector2(342,235))
	deploy(b,wing,[1,0],Vector2(260,128))
	var both=[a.id,wing.id]
	var axis=PackedVector2Array([Vector2(390,200),Vector2(425,224)])
	Commands.apply(b,Commands.order(both,b.COLUMN,axis))
	check(a.spear!=null and a.spear==wing.spear,"two groups share the attack axis")
	b.withdraw(a,Vector2(255,225))
	b.issue(a,b.ADVANCE,axis)
	check(a.retreat and not a.guards.is_empty() and not a.pending.is_empty(),"normal fallback has a guard and a follow-up")
	var tank=a.units[0]
	var full=b.demobilization.value(tank)
	tank.ammo=0.
	var empty=b.demobilization.value(tank)
	tank.isolated=true
	check(full>empty and empty>b.demobilization.value(tank),"ammunition and isolation lower residual value")
	tank.ammo=100.
	tank.isolated=false
	var walker=a.units[2]
	var carrier=a.units[1]
	walker.boarding=true
	walker.ride=weakref(carrier)
	carrier.rider=weakref(walker)
	var truck=a.units[3]
	truck.freight=true
	truck.state=b.Rotation.RETURNING
	truck.delivery_point=a.center
	var cash=b.money[0]
	var expected=b.demobilization.estimate(a)
	Commands.apply(b,["disband",a.id])
	check(a.spear==null and a.guards.is_empty() and a.history.is_empty() and a.pending.is_empty() and a.fallback_at==-1,"withdrawal supersedes ordinary retreat and its pending command")
	check(not walker.ride and not walker.boarding and not carrier.rider and not truck.freight and truck.state==b.Rotation.FRONT,"aborted pickup and truck route")
	var active=a.order_id
	Commands.apply(b,Commands.order(both,b.ADVANCE,axis))
	Commands.apply(b,["undo",[a.id]])
	check(a.order_id==active and a.disbanding and wing.mode==b.ADVANCE and wing.line==axis,"multi-order still reaches its active wing")
	run_home(b,a,1900)
	check(wing.alive and b.money[0]==cash+expected and b.own_group(wing.id)==wing and not b.own_group(a.id),"only withdrawing wing settles")

func physical(side:int):
	var b:=field()
	var g=b.groups[side]
	deploy(b,g,[1,0,5,2],Vector2(400 if side==0 else 80,145))
	var carrier=g.units[0]
	var foot=g.units[1]
	foot.ride=weakref(carrier)
	carrier.rider=weakref(foot)
	b.transport.sync(foot,carrier)
	var truck=g.units[2]
	b.park_truck(g,truck)
	check(g.funded_ratio()==1. and g.parked==[truck],"parked vehicle funded")
	var cash=b.money[side]
	var expected=b.demobilization.estimate(g)
	var parked=b.demobilization.value(truck)
	Commands.apply(b,["disband",side],side)
	check(foot.embarked() and g.parked.is_empty() and b.money[side]==cash+parked and g.size==3,"parked truck settled, APC keeps riders")
	check(b.demobilization.inside(b,g,carrier.goals[-1]),"goal in real gate polygon")
	run_home(b,g)
	check(b.money[side]==cash+expected and b.demobilization.returned[side]==expected and b.living.is_empty(),"all exits paid once from side "+str(side))
	check(not carrier.rider and not foot.ride and b.transport.rescues[side]==0,"no ghost ride")

func exercise_units():
	var b:=field()
	var g=b.groups[0]
	g.size=2
	var lost=b.spawn(g,1,Vector2(240,90))
	var survivor=b.spawn(g,2,Vector2(250,95))
	lost.hp=0.
	b.recover()
	var cash=b.money[0]
	var expected=b.demobilization.value(survivor)
	check(g.vacancies[0].index==-1 and g.roster.is_empty(),"direct placement has no purchase slots")
	Commands.apply(b,["disband",g.id])
	check(g.vacancies.is_empty() and g.size==1 and b.money[0]==cash,"no refund or slot compaction for a missing drill unit")
	run_home(b,g)
	check(b.money[0]==cash+expected,"drill survivor also needs physical extraction")

func walkers_and_support():
	var b:=field()
	var g=b.groups[0]
	deploy(b,g,[0,7,5,18,19,20],Vector2(405,200))
	g.car_lift=false
	b.time=1
	b.Reinforcements.stage(b,g,g.units[4])
	var cash=b.money[0]
	var estimate=b.demobilization.estimate(g)
	check(g.staged==1 and b.air.air_units==3,"staged and support fixtures")
	Commands.apply(b,["disband",0])
	check(g.staged==0 and g.units.all(func(u):return not u.staging),"release staged units")
	for i in 160: b.step()
	check(g.alive and g.retreat and g.disbanding and g.units.any(func(u):return u.people.foot),"no timeout refund after 30 seconds")
	run_home(b,g,4400)
	check(b.air.air_units==0 and b.living.is_empty() and b.money[0]==cash+estimate,"walkers, truck, air and AA all extracted")

func deathmatch():
	var b:=field()
	var g=b.groups[0]
	deploy(b,g,[0,2])
	deploy(b,b.groups[1],[1],Vector2(400,280))
	Commands.apply(b,["disband",0])
	var cash=b.money[0]
	b.disable_point(0)
	Commands.apply(b,["disband",0])
	b.step()
	check(b.deathmatch and g.alive and not g.disbanding and not g.retreat and g.size==2 and not g.replenish and b.money[0]==cash,"deathmatch retains survivors and locks economics")

func shelter_and_rescue():
	var b:=field(false,[{"kind":"house","id":"home","at":[120,120],"size":[12,10,7],"variant":9}])
	var g=b.groups[0]
	deploy(b,g,[0],Vector2(106,120))
	var foot=g.units[0]
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(120,120)]))
	for i in 90:
		b.step()
		if foot.garrison==0: break
	check(foot.garrison==0 and b.quarters.claims.has(0),"enter shelter")
	Commands.apply(b,["disband",0])
	check(foot.garrison<0 and foot.house_goal<0 and b.quarters.claims.is_empty(),"garrison leaves on withdrawal")
	run_home(b,g,1500)
	b=field()
	g=b.groups[0]
	deploy(b,g,[1,0])
	var apc=g.units[0]
	foot=g.units[1]
	foot.ride=weakref(apc)
	apc.rider=weakref(foot)
	b.transport.sync(foot,apc)
	Commands.apply(b,["disband",0])
	var cash=b.money[0]
	apc.hp=0.
	b.recover()
	check(b.transport.rescues[0]==1 and not foot.ride and g.units==[foot] and b.money[0]==cash,"APC destroyed before return, no carrier credit")
	var rescued=b.demobilization.value(foot)
	run_home(b,g,2100)
	check(b.money[0]==cash+rescued,"only surviving passenger returns")

func reduce(b,g,count:=3):
	for i in count: g.units[-1-i].hp=0.
	b.recover()

func review(b,cycles:int,account:=0):
	for i in cycles:
		b.time+=20
		b.demobilization.review(b,account)

func ai_finance():
	var b:=field()
	var g=b.groups[0]
	deploy(b,g,[2,2,2,2])
	var core=b.create(0,"main",0)
	deploy(b,core,[0],Vector2(122,85))
	reduce(b,g,2)
	b.money[0]=0.
	review(b,8)
	check(g.funded_ratio()==.5 and g.readiness_factor()==1. and g.short_since<0,"half funded is not critical")
	check(core.funded_ratio()==1. and core.readiness_factor()==1.,"a small full group is not penalized")
	reduce(b,g,1)
	check(g.funded_ratio()==.25 and g.readiness_factor()==.75,"below half reduces planning weight")
	var board=preload("res://sim/objective_plan.gd")
	var picture=board.new(b,0,0,board.defaults)
	check(is_equal_approx(picture.power[g.id],.1875) and picture.power[core.id]==1.,"planner applies the penalty only to the short group")
	var due=b.Reinforcements.debt(b,g)
	b.money[0]=due*.8
	review(b,7)
	check(g.short_since<0,"small deficit tolerated")
	b.money[0]=0.
	b.income=5.
	b.heat=1.
	var projected=b.demobilization.budget(b,0)
	var heat=b.heat
	var forecast:=0.
	for i in 150:
		forecast+=(180.+1080.*heat)*b.income/300.
		heat=maxf(0.,heat-.003)
	check(is_equal_approx(projected,forecast) and projected>due,"30s forecast includes decaying heat")
	review(b,7)
	check(g.short_since<0,"income can cover arrears")
	b.income=0.
	review(b,5)
	check(not g.disbanding and g.short_since>=0,"no hasty cuts")
	b.money[0]=due
	review(b,1)
	check(g.short_since<0,"funding recovery resets grace")
	b.money[0]=0.
	review(b,5)
	b.time+=40
	review(b,1)
	check(not g.disbanding and g.short_since==b.time,"manual interval breaks grace")
	review(b,5)
	check(g.disbanding and not core.disbanding and b.demobilization.decisions[0]==1 and g.vacancies.is_empty(),"persistent backlog pruned")

func ai_safeguards():
	var b:=field()
	var g=b.groups[0]
	deploy(b,g,[2,2,2,2])
	reduce(b,g)
	b.money[0]=0.
	review(b,8)
	check(not g.disbanding and g.short_since<0,"preserve last ground force")
	b.money[0]=1000.
	deploy(b,b.create(0,"main",0),[2],Vector2(118,88))
	b.money[0]=0.
	g.units[0].pos=b.points[0]
	b.Reinforcements.track_body(g,b.time)
	b.capture()
	review(b,8)
	check(b.presence[0]==1 and g.short_since<0,"protect active capture")
	b.owner[0]=0
	b.presence[0]=3
	review(b,8)
	check(g.short_since<0,"protect contested point")
	b.presence[0]=1
	g.replenish=false
	review(b,8)
	check(g.short_since<0,"no replacement request means no debt")
	g.replenish=true
	g.units[0].joined=false
	review(b,8)
	check(g.short_since<0,"wait for a field reinforcement to join")
	g.units[0].joined=true
	g.expand([0])
	g.expand([2,2,2])
	for i in 3:
		var t=g.arrivals.pop_back()
		t.replacement=true
		g.vacancies.append(t)
	review(b,8)
	check(g.funded_ratio()==.25 and g.short_since<0,"paid inbound counts while waiting")
	Commands.apply(b,["disband",0])
	b.capture()
	check(b.presence[0]==0,"manual withdrawal immediately forfeits presence")

func ai_priorities():
	var b:=field(true)
	var high=b.groups[2]
	var low=b.create(0,"low",0,true)
	var main=b.create(0,"main",2,true)
	deploy(b,main,[2])
	for group in [high,low,b.groups[0]]:
		deploy(b,group,[2,2,2,2])
		reduce(b,group)
	high.priority=2
	low.priority=0
	b.money[2]=0.
	review(b,6,2)
	check(low.disbanding and not high.disbanding and not b.groups[0].disbanding and b.demobilization.decisions==[0,0,1,0],"prefer lower priority, independent allied treasury")
	review(b,4,2)
	check(not high.disbanding,"one cut per cooldown")
	review(b,1,2)
	check(high.disbanding and not main.disbanding,"second persistent deficit after cooldown")
	var cash=b.money[0]
	var value=b.demobilization.estimate(low)
	low.units[0].pos=b.demobilization.goal(b,low,low.units[0])
	b.recover()
	check(b.money[0]==cash and b.money[2]==value and b.demobilization.returned==[0,0,value,0],"credit only owner")

func ai_integration():
	var b:=field()
	var g=b.groups[0]
	deploy(b,g,[2,2,2,2])
	reduce(b,g,4)
	b.money[0]=0.
	for i in 120: b.step()
	check(g.alive and g.vacancies.size()==4 and g.short_since<0,"manual side is never auto-pruned")
	Commands.apply(b,["pilot",true])
	for i in 81: b.step()
	var view=FrameProjection.new().build(b,false,{})
	check(view.groups[0].disband_review==4 and view.groups[0].readiness==.5,"show early warning and penalty to AI supervisor")
	Commands.apply(b,["pilot",false])
	check(g.short_since<0 and b.demobilization.warning(b,g)<0,"immediate manual takeover clears assessment")
	Commands.apply(b,["pilot",true])
	for i in 19: b.step()
	for i in 101: b.step()
	check(not g.alive and b.demobilization.completed[0]==1 and b.demobilization.decisions[0]==1,"pilot retires a completely unfunded roster in real steps")
	check(b.money[0]==0. and b.replacements_paid[0]==0,"no income from missing units")

func guest_view():
	var s=preload("res://sim/session.gd").new(preload("res://tests/arenas.gd").arena(41,0))
	var b=s._battle
	b.configure_versus(false)
	b.income=0.
	b.time=5
	var g=b.groups[1]
	deploy(b,g,[2,1],Vector2(286,200))
	Commands.apply(b,["disband",1],1)
	var estimate=b.demobilization.estimate(g)
	var cash=b.money[1]
	var packet:PackedByteArray=s._snapshot(false,true).remote_packet
	var frame=bytes_to_var(packet.slice(8).decompress(packet.decode_u32(4),FileAccess.COMPRESSION_ZSTD))[1]
	var row=frame.groups[0]
	check(row.id==1 and row.team==0 and row.disbanding and row.estimate==estimate and row.entry==g.entry,"guest sees own route and estimate over compressed projection")
	run_home(b,g)
	var host=s._snapshot(false,true)
	packet=host.remote_packet
	frame=bytes_to_var(packet.slice(8).decompress(packet.decode_u32(4),FileAccess.COMPRESSION_ZSTD))[1]
	check(frame.groups.is_empty() and frame.ledger.disbanded==1 and frame.ledger.returned==estimate and frame.money==cash+estimate,"remote ledger credited after physical exit")
	check(host.ledger.disbanded==0 and host.ledger.returned==0 and host.groups[0].id==0,"no credit in host's account")

func _init():
	authorization()
	cashflow()
	keep_survivors()
	moving_column()
	for side in 2: physical(side)
	exercise_units()
	walkers_and_support()
	deathmatch()
	shelter_and_rescue()
	ai_finance()
	ai_safeguards()
	ai_priorities()
	ai_integration()
	guest_view()
	print("DEMOBILIZATION checks ",checks," failures ",failures)
	quit(int(failures!=0))
