extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Arenas=preload("res://tests/arenas.gd")
const Group=Battle.Group
const Signals=preload("res://view/group_signals.gd")
const Waves=Battle.Reinforcements
var checks:=0
var fails:=0

func check(condition:bool,what:String):
	checks+=1
	if not condition:
		fails+=1
		printerr("FAIL ",what)

func fixture(x:float,sku:=2):
	var b:=Battle.new(451,Arenas.arena(451,0))
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.map.tiles.fill(0)
	b.front.linked[0].fill(1)
	b.front.zones.fill(1)
	var g:=b.groups[0]
	g.entry=Vector2(0,192)
	g.center=Vector2(x,192)
	g.roster=[sku,sku,sku,sku,sku,sku]
	g.size=6
	for i in 6:
		var u:=b.spawn(g,sku,g.center+Vector2(0,i*10-25))
		u.heading=0.
		u.face=0.
		u.gun_yaw=0.
		u.cooldown.fill(0.)
	b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(320,192)]))
	g.org=.06
	return b

func tick_low(b,n:int):
	for i in n:
		b.time+=1
		b.groups[0].org=.06
		b.recover()

func return_fire(b):
	var g=b.groups[0]
	var enemy=b.groups[1]
	enemy.roster=[5]
	enemy.size=1
	var target=b.spawn(enemy,5,g.center+Vector2(75,0))
	target.seen=b.time+50
	for i in 15:
		b.time+=1
		b.weapons.resolve(b)
		if target.hp<=0: break
	var count:=0
	for u in g.units:
		if u.ammo<100 or u.at_rounds<u.model.at_capacity:
			if g.retreat: check(g.covering(u),"only rear guard infantry fire")
			count+=1
	check(count>0,"armed defenders actually fire")
	print("DEFENDERS ",count," retreat ",g.retreat)

func siege():
	var b=fixture(65,0)
	b.groups[0].units[5].pos=Vector2(6,192)
	var g=b.groups[0]
	Waves.stage(b,g,g.units[5])
	check(g.staged==1,"reserves assembled")
	tick_low(b,12)
	check(not g.retreat and not g.rally,"brief stress")
	tick_low(b,1)
	check(g.rally and not g.retreat and g.mode==b.HOLD,"defend gate")
	var mark:=Signals.state({"cut":g.cut,"rally":g.rally,"count":g.units.size(),"retreat":g.retreat})
	check(mark==Signals.DEFEND and Signals.GLYPHS.size()==Signals.WORD.size(),"hold badge")
	check(g.staged==0 and not g.units[5].staging,"reserve joins")
	check(g.units[5].goals.size()==1 and g.units[5].goals[0].x>30.,"reserve receives route to held line")
	Waves.stage(b,g,g.units[5])
	check(g.staged==0,"skip new gathering")
	g.absorb_loss(b.time,1.)
	g.units[0].hp=60
	check(b.rotation.eligible(b,g,b.rotation.weights).is_empty(),"stay on line while armed")
	return_fire(b)
	var order:int=g.order_id
	for i in 200:
		g.absorb_loss(b.time,8.)
		tick_low(b,1)
	check(g.order_id==order and g.rally and not g.retreat,"no repeat rout under sustained attack")
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(100,100)]))
	tick_low(b,25)
	check(g.order_id==order+1 and not g.rally and g.mode==b.MOVE,"manual order effective even while shaken")

func depth():
	var b=fixture(245,0)
	var g=b.groups[0]
	tick_low(b,13)
	check(g.retreat and g.guards.size()==2 and g.line[-1].x<200,"withdraw under cover")
	if not g.retreat: return
	var old:Dictionary=g.guards.duplicate()
	for u in g.units:
		check(u.goals.is_empty()==g.covering(u),"separate orders")
	return_fire(b)
	for u in g.units:
		if not g.covering(u): u.pos.x-=20.
	b.time=g.fallback_at+45
	b.recover()
	check(g.relieved and g.guards.size()==2,"second echelon takes over")
	for u in g.units:
		if old.has(u.id): check(not g.covering(u) and not u.goals.is_empty(),"first echelon released")
	b.issue(g,b.COLUMN,PackedVector2Array([Vector2(100,150)]))
	g.org=.60
	b.recover()
	check(not g.retreat and g.guards.is_empty() and g.mode==b.COLUMN,"rejoin and execute")
	tick_low(b,175)
	check(not g.retreat and not g.rally,"cooldown also needs recovery")
	g.org=.52
	b.recover()
	tick_low(b,13)
	check(g.retreat,"new withdrawal possible after recovery")
	b.time=g.fallback_at+150
	b.recover()
	check(not g.retreat and g.rally and g.guards.is_empty(),"bounded fallback")

func encirclement():
	var b=fixture(40)
	var g=b.groups[0]
	for u in g.units: u.isolated=true
	g.cut=true
	tick_low(b,20)
	check(g.units.size()==6 and g.rally,"temporary loss of gate supply")
	g.cut=false
	tick_low(b,1)
	check(g.besieged_since==-1,"reconnection clears siege timer")
	g.cut=true
	tick_low(b,152)
	check(g.units.is_empty(),"prolonged cut at gate")

func long_leg():
	var b=fixture(300,0)
	var g=b.groups[0]
	var u=g.units[0]
	b.rotation.request(b,g,u,Battle.Rotation.GATE)
	check(u.service_deadline>1200,"foot travel has a distance budget")
	b.time=1250
	b.rotation.step(b)
	check(u.state==Battle.Rotation.OUTBOUND,"long trip not recalled at old deadline")
	b.time=u.service_deadline+1
	b.time+=5-b.time%5
	b.rotation.step(b)
	check(u.state==Battle.Rotation.RETURNING and u.service_deadline>b.time,"stalled request returns on independent clock")

func live_bound(sku:int):
	var b=fixture(240,sku)
	var g=b.groups[0]
	var origin:Vector2=g.center
	var covered:=0
	var changed:=false
	for i in 180:
		b.step()
		if g.retreat:
			covered+=int(g.guards.size()>0)
			changed=changed or g.relieved
	var metres:=Battle.Pace.metres(origin.x-g.center.x)
	print("BOUND ",sku," covered ",covered," changed ",changed," metres ",metres)
	check(not g.retreat and covered>40,"full tick withdrawal covered")
	check(metres>10.,"rear group made progress")
	check(changed,"fresh troops relieve guard in motion")

func _init():
	live_bound(0)
	live_bound(2)
	encirclement()
	long_leg()
	siege()
	depth()
	var b=fixture(220)
	b.front.linked[0].fill(0)
	tick_low(b,13)
	check(b.groups[0].rally and not b.groups[0].retreat,"no safe path")
	for tempo in 3:
		b=fixture(220)
		b.groups[0].tempo=tempo
		tick_low(b,8)
		check(b.groups[0].retreat==(tempo==Group.Tempo.CAREFUL),"tempo delay")
		tick_low(b,12)
		check(b.groups[0].retreat,"all eventually respond")
	print("REAR GUARD checks ",checks," failures ",fails)
	quit(int(fails>0))
