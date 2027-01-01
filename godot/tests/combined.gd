extends SceneTree
const Battle=preload("res://sim/battle.gd")
var failures:=0
var checks:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func arena(house:=true,ridge:=false) -> Battle:
	var grid:=PackedByteArray()
	grid.resize(900)
	var h:=PackedInt32Array()
	h.resize(900)
	if ridge:
		for y in range(4,26): h[15+y*30]=14
	var props:=[{"kind":"house","id":"home","at":[120,120],"size":[12,10,7],"variant":9}] if house else []
	var b:=Battle.new(32,{"extent":240,"grid":grid,"elevation":h,"environment":{"objects":props,"climate":"temperate","spread":false},"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],"points":[[120,120,-1]]})
	b.pilot=[false,false]
	b.map.budget=30
	return b

func spawn(b:Battle,side:int,m:int,p:Vector2):
	var g=b.groups[side]
	g.size+=1
	g.roster.append(m)
	return b.spawn(g,m,p)

func funds():
	var b:=arena()
	expect(b.set_starting_cash(1260)==1260 and b.money==[1260.,1260.],"same grant for both sides")
	b.buy(b.groups[0],[0,2,1])
	var spent:=1260.-float(b.money[0])
	expect(spent>0.,"pregame purchase")
	b.set_starting_cash(0)
	expect(b.money[0]>=0 and b.money[1]-b.money[0]==spent,"respect commitments")
	b.set_starting_cash(1260)
	expect(b.money[0]==1260.-spent,"no free refund")
	b.time=1
	expect(b.set_starting_cash(6000)==1260,"locked at start")

func geometry():
	var b:=arena()
	var a:=Vector2(84,120)
	var c:=Vector2(164,120)
	expect(not b.map.traversable(a,c),"continuous wall collision")
	for swim in [false,true]:
		var route:=b.map.route(a,c,swim,1.05)
		var p:=a
		var clear:=route.size()>=2
		for q in route:
			if not b.map.passable(p,q,swim,1.05): clear=false
			p=q
		expect(clear and p==c,"hex route detours around a house including amphibious units")
	var u=spawn(b,0,0,Vector2(120,120))
	expect(b.map.structures.first(u.pos,u.pos,u.clearance).y<0,"no spawning inside wall")
	b.environment.damage(0,999.,false)
	expect(b.map.traversable(a,c),"rubble opens passage")
	b.environment.restore(0)
	expect(not b.map.traversable(a,c),"repair closes passage")
	var hill:=arena(false,true)
	expect(not hill.map.passable(a,c,true) and not hill.map.passable(a,c,false),"cliff blocks movement")
	var path:=hill.map.route(a,c,false)
	expect(not path.is_empty() and path[-1]==c,"hex path around cliff")

func garrisons():
	var b:=arena()
	var u=spawn(b,0,0,Vector2(106,120))
	var v=spawn(b,0,0,Vector2(105,124))
	var hull=spawn(b,0,2,Vector2(135,120))
	var g=b.groups[0]
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(120,120)]))
	for n in 74:
		b.step()
		if u.garrison>=0: break
	expect(u.garrison==0 and v.garrison<0 and hull.garrison<0,"one infantry squad per house")
	expect(u.pos==Vector2(120,120) and b.quarters.entries[0]==1,"squad arrived inside house")
	var incoming:={"kind":"cannon","indirect":false,"damage":3.,"vs":[1.,1.,1.,1.,1.,1.]}
	var hp:float=u.hp
	b.weapons.damage(b,u,incoming,null,u.pos,1.,0)
	expect(u.hp<hp and u.hp>hp-1.,"wall mitigates tank cannon")
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(25,33)]))
	b.step()
	expect(u.garrison<0 and not b.map.structures.boxes[0].has_point(u.pos),"new orders exit via door")
	var c:=arena()
	var crew=spawn(c,0,7,Vector2(110,120))
	for n in 62: c.step()
	expect(crew.garrison==0,"idle AT section takes shelter")
	var old:float=crew.hp
	c.environment.damage(0,1000.,false)
	c.step()
	expect(crew.garrison<0 and crew.hp<old and crew.hp>0 and c.quarters.claims.is_empty(),"evacuate survivors from collapse")

func gun_lanes():
	var a:=Vector2(80,120)
	var e:=Vector2(170,120)
	for b in [arena(),arena(false,true)]:
		var u=spawn(b,0,2,a)
		var v=spawn(b,1,2,e)
		u.gun_yaw=0.
		var mag:float=u.ammo
		expect(not b.weapons.shoot(b,u,v,0) and u.ammo==mag,"ridge or building blocks direct fire without cost")
		expect(b.weapons.Geometry.arc_clear(b,u,e),"lofted fire crosses normal roof or ridge")
	var c:=arena(false)
	var u=spawn(c,0,2,a)
	var v=spawn(c,1,2,e)
	var friend=spawn(c,0,1,Vector2(135,120))
	u.gun_yaw=0.
	var mag:float=u.ammo
	expect(not c.weapons.shoot(c,u,v,0) and c.discipline.withheld[0]>0 and u.ammo==mag,"friendly obstructs gun line")
	friend.pos.y+=8.
	c.traffic.rebuild(c)
	expect(c.weapons.shoot(c,u,v,0) and u.ammo<mag,"clear lane releases gun")
	expect(not c.weapons.Geometry.within_arc(u,u.model.weapons[0],3.,-10.),"turret depression blocked")
	expect(not c.weapons.Geometry.within_arc(u,u.model.weapons[0],3.,11.),"turret elevation blocked")
	var rifle=spawn(c,0,0,a+Vector2.UP*20.)
	rifle.people.pos[1]=Vector2(120,100)
	c.traffic.rebuild(c)
	var pt:Vector2=c.traffic.intercept(c,rifle,v,0,Vector2(80,100),Vector2(170,100),1.5,1.5,true)
	expect(pt.y>=0 and c.traffic.owners[int(pt.y)]==rifle,"another soldier in the same squad counts")
	var d:=arena()
	var crew=spawn(d,0,7,Vector2(110,120))
	for n in 72: d.step()
	var tank=spawn(d,1,2,Vector2(184,120))
	var charges:int=crew.at_rounds
	tank.cooldown.fill(500.)
	for n in 60:
		tank.seen=d.time+4
		d.step()
		if crew.at_rounds<charges: break
	expect(crew.garrison==0 and crew.at_rounds<charges,"garrison uses real AT ammunition through its windows")
	var p:=arena(false)
	var car=spawn(p,0,2,Vector2(90,90))
	var infantry=spawn(p,0,0,Vector2(95,93))
	car.prev=Vector2(87,90)
	infantry.people.pos[0]=Vector2(90,90)
	infantry.people.prev[0]=Vector2(90,90)
	p.traffic.contacts(p)
	expect(p.discipline.run_over[0]>0 and car.group==0 and p.groups[0].tk_cost>0. and p.groups[0].damage_dealt==0.,"run-over counts as friendly loss")
	var r:=arena(false)
	var hull=spawn(r,0,2,Vector2(86,99))
	var other=spawn(r,1,1,Vector2(87,99))
	hull.prev=Vector2(83,99)
	r.traffic.contacts(r)
	expect(hull.hp<hull.model.hp and other.hp<other.model.hp and r.discipline.crashes[0]==1 and r.discipline.cost[0]==0.,"vehicle collision damages both")
	var old:float=other.hp
	r.traffic.contacts(r)
	expect(other.hp==old,"no repeated damage while touching")

func rides():
	for id in [1,8,9]:
		var b:=arena(false)
		var u=spawn(b,0,0,Vector2(32,106))
		var v=spawn(b,0,id,Vector2(29,120))
		var g=b.groups[0]
		var ammo:int=u.at_rounds
		b.issue(g,b.MOVE,PackedVector2Array([Vector2(210,120)]))
		var mounted:=false
		for tick in 230:
			b.step()
			if u.embarked():
				if not mounted:
					expect(b.time>1 and v.rider.get_ref()==u and u.pos==v.pos,"real pickup, mutual links")
					var ss=preload("res://sim/session.gd").new()
					ss._battle=b
					ss.data=b.data
					var frame:=ss._snapshot(false)
					expect(frame.groups[0].mounted==1 and frame.groups[0].people==u.people.alive+v.people.alive and not frame.squads.has(u.id) and frame.passengers.has(v.id),"roster counts seated troops without drawing them")
				mounted=true
				if id==8:
					v.hp=0.
					b.recover()
					break
				if id==9 and v.pos.x>85.:
					v.contact_until=b.time+8
			elif mounted: break
		expect(mounted and b.transport.pickups[0]==1 and not u.ride and not v.rider,"load and unload "+str(id))
		expect(u.at_rounds==ammo and u.hp>0. and b.transport.drops[0]==1,"survivor and equipment preserved")
		if id==1: expect(u.pos.x>157. and u.pos.x<215.,"drop near the destination")
		if id==8: expect(u.hp<u.model.hp and b.transport.rescues[0]==1,"damaged emergency dismount")
		if id==9: expect(u.pos.x>70. and u.pos.x<125.,"dismount on contact")
	var c:=arena(false)
	var foot=spawn(c,0,6,Vector2(42,121))
	spawn(c,0,2,Vector2(46,121))
	spawn(c,0,5,Vector2(49,121))
	c.issue(c.groups[0],c.MOVE,PackedVector2Array([Vector2(186,120)]))
	for n in 21: c.step()
	expect(not foot.ride and c.transport.pickups[0]==0,"tank and logistics vehicles do not carry infantry")

func blocked_transport():
	# A dense district on the regular map. A formation slot in the
	# next block is inaccessible to a BMP, but infantry can cross on foot.
	var b:=Battle.new(332)
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var g=b.groups[1]
	var mark:=Vector2(1561.04,1542.55)
	var house:=b.quarters.destination(b,mark)
	expect(house>=0,"town destination")
	if house<0: return
	var target:Vector2=b.environment.props.pos[house]
	var squad=spawn(b,1,7,Vector2(1472.78,1608.206))
	var car=spawn(b,1,9,Vector2(1468.101,1606.442))
	b.issue(g,b.MOVE,PackedVector2Array([target]))
	var initial:Vector2=car.goals[-1]
	for tick in 940:
		b.step()
		if squad.garrison>=0: break
	expect(b.transport.pickups[1]==1 and b.transport.drops[1]==1,"one vehicle journey in a town")
	expect(car.goals[-1]!=initial and car.pos.distance_to(target)<44.,"reachable alternate drop point")
	expect(squad.garrison==house and g.line[-1]==target,"alternate staging preserves the assigned house")
	# A vehicle with a valid route but no room to manoeuvre must also
	# release its passengers. The same car cannot immediately collect them.
	var c:=arena(false)
	var walkers=spawn(c,0,0,Vector2(24,108))
	var stuck=spawn(c,0,1,Vector2(21,110))
	var order=c.groups[0]
	c.issue(order,c.MOVE,PackedVector2Array([Vector2(218,116)]))
	for tick in 72:
		c.step()
		if walkers.embarked(): break
	expect(walkers.embarked(),"board before breakdown")
	stuck.crash_until=c.time+350
	var origin:Vector2=stuck.pos
	for tick in 310: c.step()
	expect(not walkers.ride and not stuck.rider and c.transport.pickups[0]==1,"leave immobilized transport without a reboarding loop")
	expect(walkers.pos.x>origin.x+17. and stuck.pos==origin,"walk the remaining route independently")

func field_orders():
	var b:=arena()
	var g=b.groups[0]
	for j in 7: spawn(b,0,2,Vector2(40.,25.+j*27.))
	var squad=spawn(b,0,7,Vector2(32,113))
	var target:=Vector2(120,120)
	b.issue_many([g.id],b.MOVE,PackedVector2Array([target]))
	expect(g.shelter_squad==squad.id and squad.goals[0].distance_to(target)<8.,"nearest foot squad gets the door despite a late formation slot")
	for n in 960:
		b.step()
		if squad.garrison>=0: break
	expect(squad.garrison==0 and b.quarters.entries[0]==1,"walk to exact house")
	b.issue(g,b.HOLD,PackedVector2Array([target]))
	b.step()
	expect(squad.garrison==0,"hold stays indoors")
	b.issue(g,b.COLUMN,PackedVector2Array([Vector2(150,152),Vector2(195,190)]))
	b.step()
	expect(squad.garrison<0 and g.shelter_id<0,"march leaves the previous house")
	var r:=arena()
	var fresh=r.groups[0]
	r.issue(fresh,r.MOVE,PackedVector2Array([target]))
	var arriving=spawn(r,0,0,Vector2(92,117))
	expect(fresh.shelter_squad==arriving.id,"deploy after order")
	for n in 300: r.step()
	expect(arriving.garrison==0,"reinforcements also enter")
	var p:=arena(false)
	var car=spawn(p,0,2,Vector2(65,120))
	var foot=spawn(p,0,0,Vector2(68,120))
	foot.people.pos.fill(foot.pos)
	foot.people.prev.fill(foot.pos)
	p.traffic.rebuild(p)
	var cap:=p.traffic.safe_speed(car,Vector2(95,120),8.,p.DT)
	expect(cap<=2.75,"driver anticipates crossing infantry")
	car.heading=PI*.5
	expect(p.traffic.safe_speed(car,Vector2(65,156),8.,p.DT)==8.,"crossing uses the direction of travel")
	foot.team=1
	car.heading=0.
	expect(p.traffic.safe_speed(car,Vector2(95,120),8.,p.DT)==8.,"no invisible enemy detection from traffic")

func air_contact():
	var b:=arena(false)
	var heli=spawn(b,0,18,Vector2(43,33))
	b.issue(b.groups[0],b.MOVE,PackedVector2Array([Vector2(206,41)]))
	var max_slip:=0.
	var max_rate:=0.
	var turns:=0
	for j in 155:
		if j==23: b.issue(b.groups[0],b.MOVE,PackedVector2Array([Vector2(114,191)]))
		if j==66: b.issue(b.groups[0],b.MOVE,PackedVector2Array([Vector2(52,182)]))
		var old:float=heli.heading
		b.step()
		var turn:=angle_difference(old,heli.heading)
		if absf(turn)>.01: turns+=1
		max_rate=maxf(max_rate,absf(turn)/b.DT)
		var step:Vector2=heli.pos-heli.prev
		if step.length()>.21:
			max_slip=maxf(max_slip,absf(angle_difference(step.angle(),old+turn*.5)))
	expect(turns>=10 and max_rate<.92 and max_slip<.061,"helicopter nose leads movement through turns")
	expect(heli.pos.distance_to(heli.goals[-1])<3. and heli.velocity.length()<.03,"helicopter stops without sideways slide")
	var c:=arena(false)
	var firing=spawn(c,0,1,Vector2(96,120))
	var target=spawn(c,1,18,Vector2(143,120))
	target.cooldown.fill(300.)
	firing.cooldown.fill(0.)
	var seen:=false
	var shot:=false
	for j in 52:
		c.step()
		if target.seen>=c.time: seen=true
		for tracer in c.weapons.shots:
			if tracer[3]==0 and tracer[2]=="auto": shot=true
		if shot: break
	expect(seen and shot,"IFV acquires and shoots a low helicopter without manual target")
	var model=c.data.units[2]
	expect(not c.weapons.Geometry.air_capable(model.weapons[0]),"tank cannon does not acquire airborne targets")
	var s:=preload("res://sim/session.gd").new()
	var game=s._battle
	var enemy=spawn(game,1,2,Vector2(180,120))
	var flight=game.air.flights[game.air.buy(game,1,0)]
	var aircraft=flight.aircraft[0]
	aircraft.active=true
	aircraft.pos=Vector2(540,400)
	aircraft.seen=17
	enemy.seen=17
	var last_air:Vector2=aircraft.pos
	var last_land:Vector2=enemy.pos
	var shooter=spawn(game,0,1,Vector2(96,120))
	var launcher=spawn(game,0,0,Vector2(112,125))
	shooter.sight_id=enemy.id
	shooter.sight_slot=0
	launcher.air_target=aircraft.id
	launcher.man_hold=24
	for tick in [17,18,22,23,24]:
		game.time=tick
		shooter.sight_tick=tick
		if tick>17:
			enemy.pos.x+=20.
			aircraft.pos.y+=40.
			aircraft.altitude+=212.
		var snapshot=s._snapshot(false)
		expect(snapshot.tracks.size()==(2 if tick==17 else 0),"target lines require live eyes "+str(tick))
		if tick>17 and tick<=23:
			var idx:int=snapshot.squads.find(enemy.id)
			expect(idx>=0 and snapshot.lingering.has(enemy.id) and snapshot.pos[idx]==last_land and snapshot.prev[idx]==last_land and snapshot.sight[idx]==0,"freeze ground report")
			expect(snapshot.air.planes.is_empty() and snapshot.air.echoes.size()==1,"no live radar after loss")
			var stale=snapshot.air.echoes[0]
			expect(stale.lingering and stale.pos==last_air and stale.prev==last_air and stale.tick==17,"freeze last silhouette")
		var shapes=preload("res://view/air_display.gd").silhouettes(snapshot.air)
		expect(snapshot.squads.has(enemy.id)==(tick<=23) and shapes.size()==int(tick<=23),"ground and aircraft grace "+str(tick))
		expect(snapshot.air.planes.size()==int(tick==17),"enemy displayed on radar only while visible")
		if tick>17: expect(enemy.seen<game.time and aircraft.seen<game.time,"no extra targeting time")
	enemy.seen=25
	game.time=27
	expect(s._snapshot(false).squads.has(enemy.id),"a new sighting refreshes grace")

func inspection():
	var probe=preload("res://view/sight_probe.gd")
	var b:=arena()
	var x:=Vector2(48,120)
	var e:=Vector2(172,120)
	var tank=spawn(b,0,2,x)
	var wing=spawn(b,0,1,Vector2(75,120))
	var f:={"squads":[tank.id,wing.id],"members":[-1,-1],"equipment":[16,8],"pos":[x,wing.pos],"prev":[x,wing.pos],
		"groups":[{"first":0,"end":2,"team":0}],"special":{},"indoor":{}}
	var ctx:Dictionary=probe.context(b.map,f,0,tank.model,e)
	var gun:Dictionary=tank.model.weapons[0]
	expect(probe.line_state(b.map,x,e,124.,gun,ctx)==probe.Lane.BLOCKED,"ruler accounts for buildings")
	var known:=Battle.Terrain.new({"extent":b.map.extent,"source_extent":b.map.source_extent,"display_source":b.map})
	known.structures.copy_layout(b.map.structures)
	b.environment.damage(0,1000.,false)
	expect(probe.line_state(b.map,x,e,124.,gun,ctx)==probe.Lane.FRIEND,"ruler reports exposed friendly")
	expect(probe.line_state(known,x,e,124.,gun,ctx)==probe.Lane.BLOCKED,"no offscreen structure knowledge")
	known.structures.set_closed(0,false)
	expect(probe.line_state(known,x,e,124.,gun,ctx)==probe.Lane.FRIEND,"visible destruction opens the lane")
	ctx.bodies.clear()
	expect(probe.line_state(known,x,e,124.,gun,ctx)==probe.Lane.OPEN,"clear fire lane")
	ctx.floor=320.
	expect(probe.line_state(known,x,e,124.,gun,ctx)==probe.Lane.ELEVATION,"ruler shares gun depression limits")

# Use the actual models and group orders. The infantry must be the very
# same soldiers after riding, firing from the house and leaving through a door.
func combined_orders():
	var bundle=JSON.parse_string(FileAccess.get_file_as_string("res://assets/validated_ai.json"))
	for model in [1,8,9]:
		var b:=arena()
		expect(b.install_bundle(bundle),"load the in-game policy")
		var g=b.groups[0]
		var at=spawn(b,0,7,Vector2(13,119))
		var car=spawn(b,0,model,Vector2(9,124))
		var other=b.create(0,"lead",0)
		other.size=1
		other.roster=[0 if model==8 else 2]
		b.spawn(other,other.roster[0],Vector2(8,25))
		var charges:int=at.at_rounds
		var target:=Vector2(120,120)
		b.issue_many([other.id,g.id],b.MOVE,PackedVector2Array([target]))
		expect(g.shelter_squad==at.id and other.shelter_id<0,"infantry closest to house even when selected second")
		var aboard:=false
		var on_foot:=false
		for n in 780:
			b.step()
			if at.embarked(): aboard=true
			elif aboard and not at.ride and at.garrison<0: on_foot=true
			if at.garrison>=0: break
		expect(aboard and on_foot and at.garrison==0 and at.at_rounds==charges and not car.rider,"ride, walk and enter "+str(model))
		var tank=spawn(b,1,2,Vector2(184,120))
		tank.cooldown.fill(500.)
		car.cooldown.fill(500.)
		for n in 60:
			b.step()
			if at.at_rounds<charges: break
		expect(at.garrison==0 and at.at_rounds<charges and tank.seen>=b.time,"acquire and engage from cover")
		b.issue_many([g.id],b.MOVE,PackedVector2Array([Vector2(20,150)]))
		# A destroyed contact may allow immediate re-boarding at the door.
		for n in 180:
			b.step()
			if at.garrison<0 and at.pos.distance_to(target)>9.: break
		# With a second infantry section present (BTR case), it may claim the
		# newly vacant house while the directed AT team is walking away.
		var released:=b.quarters.claims.is_empty()
		if model==8 and b.quarters.claims.has(0):
			var next=other.units[0]
			released=b.quarters.claims[0].get_ref()==next and (next.house_goal==0 or next.garrison==0)
		expect(released and at.garrison<0 and at.house_goal<0 and at.pos.distance_to(target)>9.,"release door and march away")
	var queued:=arena()
	var foot=queued.create(0,"waiting",1)
	queued.buy(foot,[7,1])
	spawn(queued,0,2,Vector2(26,55))
	queued.issue_many([0,foot.id],queued.MOVE,PackedVector2Array([Vector2(120,120)]))
	expect(foot.shelter_id==0 and queued.groups[0].shelter_id<0,"pending infantry get the destination ahead of armour")

func cover_and_continue():
	for mode in [Battle.ADVANCE,Battle.COLUMN]:
		var b:=arena()
		var g=b.groups[0]
		var at=spawn(b,0,7,Vector2(108,119))
		var scout=spawn(b,0,3,Vector2(149,84))
		var tank=spawn(b,1,2,Vector2(185,132))
		tank.cooldown.fill(500.)
		scout.cooldown.fill(500.)
		b.issue(g,mode,PackedVector2Array([Vector2(197,114),Vector2(206,147)]))
		var goal:Vector2=at.goals[-1]
		var rounds:int=at.at_rounds
		var exchange:=-1
		var departure:=-1
		for tick in (1150 if mode==Battle.ADVANCE else 86):
			b.step()
			if at.garrison>=0 and at.at_rounds<rounds and exchange<0:
				expect(at.house_cover_until>0 and at.leg<at.goals.size(),"fire from temporary cover with a pending leg")
				exchange=b.time
				tank.hp=0.
				b.groups[1].replenish=false
				b.recover()
			if exchange>=0 and at.garrison<0 and departure<0: departure=b.time
		if mode==Battle.COLUMN:
			expect(not b.quarters.entries[0] and at.house_goal<0,"no unscheduled garrison on a route")
		else:
			expect(exchange>0 and departure==exchange+Battle.Garrison.COVER_TICKS,"release temporary position after last exchange")
			expect(at.leg==at.goals.size() and at.pos.distance_to(goal)<2. and b.quarters.claims.is_empty(),"resume and finish the original advance")

func collateral():
	# A delayed shell can land after the battery has been destroyed. Apply
	# the penalty to its original side even if only friendly soldiers remain.
	var b:=arena(false)
	var arty=spawn(b,0,4,Vector2(14,100))
	var infantry=spawn(b,0,0,Vector2(134,120))
	var group=b.groups[0]
	var hp:float=infantry.hp
	var shell:Dictionary=arty.model.weapons[0]
	var point:Vector2=infantry.people.pos[0]
	b.weapons.shells.append([b.time+1,point,1,shell,arty])
	arty.hp=0.
	b.recover()
	b.step()
	var d=b.discipline
	expect(infantry.hp<hp and d.cost[0]>0. and d.cost[1]==0.,"delayed shell hurts own infantry")
	expect(is_equal_approx(d.loss[0],hp-infantry.hp) and d.people[0]==infantry.model.seats-infantry.people.alive,"actual collateral casualties credited once")
	expect(group.damage_dealt==0. and group.tk_cost==d.cost[0] and d.from_air[0]==0.,"lost battery still owns its TK")
	var c:=arena(false)
	var friend=spawn(c,0,0,Vector2(136,120))
	var enemy=spawn(c,1,2,Vector2(137,120))
	var plane=c.air.flights[c.air.buy(c,0,c.Catalog.STRIKER)].aircraft[0]
	plane.launch(Vector2(30,120),enemy.pos,1,c.map.extent,c.DT)
	plane.lock=2.
	plane.altitude=c.Catalog.STRIKE_RUN
	plane.cooldown=0.
	var ammo:int=plane.rounds
	c.air.combat.attack_ground(c,c.air,plane,enemy)
	expect(plane.rounds==ammo and c.air.combat.rounds.is_empty() and c.discipline.withheld[0]==1 and plane.leaving(),"CAS aborts for nearby friendlies")
	# A friend can walk into the landing zone after launch. The rocket is
	# committed to its original coordinates. Do not award a support hit.
	enemy.pos=Vector2(215,190)
	var rocket:=Battle.Airspace.Combat.Round.new()
	rocket.team=0
	rocket.kind=Battle.Airspace.Combat.ROCKET
	rocket.dest=Vector3(friend.people.pos[0].x,friend.people.pos[0].y,0.)
	c.air.combat.detonate(c,c.air,rocket)
	expect(c.discipline.cost[0]>0. and c.discipline.cost[0]==c.discipline.from_air[0] and c.air.stats[0].support==0.,"late friendly arrival counts as CAS TK only")
	var collision:=arena(false)
	var driver=spawn(collision,1,1,Vector2(86,99))
	var supply=spawn(collision,1,5,Vector2(87,99))
	driver.prev=Vector2(83,99)
	collision.traffic.contacts(collision)
	expect(supply.hp<supply.model.hp and collision.discipline.cost[1]>0. and collision.groups[1].damage_dealt==0.,"red-on-red traffic damage penalized")

func fading_poses():
	var s=preload("res://sim/session.gd").new()
	var game=s._battle
	var enemies:=[]
	for id in [4,14,15,Battle.Catalog.HIND,Battle.Catalog.GUN,Battle.Catalog.SAM]:
		var target=spawn(game,1,id,Vector2(130+enemies.size()*25,143))
		target.carriage=Vector3(1,2,3)
		if target.aerial: target.altitude=56.
		target.seen=120
		enemies.append(target)
	game.time=120
	s._snapshot(false)
	for target in enemies:
		target.carriage=Vector3.ZERO
		target.pos.x+=38.
		if target.aerial: target.altitude=170.
	for tick in [121,126,127]:
		game.time=tick
		var f:Dictionary=s._snapshot(false)
		for target in enemies:
			var row:int=f.squads.find(target.id)
			if tick==127:
				expect(row<0 and not f.carriages.has(target.id),"no expired artillery in render snapshot")
				continue
			expect(row>=0 and f.lingering.has(target.id) and f.pos[row]==target.last_seen_at,"stationary stale report")
			if target.model.k==4: expect(f.carriages.get(target.id)==Vector3(3,3,3),"freeze reported carriage")
			if target.model.id>=Battle.Catalog.BASE:
				expect(f.special.get(row)==Vector3.ONE*(56. if target.aerial else 0.),"freeze reported altitude")
	# Deliberately skip the observation frame. Do not read hidden motion.
	for target in enemies:
		target.seen=146
		target.carriage=Vector3(2,3,4)
		if target.aerial: target.altitude=30.
	game.time=147
	var late:Dictionary=s._snapshot(false)
	for target in enemies:
		var i:int=late.squads.find(target.id)
		if target.model.k==4: expect(late.carriages.get(target.id)==Vector3.ZERO,"safe fallback for skipped artillery snapshot")
		if target.aerial: expect(late.special.get(i)==Vector3.ONE*170.,"skipped altitude stays on last report")

# Paired arrivals to a held position and the last leg of a service trip
# both have a destination. Neither should move an existing defender.
func reinforcement_rides():
	var session:=preload("res://sim/session.gd").new()
	var b:=arena(false)
	var g=b.groups[0]
	session._battle=b
	session.data=b.data
	session._apply(["gate",0,0])
	var waiting=spawn(b,0,1,Vector2(4,47))
	session._apply(["gate",0,2])
	var edge:=Vector2(4,204)
	var at:=b.transport.near_entry(b,g,0,edge)
	expect(at.distance_to(edge)<=38.6 and at.distance_to(waiting.pos)>100.,"old gate cannot steal new purchases")
	var defence:=arena(false)
	var hold=defence.groups[0]
	var guard=spawn(defence,0,2,Vector2(199,115))
	defence.issue(hold,defence.HOLD,PackedVector2Array([Vector2(207,125)]))
	expect(defence.buy(hold,[0,1]),"buy held reinforcements")
	for n in 215: defence.step()
	expect(defence.transport.pickups[0]==1 and defence.transport.drops[0]==1,"carry arriving reserves to a held line")
	expect(hold.mode==defence.HOLD and guard.goals.is_empty() and guard.pos.distance_to(Vector2(199,115))<2.,"defenders stay put")
	for returning in [1,2,3]:
		var c:=arena(false)
		var unit=spawn(c,0,0,Vector2(32,106))
		var hull=spawn(c,0,1,Vector2(29,120))
		var group=c.groups[0]
		c.issue(group,c.MOVE,PackedVector2Array([Vector2(210,120)]))
		group.tempo=c.Group.Tempo.PRESSURE
		for v in [unit,hull]:
			if (returning & (1 if v==unit else 2))==0: continue
			v.state=c.Rotation.WORKING
			v.saved_order=group.order_id
			v.saved_leg=0
			v.saved=Vector2(201,120)
			v.started=0
			v.depart_strength=.75
			c.rotation.send_back(c,group,v)
		for n in 700: c.step()
		expect(c.transport.pickups[0]==1 and c.transport.drops[0]==1,"carry returning crew "+str(returning))
		expect(not unit.ride and not hull.rider and unit.pos.x>170. and hull.pos.x>170.,"ride terminates near destination")
		expect(not unit.state and not hull.state and c.rotation.completed==(2 if returning==3 else 1),"resume each exactly once")
	var stop:=arena(false)
	var pax=spawn(stop,0,0,Vector2(32,106))
	var car=spawn(stop,0,1,Vector2(29,120))
	var team=stop.groups[0]
	stop.issue(team,stop.MOVE,PackedVector2Array([Vector2(212,120)]))
	for i in 60:
		stop.step()
		if pax.embarked(): break
	expect(pax.embarked(),"moving before stop")
	stop.issue(team,stop.HOLD,PackedVector2Array([car.pos]))
	stop.step()
	expect(not pax.ride and not car.rider and pax.goals.is_empty() and car.goals.is_empty(),"stop order dismounts and holds both")

func crowded_entry():
	var b:=arena(false)
	var g=b.groups[0]
	g.entry=Vector2(0,120)
	var car=spawn(b,0,1,Vector2(4,223))
	b.Reinforcements.stage(b,g,car)
	var edge:=Vector2(4,75)
	var pos:=b.transport.near_entry(b,g,0,edge)
	expect(absf(pos.x-edge.x)<.01 and pos.distance_to(car.pos)<16.,"crowded gate preserves the pair on the edge")
	var walkers=spawn(b,0,0,pos)
	b.Reinforcements.stage(b,g,walkers)
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(188,151)]))
	b.Reinforcements.release(b,g)
	for i in 90:
		b.step()
		if walkers.embarked(): break
	expect(walkers.embarked() and b.transport.pickups[0]==1,"staged team really boards the last carrier")

func _init():
	crowded_entry()
	reinforcement_rides()
	fading_poses()
	funds()
	geometry()
	garrisons()
	gun_lanes()
	rides()
	blocked_transport()
	field_orders()
	air_contact()
	inspection()
	combined_orders()
	cover_and_continue()
	collateral()
	print("COMBINED checks ",checks," failures ",failures)
	quit(int(failures!=0))
