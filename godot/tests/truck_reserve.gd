extends "res://tests/field_supply.gd"
## Exercise real edge trips separately from capacity and admission rules.

func return_trip(team:int):
	var b:=field()
	var g=b.groups[team]
	var x:=1. if team==0 else -1.
	var edge:float=0. if team==0 else b.map.extent
	var tank=add(b,g,2,Vector2(edge+x*260.,216.))
	var t=add(b,g,5,Vector2(edge+x*93.,216.))
	t.cargo=23.
	t.hp-=1.
	var hp:float=t.hp
	for i in 450:
		b.step()
		if g.parked.has(t): break
		check(b.living.has(t),"truck must still be present on its way home")
	check(g.parked.has(t) and not b.living.has(t) and Supply.depth(b,t)<=Supply.EDGE,"real trip to own edge")
	check(t.cargo==23. and t.hp==hp and g.stock==0.,"parking does not repair, reload or unload")
	var parked_at:=b.time
	for i in 40: b.step()
	check(g.parked.has(t) and not b.living.has(t),"no release while clients are supplied")
	tank.ammo=0.
	for i in 5: b.step()
	check(b.living.has(t) and g.parked.is_empty() and t.hp==hp and t.cargo==t.model.cargo,"same truck loads on demand")
	check(tank.ammo==0. and g.stock==0.,"no remote delivery")
	for i in 550:
		b.step()
		if tank.ammo>0.: break
	check(tank.ammo>0. and t.delivered>0. and Supply.depth(b,t)>145.,"physical delivery by recalled truck")
	print("RESERVE side ",team," parked ",parked_at," delivered ",b.time)

func metering():
	var b:=field()
	var g=b.groups[0]
	var tanks:=[]
	var trucks:=[]
	for i in 4: tanks.append(add(b,g,2,Vector2(310,190+i*10)))
	for i in 3: trucks.append(add(b,g,5,Vector2(4,190+i*10)))
	b.time=5
	b.rotation.step(b)
	check(g.parked.size()==3 and g.stock_limit==450.,"available capacity includes parked trucks")
	for u in tanks: u.ammo=0.
	b.time+=5
	g.stock=400.
	Supply.dispatch(b,g,[],tanks,tanks[0].pos)
	check(g.parked.size()==3,"existing group stock covers shortage")
	g.stock=0.
	g.feed=false
	b.rotation.step(b)
	check(g.parked.size()==3,"disabled supply never calls up a truck")
	g.feed=true
	g.cut=true
	b.rotation.step(b)
	check(g.parked.size()==3,"no release into encirclement")
	g.cut=false
	g.retreat=true
	b.rotation.step(b)
	check(g.parked.size()==3,"no convoy during withdrawal")
	g.retreat=false
	var old:PackedByteArray=b.front.linked[0].duplicate()
	b.front.linked[0].fill(0)
	for u in tanks: b.front.linked[0][b.front.cell(u.pos)]=1
	b.rotation.step(b)
	check(g.parked.size()==3,"disconnected gate blocks admission")
	b.front.linked[0]=old
	b.rotation.step(b)
	check(g.parked.size()==2 and b.living.has(trucks[0]),"one truck at first demand")
	for i in 4:
		b.time+=5
		b.rotation.step(b)
		check(g.parked.size()==2,"no burst during cooldown")
	b.time+=5
	b.rotation.step(b)
	check(g.parked.size()==1 and b.living.has(trucks[1]),"second truck after five seconds")
	for u in tanks: u.ammo=50.
	for i in 10:
		b.time+=5
		b.rotation.step(b)
	check(g.parked.size()==1,"two inbound loads cover remaining demand")

func cache_lifetime():
	var b:=field()
	if not b.map.native: return
	var g=b.groups[0]
	var t=add(b,g,5,Vector2(270,205))
	b.map.budget=0
	Supply.plan(b,g,t,true,t.pos)
	var original=t.exit_survey
	check(original!=null and t.route.is_empty(),"budget failure remembers the exit survey")
	Supply.plan(b,g,t,true,t.pos)
	check(original==t.exit_survey,"fixed origin reuses the survey")
	b.map.routing_epoch+=1
	Supply.plan(b,g,t,true,t.pos)
	check(original!=t.exit_survey,"routing change invalidates the survey")
	original=t.exit_survey
	b.map.structures.revision+=1
	Supply.plan(b,g,t,true,t.pos)
	check(original!=t.exit_survey,"structure change invalidates the survey")
	original=t.exit_survey
	t.pos.y+=4.
	Supply.plan(b,g,t,true,t.pos)
	check(original!=t.exit_survey,"motion invalidates the survey")
	b.map.budget=24
	b.front.linked[0].fill(0)
	Supply.plan(b,g,t,true,t.pos)
	check(t.route.is_empty() and b.map.budget==24,"cached cells obey the current front")
	b.front.linked[0].fill(1)
	Supply.plan(b,g,t,true,t.pos)
	check(not t.route.is_empty() and not t.exit_survey,"reconnection and successful release")

func saturated(side:int):
	var b:=field()
	if not b.map.native or not Supply.packed_exits: return
	var g=b.groups[side]
	var truck=add(b,g,5,Vector2(224,160))
	b.front.linked[side].fill(1)
	var x:float=3. if not side else b.map.extent-3.
	var gate:=Vector2(x,160)
	b.map.budget=0
	for i in b.map.ROUTES_PER_STEP: b.map.deferred_corridors[Vector3i(i,i,0)]=false
	Supply.plan(b,g,truck,true,gate)
	var survey:Supply.ExitSurvey=truck.exit_survey
	check(survey and survey.cells.is_empty() and truck.next_route_check==1,"no reachable cached origin skips the full exit scan")
	var width:=b.map.hex.width
	check(not survey.may_exit(b.map,PackedInt32Array([width/2])),"interior corridor cannot reach the bank")
	for row in b.map.hex.rows:
		var point:=Vector2(x,clampf(row*Supply.Hex.DY,3.,b.map.extent-3.))
		var cell:=b.map.anchor(point,truck.swim)
		check(cell<0 or survey.may_exit(b.map,PackedInt32Array([cell])),"gate anchor retained across staggered rows")
	b.map.budget=1
	check(not b.map.route(truck.pos,gate,truck.swim,truck.clearance).is_empty(),"prime a gate corridor")
	check(b.map.budget==0,"route capacity is full again")
	Supply.plan(b,g,truck,true,gate)
	check(not truck.route.is_empty() and not truck.exit_survey,"new cached path is visible on next retry")
	var near=add(b,g,5,gate+Vector2(10. if not side else -10.,0.))
	Supply.plan(b,g,near,true,gate)
	check(not near.route.is_empty(),"a local bank approach needs no cached corridor")

func _init():
	cache_lifetime()
	saturated(0)
	saturated(1)
	metering()
	return_trip(0)
	return_trip(1)
	print("TRUCK RESERVE ",checks," failures ",failed)
	quit(int(failed>0))
