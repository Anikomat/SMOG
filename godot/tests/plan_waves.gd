extends SceneTree
# Many simultaneous first contacts must still get an immediate reaction.
# Only the subsequent routine re-evaluation may move by up to two steps.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
var failures:=0
var checks:=0

func check(v:bool,msg:String):
	checks+=1
	if v: return
	failures+=1
	if failures<8: printerr("FAIL ",msg)

func _init():
	var b:=Battle.new()
	var brain:=b.tactics
	var force:Array[Squad]=[]
	for i in 1000:
		var u:=Squad.new()
		u.id=i
		u.next_plan=7 if i<160 else 8
		force.append(u)
	brain.begin_step(force,7)
	check(not brain.spread_plans,"ordinary cycle at 160")
	for i in range(160,200): force[i].next_plan=7
	brain.begin_step(force,7)
	check(not brain.spread_plans,"one fifth of the force")
	force[201].next_plan=5
	force[201].state=1
	brain.begin_step(force,7)
	check(not brain.spread_plans,"units rotating out are excluded")
	force[201].state=0
	brain.begin_step(force,7)
	check(brain.spread_plans,"detected simultaneous wave")
	brain.begin_step(b.living,8)
	check(not brain.spread_plans,"no stale overload state")

	b.pilot=[false,false]
	b.time=50
	for j in 10:
		var g:=b.create(j%2,"wave",0)
		g.size=20
		for i in 20:
			var u:=b.spawn(g,2,b.map.dry(Vector2(290+j*30,470+i*24)))
			u.next_plan=b.time
			u.contact=u.pos+Vector2(30,8)
			u.contact_until=b.time+8
	var n:int=brain.calls[0]
	brain.begin_step(b.living,b.time)
	check(brain.spread_plans,"simultaneous requests detected")
	var phases:=[[0,0,0,0,0],[0,0,0,0,0]]
	for u in b.living:
		brain.squad(b,b.groups[u.group],u)
		var delay:=u.next_plan-b.time
		check(delay>=6 and delay<=10,"bounded next review")
		if delay>=6 and delay<=10: phases[u.team][delay-6]+=1
	check(brain.calls[0]-n==200,"every first decision still occurs")
	for team in phases:
		for count in team: check(count==20,"balanced routine phases")
	brain.begin_step(b.living,b.time+6)
	check(not brain.spread_plans,"dispersed follow-up plans")
	for u in b.living:
		if u.next_plan!=b.time+6: continue
		b.time+=6
		brain.squad(b,b.groups[u.group],u)
		check(u.next_plan==b.time+8,"normal cadence restored")
		u.contact_until=-1
		u.engaged_until=-1
		u.response=-1
		u.next_plan=b.time
		brain.squad(b,b.groups[u.group],u)
		check(u.next_plan==b.time+16,"unengaged rhythm")
		break
	print("REVIEW ",checks," checks ",failures," failures ",phases)
	quit(int(failures>0))
