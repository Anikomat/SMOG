extends "res://tests/motion_course.gd"
## Offline cross-entropy policy search. This runs the production Godot
## controller, not a surrogate. The held-out split never ranks a candidate.
const Pace=preload("res://sim/ground_pace.gd")
const Convoy=preload("res://tests/convoy_course.gd")
const BOUNDS:=Pace.BOUNDS
const INITIAL:=Pace.INITIAL
const STEPS:=6
const POP:=16
const ELITES:=4
const TRAIN_SEED:=87125
const HOLDOUT:=312418
const DENSE_TRAIN:=12
const DENSE_HOLDOUT:=48
const AUDIT:=880799

static func objective(single:Dictionary,traffic:Dictionary) -> float:
	if traffic.is_empty(): return single.cost
	return single.cost+traffic.cost+5.*traffic.congestion

func _init():
	setup()
	var args:=OS.get_cmdline_user_args()
	var dense:="--solo" not in args
	var installed:=Pace.policy.duplicate()
	var traffic:=Convoy.new() if dense else null
	if "--probe" in args:
		print("MOTION probe ",score(444201,10))
		if dense: print("CONVOY probe ",traffic.score(444277,4))
		quit()
		return
	var gen:=RandomNumberGenerator.new()
	gen.seed=942172
	var mean:Dictionary=Convoy.REFERENCE.duplicate() if dense else INITIAL.duplicate()
	var sigma:={}
	for k in BOUNDS:
		sigma[k]=(BOUNDS[k][1]-BOUNDS[k][0])*.39
	var best:=INF
	var candidate:=mean.duplicate()
	for epoch in STEPS:
		var population:=[]
		for i in POP:
			var p:=candidate.duplicate()
			if i>0:
				for k in BOUNDS:
					var r:Array=BOUNDS[k]
					p[k]=snappedf(clampf(gen.randfn(mean[k],sigma[k]),r[0],r[1]),.001)
			Pace.policy=p
			var result:=score(TRAIN_SEED,45)
			var convoy:=traffic.score(Convoy.TRAIN,DENSE_TRAIN) if dense else {}
			var cost:=objective(result,convoy)
			population.append({"p":p,"cost":cost})
			if cost<best:
				best=cost
				candidate=p
		population.sort_custom(func(x,y): return x.cost<y.cost)
		for k in BOUNDS:
			var avg:=0.
			for i in ELITES: avg+=float(population[i].p[k])/ELITES
			var spread:=0.
			for i in ELITES: spread+=pow(population[i].p[k]-avg,2.)/ELITES
			mean[k]=avg
			sigma[k]=maxf(sqrt(spread),(BOUNDS[k][1]-BOUNDS[k][0])*.06)
		print("MOTION fit ",epoch+1," best ",best)
	Pace.policy=Convoy.REFERENCE if dense else INITIAL
	var initial:=score(HOLDOUT,120)
	var before:=traffic.score(Convoy.HOLDOUT,DENSE_HOLDOUT) if dense else {}
	Pace.policy=candidate
	var final:=score(HOLDOUT,120)
	var after:=traffic.score(Convoy.HOLDOUT,DENSE_HOLDOUT) if dense else {}
	print("MOTION initial ",JSON.stringify(initial))
	print("MOTION final ",JSON.stringify(final))
	print("MOTION parameters ",JSON.stringify(candidate))
	if dense:
		print("CONVOY initial ",JSON.stringify(before))
		print("CONVOY final ",JSON.stringify(after))
		# Independent sensitivity report only. Never rank candidates by it.
		Pace.policy=Convoy.REFERENCE
		print("AUDIT initial ",JSON.stringify(traffic.score(AUDIT,96)))
		Pace.policy=candidate
		print("AUDIT final ",JSON.stringify(traffic.score(AUDIT,96)))
	var eligible:bool=objective(final,after)<objective(initial,before) and final.arrivals==24 and final.peak_delta<.9 and final.cost<11.
	if dense:
		eligible=eligible and after.reached==after.flags and after.cost<=before.cost*1.01 and after.congestion<before.congestion*.95
		eligible=eligible and after.progress_m>=before.progress_m*.98 and final.progress_m>=initial.progress_m*.98
		eligible=eligible and after.reversals<=before.reversals and after.creep_starts<=before.creep_starts
		eligible=eligible and after.overlap<=before.overlap and after.blocked<=before.blocked and after.crashes<=before.crashes
		eligible=eligible and final.reversals<=60 and final.stops<=240 and final.step_variation<1. and final.cost<=initial.cost*1.08
	# Save candidates and the comparison against the installed policy
	# outside the game. A failed gate must not erase the training result.
	var index:=args.find("--report")
	if index>=0 and index+1<args.size():
		Pace.policy=installed
		var current:=score(HOLDOUT,120)
		var convoy:=traffic.score(Convoy.HOLDOUT,DENSE_HOLDOUT) if dense else {}
		var report:=FileAccess.open(args[index+1],FileAccess.WRITE)
		if not report:
			quit(2)
			return
		report.store_line(JSON.stringify({"parameters":candidate,"installed":installed,"eligible":eligible,
			"motion":[current,final],"convoy":[convoy,after],"objective":[objective(current,convoy),objective(final,after)],
			"training":{"seed":TRAIN_SEED,"epochs":STEPS,"candidates":POP,"elite":ELITES,"cost":best}},"  "))
		report.close()
	if not eligible:
		print("MOTION retaining existing policy")
		quit(1)
		return
	if "--save" in OS.get_cmdline_user_args():
		var f:=FileAccess.open(Pace.MODEL,FileAccess.WRITE)
		if not f:
			quit(1)
			return
		var checkpoint:={"parameters":candidate,"training":{"seed":TRAIN_SEED,
			"epochs":STEPS,"candidates":POP,"elite":ELITES,"cost":best},
			"holdout":{"seed":HOLDOUT,"initial":initial,"trained":final}}
		if dense:
			checkpoint.training.convoy_seed=Convoy.TRAIN
			checkpoint.training.convoy_cases=DENSE_TRAIN
			checkpoint.holdout.convoy={"seed":Convoy.HOLDOUT,"initial":before,"trained":after}
		f.store_line(JSON.stringify(checkpoint,"  "))
		f.close()
	quit()
