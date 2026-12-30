extends SceneTree
# Feed deterministic frame durations into the real threaded client. Waiting
# for a snapshot must not inject extra simulated time or change the clock.
const Main=preload("res://view/main.gd")
var ui:Main

func _init():
	call_deferred("run")

func run():
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	var failures:=0
	for rate in [1,2,5]:
		ui.act(str(rate))
		ui.act("run")
		var first:int=ui.frame.tick
		for i in 1200:
			ui._process(1./60.)
			while ui.session.busy:
				OS.delay_usec(240)
				ui._process(0.)
		var ticks:int=ui.frame.tick-first
		print("20 real seconds at ",rate,"x -> ",ticks," ticks, credit ",ui.credit)
		if ticks!=roundi(20.*rate/Main.Battle.DT) or ui.credit>.00001: failures+=1
		ui.act("run")
		var stopped:int=ui.frame.tick
		for i in 60: ui._process(1./60.)
		if ui.frame.tick!=stopped: failures+=1
	# Two earned steps may coexist, never overwrite one another or the
	# input copied into a queued request. Commands alone cost no ticks.
	var before:int=ui.frame.tick
	var jobs:=[["pilot",true]]
	ui.session.request(jobs,true)
	jobs[0][1]=false
	ui.session.request(jobs,true)
	if ui.session.has_room(): failures+=1
	for i in 2:
		var result:=wait_result()
		if result.get("tick",-1)!=before+i+1 or result.get("pilot")!=(i==0): failures+=1
		var stages:Vector4=result.get("stage_ms",Vector4.ZERO)
		if stages.w<=0. or stages.x+stages.y+stages.z+stages.w>result.get("ms",0.)+.01: failures+=1
	ui.session.request([["pilot",true]],false)
	var commands:=wait_result()
	if ui.session.busy or commands.get("tick",-1)!=before+2 or not commands.get("pilot",false): failures+=1
	# Deliberately deliver a slow sequence with some rapid catch-up ticks.
	var clock:=preload("res://view/presentation_clock.gd").new()
	var alpha:=1.
	var tick:=0
	var frozen:=0
	for gap in [10,11,12,10,8,13,11,12,7,9,3,3,6,7]:
		for i in gap:
			var previous:=tick+alpha
			if i==0: tick+=1
			alpha=clock.advance(alpha,.19,i==0)
			if tick+alpha<previous-.00001 or alpha< -1. or alpha>1.: failures+=1
			if is_equal_approx(tick+alpha,previous): frozen+=1
	if frozen>20: failures+=1
	clock.measure(2,false,0.,Main.Battle.DT)
	clock.measure(2,true,14.,Main.Battle.DT,Vector4(3,2,4,5))
	clock.started-=2100000
	clock.measure(2,true,10.,Main.Battle.DT,Vector4(1,2,3,4))
	if clock.average!=Vector4(2,2,3.5,4.5) or clock.p95!=14.: failures+=1
	clock.measure(0,false,0.,Main.Battle.DT)
	if clock.average!=Vector4.ZERO or clock.actual!=0.: failures+=1
	print("TEMPO CLOCK failures ",failures)
	quit(int(failures>0))
func wait_result() -> Dictionary:
	var until:=Time.get_ticks_msec()+5000
	while Time.get_ticks_msec()<until:
		var result:=ui.session.poll()
		if not result.is_empty(): return result
		OS.delay_usec(200)
	return {}
