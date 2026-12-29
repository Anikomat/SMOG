extends SceneTree
# Regression checks for close contact, gear changes and column following.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const P:=Vector2(248,248)
var failed:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	failed+=1
	if failed<12: printerr("FAIL ",label)

func arena() -> Battle:
	var grid:=PackedByteArray()
	grid.resize(64*64)
	var heights:=PackedInt32Array()
	heights.resize(grid.size())
	var b:=Battle.new(427,{"extent":512,"grid":grid,"elevation":heights,"points":[[250,35,-1]],
		"entries":[[[1,40],[1,256],[1,472]],[[511,40],[511,256],[511,472]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	for g in b.groups:
		g.replenish=false
		g.feed=false
		g.columns=1
	return b

func add(b:Battle,side:int,kit:int,at:Vector2) -> Squad:
	var g=b.groups[side]
	g.size+=1
	g.roster.append(kit)
	var u:=b.spawn(g,kit,at)
	u.cooldown.fill(0.)
	return u

func priority():
	var b:=arena()
	var u:=add(b,0,2,P)
	var far:=add(b,1,2,P+Vector2.UP*94.)
	far.seen=10
	far.cooldown.fill(99.)
	b.step()
	check(u.sight_id==far.id and u.last_shot<0,"acquire off-axis target first")
	var near:=add(b,1,2,P+Vector2.RIGHT*14.)
	near.seen=10
	near.cooldown.fill(99.)
	u.hold_fire=true
	u.next_plan=12
	for i in 4:
		b.step()
		if u.last_shot>0: break
	check(u.sight_id==near.id and u.last_shot>0 and u.last_shot<=5,"visible close threat interrupts distant lock and neural delay")
	check(u.cooldown[0]>0 and u.ammo<100.,"real shot spends a round")
	near.hp=0.
	b.step()
	check(u.sight_id!=near.id or u.sight_tick<b.time,"destroyed vehicle cannot retain a live lock")
	print("FIRST close shot tick ",u.last_shot)

func visible_members():
	# Both squads are known to the team. The closer squad's command
	# point is exposed but all its actual survivors are behind a ridge.
	var b:=arena()
	var u:=add(b,0,3,P)
	var hidden:=add(b,1,0,P+Vector2(9,0))
	var visible:=add(b,1,0,P+Vector2(23,0))
	hidden.seen=20
	visible.seen=20
	b.map.tiles[b.map.index(P+Vector2.UP*12.)]=4
	b.map.blockers.clear()
	for i in hidden.people.alive:
		hidden.people.pos[i]=P+Vector2.UP*(24.+i)
		visible.people.pos[i]=P+Vector2.RIGHT*(23.+i)
	check(b.map.clear(P,hidden.pos,true) and not b.map.clear(P,hidden.people.pos[0],true),"command point differs from a real member")
	b.time=1
	u.orient(b.time)
	b.weapons.resolve(b)
	check(u.sight_id==visible.id and u.last_shot==b.time,"occluded squad cannot block a visible target")
	check(u.headway>=22.,"no braking at a vacant command point")

func discipline():
	var b:=arena()
	var u:=add(b,0,1,P)
	var v:=add(b,1,2,P+Vector2.RIGHT*7.)
	v.cooldown.fill(90.)
	v.seen=50
	var at:=u.at_rounds
	for i in 8: b.step()
	check(u.at_rounds==at and u.ammo==100.,"minimum AT range and impenetrable armour")
	v.pos=P+Vector2.RIGHT*45.
	for i in 10:
		b.step()
		if u.at_rounds<at: break
	check(u.at_rounds<at,"AT fires once in range")
	var gun:=add(b,0,2,P+Vector2.DOWN*92.)
	var target:=add(b,1,2,gun.pos+Vector2.RIGHT*12.)
	target.cooldown.fill(90.)
	target.seen=90
	for state in [Battle.Rotation.WAITING,Battle.Rotation.WORKING]:
		gun.state=state
		b.time+=1
		gun.orient(b.time)
		b.weapons.resolve(b)
		check(gun.last_shot<0,"no firing during service")
	for state in [Battle.Rotation.RETURNING,Battle.Rotation.OUTBOUND]:
		gun.state=state
		gun.cooldown.fill(0.)
		b.time+=1
		gun.orient(b.time)
		b.weapons.resolve(b)
		check(gun.last_shot==b.time,"moving unit can defend itself")
		gun.cooldown.fill(0.)
		target.pos=gun.pos+Vector2.RIGHT*84.
		b.time+=1
		gun.orient(b.time)
		b.weapons.resolve(b)
		check(gun.last_shot<b.time,"no distant missions on service route")
		target.pos=gun.pos+Vector2.RIGHT*12.

func meeting(mode:int):
	var b:=arena()
	var one:=add(b,0,2,P-Vector2.RIGHT*19.)
	var two:=add(b,1,2,P+Vector2.RIGHT*19.)
	for u in [one,two]:
		var g=b.groups[u.team]
		var end:=P+Vector2(100 if u.team==0 else -100,0)
		b.issue(g,mode,PackedVector2Array([end-Vector2.DOWN*5.,end+Vector2.DOWN*5.]))
		u.goals=PackedVector2Array([end])
		u.route=u.goals.duplicate()
		u.gun_yaw=PI*.5
		u.cooldown.fill(.2)
	var gap:=INF
	var shots:=[0,0]
	for i in 60:
		b.step()
		gap=minf(gap,one.pos.distance_to(two.pos))
		for q in b.weapons.shots:
			if q[2]=="cannon": shots[q[3]]+=1
		if shots.min()>0 and i>=35: break
		if one.hp<=0. or two.hp<=0.: break
	check(gap>=7.5,"do not drive through a visible opponent "+str(mode))
	check(shots.min()>0,"both vehicles turn, settle and fire "+str(mode))
	check(b.tactics.calls[0]>0,"live neural orders")
	print("MEETING ",mode," minimum gap ",gap," main gun shots ",shots)

func following():
	var b:=arena()
	var g=b.groups[0]
	g.mode=Battle.COLUMN
	var leader:=add(b,0,10,Vector2(100,150))
	var follower:=add(b,0,3,Vector2(90,150))
	for u in [leader,follower]:
		u.goals=PackedVector2Array([Vector2(440,150)])
		u.route=u.goals.duplicate()
	var pauses:=0
	var min_gap:=INF
	for i in 105:
		b.time+=1
		for u in [leader,follower]:
			b.move(u,g)
			u.orient(b.time)
		min_gap=minf(min_gap,leader.pos.x-follower.pos.x)
		if i>5 and not follower.moving: pauses+=1
	check(pauses==0 and min_gap>=3. and follower.pos.x>145.,"fast wheeled follower holds a continuous gap")
	print("FOLLOW pauses ",pauses," minimum gap ",min_gap)

func riverbank():
	var cfg:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/winter/lake/map.json"))
	cfg.battlefield=true
	var b:=Battle.new(427,cfg)
	var g=b.groups[0]
	var u:=add(b,0,Battle.Eras.sku(5,0),Vector2(398.5139,476.1588))
	u.heading=deg_to_rad(-9.)
	u.gun_yaw=u.heading
	var dest:=Vector2(386.6803,470.25)
	u.goals=PackedVector2Array([dest])
	u.route=u.goals.duplicate()
	var changes:=0
	for i in 150:
		b.time+=1
		b.move(u,g)
		u.orient(b.time)
		if (u.pos-u.prev).dot(u.prev-u.before)<-.0001: changes+=1
		check(u.swim or b.map.tiles[b.map.index(u.pos)]!=5,"bank traversal stays dry")
		if u.leg==1: break
	print("BANK gear changes ",changes," ticks ",b.time," distance to goal ",u.pos.distance_to(dest))
	check(changes<=5 and u.pos.distance_to(dest)<.001,"turn along the shore without oscillation")

func _init():
	priority()
	visible_members()
	discipline()
	meeting(Battle.ADVANCE)
	meeting(Battle.COLUMN)
	following()
	riverbank()
	print("CONTACT checks ",checks," failures ",failed)
	quit(int(failed>0))