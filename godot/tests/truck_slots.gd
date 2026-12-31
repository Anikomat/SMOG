extends SceneTree
## Off-map vehicles keep their inventory and both formation slots. They
## cannot appear in the previous observation grid or count as survivors.
const Battle=preload("res://sim/battle.gd")
var errors:=0
var checks:=0

func check(ok:bool,description:String):
	checks+=1
	if ok: return
	errors+=1
	printerr("FAIL ",description)

func _init():
	var b:=Battle.new(9876,Battle.Maps.load_map(Battle.Maps.folder("freight"),true,false))
	b.pilot=[false,false]
	b.time=1
	var g:=b.groups[0]
	g.roster=[5,2,5,5]
	g.size=g.roster.size()
	var t:=b.spawn(g,5,Vector2(3,56))
	var other:=b.spawn(b.groups[1],2,Vector2(100,100))
	var tank:=b.spawn(g,2,Vector2(160,100))
	var second:=b.spawn(g,5,Vector2(3,86))
	t.hp-=1.
	t.cargo=12.
	t.delivered=7.
	t.seen=b.time
	t.locked=weakref(other)
	t.route=PackedVector2Array([tank.pos])
	t.moving=true
	t.shunt_left=4.
	t.drive_yaw=.7
	var before:=[t.hp,t.cargo,t.delivered,t.people.alive,t.slot,t.roster_slot,b.money.duplicate(),b.seq]
	var exit:=t.pos
	b.weapons.prepare(b)
	b.weapons.add_contact(t)
	b.weapons.add_contact(other)
	b.rotation.trucks[t.id]=t
	b.park_truck(g,t)
	b.park_truck(g,t)
	check(g.parked.size()==1 and not b.living.has(t) and not g.units.has(t),"one parked object")
	check(t.pos==exit and t.seen<0 and t.locked==null and not b.rotation.trucks.has(t.id),"contact and station retired")
	check(b.weapons.active.size()==1 and b.weapons.active[0].has(other),"keep unrelated contacts")
	check(not b.traffic.friendly_at(b,0,exit,1.),"no collision body")
	check(g.open_slot(5)==3 and g.open_slot(5,true)==3,"both slots remain reserved")
	check(g.strength_slots()==PackedByteArray([2,2,2,0]) and g.joined_ratio()==.75,"joined credit kept")
	b.park_truck(g,second)
	var p:=Vector2(3,120)
	b.recall_truck(g,second,second.pos)
	b.recall_truck(g,t,p)
	b.recall_truck(g,t,exit)
	check(g.units==[t,tank,second] and b.living==[t,other,tank,second],"reverse recall preserves spawn order")
	check(t.pos==p and t.prev==p and t.before==p and t.turn_from==t.heading and t.turn_before==t.heading,"no interpolated crossing")
	check(t.route.is_empty() and not t.moving and t.shunt_left==0. and is_inf(t.drive_yaw),"no stale driving state")
	check([t.hp,t.cargo,t.delivered,t.people.alive,t.slot,t.roster_slot,b.money.duplicate(),b.seq]==before,"same vehicle and inventory without a new purchase")
	b.park_truck(g,t)
	b.park_truck(g,second)
	tank.hp=0.
	b.recover()
	check(g.units.is_empty() and g.center==g.entry and g.capture_position()==Vector2.INF,"empty field has no marker")
	check(b.Deathmatch.survivors(b,0).groups==0 and not b.living.has(t),"depot is off map")
	check(g.vacancies.size()==1 and g.vacancies[0].sku==2 and g.arrivals.is_empty(),"only a real casualty needs replacement")
	b.time=25
	b.reinforcements.purchase(b)
	check(g.arrivals.size()==1 and g.arrivals[0].sku==2 and g.parked.size()==2,"buy only the lost tank")
	print("TRUCK SLOTS checks ",checks," failures ",errors)
	quit(int(errors>0))
