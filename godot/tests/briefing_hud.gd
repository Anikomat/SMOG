extends "res://tests/field_orders.gd"
## Snapshot the regular game canvas using actual input and purchases.
const Menu=preload("res://view/briefing/menu.gd")

func shot(tag:String):
	if ui.paused:await flush()
	else:
		# At 5x the worker may always have a step in flight. The displayed
		# frame is complete after post_draw, even if the next step has begun.
		await RenderingServer.frame_post_draw
		check(ui.pending.is_empty() and ui.frame.tick>0,"live orders submitted")
	var folder=ProjectSettings.globalize_path("res://../outputs/SMOG-Unified")
	DirAccess.make_dir_recursive_absolute(folder)
	var image=root.get_texture().get_image()
	check(image.save_png(folder.path_join(tag+".png"))==OK,tag)
	print("HUD ",tag," ",image.get_size())

func play():
	Main.quick_skus=Menu.Deck.initial()
	Main.quick_skus[12]=Main.Battle.Loadout.aircraft(0,1)
	var combat:="--combat" in OS.get_cmdline_user_args()
	Main.map_folder=Main.Maps.folder("freight" if combat else "moscow")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	ui=current_scene
	await flush()
	check(ui.font==Menu.Station.FACE,"shared bitmap strike")
	if combat:
		await contact_view()
		print("CONTACT checks ",checks," failures ",failures)
		quit(int(failures>0))
		return
	await shot("opening")
	if "--uhd" in OS.get_cmdline_user_args():
		var original=root.size
		root.size=Vector2i(3840,2160)
		await shot("opening-4k")
		root.size=original
		await flush()
	ui.field.center=ui.field.project(Vector2(2500,2500))
	ui.field.scale_factor=1.16
	ui.field.reframe()
	ui.refresh()
	for i in 60:
		await process_frame
		if i>7 and not ui.field.levels.is_processing():break
	await key(KEY_N)
	await shot("maps")
	await key(KEY_ESCAPE)
	await key(KEY_B)
	await button("kit_select",3)
	await shot("formations")
	await button("kit_add")
	check(ui.player().size==Main.Battle.Deployment.Formation.SIZE,"new group")
	await key(KEY_B)
	await button("kit_select",10)
	await button("kit_new")
	check(ui.player().number==2,"second group")
	var slots=ui.buttons.filter(func(b):return b[1]=="card")
	check(slots.size()==12 and ui.CARD_LIST.encloses(slots.back()[0]),"all briefing cards inside panel")
	var mouse=InputEventMouseMotion.new()
	mouse.position=slots[2][0].get_center()
	ui._input(mouse)
	await shot("unit")
	mouse.position=Vector2(765,480)
	ui._input(mouse)
	await key(KEY_A)
	await shot("orders")
	await key(KEY_ESCAPE)
	await key(KEY_L)
	await shot("command")
	await key(KEY_L)
	await key(KEY_F6)
	await shot("settings")
	var scan=ui.skin.scans
	await button("scans")
	check(ui.skin.scans!=scan and ui.glass.material.get_shader_parameter("scan_enabled")!=scan,"scan switch")
	await button("scans")
	check(ui.skin.scans==scan,"restore scan switch")
	await key(KEY_F6)
	await button("tab",1)
	await shot("armour")
	await button("tab",3)
	await button("jet_buy",3)
	await shot("air")
	await button("quick")
	await button("group_roster",0)
	await shot("roster")
	await button("pilot")
	await button("5")
	# Start at full speed without waiting for the simulation to become idle.
	var run=ui.buttons.filter(func(b):return b[1]=="run")
	check(run.size()==1,"run button")
	click(run[0][0].get_center(),true)
	click(run[0][0].get_center(),false)
	for i in 300:
		await process_frame
		if ui.frame.tick>=12:break
	await shot("live")
	check(ui.frame.tick>0,"simulation running")
	print("HUD checks ",checks," failures ",failures)
	quit(int(failures>0))

func contact_view():
	# The same manual opening used by field_orders. Keep normal visibility.
	await key(KEY_B)
	await button("kit_select",3)
	await button("kit_add")
	await draw_order(KEY_A,[Vector2(480,415),Vector2(495,579)])
	await key(KEY_B)
	await button("kit_select",10)
	await button("kit_new")
	await key(KEY_L)
	await button("tempo",2)
	await button("density",2)
	await key(KEY_L)
	await draw_order(KEY_D,[Vector2(124,665),Vector2(253,706),Vector2(406,680),Vector2(502,631)])
	await button("5")
	await key(KEY_SPACE)
	var until:=Time.get_ticks_msec()+120000
	while ui.frame.tick<1400 and Time.get_ticks_msec()<until:
		await process_frame
		for group in ui.frame.groups:
			if group.team or not group.engaged:continue
			await key(KEY_SPACE)
			ui.selected=[group.id]
			ui.cursor=Vector2(1100,400)
			ui.field.scale_factor=1.75
			ui.field.focus_on(group.center)
			ui.refresh()
			await button("group_roster",0)
			await shot("contact")
			ui.field.scale_factor=3.4
			ui.field.focus_on(group.center)
			ui.refresh()
			await shot("contact-close")
			print("CONTACT tick ",ui.frame.tick)
			return
	check(false,"no contact in allotted time")
