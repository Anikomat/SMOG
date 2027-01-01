extends SceneTree
# Exercise the project entry point and the UI's reload paths. A bare Main.new()
# misses overrides serialized in main.tscn and cannot test scene replacement.
const Main=preload("res://view/main.gd")
var checks:=0
var errors:=0

func _init(): call_deferred("run")

func check(ok:bool,message:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(message)

func run():
	var args:=OS.get_cmdline_user_args()
	var three:="--world2d" not in args or "--world3d" in args
	var main_path:String=ProjectSettings.get_setting("application/run/main_scene")
	if change_scene_to_file(main_path)!=OK:
		push_error("Cannot start "+main_path)
		quit(1)
		return
	await scene_changed
	if current_scene.name=="Briefing":
		if not current_scene.launching:current_scene.launch()
		await scene_changed
	var previous:=0
	var expected:=Main.Maps.folder("moscow")
	for a in args:
		if a.begins_with("--map="): expected=Main.Maps.folder(a.trim_prefix("--map="))
	for action in [-1,-2,-3,0,-1]:
		if current_scene and previous:
			if action==-3:
				current_scene.act("reset")
			else:
				expected=Main.crossing_folder() if action==-2 else ("" if action<0 else Main.winter_folder(action))
				current_scene.act("launch_map",action)
		for i in 120:
			await process_frame
			if current_scene and current_scene.get_instance_id()!=previous: break
		if not current_scene or current_scene.get_instance_id()==previous:
			check(false,"scene change timed out %s"%action)
			break
		var ui:Main=current_scene
		previous=ui.get_instance_id()
		var f:=ui.field
		check(Main.map_folder==expected,"map selection")
		check((f.volume!=null)==three,"renderer on reload")
		check(f.extent==ui.session.terrain.extent,"simulation extent")
		check(ui.paused and not ui.live and ui.frame.tick==0 and ui.frame.pos.is_empty(),"empty normal opening")
		check(ui.frame.air.crews.is_empty() and not ui.air_mode and not ui.show_service,"no preloaded task")
		check(ui.session._battle.environment.timeline.is_empty(),"no forced events")
		if errors: break
		var pt:=Vector2.ONE*float(f.extent)*.5
		f.center=f.project(pt)
		f.scale_factor=6.8
		f.reframe()
		f.present(ui.frame,ui.interp)
		ui.queue_redraw()
		for j in 240:
			await process_frame
			if j>=5 and not f.levels.is_processing(): break
		await RenderingServer.frame_post_draw
		check(ui.get_window().title=="SMOG","title after map load")
		check(not f.levels.is_processing(),"terrain workers")
		if three:
			var v=f.volume
			check(v.camera.is_current() and v.camera.projection==Camera3D.PROJECTION_ORTHOGONAL,"one orthographic camera")
			check(not f.levels.live.is_empty() and v.terrain.count>0,"paged material")
			check(v.districts.props==ui.session.scenery.positions.size(),"prop instances")
			for p in [Vector2(300,276),preload("res://view/hud_layout.gd").FIELD*.5,Vector2(755,539)]:
				var projected:Vector2=v.screen_of(v.spatial_point(f.world(p)))
				check(projected.distance_to(p)<.2,"input after reload %.3f"%projected.distance_to(p))
		# Retire this map with work queued for the next area.
		f.center=f.project(pt+Vector2(160.,105.))
		f.reframe()
		await process_frame
		print("ENTRY map ",expected.get_file()," 3D ",three," zoom ",f.scale_factor," id ",previous)
	print("ENTRY checks ",checks," failures ",errors)
	quit(1 if errors else 0)
