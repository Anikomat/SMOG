extends SceneTree

const Main=preload("res://tests/fixtures/field_view.gd")
const Reward=preload("res://tests/role_ledger.gd")
var failures:=0
var checks:=0
var ui:Main

func check(ok:bool,message:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",message)

func _init():
	call_deferred("test")

func check_live_groups():
	var b:=Main.Battle.new()
	check(b.rotation.available,"normal battle loads DNN")
	b.create(0,"player",1)
	for g in b.groups: g.size=1
	b.money[1]=100000
	b.strategy(1)
	check(b.groups.size()==4 and b.groups.back().team==1,"AI expansion")
	# Keep the logistics probe independent of the command policy's chosen line.
	b.issue(b.groups[1],b.ADVANCE,PackedVector2Array([b.points[0],b.points[1]]))
	for g in b.groups:
		var u:=b.spawn(g,0,g.entry.lerp(Vector2.ONE*b.map.extent*.5,.05))
		u.ammo=8
	b.time=5
	b.rotation.step(b)
	check(b.rotation.net.calls==0,"ground resupply uses the field supply system")
	for g in b.groups:
		check(g.units[0].state==Main.Battle.Rotation.FRONT,"ground unit stays with group %d"%g.id)
		var rotor:=b.spawn(g,Main.Battle.Catalog.HIND,g.entry.lerp(Vector2.ONE*b.map.extent*.5,.05))
		rotor.ammo=8
	b.time=10
	b.rotation.step(b)
	check(b.rotation.net.calls==4,"both initial groups and both expansions run inference")
	for g in b.groups:
		# The advancing helicopter stays in line. A simple ammunition
		# threshold would dispatch all four.
		var expected:=Main.Battle.Rotation.FRONT if g.mode==Main.Battle.ADVANCE else Main.Battle.Rotation.OUTBOUND
		check(g.units[-1].state==expected,"DNN decision for group %d"%g.id)

func test():
	var net:=Main.Battle.Rotation.Neural.new()
	check(not net.load_model("res://assets/rotation_policy.json"),"reject legacy weights")
	check(net.load_model(),"load shipped network")
	if failures: quit(1); return
	var low:=PackedFloat32Array([.8,.45,.25,.1,.6,.4,.2,0,.75,.85,.4,.78,.28,1,0,0,0,.07,.22,1])
	var high:=PackedFloat32Array([.8,.45,.25,.1,.6,.4,.2,0,.31,.5,.4,.35,.28,1,0,0,0,.34,.22,1])
	for k in 6:
		if k==5:
			low[10]=1; high[10]=1
			low[13]=0; high[13]=0
			low[14]=.55; high[14]=.55
		var a:=net.probability(low,k)
		var z:=net.probability(high,k)
		print("head ",k," mild ",a," severe ",z)
		check(a<.5 and z>.5,"role sensitivity %d"%k)
	var group:=PackedFloat32Array([.8,.6,.3,.1,.4,.5,0,0,0,0,0,0,0,0,0,0,0,0,0,0])
	var normal:=net.probability(group,6)
	group[6]=1
	check(normal<.5 and net.probability(group,6)>.5,"group urgency")
	check(Reward.WEIGHTS[3][4]>Reward.WEIGHTS[0][4],"spotting reward")
	check(Reward.WEIGHTS[5][5]>0 and Reward.WEIGHTS[5][6]>0,"support rewards")
	check(Reward.WEIGHTS[4][8]>Reward.WEIGHTS[2][8],"artillery efficiency")
	check_live_groups()
	ui=Main.new(Main.Layout.SERVICE)
	root.add_child(ui)
	var b:=ui.session._battle
	var home=b.groups[0]
	home.roster.append(Main.Battle.Catalog.HIND)
	home.size=home.roster.size()
	var rotor:=b.spawn(home,Main.Battle.Catalog.HIND,home.entry+Vector2(18,0))
	rotor.ammo=8.
	await process_frame
	if not ui.show_service:
		printerr("Missing maintenance data")
		quit(1)
		return
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var actions:=ui.buttons.map(func(button): return button[1])
		check("feed" in actions and "replenish" in actions and "policy" not in actions,"logistics controls")

	ui.act("pause")
	var prior:=0
	var cutoff:=Time.get_ticks_msec()+20000
	while ui.frame.tick<105 and Time.get_ticks_msec()<cutoff:
		ui.credit=.2
		await process_frame
		if ui.frame.tick==prior: continue
		prior=ui.frame.tick
		if prior==25 and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/neural/ingame.png"))
	ui.act("pause")
	for i in 100:
		await process_frame
		if not ui.session.busy: break
	print("tick ",prior," calls ",b.rotation.net.calls," requests ",b.rotation.decisions," returns ",b.rotation.completed)
	check(prior>=105 and b.rotation.net.calls>0,"live inference")
	check(b.rotation.net.samples.is_empty(),"inference does not log training samples")
	check(b.rotation.completed>0 and rotor.ammo>8. and rotor.state==Main.Battle.Rotation.FRONT,"refit while holding")
	print("NEURAL checks ",checks," failures ",failures)
	ui.queue_free()
	await process_frame
	quit(int(failures>0))
