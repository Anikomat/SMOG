extends SceneTree
const Course=preload("res://tests/convoy_course.gd")
const Pace=preload("res://sim/ground_pace.gd")

func fixtures(run) -> bool:
	var rng:=RandomNumberGenerator.new()
	rng.seed=4411
	run.deploy(rng,0)
	var group=run.b.living
	for i in Course.MEMBERS:
		group[i].pos=Vector2(100.+30.*i,250.)
		group[i].prev=group[i].pos
	run.b.time=10
	run.measure()
	if run.penalty!=0.: return false
	var lead=group[1]
	lead.pos=Vector2(103.,250.)
	lead.prev=lead.pos
	for i in Course.JAM_WAIT: run.measure()
	if run.near!=Course.JAM_WAIT or run.blocked!=0 or run.penalty<=0.: return false
	run.measure()
	if run.blocked!=1: return false
	lead.pos=Vector2(100.,250.)
	var previous:float=run.penalty
	run.measure()
	if run.penalty-previous<1.2 or run.overlap!=1: return false
	lead.pos=Vector2(103.,250.)
	lead.prev=lead.pos
	group[0].prev=group[0].pos-Vector2.RIGHT*1.5
	for i in Course.JAM_WAIT+1: run.measure()
	if run.blocked!=1: return false
	var moving=group[0]
	moving.pos=Course.FLAG
	for tick in Course.WINDOW:
		moving.prev=moving.pos
		if tick%4==0: moving.pos+=Vector2.RIGHT*(.25 if tick%8==0 else -.25)
		run.observation(tick)
	return run.reversals==6 and run.creeping==6

func _init():
	var run:=Course.new()
	if not fixtures(run):
		printerr("FAIL graded overlap, blocked corridor or station restart fixture")
		quit(1)
		return
	var policy:=Pace.policy
	Pace.policy=Course.REFERENCE
	var baseline:=run.score(Course.HOLDOUT,48)
	Pace.policy=policy
	var deployed:=run.score(Course.HOLDOUT,48)
	print("CONVOY reference ",JSON.stringify(baseline))
	print("CONVOY current ",JSON.stringify(deployed))
	var valid:bool=deployed.reached==deployed.flags and deployed.progress_m>=baseline.progress_m*.98
	valid=valid and deployed.cost<=baseline.cost*1.01 and deployed.congestion<=baseline.congestion*1.01
	if not valid: printerr("FAIL convoy progress, block or cost regression")
	quit(int(not valid))
