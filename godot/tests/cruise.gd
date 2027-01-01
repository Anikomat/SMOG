extends SceneTree
## Open road, no opponents or terminal braking. Use actual orders, pathfinding,
## vehicle movement, collision resolution and orientation for every measurement.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const Group=Battle.Group
const Commands=preload("res://sim/player_commands.gd")
const STEPS:=240
var failures:=0
var measure:="--measure" in OS.get_cmdline_user_args()

func check(ok:bool,label:String):
	if ok or measure: return
	printerr("FAIL ",label)
	failures+=1

func field(models:Array) -> Battle:
	var cells:=PackedByteArray()
	cells.resize(120*120)
	cells.fill(1)
	var b:=Battle.new(7865,{"extent":960,"grid":cells,"elevation":[]})
	b.pilot=[false,false]
	b.tactics=null
	var g:=b.groups[0]
	g.entry=Vector2(2,500)
	g.center=Vector2(165,500)
	g.size=models.size()
	g.roster.assign(models)
	for i in models.size(): b.spawn(g,models[i],g.center+Vector2(0,i*10))
	return b

func tick(b:Battle):
	b.time+=1
	b.map.budget=24
	b.advance()
	b.spacing.apply(b.living,b.map)
	b.transport.after_move(b)
	b.follow_members()
	b.traffic.rebuild(b)
	b.traffic.contacts(b)
	for u in b.living: u.orient(b.time)

func place(u:Squad,p:Vector2):
	u.pos=p
	u.prev=p
	u.before=p

func run(label:String,mode:int,density:int,models:Array,spear:=false):
	var b:=field(models)
	var g:=b.groups[0]
	g.density=density
	g.columns=1
	var front:=PackedVector2Array([Vector2(1100,423),Vector2(1100,577)])
	var axis:=PackedVector2Array([Vector2(1030,500),Vector2(1100,500)])
	if spear: b.issue_many([0],mode,axis)
	else: b.issue(g,mode,front if mode==b.ADVANCE else axis)
	var start:=PackedVector2Array()
	for i in g.size:
		var u:=g.units[i]
		# Independent orders sharing a through lane. There is no file or
		# spearhead leader to mask a traffic-controller oscillation.
		if mode==b.MOVE: u.goals=PackedVector2Array([axis[-1]])
		var p:=Vector2(165,u.goals[0].y) if mode==b.ADVANCE else Vector2(165.-i*11.,500)
		place(u,p)
		start.append(p)
	b.traffic.rebuild(b)
	var largest:=0.
	var stalls:=0
	var brakes:=0
	var variance:=0.
	var collisions:=0
	var gap:=INF
	var above:=0
	var speed:=PackedFloat64Array()
	speed.resize(g.size)
	for t in STEPS:
		tick(b)
		for i in g.size:
			var u:=g.units[i]
			var now:=u.pos.distance_to(u.prev)/Battle.DT
			if now>u.model.speed*u.speed[1]+.01: above+=1
			if u.last_collision==b.time: collisions+=1
			if mode!=b.ADVANCE and i>0: gap=minf(gap,u.pos.distance_to(g.units[i-1].pos))
			if t>=25:
				var delta:=speed[i]-now
				if now<.05 and speed[i]>=.05: stalls+=1
				if delta>1.: brakes+=1
				largest=maxf(largest,delta)
				variance+=delta*delta
			speed[i]=now
	var lo:=INF
	var hi:=-INF
	var mean:=0.
	for i in g.size:
		var x:=g.units[i].pos.x
		lo=minf(lo,x)
		hi=maxf(hi,x)
		mean+=(x-start[i].x)*2./g.size
	print("CRUISE ",label," ",JSON.stringify({"stops":stalls,"hard_brakes":brakes,
		"max_drop_kmh":snappedf(largest*7.2,.01),"rms_delta_kmh":snappedf(sqrt(variance/((STEPS-25)*g.size))*7.2,.001),
		"spread_m":snappedf((hi-lo)*2.,.1),"mean_m":snappedf(mean,.1),"collisions":collisions,
		"min_gap_m":snappedf(gap*2.,.1) if is_finite(gap) else null,"overspeed":above}))
	check(stalls==0 and brakes==0,label+" continuous travel")
	check(above==0 and collisions==0 and gap>=3.5,label+" caps and clearance")
	check(mean>570.,label+" keeps moving")
	if mode==b.ADVANCE: check(hi-lo<70.,label+" mixed cruising band")

func curve(model:int,amplitude:float):
	var b:=field([model])
	var g:=b.groups[0]
	var u:=g.units[0]
	var axis:=PackedVector2Array()
	for x in range(20,661,20):
		axis.append(Vector2(165+x,500+amplitude*sin(x*.011)))
	Commands.apply(b,Commands.order([0],b.COLUMN,axis))
	b.traffic.rebuild(b)
	var ceiling:float=u.model.speed*u.speed[1]
	var worst:=0.
	var slip:=0.
	var passed:=0
	for t in STEPS:
		var leg:=u.leg
		tick(b)
		var delta:=u.pos-u.prev
		var turn:=angle_difference(u.turn_from,u.heading)
		slip=maxf(slip,absf(delta.cross(Vector2.from_angle(u.turn_from+turn*.5))))
		if t>30: worst=maxf(worst,absf(ceiling-delta.length()/Battle.DT))
		if u.leg!=leg:
			passed+=1
			var mark:=u.goals[leg]
			var near:=Geometry2D.get_closest_point_to_segment(mark,u.prev,u.pos)
			check(u.leg==leg+1 and mark.distance_to(near)<.02,"touch each intermediate mark")
	print("CURVE ",model," amplitude ",amplitude," worst km/h ",snappedf(worst*7.2,.001)," slip ",slip," marks ",passed)
	check(passed>=15 and g.line==axis and u.leg<u.goals.size(),"preserve hand-drawn corridor")
	check(worst<.05 and slip<.0004,"steady cruise through gentle bends without lateral sliding")

func corner():
	var b:=field([2])
	var u:=b.groups[0].units[0]
	u.swim=false
	# The next mark is reachable, but continuing the old tangent enters water.
	var p:=Vector2(199.,200.01)
	place(u,p-Vector2(.2,0))
	u.before=u.prev-Vector2(1.6,0)
	var left:=Battle.Drive.advance(u,b.map,p,8.,Battle.DT)
	var q:=p+Vector2(20.,-.6)
	b.map.tiles[b.map.index(p+Vector2(1.2,0))]=5
	check(left>.1 and u.pos==p and b.map.passable(p,q,false,u.clearance),"shallow bend at bank")
	Battle.Drive.advance(u,b.map,q,8.,left)
	check(u.pos==p,"never carry speed into blocked ground")
	b.map.tiles.fill(1)
	Battle.Drive.advance(u,b.map,p+Vector2(0.,30.),8.,left)
	check(u.pos==p,"no extra distance on a right-angle turn")

func _init():
	for model in [2,3]:
		curve(model,.5)
		curve(model,12.)
	corner()
	for density in 3:
		run("front-%d"%density,Battle.ADVANCE,density,[2,1,8,2,3,2])
	run("file",Battle.COLUMN,1,[2,8,3,1,8])
	run("spear",Battle.COLUMN,1,[2,8,3,1,8],true)
	run("rolling",Battle.COLUMN,1,[10,3,8,2,3])
	run("lane",Battle.MOVE,1,[10,3,8,2,3])
	quit(int(failures>0))
