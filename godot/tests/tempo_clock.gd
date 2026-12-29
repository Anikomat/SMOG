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
		if ticks!=85*rate or ui.credit>.00001: failures+=1
		ui.act("run")
		var stopped:int=ui.frame.tick
		for i in 60: ui._process(1./60.)
		if ui.frame.tick!=stopped: failures+=1
	print("TEMPO CLOCK failures ",failures)
	quit(int(failures>0))