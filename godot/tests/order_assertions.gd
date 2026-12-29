extends RefCounted
const Battle=preload("res://sim/battle.gd")
const Arenas=preload("res://tests/arenas.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("ORDER CHECK FAILED ",label)

func run(bundle=null)->bool:
	var b:=Battle.new(451,Arenas.arena(451,0))
	if bundle!=null and not b.install_bundle(bundle): return false
	b.map.tiles.fill(0)
	b.time=25
	b.pilot=[false,false]
	var a=b.groups[0]
	var e=b.groups[1]
	a.size=4
	var inf=b.spawn(a,0,Vector2(50,100))
	var ifv=b.spawn(a,1,Vector2(45,112))
	var gun=b.spawn(a,4,Vector2(37,110))
	var truck=b.spawn(a,5,Vector2(46,106))
	var line:=PackedVector2Array([Vector2(104,100),Vector2(104,260),Vector2(310,260)])
	b.issue(a,b.COLUMN,line)
	var last:Vector2=gun.goals[-1]
	check(last.y>232 and last.x<220,"rear stays on last bend")
	check(truck.goals[-1].x<inf.goals[-1].x,"truck behind lead")
	for u in a.units:
		var orders=u.goals.duplicate()
		u.next_plan=0
		b.tactics.squad(b,a,u)
		check(u.goals==orders and a.line==line,"local routes preserve player path")
		check(u.posture.size()==11,"doctrine called")
		if not u.route.is_empty(): check(u.route[-1]==u.goals[0],"lane rejoins original waypoint")
	var narrow:float=inf.posture[0]
	var buddy:float=ifv.posture[3]
	b.issue(a,b.ADVANCE,PackedVector2Array([Vector2(260,50),Vector2(260,150)]))
	for u in a.units:
		u.next_plan=0
		u.contact=Vector2(83,100)
		u.contact_until=b.time+5
		b.tactics.squad(b,a,u)
	check(inf.posture[0]>narrow,"contact broadens infantry front")
	check(ifv.posture[3]>buddy,"mech support in contact")
	check(gun.posture[5]>inf.posture[5],"rear priority")
	for j in inf.people.offset.size():
		for i in j: check(inf.people.offset[j].distance_to(inf.people.offset[i])>3.5,"soldier spacing")
	var target=b.spawn(e,5,Vector2(74,100))
	var w=gun.model.weapons[0]
	var order=b.weapons.shells.size()
	b.weapons.barrage(b,gun,w)
	check(b.weapons.shells.size()==order,"no blind automatic bombardment")
	var x=b.spawn(e,5,Vector2(275,100))
	x.seen=b.time+5
	for t in 5:
		gun.orient(b.time)
		b.weapons.barrage(b,gun,w)
		if b.weapons.shells.size()>order: break
		b.time+=1
	check(b.weapons.shells.size()==order+1 and gun.contact==x.pos,"friendly spotting")
	x.seen=-1
	gun.cooldown[0]=0
	b.zone=Vector3(280,180,10)
	for t in 16:
		b.time+=1
		gun.orient(b.time)
		b.weapons.barrage(b,gun,w)
		if b.weapons.shells.size()>order+1: break
	check(b.weapons.shells.size()==order+2,"ordered bombardment can use coordinates")
	b.zone=Vector3.ZERO
	var team=b.spawn(a,7,Vector2(44,100))
	team.at_rounds=1
	team.people.reload_at.fill(0)
	target.seen=b.time+1
	b.weapons.resolve(b)
	check(team.at_rounds==1,"save last missile against truck")
	var tank=b.spawn(e,2,Vector2(105,100))
	tank.seen=b.time+2
	team.people.reload_at.fill(0)
	b.weapons.resolve(b)
	check(team.at_rounds==0,"use last missile against heavy armour")
	var logs=b.rotation
	truck.engaged_until=b.time+6
	check(logs.station(b,a,inf)==logs.GATE,"under-fire supply truck excluded")
	print("ORDER checks ",checks," failures ",failures)
	return failures==0
