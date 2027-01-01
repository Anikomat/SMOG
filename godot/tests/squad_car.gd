extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Deck=preload("res://view/briefing/deck.gd")
const FrameProjection=preload("res://sim/frame_projection.gd")
const Commands=preload("res://sim/player_commands.gd")
const Era=Battle.Eras
const Car=Battle.SquadCar
var failures:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func field() -> Battle:
	var grid:=PackedByteArray()
	grid.resize(3600)
	var heights:=PackedInt32Array()
	heights.resize(grid.size())
	var b:=Battle.new(71,{"extent":480,"grid":grid,"elevation":heights,"entries":[[[0,30],[0,60],[0,450]],[[480,30],[480,60],[480,450]]],"points":[[240,450,-1]],"environment":{"objects":[],"climate":"temperate","spread":false}})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.income=0
	b.money=[5000.,5000.]
	b.map.budget=24
	return b

func add(b,side:int,id:int,p:Vector2):
	var g=b.groups[side]
	g.size+=1
	g.roster.append(id)
	return b.spawn(g,id,p)

func catalogue():
	var b:=field()
	var seen:={}
	for era in 3:
		for tab in [false,true]:
			for sku in Deck.catalogue(era,Deck.NATO,tab):
				var m:=Deck.Loadout.model(b.data.units,sku)
				check(m.nato and m.era==era and m.sku==sku and not seen.has(sku),"card "+str(sku))
				seen[sku]=true
				if sku>=Deck.Loadout.JET: continue
				check(Era.sku(sku,era)==sku and m.price==m.equipment+m.wage*m.seats and m.name!=b.data.units[sku-Era.SIDE_SIZE].name,"cost and variant")
				for w in m.weapons:
					check(w.range>w.min and not w.name.is_empty() and w.cycle>0. and w.pen>0.,"weapon "+m.name)
				var u=add(b,era%2,sku,Vector2(120+era*80,120+m.id*10))
				check((u.car!=null)==(m.k==0),"one vehicle per foot squad")
	check(seen.size()==75,"all NATO cards")
	var slots:=Deck.initial()
	slots[0]=Era.sku(0,2,true)
	slots[1]=Deck.Loadout.aircraft(0,1,true)
	check(Deck.valid(slots),"mixed deck")
	b.loadouts[0]=slots
	Commands.apply(b,["air_buy",0,1])
	check(b.air.flights.is_empty(),"same-era other faction disallowed")
	Commands.apply(b,["air_buy",0,1,true])
	check(b.air.flights.size()==1 and b.air.flights[0].aircraft[0].model.name=="F-16C","NATO flight issued")
	if not b.air.flights.is_empty():
		var plane=b.air.flights[0].aircraft[0]
		plane.state=b.Airspace.Jet.LOST
		check(b.air.replace(b,0,0) and plane.model.nato,"NATO replacement aircraft")
	var frame:=FrameProjection.new().build(b,false,{})
	check(frame.air.crews.size()==1 and frame.air.crews[0].nato,"air snapshot")
	check(frame.cars.size()==6,"only friendly parked cars visible")
	for i in 15: b.step()

func ride(side:int):
	var b:=field()
	var g:=b.groups[side]
	var p:=Vector2(40 if side==0 else 440,60)
	var u=add(b,side,Era.sku(0,1,side==1),p)
	var goal:=Vector2(330 if side==0 else 150,60)
	b.issue(g,b.MOVE,PackedVector2Array([goal]))
	var mounted:=false
	for i in 420:
		b.step()
		if u.riding_car():
			if not mounted:
				var frame:=FrameProjection.new().build(b,false,{},side)
				var table=preload("res://view/group_roster.gd").new()
				table.rebuild(frame,[side],b.data.units)
				check(table.totals.people==u.people.alive and frame.groups[0].mounted==1,"mounted once")
				check(frame.cars[u.id][Car.Row.OCCUPANTS]==u.people.alive,"vehicle pose matches active roster")
			mounted=true
			check(u.people.pos[0]==u.pos and u.car.pos==u.pos and not u.can_fire(u.model.weapons[0]),"riders follow and cease fire")
		if mounted and not u.riding_car(): break
	check(mounted and u.pos.distance_to(goal)<24. and not u.riding_car(),"dismount near goal")
	check(g.size==1 and g.units.size()==1 and b.living.size()==1,"no extra slot")
	var car=u.car
	b.issue(g,b.MOVE,PackedVector2Array([p]))
	for i in 180:
		b.step()
		if u.riding_car(): break
	check(u.riding_car() and u.car==car,"reuse organic car")
	u.contact_until=b.time+10
	b.step()
	check(not u.riding_car() and u.can_fire(u.model.weapons[0]),"contact dismount")
	print("ride ",side," tick ",b.time," position ",u.pos)

func replacements(side:int):
	var b:=field()
	var g:=b.groups[side]
	var origin:=Vector2(90 if side==0 else 390,60)
	var u=add(b,side,Era.sku(0,1,side==1),origin)
	var count:int=u.people.alive
	var start:float=b.money[side]
	for j in 2: u.people.hit(b,u,100.,u.pos,j)
	g.replenish=false
	for i in 30: b.step()
	check(u.car.mode==Car.ESCORT and u.people.alive==count-2,"disabled")
	g.replenish=true
	var gate:=false
	var inbound:=false
	for i in 330:
		b.step()
		if u.car.mode==Car.TO_GATE: gate=true
		if not inbound and u.car.mode==Car.RETURN and u.car.cargo==2:
			var frame:=FrameProjection.new().build(b,false,{},side)
			check(frame.cars[u.id][Car.Row.OCCUPANTS]==2,"onboard replacements visible")
			var phase:float=frame.cars[u.id][Car.Row.TRAVEL]
			check(phase>=0. and phase<Car.REVOLUTION,"wheel phase only")
			inbound=true
		if u.people.alive==count: break
	check(gate and inbound and u.people.alive==count,"two replacements delivered")
	check(b.money[side]==start-2*u.model.wage and g.stock==0. and u.pos.distance_to(origin)<2.,"no free soldiers or phantom stock")
	print("replacement ",side," tick ",b.time," people ",u.people.alive," cost ",start-b.money[side])
	u.people.hit(b,u,100.,u.pos,0)
	g.cut=true
	for i in 20: u.car.step(b,g,u)
	check(u.car.mode==Car.ESCORT,"cut")
	g.cut=false
	b.deathmatch=true
	for i in 20: u.car.step(b,g,u)
	check(u.car.mode==Car.ESCORT,"deathmatch")

func dispatch():
	var b:=field()
	var g:=b.groups[0]
	var sku:=Era.sku(7,2,true)
	check(b.buy(g,[sku]),"buy AT team")
	for i in 5: b.step()
	var u=g.units[0]
	var old=u.car
	u.hp=0.
	b.recover()
	for i in 20: b.step()
	check(g.units.size()==1 and g.units[0].model.sku==sku and g.units[0].car!=old,"rebuilt with new car")
	Commands.apply(b,["car_lift",0,false],1)
	check(g.car_lift,"opponent cannot disable rides")
	Commands.apply(b,["car_lift",0,false])
	check(not g.car_lift,"manual lift control")
	var v=g.units[0]
	var origin:Vector2=v.pos
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(346,140)]))
	for i in 90: b.step()
	check(v.car.mode==Car.ESCORT and origin.distance_to(v.pos)<25.,"walk with car")
	Commands.apply(b,["car_lift",0,true])
	for i in 160:
		b.step()
		if v.riding_car(): break
	check(v.riding_car(),"re-enable while walking")
	Commands.apply(b,["car_lift",0,false])
	b.step()
	check(not v.riding_car(),"manual dismount")
	v.people.hit(b,v,100.,v.pos,0)
	for i in 90:
		b.step()
		if v.car.mode==Car.RETURN: break
	check(v.car.cargo>0,"resupply independent of lift")
	var funds:float=b.money[0]
	g.replenish=false
	b.step()
	check(v.car.cargo==0 and v.car.mode==Car.ESCORT and b.money[0]==funds,"cancel inbound without charge")

func _init():
	dispatch()
	catalogue()
	for side in 2:
		ride(side)
		replacements(side)
	print("SQUAD CAR ",checks," failures ",failures)
	quit(1 if failures else 0)
