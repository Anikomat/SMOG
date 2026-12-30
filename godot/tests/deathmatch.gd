extends SceneTree
## Final flag, persistent ground roster, in-flight commitments and tiebreaks.
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const DM=Battle.Deathmatch
const A:=Vector2(320,390)
const B:=Vector2(690,390)
var checks:=0
var errors:=0

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	errors+=1
	printerr("FAIL ",label)

func arena() -> Session:
	var cells:=PackedByteArray()
	cells.resize(128*128)
	var s:=Session.new({"seed":1591,"extent":1024,"grid":cells,"elevation":[],
		"entries":[[[10,140],[10,512],[10,886]],[[1014,140],[1014,512],[1014,886]]],
		"points":[[A.x,A.y,0],[B.x,B.y,1]]})
	var b:=s._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.money=[10000.,10000.]
	b.escalation.level=1
	return s

func unit(b:Battle,t:int,sku:int,p:Vector2):
	var g=b.groups[t]
	g.size+=1
	g.roster.append(sku)
	g.feed=false
	return b.spawn(g,sku,p)

func repeated():
	var s:=arena()
	var b:=s._battle
	var n=b.strike
	var z=b.support.nukes[1]
	unit(b,0,2,Vector2(80,900))
	unit(b,1,2,Vector2(915,900))
	b.scores=[56,902]
	s._apply(["nuclear",B])
	check(n.launches==1 and n.available==n.COOLDOWN and z.ready(b),"independent launch")
	for i in n.WARNING: b.step()
	check(n.disabled=="B" and b.point_masks[0] and not b.point_masks[1],"first point cratered")
	check(not b.deathmatch and b.winner<0 and b.income>0.,"one flag still scores")
	while b.time<n.COOLDOWN-1 and b.winner<0: b.step()
	check(not n.request(b,A) and n.launches==1,"cooldown is exclusive before tick")
	b.step()
	check(n.ready(b) and n.request(b,A) and n.launches==2 and n.disabled=="" and n.impact<0,"reload on tick")
	check(not n.request(b,B) and n.target==A,"cannot retarget")
	for i in n.WARNING-1: b.step()
	check(not b.deathmatch and b.winner==-1,"last flag still present in flight")
	b.step()
	var f:=s._snapshot(true)
	check(b.deathmatch and b.deathmatch_at==n.COOLDOWN+n.WARNING and b.winner==-1,"last point enters sudden death")
	check(f.deathmatch and f.deathmatch_at==b.time and f.income==0. and f.point_masks.count(0)==2,"state projected")
	check(f.survivors.fighting==1 and f.survivors.counts[2]==1 and f.survivors.groups==1,"friendly survivors only")
	check(n.disabled=="A" and b.map.craters.size()==2 and f.defcon.nukes[0].launches==2,"both impacts retained")
	check(not n.ready(b) and not z.ready(b) and not z.request(b,A),"both launchers stop")
	var cash=b.money.duplicate()
	var scores=b.scores.duplicate()
	b.time=Battle.Maps.TIME_LIMIT
	for i in 30: b.step()
	check(b.winner<0 and scores==b.scores and cash==b.money,"no score, clock win or income")
	check(not n.ready(b) and b.support.request(b,0,"artillery",B),"no new nuke after cooldown, other support remains")
	b.living[1].hp=0.
	b.step()
	check(b.winner==0 and b.scores[0]<b.scores[1],"last combat force wins despite deficit")

func logistics():
	var s:=arena()
	var b:=s._battle
	b.time=25
	var tanks:=[]
	var infantry:=[]
	for team in 2:
		var g=b.groups[team]
		var p:=Vector2(105+800*team,736)
		b.front.linked[team].fill(1)
		tanks.append(unit(b,team,2,p))
		infantry.append(unit(b,team,0,p+Vector2(0,28)))
		unit(b,team,1,p+Vector2(0,56)).hp=0.
		g.replenish=true
	b.recover()
	b.reinforcements.purchase(b)
	for team in 2:
		var g=b.groups[team]
		check(g.arrivals.size()==1 and g.arrivals[0].replacement and g.arrivals[0].paid>0,"paid loss")
		check(b.buy(g,[0,2,2]) and b.money[team]<10000.,"fresh queue")
		Battle.Reinforcements.stage(b,g,tanks[team])
		check(g.staged==1 and tanks[team].staging,"survivor at gate")
	b.disable_point(0)
	check(not b.deathmatch and b.groups[0].arrivals.size()==4,"one surviving point does not cancel")
	b.disable_point(1)
	b.disable_point(1)
	for team in 2:
		var g=b.groups[team]
		check(g.arrivals.is_empty() and g.size==3 and g.roster.size()==3 and g.vacancies.size()==1,"undelivered orders reversed")
		check(g.vacancies[0].index==2 and g.vacancies[0].paid==0 and g.vacancies[0].replacement,"vacancy restored")
		check(not g.replenish and not g.gathering and not g.staged and not tanks[team].staging,"released survivors")
		check(b.money[team]==10000. and b.replacements_paid[team]==0 and b.land_paid[team]==0 and g.spent==0,"refund once")
		check(not b.buy(g,[1]) and b.spawn(g,1,g.entry)==null,"direct procurement blocked")
		check(Battle.Reinforcements.debt(b,g)==0,"no projected debt")
		g.replenish=true # stale in-flight state cannot bypass the simulation guard
		b.reinforcements.purchase(b)
		b.reinforcements.admit_wave(b,g)
		check(g.arrivals.is_empty() and g.units.size()==2,"no automatic order")
		var foot=infantry[team]
		foot.people.health[0]=0.
		foot.people.alive-=1
		foot.hp-=foot.people.max_hp
		var alive:int=foot.people.alive
		foot.people.replace_one(b,foot)
		var tank=tanks[team]
		tank.hp*=.38
		for u in [tank,foot]:
			var hp:float=u.hp
			u.ammo=1.
			for tick in 3: b.rotation.service(b,g,u,null)
			check(u.hp==hp and u.ammo>1.,"ammo without repair")
		check(foot.people.alive==alive and b.money[team]==10000.,"no crew replacement")
		g.replenish=false
	var count:=b.groups.size()
	for cmd in [["fresh",[1],0,"reserve"],["new",1],["buy",0,[1]],["replenish",0,true],["rate",3.],["priority",[0],2],["gate",0,2]]:
		s._apply(cmd)
	check(b.groups.size()==count and not b.groups[0].replenish and b.groups[0].arrivals.is_empty(),"stale player commands rejected")
	check(b.income==0. and b.groups[0].priority==1 and b.money==[10000.,10000.],"no economic changes")
	b.pilot=[true,true]
	var ids:=b.seq
	for i in 26: b.step()
	check(b.seq==ids and b.groups.size()==count and b.money==[10000.,10000.],"neither AI buys or spawns")

func committed():
	var s:=arena()
	var b:=s._battle
	b.disable_point(0)
	var p:=B+Vector2(53,0)
	# Isolate the two impacts from ordinary fire. Both teams aim inside
	# the last circle, but only the offset blast reaches blue's tank.
	var blue=unit(b,0,2,B+Vector2(96,0))
	var red=unit(b,1,2,B)
	blue.cooldown.fill(100.)
	red.cooldown.fill(100.)
	var truck=unit(b,1,5,Vector2(1000,880))
	check(b.strike.request(b,B),"attack last flag")
	for i in 5: b.step()
	check(b.support.request(b,1,"nuclear",p),"counterstrike in flight")
	for i in b.strike.WARNING-5: b.step()
	check(truck.hp>0 and red.hp<=0 and blue.hp>0,"first impact spares logistics and the offset tank")
	check(b.deathmatch and b.winner==-1 and b.living.size()==2 and not b.support.nukes[1].ready(b),"pending counterstrike delays result")
	for i in 5: b.step()
	check(b.winner==2 and b.living.size()==1 and b.living[0].model.k==5 and b.map.craters.size()==2,"both sides wiped, logistics cannot win")

func search():
	var s:=arena()
	var b:=s._battle
	var blue=unit(b,0,2,Vector2(43,805))
	var red=unit(b,1,2,Vector2(980,810))
	blue.seen=-1
	red.seen=-1
	var start:float=blue.pos.distance_to(red.pos)
	for g in b.groups: g.center=g.units[0].pos
	b.pilot=[true,true]
	b.disable_point(0)
	b.disable_point(1)
	b.step()
	check(b.groups[0].mode==b.ADVANCE and b.groups[1].mode==b.ADVANCE,"both pilots switch to search")
	for g in b.groups:
		check(g.line.size()==2 and g.line[0].lerp(g.line[1],.5).distance_to(B)<2.,"search starts at public rendezvous")
	var nearest:=start
	for i in 1200:
		b.step()
		nearest=minf(nearest,blue.pos.distance_to(red.pos))
		if b.winner>=0: break
	print("SEARCH start ",start," nearest ",nearest," shots ",blue.last_shot," / ",red.last_shot," winner ",b.winner," time ",b.time)
	check(nearest<start*.75 and (blue.last_shot>0 or red.last_shot>0),"hidden survivors close and fight")
	check(b.winner>=0,"AI ends deathmatch")

func air_defence_duel():
	# Neither SAM has a ground weapon. With no resupply path the pilots
	# must still be able to finish a duel using their remaining support.
	var s:=arena()
	var b:=s._battle
	var blue=unit(b,0,20,Vector2(313,492))
	var red=unit(b,1,20,Vector2(757,508))
	b.pilot=[true,true]
	for g in b.groups: g.center=g.units[0].pos
	b.disable_point(0)
	b.disable_point(1)
	var visible:=0
	for i in 4800:
		b.step()
		if b.time==b.support.DUEL_DELAY-1:
			for side in 2:
				check(b.support.batteries[side].due<0 and b.support.blizzards[side].due<0,"density threshold during early duel")
		if red.seen>=b.time or blue.seen>=b.time: visible+=1
		if b.winner>=0: break
	print("SAM DUEL visible ",visible," positions ",blue.pos," / ",red.pos," health ",blue.hp," / ",red.hp," winner ",b.winner," time ",b.time)
	check(b.winner>=0,"no stalemate for air-defence survivors")

func _init():
	repeated()
	logistics()
	committed()
	search()
	air_defence_duel()
	print("DEATHMATCH checks ",checks," errors ",errors)
	quit(int(errors>0))
