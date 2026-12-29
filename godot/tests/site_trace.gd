extends SceneTree
# Locate actual decisions for manual inspection. Never sets a unit's destination.
const Battle=preload("res://sim/battle.gd")
const Drill=preload("res://tests/fixtures/approach.gd")
const Preview=preload("res://tests/fixtures/position.gd")
const Armor=preload("res://tests/fixtures/traverse.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var b:=Battle.new(74219)
	var ai=b.tactics.positions
	if args.size() and args[0]!="-":
		if not ai.load_model(args[0]):
			quit(2)
			return
		ai.enabled=[true,true]
	if "--site" in args: Preview.setup(b,0)
	elif "--armor" in args: Armor.setup(b)
	else: Drill.setup(b,0)
	var active:={}
	for i in 255:
		b.step()
		for u in b.living:
			if u.team or not u.fire_site: continue
			var site=u.fire_site
			if active.get(u.id)==site: continue
			active[u.id]=site
			var p:Vector2=u.pos if site.member<0 else u.people.pos[site.member]
			print(b.time," #",u.id," ",u.model.name," ",site.member," ",u.model.weapons[site.slot].kind," ",p.snapped(Vector2.ONE)," to ",site.point.snapped(Vector2.ONE)," ",("plant" if site.stop else "pass")," dist %.1f"%p.distance_to(site.point))
	print("END ",ai.considered," ",ai.orders," ",ai.rolling," ",ai.lost)
	quit()
