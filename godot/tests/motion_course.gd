extends SceneTree
# Fixed-step training course. The inputs below are observations / intents;
# only Battle.move and the production chassis code are allowed to move units.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const LENGTH:=135
const TRIALS:=5
var b:Battle

func setup():
	var cells:=PackedByteArray()
	cells.resize(90*90)
	cells.fill(1)
	b=Battle.new(9047,{"extent":720,"grid":cells,"elevation":[]})
	b.pilot=[false,false]
	b.groups[0].mode=Battle.ADVANCE

func score(seed_value:int,count:int) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var loss:=0.
	var stalls:=0
	var reversals:=0
	var lurch:=0.
	var advanced:=0.
	var arrivals:=0
	var forced:=0
	var peak:=0.
	var g=b.groups[0]
	for trial in count:
		var scene:=trial%TRIALS
		var id:int=[1,2,3,8,9,13,17][rng.randi_range(0,6)]
		if scene==0: id=[0,6,7][rng.randi_range(0,2)]
		var start:=Vector2(220,100)
		var u:Squad=b.spawn(g,id,start)
		var top:float=u.model.speed*u.speed[1]
		var leg:=top*rng.randf_range(5.,11.) if scene==4 else 510.
		u.goals=PackedVector2Array([start+Vector2(leg,0.)])
		u.route=u.goals.duplicate()
		u.pace=rng.randi_range(1,2) if scene==0 else 0
		var run:=rng.randi_range(14,27)
		var previous:=0.
		var last_dir:=0.
		var stopped:=false
		var arrived:=false
		var cost:=0.
		for t in LENGTH:
			b.time=t+1
			b.map.budget=12
			var ideal:=1.
			match scene:
				0: # March under fire, independent of individual rifle stance.
					u.engaged_until=b.time+1
					ideal=.42 if u.pace==1 else .57
				1: # Partly obscured hostile moving across the firing lane.
					if t>=run and t<93:
						var gap:=maxf(0.,float(run+10-t)*top*.17)
						if rng.randf()>.21:
							u.close_tick=t
							u.headway=15.+gap+rng.randf_range(-1.4,1.4)
						ideal=minf(1.,gap/top)
						if gap==0.: forced+=1
				2: # Intermittent pressure to back out of a contested lane.
					if t==run or t==run+12 or t==run+24:
						u.avoid_until=b.time+rng.randi_range(7,11)
						u.avoid=u.pos-Vector2.RIGHT*18.
					if t>=run and t<run+33: ideal=-.42
				3: # Short contact pulses and alternating pace decisions.
					u.engaged_until=t+1
					u.approach_speed=rng.randf_range(.67,1.)
					if t%8==0: u.pace=rng.randi_range(0,2)
					ideal=.82*[1.,.59,.74][u.pace]
				4: # Brake to an exact endpoint without overshoot.
					ideal=minf(1.,sqrt(maxf(0.,(start.x+leg-u.pos.x)/top)))
			b.move(u,g)
			u.orient(b.time)
			var v:float=(u.pos.x-u.prev.x)/(Battle.DT*top)
			var diff:=absf(v-previous)
			peak=maxf(peak,diff)
			lurch+=diff*diff
			cost+=pow(v-ideal,2.)+1.3*diff*diff
			if absf(v)<.004:
				if absf(previous)>.004 and not arrived:
					stalls+=1
					stopped=true
			else:
				if stopped and absf(last_dir)>0.:
					cost+=.55
				stopped=false
				if last_dir*v<0.:
					reversals+=1
					cost+=1.4
				last_dir=signf(v)
			previous=v
			if not arrived and u.leg>=u.goals.size():
				arrived=true
				arrivals+=1
		if scene==4 and not arrived: cost+=100.
		loss+=cost
		advanced+=u.pos.x-start.x
		g.units.clear()
		b.living.clear()
	return {"cost":loss/count,"stops":stalls,"reversals":reversals,"step_variation":lurch/count,"peak_delta":peak,"progress_m":advanced*2./count,"arrivals":arrivals,"standoff_ticks":forced,"cases":count}

func stop_and_resume() -> bool:
	var g:=b.groups[0]
	var u:=b.spawn(g,1,Vector2(120,144))
	var mark:=Vector2(203,144)
	u.goals=PackedVector2Array([mark])
	u.route=u.goals.duplicate()
	var previous:=0.
	var braking_steps:=0
	for t in 105:
		b.time=t+1
		b.move(u,g)
		u.orient(b.time)
		var dx:=u.pos.x-u.prev.x
		if dx<0. or u.pos.x>mark.x: return false
		if dx>0. and dx<previous-.005: braking_steps+=1
		previous=dx
	if braking_steps<4 or u.pos.distance_to(mark)>.001 or u.moving: return false
	u.settle_until=b.time+5
	u.lane_held=true
	g.mode=Battle.MOVE
	g.line=PackedVector2Array([mark+Vector2.RIGHT*90.])
	b.assign(g,u,0)
	if u.lane_held or u.settle_until>=b.time: return false
	g.mode=Battle.ADVANCE
	g.retreat=true
	u.settle_until=b.time+5
	u.avoid_until=b.time+5
	u.avoid=mark-Vector2.RIGHT*10.
	b.time+=1
	b.move(u,g)
	return u.pos.x>mark.x

func _init():
	setup()
	var result:=score(312418,120)
	print("MOTION ",JSON.stringify(result))
	var pace=preload("res://sim/ground_pace.gd")
	var fallback_ok:bool=pace.read_policy("res://missing_motion.json")==pace.INITIAL
	var broken:Dictionary=pace.policy.duplicate()
	for bad in [null,0.,"oops",INF]:
		broken.follow=bad
		fallback_ok=fallback_ok and pace.validated({"parameters":broken})==pace.INITIAL
	if not stop_and_resume():
		printerr("FAIL final brake, new order reset or retreat override")
		quit(1)
		return
	if not fallback_ok or result.arrivals!=24 or result.reversals>60 or result.stops>240 or result.step_variation>1. or result.progress_m<190. or result.peak_delta>.9 or result.cost>11.:
		printerr("FAIL motion control or policy fallback")
		quit(1)
		return
	quit()
