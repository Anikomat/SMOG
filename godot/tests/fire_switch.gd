extends SceneTree
## Exercise the actual lock, reload, and sight validation path without
## changing positions through pathfinding or firing during the lock tests.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
var checks:=0
var failures:=0

func check(ok:bool,reason:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",reason)

func field() -> Battle:
	var grid:=PackedByteArray()
	grid.resize(60*60)
	var heights:=PackedInt32Array()
	heights.resize(grid.size())
	var b:=Battle.new(739,{"extent":480,"grid":grid,"elevation":heights,"points":[[30,30,-1]],
		"entries":[[[1,40],[1,240],[1,440]],[[479,40],[479,240],[479,440]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	return b

func add(b:Battle,team:int,sku:int,p:Vector2) -> Squad:
	var g=b.groups[team]
	g.size+=1
	g.roster.append(sku)
	var u:=b.spawn(g,sku,p)
	u.seen=500
	u.cover_probe=500
	u.cooldown.fill(50.)
	return u

func resolve(b:Battle):
	b.time+=1
	for u in b.living:
		if u.hp>0: u.orient(b.time)
	b.weapons.resolve(b)

func late_contact(on_reload:bool):
	var b:=field()
	var u:=add(b,0,2,Vector2(80,240))
	var truck:=add(b,1,5,Vector2(190,240))
	resolve(b)
	check(u.sight_id==truck.id and u.sight_tick==b.time,"first contact")
	var threat:=add(b,1,1,Vector2(210,264))
	threat.hp*=.8
	threat.heading=0.
	if on_reload: u.cooldown[0]=b.DT
	for n in (1 if on_reload else 6): resolve(b)
	check(u.sight_id==threat.id and u.sight_tick==b.time,"switch to armed contact, reload="+str(on_reload))
	u.cooldown.fill(50.)
	threat.hp=0.
	resolve(b)
	check(u.sight_id==truck.id and u.sight_tick==b.time,"replace lost lock in same step")
	truck.hp=0.
	resolve(b)
	check(not u.locked,"release final lost contact")

func stable_lock():
	var b:=field()
	var u:=add(b,0,2,Vector2(80,240))
	var a:=add(b,1,5,Vector2(190,224))
	var c:=add(b,1,5,Vector2(190,256))
	resolve(b)
	var first:=u.sight_id
	check(first==a.id or first==c.id,"acquire one of two equal contacts")
	for t in 32:
		a.pos.x=189. if t%2 else 191.
		c.pos.x=380.-a.pos.x
		resolve(b)
		check(u.sight_tick==b.time and u.sight_id==first,"small range changes keep lock")
	var policy=b.weapons.selection
	var before:float=policy.rating(u,a,110.,false)
	u.cooldown[0]=0.
	u.gun_yaw=(a.pos-u.pos).angle()
	policy.reserve(u,a,0)
	check(policy.rating(u,a,110.,false)<before,"imminent allied shot reduces priority")
	policy.reset()
	check(policy.rating(u,a,110.,false)==before,"reservation expires next step")

func rear_guard():
	var b:=field()
	var u:=add(b,0,2,Vector2(80,240))
	var target:=add(b,1,5,Vector2(190,240))
	var g=b.groups[u.group]
	g.retreat=true
	resolve(b)
	check(not u.locked,"withdrawing vehicle leaves distant threats")
	g.guards[u.id]=true
	resolve(b)
	check(u.sight_id==target.id and u.sight_tick==b.time,"rear guard tracks at normal range")

func _init():
	late_contact(true)
	late_contact(false)
	stable_lock()
	rear_guard()
	print("FIRE SWITCH ",checks," checks ",failures," failures")
	quit(int(failures>0))
