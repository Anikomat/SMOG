extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Storm=preload("res://sim/blizzard.gd")
var checks:=0
var failures:=0

func check(success:bool,tag:String):
	checks+=1
	if success: return
	failures+=1
	printerr("FAIL ",tag)

func exercise(side:int) -> Array:
	var grid:=PackedByteArray()
	grid.resize(80*80)
	var b:=Battle.new(7123,{"extent":640,"grid":grid,"elevation":[]})
	b.pilot=[false,false]
	var a:=Storm.new(side)
	var other:=Storm.new(1-side)
	var p:=Vector2(300,300)
	var g=b.groups[1-side]
	var foot:=b.spawn(g,0,p)
	var friend:=b.spawn(b.groups[side],2,p)
	var armour:=b.spawn(g,2,p)
	var transport:=b.spawn(g,1,p)
	var passenger:=b.spawn(g,0,p)
	passenger.ride=weakref(transport)
	var air:=b.spawn(g,18,p)
	var edge:=b.spawn(g,2,p+Vector2.RIGHT*Storm.LIMIT)
	var fringe:=b.spawn(g,2,p+Vector2.RIGHT*Storm.RADIUS*1.08)
	var entering:=b.spawn(g,2,p+Vector2.DOWN*(Storm.RADIUS+12.))
	var split:=b.spawn(g,0,p+Vector2.DOWN*(Storm.RADIUS+5.))
	split.people.pos[0]=p
	split.people.pos[1]=p+Vector2.RIGHT*Storm.RADIUS
	var full:=split.people.health[1]
	var start:float=armour.hp
	var prior:=a.snapshot(b)
	check(prior.due==-1 and prior.impact==-1 and prior.end==-1 and prior.available==-1,"empty")
	b.escalation.level=3
	check(not a.request(b,p),"locked")
	b.escalation.level=2
	check(not a.request(b,Vector2.INF) and not a.request(b,Vector2(640,0)),"bad position")
	check(a.request(b,p) and other.ready(b) and not a.request(b,p),"independent")
	check(a.due==Storm.WARNING and a.end==Storm.WARNING+Storm.DURATION,"schedule")
	for tick in Storm.WARNING:
		b.time=tick
		a.step(b)
	check(armour.hp==start and a.impact<0,"warning")
	b.time=a.due
	a.step(b)
	var first:=armour.hp
	check(first<start and a.impact==b.time and fringe.hp==start,"starts near the target")
	check(a.end-a.due==375 and Storm.LIMIT==275.,"75s 550m limit")
	check(split.people.health[0]<full and split.people.health[1]==full,"individual exposure")
	check(entering.hp==start,"outside until entry")
	a.step(b)
	check(armour.hp==first,"exactly once")
	entering.pos=p
	var saved_entry:=start
	for tick in range(a.due+1,a.end):
		b.time=tick
		a.step(b)
		if tick==a.due+Storm.PERIOD-1: check(entering.hp==start,"pulse interval")
		if tick==a.due+Storm.PERIOD:
			saved_entry=entering.hp
			entering.pos=p-Vector2.RIGHT*(Storm.LIMIT+12.)
	check(entering.hp==saved_entry and saved_entry<start,"leave region")
	check(armour.hp<first and armour.hp>0. and foot.hp<foot.model.hp*.35,"continuous")
	check(edge.hp==start and armour.hp<fringe.hp and fringe.hp<start,"falloff")
	check(air.hp==air.model.hp and passenger.hp==passenger.model.hp and transport.hp<transport.model.hp,"shelter")
	check(friend.hp<start and b.discipline.causes[side].get("blizzard",0.)>0 and armour.last_hit_team==side,"responsible")
	var saved:=armour.hp
	b.time=a.end
	a.step(b)
	check(armour.hp==saved and not a.ready(b),"end")
	check(prior.due==-1 and prior.flow.is_empty() and a.snapshot(b).flow.size()==Storm.Front.SIDE**2 and not a.snapshot(b).has("units"),"immutable spatial forecast")
	b.time=a.available-1
	check(not a.request(b,p),"cooldown")
	b.time+=1
	b.escalation.level=1
	check(a.request(b,p) and a.impact==-1 and a.due>b.time,"rearm")
	b.winner=1
	check(not other.ready(b),"finished")
	return [foot.hp,armour.hp,transport.hp,fringe.hp]

func _init():
	var first:=exercise(0)
	check(exercise(0)==first,"seed reproducibility")
	exercise(1)
	var b:=Battle.new(1221,Battle.Maps.load_map(Battle.Maps.folder("freight")))
	b.escalation.level=2
	var storm:=Storm.new()
	var props=b.environment.props
	var i:int=props.kind.find(1)
	var p:Vector2=props.pos[i]
	var inside:=b.spawn(b.groups[0],0,p)
	var outside:=b.spawn(b.groups[0],0,p)
	inside.garrison=i
	storm.request(b,p)
	b.time=storm.due
	storm.step(b)
	check(inside.hp>outside.hp and inside.hp<inside.model.hp,"building condition")
	print("BLIZZARD ",checks," failures ",failures," final HP ",first)
	quit(int(failures>0))
