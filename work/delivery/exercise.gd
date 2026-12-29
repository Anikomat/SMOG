extends SceneTree
var target:String
var issues:=0
func _initialize():
	call_deferred("run")
func check(ok:bool,why:String):
	if not ok:
		issues+=1
		printerr("QA_FAIL ",why)
func settle(n:int):
	for i in n: await process_frame
func shot(tag:String):
	await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image()
	check(picture!=null and picture.get_width()>400,tag+" readback")
	if picture: check(picture.save_png(target.path_join(tag+".png"))==OK,"save "+tag)
func press(ui,code:int):
	var e:=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	ui._input(e)
func run():
	var args:=OS.get_cmdline_user_args()
	target=args[0]
	print("QA_START ",OS.has_feature("editor")," ",RenderingServer.get_current_rendering_method()," ",OS.get_executable_path())
	if change_scene_to_file("res://main.tscn")!=OK: quit(1);return
	await scene_changed
	await settle(12)
	var ui=current_scene
	check(ui.get_window().title=="SMOG","title")
	check(ui.frame.tick==0 and ui.paused,"zero start")
	check(ui.frame.pos.is_empty(),"opening map has no preplaced units")
	await shot("start")
	press(ui,KEY_F6)
	check(ui.conditions.expanded,"graphics panel")
	await settle(2)
	await shot("settings")
	press(ui,KEY_F6)
	if "toggle" in args:
		var before=root.position
		press(ui,KEY_F11)
		check(ui.conditions.screen.full(root),"enter fullscreen")
		press(ui,KEY_F11)
		check(not ui.conditions.screen.full(root),"leave fullscreen")
		root.position=before
		print("QA_WINDOW ",ui.conditions.screen.full(root)," restored")
		await settle(6)
	press(ui,KEY_N)
	await settle(2)
	check(ui.winter_cards.size()==3,"three winter cards")
	await shot("selection")
	ui.act("close")
	var masks:=[-1,-2,0,1,2]
	if "quick" in args: masks=[-1]
	for mode in masks:
		if mode!=-1:
			ui.act("newMap")
			ui.act("launch_map",mode)
			await scene_changed
			await settle(8)
			ui=current_scene
		await inspect(ui,"scene"+str(mode))
	if "custom" in args:
		ui.act("newMap")
		ui.act("map_tab",1)
		ui.act("size",8)
		ui.act("style",3)
		ui.map_seed="74219"
		ui.act("generate")
		if not ui.generating:
			check(false,"generator unavailable "+ui.map_status)
		else:
			var timeout:=Time.get_ticks_msec()+150000
			while is_instance_valid(ui) and ui.generating and Time.get_ticks_msec()<timeout: await process_frame
			await settle(12)
			ui=current_scene
			check(ui.map_folder.ends_with("/mapA") or ui.map_folder.ends_with("/mapB"),"custom map transition "+ui.map_status)
			if ui.map_folder.ends_with("/mapA") or ui.map_folder.ends_with("/mapB"):
				await inspect(ui,"custom")
	print("QA_DONE issues=",issues)
	quit(1 if issues else 0)

func inspect(ui,tag:String):
	var field=ui.field
	var sim=ui.session._battle
	check(sim.rotation.available,tag+" rotation")
	check(sim.tactics!=null and sim.tactics.commanders[0]!=null and sim.deployment[0]!=null,tag+" DNNs")
	check(field.volume!=null,tag+" 3D")
	if not field.volume: return
	check(field.volume.districts.props>0 and field.landscape.soil_lit,tag+" terrain")
	check(field.overhead!=null and field.levels.overview!=null and field.levels.count>=8,tag+" streaming")
	press(ui,KEY_P)
	press(ui,KEY_SPACE)
	ui.act("5")
	var limit:=Time.get_ticks_msec()+11000
	while ui.frame.tick<34 and Time.get_ticks_msec()<limit: await process_frame
	check(ui.frame.tick>=12 and ui.frame.pilot,tag+" running")
	check(ui.frame.pos.size()>0,tag+" deployment")
	await shot(tag)
	if ui.frame.pos.size()>0: field.center=field.project(ui.frame.pos[0])
	field.scale_factor=4.0
	field.reframe()
	field.present(ui.frame,1.)
	await settle(30)
	check(field.levels.live.size()>0,tag+" streamed near tiles")
	print("QA_OK ",tag," extent ",ui.extent," scenery ",field.volume.districts.props," groups ",ui.frame.groups.size()," units ",ui.frame.pos.size()," tick ",ui.frame.tick," pages ",field.levels.live.size()," active ",ui.frame.pilot)
	await shot(tag+"_near")
	if "stress" in OS.get_cmdline_user_args():
		ui.act("fit")
		var finish:=Time.get_ticks_msec()+92000
		var thresholds:=[120,360,600]
		var stage:=0
		while ui.frame.tick<640 and Time.get_ticks_msec()<finish:
			await process_frame
			if stage<thresholds.size() and ui.frame.tick>=thresholds[stage]:
				print("QA_LIVE ",ui.frame.tick," ",ui.frame.groups.size()," ",ui.frame.pos.size()," ",ui.frame.heat)
				await shot("play"+str(stage))
				stage+=1
		check(ui.frame.tick>=360 and ui.frame.pos.size()>0,"extended play")
	press(ui,KEY_SPACE)
	await settle(4)
