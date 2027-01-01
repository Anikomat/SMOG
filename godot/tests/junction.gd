extends SceneTree
## Real road junction at freight E. Three vehicle groups approach one point.
## Measure the last 20 s separately so a parked formation cannot hide mixing
## or a turn made on the way to the objective.
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const Maps=Battle.Maps
const GROUPS:=3
const MEMBERS:=14
const LAST:=520
const SAMPLE:=100
const COUNT:=GROUPS*MEMBERS
const WINDOW:=25
const DRIFT:=2.
var failures:=0
var trace:=-1

func check(ok:bool,label:String):
	if not ok:
		failures+=1
		printerr("FAIL ",label)

static func arrival(mode:int,individual:bool,detail:=-1) -> Session:
	var s:=Session.new(Maps.load_map(Maps.folder("freight")))
	var b:=s._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var target:Vector2=b.points[b.point_ids.find("E")]
	if detail>=0:
		for key:int in b.map.structures.nearby(target,60.):
			if b.map.structures.closed[key]: print("WALL ",b.map.structures.boxes[key])
	var ids:=[]
	var axis:=Vector2(1.,.2).normalized()
	var across:=axis.orthogonal()
	for i in GROUPS:
		var g=b.groups[0] if not i else b.create(0,"column",1)
		g.replenish=false
		g.feed=false
		g.center=target-axis*160.+across*64.*(i-1)
		g.size=MEMBERS
		ids.append(g.id)
		for j in MEMBERS: g.roster.append([2,1,8,3,2,9,11][j%7])
		for j in MEMBERS:
			var p:Vector2=g.center+across*((j%4)-1.5)*11.-axis*12.*floori(j/4.)
			var u=b.spawn(g,g.roster[j],p)
			u.heading=axis.angle()
			u.face=u.heading
	b.traffic.rebuild(b)
	var route:=PackedVector2Array([target])
	if individual:
		for id in ids: b.issue_many([id],mode,route)
	else: b.issue_many(ids,mode,route)
	return s

func test(mode:int,individual:bool):
	var s:=arrival(mode,individual,trace)
	var b:=s._battle
	var target:Vector2=b.points[b.point_ids.find("E")]
	var turns:=0
	var moving:=0
	var restarts:=0
	var creeping:=0
	var latest:=PackedInt32Array()
	var restart_pos:=PackedVector2Array()
	latest.resize(COUNT)
	latest.fill(-WINDOW)
	restart_pos.resize(COUNT)
	var spread:=0
	var touches:=0
	var closest:=INF
	var moves:=PackedFloat32Array()
	var prev:=PackedVector2Array()
	var on:=PackedByteArray()
	moves.resize(COUNT)
	prev.resize(COUNT)
	on.resize(COUNT)
	var goal_gap:=INF
	for u in b.living:
		for v in b.living:
			if v.id<=u.id: continue
			goal_gap=minf(goal_gap,u.goals[-1].distance_to(v.goals[-1]))
	for t in LAST:
		b.step()
		if trace>=0 and t%8==0 and t>175:
			var vehicle:=b.living[trace]
			var pending:=vehicle.route.slice(vehicle.waypoint)
			var list:=[]
			for v in b.living:
				if v==vehicle or v.pos.distance_to(vehicle.pos)>8.: continue
				list.append([v.id,v.pos.snapped(Vector2.ONE*.1),v.leg])
			print("STEP ",t," p ",vehicle.pos," leg ",vehicle.leg," goal ",vehicle.goals[-1]," r ",pending," yaw ",snappedf(vehicle.heading,.01)," shift ",vehicle.shunt_left," retry ",vehicle.route_attempt," yielded ",vehicle.yield_until>=b.time," others ",list)
		# Warm up the restart window so a stop straddling the 20 s
		# observation boundary cannot be silently dropped.
		if t<LAST-SAMPLE-WINDOW: continue
		var sample:=t>=LAST-SAMPLE
		for u in b.living:
			var delta:Vector2=u.pos-u.prev
			if delta.length()>.02:
				if sample and prev[u.id].dot(delta.normalized())<-.35: turns+=1
				if not on[u.id] and prev[u.id]!=Vector2.ZERO:
					# A pivot followed by a long leg is normal. Flag a
					# second start less than 4 metres from the previous
					# one within five seconds, including across turns.
					if sample:
						restarts+=1
						if t-latest[u.id]<=WINDOW and u.prev.distance_to(restart_pos[u.id])<DRIFT: creeping+=1
					latest[u.id]=t
					restart_pos[u.id]=u.prev
				prev[u.id]=delta.normalized()
				if sample:
					moves[u.id]+=delta.length()
					moving+=1
				on[u.id]=1
			else: on[u.id]=0
			if not sample: continue
			for v in b.living:
				if v.id<=u.id: continue
				var gap:float=u.pos.distance_to(v.pos)-(1.14 if u.role==2 else .89)-(1.14 if v.role==2 else .89)
				closest=minf(closest,gap)
				if gap<0.: touches+=1
				if gap<3.: spread+=1
	var moving_cars:=0
	var arrived:=0
	var close:=0
	var worst:=0.
	for u in b.living:
		var error:float=u.pos.distance_to(u.goals[-1])
		worst=maxf(worst,error)
		if moves[u.id]>.5: moving_cars+=1
		if u.leg>=u.goals.size(): arrived+=1
		if error<8.: close+=1
		if "--detail" in OS.get_cmdline_user_args() and (moves[u.id]>.5 or error>=8.):
			print("HULL ",u.id," model ",u.model.id," p ",u.pos," end ",u.goals[-1]," travelled ",moves[u.id]," retry ",u.route_attempt," vx ",u.moving)
	print("JUNCTION mode ",mode," separate ",individual," E ",target," arrivals ",arrived," close ",close," far ",snappedf(worst,.1)," moved ",moving_cars," car_steps ",moving," reversals ",turns," restarts ",restarts," creeping ",creeping," overlap ",touches," near ",spread," min ",snappedf(closest,.01)," goals ",snappedf(goal_gap,.01))
	check(b.living.size()==COUNT,"survives")
	check(touches==0,"no stacking after arrival")
	check(turns==0 and creeping==0,"no repeated shuffling")
	check(arrived==COUNT and worst<.001,"reach every final mark")

func _init():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--track="): trace=int(arg.get_slice("=",1))
	for mode in [Battle.MOVE,Battle.ADVANCE]:
		for individual in [false,true]:
			if trace>=0 and (mode!=Battle.MOVE or individual==("--together" in OS.get_cmdline_user_args())): continue
			test(mode,individual)
	print("JUNCTION failures ",failures)
	quit(int(failures>0))
