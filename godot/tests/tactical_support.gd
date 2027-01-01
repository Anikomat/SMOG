extends SceneTree
## Exercise authority, thresholds and actual contact pictures independent
## of the user interface, map generation and automatic force purchases.
const Session=preload("res://sim/session.gd")
const Tactical=preload("res://sim/tactical_support.gd")
const Picture=Tactical.Picture
const Battle=Session.Battle
const WEST:=Vector2(210,260)
const EAST:=Vector2(710,710)
var failures:=0
var checks:=0

func check(ok:bool,tag:String):
	checks+=1
	if ok: return
	failures+=1
	printerr("FAIL ",tag)

func scene() -> Session:
	var cells:=PackedByteArray()
	cells.resize(120*120)
	var s:=Session.new({"extent":960,"grid":cells,"seed":57122,"elevation":[],
		"points":[[210,260,0],[710,710,-1],[710,260,1]]})
	s._battle.pilot=[false,false]
	s._battle.air.auto_enabled=false
	return s

func column(b:Battle,team:int,at:Vector2,count:int,visible:=true):
	var g:=b.groups[team]
	for i in count:
		var u:=b.spawn(g,2,at+Vector2((i%3-1)*5.,(i/3-1)*5.))
		u.seen=b.time if visible else b.time-1
	g.center=at
	g.size=g.units.size()

func unlocks():
	var s:=scene()
	var b:=s._battle
	var stages:=[5]
	b.time=70
	b.escalation.step(b)
	check(b.escalation.level==5 and b.escalation.pressure==0.,"quiet")
	b.report_contact()
	b.heat=1.
	for level in range(4,0,-1):
		for i in 4000:
			if b.escalation.level==level: break
			b.time+=1
			b.escalation.step(b)
		var snap:Dictionary=s._snapshot(false).defcon
		check(snap.level==level,"level "+str(level))
		stages.append(snap.level)
		for team in 2:
			check(snap.batteries[team].ready==(b.time>=Tactical.Artillery.INITIAL) and snap.batteries[team].team==team,"artillery")
			check(snap.stands[team].ready==(level<=3),"stand gate")
			check(snap.blizzards[team].ready==(level<=2),"blizzard gate")
			check(snap.nukes[team].ready==(level==1),"nuclear gate")
			for pair in [["stand",3],["blizzard",2],["nuclear",1]]:
				if level>pair[1]:
					check(not b.support.request(b,team,pair[0],WEST),"reject early "+pair[0])
	check(not b.support.request(b,2,"stand") and not b.support.request(b,0,"unknown"),"unknown")
	for bad in [["stand",false],["stand",1],["artillery",Vector2.INF],["nuclear",WEST,1],["blizzard",Vector2(-2,0)]]:
		s._apply(bad)
	check(not b.support.holding(0,b.time) and b.support.nukes[0].ready(b) and b.support.batteries[0].ready(b) and b.support.blizzards[0].ready(b),"invalid player commands")
	for team in 2:
		for action in ["stand","artillery","blizzard","nuclear"]:
			check(b.support.request(b,team,action,EAST),"authorized "+action)
			check(not b.support.request(b,team,action,WEST),"duplicate "+action)
	b.winner=0
	b.time+=10000
	check(not b.support.request(b,0,"stand") and not b.support.request(b,1,"blizzard",WEST),"finished")
	print("AUTH ",stages)

func targets():
	var b:=scene()._battle
	b.time=Tactical.Artillery.INITIAL+80
	b.escalation.level=1
	column(b,0,WEST,9,false)
	column(b,0,EAST,14,false)
	b.pilot[1]=true
	b.support.step(b)
	check(b.support.nukes[1].due<0 and b.support.blizzards[1].due<0 and b.support.batteries[1].due<0,"stale contacts")
	b.time=b.support.next_review[1]
	for u in b.living: u.seen=b.time
	b.support.step(b)
	var n:=b.support.nukes[1]
	check(n.due==b.time+Tactical.Nuclear.WARNING and n.target.distance_to(WEST)<=Tactical.Nuclear.CORE,"red prefers nine on enemy flag over fourteen elsewhere")
	check(b.support.nukes[0].ready(b) and b.support.batteries[1].ready(b),"one skill per review")
	var picture:=Picture.new(b,1)
	picture.avoid(n,Tactical.Nuclear.EDGE,b.time)
	check(not is_finite(picture.rate(WEST,95.,5,0.)) and is_finite(picture.rate(EAST,95.,5,0.)),"do not stack on active target")
	b.point_masks[0]=0
	picture=Picture.new(b,1)
	check(picture.choose(Tactical.Nuclear.EDGE,9,Tactical.Nuclear.CORE).distance_to(EAST)<20.,"ignore erased flags")
	b.owner[1]=1
	picture=Picture.new(b,1)
	check(not is_finite(picture.rate(EAST,110.,9,60.)),"protect friendly point")
	column(b,1,WEST,1)
	picture=Picture.new(b,1)
	check(not is_finite(picture.rate(WEST,110.,9,60.)),"protect friendly core")
	column(b,1,WEST,8)
	column(b,1,EAST,14)
	picture=Picture.new(b,1)
	check(not picture.choose(95.,5).is_finite() and not picture.choose(140.,7).is_finite(),"intermixed troops")
	print("RED target ",n.target," enemy flag ",WEST)

func loose_targets():
	# Eight contacts surround an open clearing. No enemy stands
	# on the one patch that can catch them all. Grid offset must not veto it.
	var picture:=Picture.new(scene()._battle,0)
	var center:=Vector2(450.,451.)
	for j in 8:
		picture.contacts.append(center+Vector2.from_angle(j*TAU/8.)*93.)
	var better:=picture.choose(95.,5)
	var count:=0
	for p in picture.contacts:
		if p.distance_to(better)<95.: count+=1
	check(count==8,"cover both edges across cell boundaries")
	picture.contacts.append_array(PackedVector2Array([Vector2(130.,850.),Vector2(130.,856.)]))
	var required:=picture.choose(95.,8)
	check(required.is_finite() and required.distance_to(center)<3.,"find eligible circle despite remote contacts")
	print("SPREAD coverage ",count,"/8  best ",better," threshold ",required)

class FullScan:
	extends Picture
	func rate(p:Vector2,r:float,minimum:int,core:float,_buckets:Dictionary={}) -> float:
		return super.rate(p,r,minimum,core)

func window_parity():
	var b:=scene()._battle
	var rng:=RandomNumberGenerator.new()
	rng.seed=36211
	var valid:=0
	for i in 12:
		var fast:=Picture.new(b,i%2)
		var slow:=FullScan.new(b,i%2)
		var size:=960. if i<6 else 5000.
		var target:=Vector2(500.,564.) if i%3 else Vector2(218.,265.)
		for j in 79+i*24:
			var p:=Vector2(rng.randf(),rng.randf())*size
			if j<14: p=target+Vector2(rng.randf()-.5,rng.randf()-.5)*110.
			fast.contacts.append(p)
			if j%5==1: fast.allies.append(Vector2(rng.randf(),rng.randf())*size)
		fast.extent=size
		slow.extent=size
		slow.contacts=fast.contacts
		slow.allies=fast.allies
		for args in [[95.,5,0.],[140.,7,0.],[110.,9,60.]]:
			var goal:=fast.choose(args[0],args[1],args[2])
			var reference:=slow.choose(args[0],args[1],args[2])
			if goal.is_finite(): valid+=1
			check(goal==reference,"local density equals full scan")
	check(valid>=20,"parity includes valid targets")
	print("WINDOW parity 36 eligible ",valid)

# Optional diagnostic. Compare identical sight pictures and the same
# proposals. FullScan changes only which contacts are visited by rate().
func density_cost():
	var b:=scene()._battle
	for n in [96,300,650,1250]:
		var rng:=RandomNumberGenerator.new()
		rng.seed=10211
		var a:=FullScan.new(b,0)
		var z:=Picture.new(b,0)
		for i in n:
			z.contacts.append(Vector2(rng.randf(),rng.randf())*5000.)
			z.allies.append(Vector2(rng.randf(),rng.randf())*5000.)
		a.contacts=z.contacts
		a.allies=z.allies
		for picture in [a,z]:
			picture.extent=5000.
			picture.friendly.clear()
			picture.hostile.clear()
		var times:=[[],[]]
		for i in 5:
			var targets:=[Vector2.INF,Vector2.INF]
			for j in 2:
				var k:=(i+j)%2
				var pic:Picture=a if k==0 else z
				var start:=Time.get_ticks_usec()
				targets[k]=pic.choose(110.,9,60.)
				times[k].append(Time.get_ticks_usec()-start)
			check(targets[0]==targets[1],"large-area result parity")
		for row in times: row.sort()
		print("DENSITY visible ",n," median us full ",times[0][2]," local ",times[1][2])

func thresholds():
	for t in 2:
		var b:=scene()._battle
		b.time=Tactical.Artillery.INITIAL+45
		var p:=WEST if t else EAST
		var foe:=1-t
		column(b,foe,p,4)
		var group:=b.groups[foe]
		var dead:=b.spawn(group,2,p)
		dead.seen=b.time
		dead.hp=0.
		var hidden:=b.spawn(group,2,p)
		hidden.seen=b.time-1
		var air:=b.spawn(group,18,p)
		air.seen=b.time
		var queued:=b.spawn(group,2,p)
		queued.seen=b.time
		queued.staging=true
		var passenger:=b.spawn(group,0,p)
		passenger.seen=b.time
		passenger.ride=weakref(group.units[0])
		check(Picture.new(b,t).contacts.size()==4 and not b.support.decide(b,t),"four contacts and ineligible extras")
		hidden.seen=b.time
		check(b.support.decide(b,t) and b.support.batteries[t].due>0,"five authorize a battery")
		var artillery:=b.support.batteries[t]
		b.time=artillery.end
		artillery.impact=artillery.due
		for u in b.living: u.seen=b.time
		b.escalation.level=2
		column(b,foe,p,1)
		check(not b.support.decide(b,t),"six insufficient for snow")
		column(b,foe,p,1)
		check(b.support.decide(b,t) and b.support.blizzards[t].due>0,"seven authorize snow")
		var snow:=b.support.blizzards[t]
		b.time=snow.end
		snow.impact=snow.due
		for u in b.living: u.seen=b.time
		b.escalation.level=1
		column(b,foe,p,1)
		check(not b.support.decide(b,t),"eight insufficient for nuclear")
		column(b,foe,p,1)
		check(b.support.decide(b,t) and b.support.nukes[t].due>0,"nine authorize nuclear")

func stand():
	for t in 2:
		var b:=scene()._battle
		b.time=80
		b.escalation.level=3
		var g:=b.groups[t]
		column(b,t,WEST,4)
		column(b,1-t,EAST,5)
		check(not Picture.new(b,t).threatened(b,t),"distant contacts only")
		var u:=g.units[0]
		Battle.Reinforcements.stage(b,g,u)
		g.last_loss=b.time
		check(g.staged==1,"wave assembled")
		var wallet:float=b.money[t]
		var before:=u.hp
		b.pilot[t]=true
		b.support.step(b)
		check(b.support.holding(t,b.time) and not b.support.holding(1-t,b.time),"AI expedites own wave")
		check(not u.staging and g.staged==0 and b.money[t]==wallet and u.hp==before,"no free units or healing")
		b.time=b.support.stand_until[t]-1
		Battle.Reinforcements.stage(b,g,u)
		check(not u.staging,"new arrivals skip assembly until expiry")
		b.time+=1
		Battle.Reinforcements.stage(b,g,u)
		check(u.staging and not b.support.can_stand(b,t),"assembly resumes during cooldown")
		b.time=b.support.available[t]
		check(b.support.can_stand(b,t),"stand cooldown")

func handoff():
	var s:=scene()
	var b:=s._battle
	b.time=Tactical.Artillery.INITIAL+90
	b.escalation.level=2
	column(b,1,EAST,7)
	b.support.step(b)
	check(b.support.blizzards[0].ready(b),"manual control does not auto-fire")
	s._apply(["pilot",true])
	b.support.step(b)
	var first:Dictionary=s._snapshot(false).defcon
	check(first.blizzards[0].due==b.time+Tactical.Blizzard.WARNING,"delegated command")
	s._apply(["pilot",false])
	s._apply(["blizzard",WEST])
	var before:=b.living[0].hp
	b.time=first.blizzards[0].due
	b.support.step(b)
	var now:Dictionary=s._snapshot(false).defcon
	check(b.living[0].hp<before and first.blizzards[0].impact<0 and now.blizzards[0].impact==b.time,"accepted strike survives handoff")
	s._apply(["stand",true])
	s._apply(["artillery",WEST])
	s._apply(["pilot",true])
	b.time+=1
	b.support.step(b)
	check(b.support.holding(0,b.time) and b.support.batteries[0].target==WEST,"manual orders survive AI takeover")
	check(not now.has("contacts") and not now.has("allies"),"no target candidates published")

func support_policy():
	for cfg in [null,{},{"weights":[1.3,.42]},{"schema":"support-2","weights":[1.3,.42]},
			{"schema":"support-1","weights":[1.2]},{"schema":"support-1","weights":[1.2,NAN]},
			{"schema":"support-1","weights":[1.2,true]},{"schema":"support-1","weights":[3.51,.99]},
			{"schema":"support-1","weights":[1.2,.399]}]:
		check(Picture.validated(cfg)==Picture.DEFAULT,"invalid support parameters fall back")
	check(Picture.load_policy("res://missing-support-test.json")==Picture.DEFAULT,"missing parameters fall back")
	var picture:=Picture.new(scene()._battle,0)
	check(picture.weights==Picture.load_policy(),"new contact picture uses loaded support policy")
	var p:=Vector2.ONE*100.
	picture.contacts=PackedVector2Array([p+Vector2(10.,0.),p,p,p,p])
	for pair in [[1.2,.4],[3.5,.99]]:
		picture.weights=Picture.validated({"schema":"support-1","weights":pair})
		picture.allies=PackedVector2Array([p])
		check(is_equal_approx(picture.rate(p,100.,5,0.),5.-pair[0]-pair[1]*100./50000.),"both parameters affect score")
		picture.allies.append(p)
		check(picture.rate(p,100.,5,0.)==-INF,"parameters cannot waive friendly-fire limits")

func _init():
	support_policy()
	unlocks()
	targets()
	loose_targets()
	window_parity()
	if "--density" in OS.get_cmdline_user_args(): density_cost()
	thresholds()
	stand()
	handoff()
	print("SUPPORT ",checks," failures ",failures)
	quit(int(failures>0))
