extends SceneTree
# Phase-two rollouts use the same six opening clashes and metrics as the
# group controller. Only the attacker's subordinate decisions vary.
const Opening=preload("res://tests/group_training.gd")
const Approach=preload("res://sim/approach.gd")
const Battle=Opening.Battle
const N:=Opening.N
const STEPS:=Opening.STEPS
const GOAL:=Vector2(192,192)
const NEIGHBOUR:=45. # 90 metres
var varied:=false

func deploy(b:Battle,g:Battle.Group,kit:Array,x:float) -> float:
	g.size=kit.size()
	g.roster=kit.duplicate()
	g.replenish=false
	g.feed=false
	g.center=Vector2(x,GOAL.y)
	g.entry=Vector2(384*g.team,GOAL.y)
	var heading:=PI*g.team
	var strength:=0.
	for i in g.size:
		var pos:=g.center+Vector2(-cos(heading)*float(i%3)*7.,(i-(g.size-1)*.5)*13.)
		var u:=b.spawn(g,kit[i],pos)
		u.heading=heading
		u.face=heading
		u.gun_yaw=heading
		u.cooldown.fill(0.)
		strength+=u.hp
	return strength

# A nearby hull alone does not provide support. Test a visible contact
# against the live fire-support check (weapon, crew, range, ammo, sight).
func supported(b:Battle,u:Battle.Squad,neighbors:Array,cache:Dictionary) -> bool:
	if neighbors.is_empty(): return false
	for report in b.tactics.siting.contacts(b,u,true):
		if not cache.has(report[0]): cache[report[0]]={}
		var ready:Dictionary=cache[report[0]]
		for v:Battle.Squad in neighbors:
			if v.hold_fire and b.time<v.next_plan-3: continue
			if not ready.has(v.id): ready[v.id]=Approach.supports(b,v,report)
			if ready[v.id]: return true
	return false

func measure(b:Battle,g:Battle.Group,distance:float,strength:float,opposition:float) -> Array:
	var progress:=0.
	var present:=0.
	var shape:=[0.,0.,0.]
	var touched:={}
	var widths:=0.
	var measurements:=0
	var assisted:=0
	var stranded:=0
	var active:=0
	for step in STEPS:
		b.step()
		if step%5!=4: continue
		var line:Array[Battle.Squad]=[]
		var low:=INF
		var high:=-INF
		for u in g.units:
			if u.hp<=0. or u.state!=0 or u.ride or u.staging: continue
			line.append(u)
			low=minf(low,u.pos.y)
			high=maxf(high,u.pos.y)
			var gap:=absf(GOAL.x-u.pos.x)
			var lateral:=absf(u.pos.y-GOAL.y)
			progress+=clampf(1.-gap/distance,0.,1.)*clampf((92.-lateral)/30.,0.,1.)
			if gap<=minf(16.,distance*.34) and lateral<62.:
				present+=1.
				touched[u.id]=true
		active+=line.size()
		if line.size()<2:
			stranded+=line.size()
			continue
		var width:=high-low
		widths+=width
		measurements+=1
		var cache:={}
		for u in line:
			var nearest:=INF
			var neighbors:=[]
			for v in line:
				if v==u: continue
				var gap:=u.pos.distance_to(v.pos)
				nearest=minf(nearest,gap)
				if gap<=NEIGHBOUR: neighbors.append(v)
			if neighbors.is_empty(): stranded+=1
			elif supported(b,u,neighbors,cache): assisted+=1
			for k in 3:
				var band:float=[8.,13.,21.][k]
				var front:=band*(N-1)
				var fit:=maxf(0.,1.-absf(width-front)/front)
				shape[k]+=.45*maxf(0.,1.-absf(nearest-band)/band)+.55*fit
	var alive:=0.
	for u in g.units: alive+=maxf(0.,u.hp)
	var count:=float(N*STEPS/5)
	return [minf(1.,g.damage_dealt/opposition),alive/strength,progress/count,
		touched.size()/float(N),present/count,shape[0]/count,shape[1]/count,shape[2]/count,
		Battle.Pace.metres(widths/maxi(1,measurements)),assisted/count,stranded/float(maxi(1,active))]

func trial(job:Array,model:Variant) -> Array:
	var key:=int(job[1])
	var kind:=key%6
	var seed_id:=47241+key*139
	# A block of twelve keeps each kit on each side. Rotate the column
	# assignment between blocks so all kits see both kinds of orders.
	var variant:=(kind+key/12)%3
	var route:=Battle.COLUMN if varied and variant==2 else Battle.ADVANCE
	var terrain:int=[0,2,3,0,6,5][kind]
	var rival:=kind
	var depth:=40.
	var scale:=1.
	if varied and variant!=0:
		var setup:=RandomNumberGenerator.new()
		setup.seed=seed_id+79
		terrain=[0,2,3,5,6,7][setup.randi_range(0,5)]
		rival=setup.randi_range(0,5)
		depth=setup.randf_range(24.,64.)
		scale=setup.randf_range(.82,1.22)
	var layout:=Opening.Arenas.arena(seed_id,terrain)
	var b:=Battle.new(seed_id,layout)
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var side:=(key/6+kind)%2
	var mode:=int(job[4])
	var intent=b.tactics.intent
	if mode!=0 and model!=null and not intent.install(model): return []
	intent.enabled=mode!=0
	intent.side=side
	intent.recording=mode==2
	intent.rng.seed=int(job[5])
	intent.samples.clear()
	var g:=b.groups[side]
	g.tempo=int(job[2])
	g.density=int(job[3])
	var sign_x:=1.-2.*side
	var distance:=22. if kind in [1,5] else (56. if kind==2 else 103.)
	distance*=scale
	var strength:=deploy(b,g,Opening.KITS[kind],GOAL.x-sign_x*distance)
	var opposition:=deploy(b,b.groups[1-side],Opening.RIVALS[rival],GOAL.x+sign_x*depth)
	b.issue_many([g.id],route,PackedVector2Array([GOAL]),side)
	var metrics:=measure(b,g,distance,strength,opposition)
	return [job[0],metrics,intent.samples]

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass -- jobs.json --sim-serial")
		quit(1)
		return
	var packet=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not packet is Dictionary or not packet.get("jobs") is Array:
		printerr("Invalid intent job packet")
		quit(1)
		return
	varied=packet.get("varied",false)
	for job in packet.jobs:
		if not job is Array or job.size()!=6 or int(job[1])<0 or not int(job[2]) in range(3) or not int(job[3]) in range(3) or not int(job[4]) in range(3):
			printerr("Invalid intent job")
			quit(1)
			return
		var result:=trial(job,packet.get("model"))
		if result.is_empty():
			printerr("Invalid intent rollout ",job[0])
			quit(1)
			return
		print("RESULT ",JSON.stringify(result))
	quit()
