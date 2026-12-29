extends SceneTree
const B=preload("res://sim/battle.gd")
func _init():
	var config:=OS.get_cmdline_user_args()[0]
	var inputs={"environment":{"weather":"clear" if config.begins_with("clear") else "auto"}}
	if config.ends_with("flat"): inputs["landscape"]={}
	var b:=B.new(74219,inputs)
	b.pilot=[true,true]
	for tick in 800:
		b.step()
		if tick%100==99 or b.weapons.fired>0:
			var climate:=b.environment.climate
			var gap:=INF
			for u in b.living:
				if u.team: continue
				for v in b.living:
					if v.team==1: gap=minf(gap,v.pos.distance_to(u.pos))
			print(config," ",b.time," ",climate.target," ",snappedf(climate.vision,.01)," closest ",roundi(gap)," shots ",b.weapons.fired)
		if b.weapons.fired>0: break
	quit()