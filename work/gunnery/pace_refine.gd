extends "res://tests/motion_course.gd"
## Focused second pass after a high braking gain caused repeated reversals.
## Keep the held-out seeds completely outside search and development.
const Pace=preload("res://sim/ground_pace.gd")
const Convoy=preload("res://tests/convoy_course.gd")
const TRAIN:=42500000
const DEV:=42510000
const TEST:=42520000
const ROUNDS:=5
const POPULATION:=12
var traffic:Convoy

func run_course(parameters:Dictionary,first:int,solo:int,lanes:int) -> Dictionary:
	Pace.policy=parameters
	var single:=score(first,solo)
	var convoy:=traffic.score(first+1000,lanes)
	var cost:float=single.cost+convoy.cost+5.*convoy.congestion
	# A lower average error can hide oscillation. Explicitly penalise
	# reversals, lurch and short stops as well as the original objective.
	var quality:float=cost+4.*single.reversals/solo+.32*single.stops/solo+.6*single.step_variation
	quality+=2.*maxf(0.,single.reversals-.45*solo)+5.*(convoy.flags-convoy.reached)
	return {"parameters":parameters,"single":single,"convoy":convoy,"objective":cost,"quality":quality}

func valid(old:Dictionary,result:Dictionary) -> bool:
	var a:Dictionary=old.single
	var b1:Dictionary=result.single
	var c:Dictionary=old.convoy
	var d:Dictionary=result.convoy
	return result.objective<old.objective and b1.arrivals==b1.cases/5 and b1.peak_delta<.9 and b1.cost<11. \
		and b1.reversals<=.5*b1.cases and b1.reversals<=a.reversals and b1.stops<=2*b1.cases and b1.step_variation<1. \
		and b1.progress_m>=a.progress_m*.98 and b1.cost<=a.cost*1.08 and d.progress_m>=c.progress_m*.98 \
		and d.reached==d.flags and d.cost<=c.cost*1.01 and d.congestion<c.congestion*.95 \
		and d.reversals<=c.reversals and d.creep_starts<=c.creep_starts and d.overlap<=c.overlap and d.blocked<=c.blocked and d.crashes<=c.crashes

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(2)
		return
	setup()
	traffic=Convoy.new()
	var gen:=RandomNumberGenerator.new()
	gen.seed=982701
	var initial:=Pace.policy.duplicate()
	var center:=initial.duplicate()
	var finalists:=[]
	for epoch in ROUNDS:
		var pool:=[]
		for j in POPULATION:
			var p:=center.duplicate()
			if j>0:
				for key in Pace.BOUNDS:
					var limits:Array=Pace.BOUNDS[key]
					var width:float=(limits[1]-limits[0])*.23*pow(.75,epoch)
					p[key]=snappedf(clampf(gen.randfn(center[key],width),limits[0],limits[1]),.001)
			pool.append(run_course(p,TRAIN+epoch*1800,60,16))
		pool.sort_custom(func(a,c):return a.quality<c.quality)
		for key in Pace.BOUNDS:
			center[key]=snappedf((pool[0].parameters[key]+pool[1].parameters[key]+pool[2].parameters[key])/3.,.001)
		finalists.append(pool[0].parameters)
		finalists.append(center.duplicate())
		print("REFINE ",epoch," best ",pool[0].quality)
	var current:=run_course(initial,DEV,180,48)
	var scores:=[]
	for p in finalists:
		var result:=run_course(p,DEV,180,48)
		result.eligible=valid(current,result)
		scores.append(result)
	scores.sort_custom(func(a,c):return a.eligible if a.eligible!=c.eligible else a.quality<c.quality)
	var selected:Dictionary=scores[0].parameters
	var old:=run_course(initial,TEST,600,192)
	var winner:=run_course(selected,TEST,600,192)
	var report:={"training":{"seed":TRAIN,"epochs":ROUNDS,"population":POPULATION},"dev_baseline":current,"scores":scores,
		"initial":old,"final":winner,"passed":scores[0].eligible and valid(old,winner)}
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("REFINE passed ",report.passed," ",old.objective," -> ",winner.objective)
	quit()
