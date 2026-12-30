extends SceneTree
const Session=preload("res://sim/session.gd")
const B=Session.Battle
const C=B.Catalog
const Jet=B.Airspace.Jet
const Arenas=preload("res://tests/arenas.gd")
var checks:=0
var fails:=0

func check(value:bool,what:String):
	checks+=1
	if not value:
		fails+=1
		printerr("WING failed ",what)

func arena():
	var a:=Arenas.arena(43,0)
	a.grid.fill(0)
	var session:=Session.new(a)
	var b=session._battle
	b.pilot=[false,false]
	b.income=0.
	b.money=[6000.,6000.]
	b.time=1
	return session

func flights():
	var s=arena()
	var b=s._battle
	var a=b.air
	s._apply(["air_buy",C.FIGHTER,1])
	s._apply(["air_assign",0,C.CAP,-1])
	var f=a.flights[0]
	var old:int=b.money[0]
	check(C.FORMATION==4 and f.aircraft.size()==4 and old==5480,"four real aircraft at unchanged per-airframe price")
	b.step()
	check(a.stats[0].launched==1 and f.departures.size()==3,"first launch")
	while not f.departures.is_empty() and b.time<20: b.step()
	var ids:=[]
	var pos:=[]
	for plane in f.aircraft:
		check(plane.active and not ids.has(plane.id) and not pos.has(plane.pos),"unique formation seats")
		ids.append(plane.id)
		pos.append(plane.pos)
		a.lose(b,plane)
	check(f.alive()==0 and f.task==C.CAP,"mission persists")
	var price:=C.spare(f.aircraft[0].model)
	for i in 18: b.step()
	check(f.alive()==0 and b.money[0]==old,"delivery delay")
	s._apply(["air_auto",0])
	for i in 35: b.step()
	check(f.alive()==0 and b.money[0]==old,"toggle disables refill")
	s._apply(["air_auto",0])
	b.money[0]=price-1.
	for i in 25: b.step()
	check(f.alive()==0 and a.stats[0].refill_paid==0,"no debt")
	b.money[0]=old
	for i in 85: b.step()
	check(f.alive()==4 and not f.prepared() and f.launches==1 and old-b.money[0]==4*price and f.replaced==4,"paid replacements in workshop")
	check(a.stats[0].spent==520+price*4 and a.stats[0].refill_paid==price*4,"full ledger")
	for i in 285: b.step()
	check(f.launches>=2 and f.task==C.CAP and a.crews[0].size()==1 and not b.pilot[0],"manual flight automatically redeploys")
	var before=f.replaced
	s._apply(["air_replace",0])
	check(f.replaced==before,"no phantom replacement")
	b.money[0]=9999.
	var new_id=a.buy(b,0,C.FIGHTER)
	var h=a.flights[new_id]
	a.assign(b,0,h.id,C.CAP,-1)
	for crew in [f,h]:
		for p in crew.aircraft:
			if not p.active: p.refill()
		if not crew.aircraft[0].active: a.launch(b,crew)
		a.lose(b,crew.aircraft[0])
		crew.replace_at=b.time
	s._apply(["air_priority",h.id,2])
	b.money[0]=price
	b.time+=5-b.time%5
	a.replenish(b)
	check(h.alive()==4 and f.alive()==3 and b.money[0]==0.,"air priority first")
	var snapshot=s._snapshot(false)
	check(snapshot.air.crews[1].priority==2 and snapshot.air.crews[0].aircraft.size()==4 and snapshot.air.crews[1].filled==1,"thread snapshot")

func anti_air():
	for id in [0,6,7]:
		for era in 3:
			var s=arena()
			var b=s._battle
			var g=b.groups[0]
			g.size=1
			var u=b.spawn(g,b.Eras.sku(id,era),Vector2(100,100))
			var man:int=u.people.health.size()-1
			check(u.has_launcher() and u.man_rounds==1,"one tube, active operator")
			check(s._snapshot(false).groups[0].aa_ready==1,"HUD counts a loaded operator")
			g.retreat=true
			b.air.collect(b)
			check(s._snapshot(false).groups[0].aa_ready==0 and b.air.shoulders[0].is_empty(),"HUD and sensor share retreat rules")
			g.retreat=false
			u.house_goal=1
			b.air.collect(b)
			check(s._snapshot(false).groups[0].aa_ready==0 and b.air.shoulders[0].is_empty(),"moving to shelter")
			u.house_goal=-1
			var old_at:int=u.at_rounds
			var enemy=b.spawn(b.groups[1],C.HIND,Vector2(169,100))
			enemy.altitude=66.
			enemy.old_alt=66.
			enemy.seen=-1
			b.air.enemies[0].append(enemy)
			for tick in 12:
				b.time+=1
				b.air.combat.shoulder_fire(b,b.air,u)
			check(u.man_rounds==1 and u.air_lock==0,"no acquisition outside visual contact")
			enemy.seen=500
			enemy.altitude=4000.
			for tick in 12:
				b.time+=1
				b.air.combat.shoulder_fire(b,b.air,u)
			check(u.man_rounds==1,"ceiling excludes high patrol")
			enemy.altitude=66.
			var hp:float=u.people.health[man]
			u.people.health[man]=0.
			b.air.collect(b)
			check(not u.has_launcher() and b.air.shoulders[0].is_empty(),"dead gunner")
			u.people.health[man]=hp
			b.air.collect(b)
			for tick in 16:
				b.time+=1
				b.air.combat.step(b,b.air)
				if u.man_rounds==0: break
			check(u.man_rounds==0 and u.at_rounds==old_at and b.air.stats[0].manpads==1,"independent low-altitude AA "+str([id,era]))
			check(b.air.combat.rounds.size()==1 and b.air.combat.rounds[0].portable and b.air.combat.rounds[0].origin.x==u.people.pos[man].x,"round launched from specific rifleman")
			for tick in 12:
				b.time+=1
				b.air.combat.step(b,b.air)
			check(b.air.stats[0].manpads==1 and b.air.combat.rounds.is_empty(),"single expenditure, guided flight and resolution")
			var t=b.spawn(g,5,Vector2(100,120))
			u.progress=1
			var stock:float=t.cargo
			b.rotation.service(b,g,u,t)
			check(u.man_rounds==1 and u.at_rounds==old_at and t.cargo==stock-B.Ballistics.AT_SUPPLY,"reload costs real truck stock")

func _init():
	flights()
	anti_air()
	print("WING checks ",checks," failures ",fails)
	quit(int(fails>0))
