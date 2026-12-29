extends SceneTree
const B=preload("res://sim/battle.gd")
const D=preload("res://sim/air_exercise.gd")
func _init():
	var x:=float(OS.get_cmdline_user_args()[0])
	for y in [-25.,-20.,-30.,-37.,-17.,-44.,-9.,-52.]:
		var b:=B.new()
		D.setup(b,D.START_TICK,Vector2(x,y))
		for k in 340:
			b.step()
			if k%8==0 and b.air.stats[0].assist+b.air.stats[1].assist>0 and b.air.stats[0].interceptions+b.air.stats[1].interceptions>0 and b.air.stats[0].sam+b.air.stats[1].sam>0 and b.air.stats[0].gun+b.air.stats[1].gun>0: break
		var s:=PackedInt32Array()
		for key in ["strikes","assist","gun","sam","interceptions"]:
			s.append(b.air.stats[0][key]+b.air.stats[1][key])
		print(x," ",y," tick ",b.time," ",s," support ",b.air.stats[0].support+b.air.stats[1].support)
		if not s.has(0): break
	quit()