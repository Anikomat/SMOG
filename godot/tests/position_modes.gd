extends SceneTree
# Exercise startup switches and absent or rejected assets in an isolated copy.
const B=preload("res://sim/battle.gd")
const D=preload("res://tests/fixtures/position.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var disabled:bool="--expect-missing" in args or "--no-fire-sites" in args or "--siting-trial" in args
	var pace:bool="--no-fire-pace" not in args
	var b:=B.new(74219)
	var ok:=b.tactics!=null and b.tactics.enabled==[true,true]
	if ok:
		var brain=b.tactics
		ok=brain.positions.enabled==[not disabled,not disabled] and brain.fire_pace.enabled==[pace,pace]
		if "--siting-trial" in args:
			ok=ok and not brain.siting.layers.is_empty()
		else:
			ok=ok and brain.approach.enabled==[true,true]
		var anchor:=D.stage(b,0,false)
		for i in 58: b.step()
		ok=ok and anchor.is_finite() and b.time==D.CASES[0].start+58 and b.weapons.fired>0
		if disabled:
			ok=ok and brain.positions.calls==[0,0]
			for u in b.living:
				if u.fire_site: ok=false
		else:
			ok=ok and brain.positions.calls[0]>0
		print("MODE ",args," sites ",brain.positions.enabled," pace ",brain.fire_pace.enabled," fired ",b.weapons.fired)
	print("CONFIG ",int(not ok)," failures")
	quit(int(not ok))
