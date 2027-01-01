extends "res://tests/corps.gd"
## Exercise the actual group commander on authored map geometry. Disable
## purchases to hold total force constant. Both controls see the same flags,
## resistance, weather and scheduled skills, with no access to the schedule.
const Board=preload("res://sim/objective_plan.gd")
const CASES:=["empty","crossfire","artillery","warning","reinforce","sectors"]

func form(b:Battle,side:int,at:Vector2,facing:Vector2,models:Array,condition:float) -> bool:
	var g:=b.groups[side] if not b.groups[side].size else b.create(side,"Wing",1)
	g.replenish=false
	g.feed=false
	g.size=models.size()
	g.roster=models.duplicate()
	g.center=Vector2.ZERO
	for j in g.size:
		var mark:=at+facing.orthogonal()*(j%4-1.5)*9.-facing*(j/4)*13.
		if not spawn_at(b,g,models[j],mark,facing.angle()): return false
		g.units[-1].hp*=condition
		g.center+=g.units[-1].pos
	g.center/=g.size
	b.Reinforcements.track_body(g,0)
	return true

func exercise(job:Dictionary,params:Array) -> Dictionary:
	var code:=int(job.case)
	var key:=int(job.seed)
	var side:=int(job.side)
	var foe:=1-side
	var steps:=int(job.steps)
	var b:=Battle.new(key,source)
	b.configure_versus(false)
	b.air.auto_enabled=false
	b.money.fill(0.)
	b.income=0.
	# Production decision order is step -> environment -> strategy at
	# 1,21,... . Suppress our own skill purchases, never the commander.
	b.pilot[side]=true
	b.support.next_review[side]=steps+1
	b.tactics.commanders[side].coordinate=not params.is_empty()
	if not params.is_empty():
		b.tactics.commanders[side].weights=Board.validate({"schema":"objective-1","weights":params})
		if b.tactics.commanders[side].weights!=PackedFloat32Array(params): return {}
	var rng:=RandomNumberGenerator.new()
	rng.seed=key
	var targets:=sectors(b,key%1000+int(job.get("test",false))*2000)
	if code in [0,2,3,4]: targets.resize(1)
	elif code==1: targets.resize(2)
	for i in b.points.size():
		if not targets.has(i): b.point_masks[i]=0
	var n:int=job.get("groups",6)
	placed.clear()
	occupied.clear()
	var attack:=Vector2.RIGHT if not side else Vector2.LEFT
	attack=attack.rotated(rng.randf_range(-.52,.52))
	for j in n:
		var target:=b.points[targets[j%targets.size()]]
		var depth:float=rng.randf_range(100.,162.)+26.*float(j/5)
		var band:=((j/targets.size())%5-2)*52.
		var center:=target-attack*depth+attack.orthogonal()*band
		var force:=[2,1,8,2,3,1] if j%2==0 else [8,9,2,11,3,1]
		if n>=12: force=KITS[(j+key)%KITS.size()]
		if not form(b,side,center,attack,force,.30 if code==4 and j==0 else 1.): return {}
	if code in [1,4,5]:
		var opposition:=maxi(2,n*2/3) if code!=4 else 2
		for j in opposition:
			var index:int=targets[j%targets.size()]
			var center:=b.points[index]+attack*(24.+j%3*16.)+attack.orthogonal()*((j/targets.size())%5-1)*39.
			var force:Array=[2,1,7,1,9,0] if n<12 else KITS[(key+j+1)%KITS.size()]
			if not form(b,foe,center,-attack,force,1.): return {}
			b.owner[index]=foe
	# A high public threat estimate can be a false alarm. Independent
	# enemy readiness is private even in an exercise with a fixed strike.
	var alert:bool=job.get("alert",false)
	if alert: b.readiness(side).level=1
	if code in [3,5]: b.readiness(foe).level=1
	var first:=b.points[targets[0]]
	var first_capture:=-1
	var owned:=0
	var present:=0
	var secured:=0
	var checks:=0
	var marks:={}
	var previous:={}
	var switches:=0
	var initial:=b.living.duplicate()
	var sums:=[0.,0.]
	for u:Battle.Squad in initial: sums[u.team]+=u.model.price
	var ledger:=Risk.new()
	var denial:=steps-62
	var accepted:=0
	var blast_loss:=0
	for tick in steps:
		if code in [1,2,5] and tick==35:
			b.support.batteries[foe].available=0
			accepted+=int(b.support.request(b,foe,"artillery",first))
		if code in [3,5] and tick==denial:
			accepted+=int(b.support.request(b,foe,"nuclear",first))
		var strike:=b.support.nukes[foe]
		b.step()
		if b.time%20==1 and not b.deathmatch:
			for g in b.groups:
				if g.team!=side: continue
				if previous.has(g.id) and previous[g.id]!=g.objective: switches+=1
				previous[g.id]=g.objective
		if strike.impact==b.time: blast_loss+=strike.impact_losses[side]
		if b.time%5==0:
			ledger.sample(b)
			for i in targets:
				if not b.point_masks[i]: continue
				checks+=1
				if b.presence[i]&(side+1): present+=1
				if b.owner[i]==side or b.presence[i]&(side+1): secured+=1
				if b.owner[i]!=side: continue
				if not (b.presence[i]&(foe+1)) and b.scoring_point(side,i): owned+=1
				marks[i]=true
				if first_capture<0: first_capture=b.time
		if b.winner>=0: break
	var loss:=[0.,0.]
	var deaths:=0
	for u:Battle.Squad in initial:
		loss[u.team]+=u.model.price*(1.-clampf(u.hp/u.model.hp,0.,1.))
		if u.team==side and u.hp<=0.: deaths+=1
	var control:=float(owned)/maxi(1,checks)
	var reach:=float(present)/maxi(1,checks)
	var conversion:=float(marks.size())/targets.size()
	var survival:=1.-float(loss[side])/maxf(1.,sums[side])
	var trade:=float(loss[foe])/maxf(1.,sums[foe])
	var risk:Dictionary=ledger.results()[side]
	# Keep the presence metric separate. A secured point continues scoring
	# when the last badge clears it, so there is no reward for camping.
	var quality:float=.40*control+.20*conversion+.17*secured/maxi(1,checks)+.24*survival+.09*trade-.38*risk.penalty-.007*switches/n
	return {"score":quality,"controlled":control,"reached":reach,"converted":conversion,
		"survival":survival,"trade":trade,"penalty":risk.penalty,"excess_seconds":risk.excess_seconds,
		"lingering_seconds":risk.lingering_seconds,"shared_seconds":risk.shared_seconds,
		"nuclear_seconds":risk.nuclear_seconds,"barrage_seconds":risk.barrage_seconds,
		"peak_badges":risk.peak_badges,"lost":deaths,"blast_tick_loss":blast_loss,"first":first_capture,
		"skills":accepted,"shells":b.support.batteries[foe].landed,"nukes":b.support.nukes[foe].launches,
		"calls":b.tactics.commanders[side].calls[side],"switches":switches,"units":initial.size(),
		"spawn":hash(placed),"map":map_id,"case":CASES[code],"seed":key,"side":side,"alert":alert}

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Supply a strategy exercise packet")
		quit(1)
		return
	var packet=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not load_field(packet.map):
		quit(1)
		return
	for job in packet.jobs:
		for weights in packet.candidates:
			var row:=exercise(job,weights)
			if row.is_empty() or row.calls<=0:
				printerr("Invalid exercise ",job)
				quit(1)
				return
			print("STRATEGY ",JSON.stringify(row))
	quit()
