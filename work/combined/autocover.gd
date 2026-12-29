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
func _init():
	for mode in [1,2,3]:
		var b:=arena()
		var g=b.groups[0]
		var at=spawn(b,0,7,Vector2(108,119))
		var scout=spawn(b,0,3,Vector2(149,84))
		var tank=spawn(b,1,2,Vector2(185,132))
		tank.cooldown.fill(500.)
		scout.cooldown.fill(500.)
		var values:=PackedVector2Array([Vector2(197,114),Vector2(206,147)])
		b.issue(g,mode,values)
		var stamps:=[-1,-1,-1,-1,-1]
		var ammo:int=at.at_rounds
		var last=at.goals[-1]
		for i in 321:
			b.step()
			if at.contact_until>=b.time and stamps[0]<0:stamps[0]=b.time
			if at.house_goal>=0 and stamps[1]<0: stamps[1]=b.time
			if at.garrison>=0 and stamps[2]<0:stamps[2]=b.time
			if stamps[2]>=0 and at.garrison>=0 and at.at_rounds<ammo and stamps[3]<0:
				stamps[3]=b.time
				tank.hp=0.
				b.groups[1].replenish=false
				b.recover()
			if stamps[2]>=0 and at.garrison<0 and stamps[4]<0:stamps[4]=b.time
		print(mode," ",stamps," ",at.pos," ",last," status ",at.house_cover_until," goal ",at.leg," ammo ",at.at_rounds)
	quit()
