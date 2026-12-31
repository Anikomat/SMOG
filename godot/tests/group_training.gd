extends SceneTree
# Headless worker for work/group/train.cjs. The agent only sees its normal
# contacts. Full rosters are used here to score the outcome after each step.
const Battle=preload("res://sim/battle.gd")
const Policy=Battle.Group.Policy
const Arenas=preload("res://tests/arenas.gd")
const KITS:=[[2,1,8,10,9,3],[0,6,0,7,6,0],[2,0,7,10,6,3],[8,1,9,3,12,8],[11,2,10,3,1,9],[0,0,7,6,0,7]]
const RIVALS:=[[1,7,2,0],[0,6,0,0],[1,0,6,7],[8,1,3,9],[2,10,7,1],[6,0,7,0]]
const STEPS:=160
const N:=6

func deploy(b,g,kit:Array,x:float,heading:float) -> float:
	g.size=kit.size()
	g.roster=kit.duplicate()
	g.replenish=false
	g.feed=false
	g.center=Vector2(x,192)
	g.entry=Vector2(0 if heading==0. else 384,192)
	var strength:=0.
	for i in g.size:
		var pos:Vector2=g.center+Vector2(-cos(heading)*float(i%3)*7.,(i-(g.size-1)*.5)*13.)
		var u=b.spawn(g,kit[i],pos)
		u.heading=heading
		u.face=heading
		u.gun_yaw=heading
		u.cooldown.fill(0.)
		strength+=u.hp
	return strength

func trial(key:int,tempo:int,density:int) -> Array:
	var kind:=key%6
	var seed_id:=47241+key*139
	var layout:=Arenas.arena(seed_id,[0,2,3,0,6,5][kind])
	var b:=Battle.new(seed_id,layout)
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var side:=(key/6+kind)%2
	var sign_x:=1.-2.*side
	var g:=b.groups[side]
	var enemy:=b.groups[1-side]
	g.tempo=tempo
	g.density=density
	var distance:=22. if kind in [1,5] else (56. if kind==2 else 103.)
	var goal:=Vector2(192,192)
	var start:=goal.x-sign_x*distance
	var strength:=deploy(b,g,KITS[kind],start,PI*side)
	var opposition:=deploy(b,enemy,RIVALS[kind],goal.x+sign_x*40.,PI*(1-side))
	b.issue_many([g.id],b.ADVANCE,PackedVector2Array([goal]),side)
	var progress:=0.
	var present:=0.
	var shape:=[0.,0.,0.]
	var touched:={}
	var widths:=0.
	var measurements:=0
	for step in STEPS:
		b.step()
		if step%5!=4: continue
		var line:=[]
		for u in g.units:
			if u.hp<=0. or u.state!=0 or u.ride or u.staging: continue
			line.append(u)
			var gap:=absf(goal.x-u.pos.x)
			var lateral:=absf(u.pos.y-goal.y)
			var delta:=clampf(1.-gap/distance,0.,1.)*clampf((92.-lateral)/30.,0.,1.)
			progress+=delta
			if gap<=minf(16.,distance*.34) and lateral<62.:
				present+=1.
				touched[u.id]=true
		# Combine nearest-neighbour spacing with the whole line's width.
		# Fixed denominator prevents a lone survivor scoring perfect cohesion.
		var low:=INF
		var high:=-INF
		for u in line:
			low=minf(low,u.pos.y)
			high=maxf(high,u.pos.y)
		if line.size()<2: continue
		var width:=high-low
		widths+=width
		measurements+=1
		for i in line.size():
			var nearest:=INF
			for j in line.size():
				if i!=j: nearest=minf(nearest,line[i].pos.distance_to(line[j].pos))
			if nearest==INF: continue
			for k in 3:
				var band:float=[8.,13.,21.][k]
				var front:=band*(N-1)
				var fit:=maxf(0.,1.-absf(width-front)/front)
				shape[k]+=.45*maxf(0.,1.-absf(nearest-band)/band)+.55*fit
	var alive:=0.
	for u in g.units: alive+=maxf(0.,u.hp)
	var samples:=float(N*STEPS/5)
	return [minf(1.,g.damage_dealt/opposition),alive/strength,progress/samples,
		touched.size()/float(N),present/samples,shape[0]/samples,shape[1]/samples,shape[2]/samples,Battle.Pace.metres(widths/maxi(1,measurements))]

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		print("Run node work/group/train.cjs from the project root")
		quit()
		return
	var jobs=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	for job in jobs:
		Policy.rows=job[4]
		if not Policy.valid(Policy.rows):
			printerr("Invalid policy")
			quit(1)
			return
		print("RESULT ",JSON.stringify([job[0],trial(int(job[1]),int(job[2]),int(job[3]))]))
	quit()
