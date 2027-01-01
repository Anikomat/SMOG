extends "res://tests/strategy_arena.gd"
## Replays of a reserve crossing an empty urban point and of a second
## formation crossing a live warning. Keep the original spawn and policy
## as a stress test, then repeat with the currently installed parameters.

func _init():
	var failures:=0
	for spec in [
		["moscow", 323703, 0, 0, [3.561661,2.859153,1.692621,1.537947,1.304193,.372444,1.142021,.557837,.629514]],
		["lake", 323403, 3, 1, [3.233023,.35,.959756,.578721,2.007669,.262978,.958001,.537015,.202524]]
	]:
		if not load_field(spec[0]):
			quit(1)
			return
		var job:={"seed":spec[1],"case":spec[2],"side":spec[3],"steps":240,"groups":6,"test":false}
		var initial:=-1
		for params in [spec[4], Array(Board.defaults)]:
			var result:=exercise(job,params)
			if result.is_empty():
				failures+=1
				continue
			if initial<0: initial=result.spawn
			print("SCREEN ",result.map," tick ", result.first, " peak ",result.peak_badges,
				" excess ",result.excess_seconds," lost ",result.blast_tick_loss)
			if result.spawn!=initial or result.first<=0 or result.first>150 or result.peak_badges!=1 or result.excess_seconds>0.:
				failures+=1
			if spec[2]==3 and (result.nukes!=1 or result.blast_tick_loss>6): failures+=1
	print("SCREEN ROUTES failures ",failures)
	quit(int(failures>0))
