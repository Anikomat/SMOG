extends SceneTree

const Main = preload("res://view/main.gd")
var errors := 0

func _init():
	call_deferred("run")

func check(ok: bool, message: String):
	if not ok:
		errors+=1
		printerr("FAIL ", message)

func scene_ready():
	for i in 180:
		await process_frame
		if current_scene != null:
			return

func capture(tag: String):
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/migration/winter_"+tag+".png"))

func run():
	change_scene_to_file("res://main.tscn")
	await scene_ready()
	for i in Main.WINTER.size():
		var tag: String = Main.WINTER[i][0]
		var ui: Main = current_scene
		ui.act("newMap")
		ui.act("winter",i)
		ui.act("launch_map",ui.winter_index)
		await process_frame
		await scene_ready()
		ui=current_scene
		check(Main.map_folder==Main.winter_folder(i),tag+" selection")
		var map := ui.session.terrain
		check(map.extent==(2000 if i==0 else 1000) and map.surface!=null,tag+" elevation")
		check(ui.frame.points.size()==9 and ui.frame.pos.is_empty(),tag+" opening")
		var paths := 0
		for side in ui.session.data.entries:
			for gate in side:
				var start := Vector2(gate[0],gate[1])
				check(map.tiles[map.index(start)]!=5,tag+" entry")
				for goal in ui.frame.points:
					if map.tiles[map.index(goal)]!=5 and not map.land.get_id_path(map.anchor(start,false),map.anchor(goal,false)).is_empty():
						paths+=1
		check(paths==54,tag+" reachability")
		ui.act("fit")
		ui.field.fog.fill(Color.WHITE)
		ui.field.fog_texture.update(ui.field.fog)
		await capture(tag)
		if i!=0 and DisplayServer.get_name()!="headless":
			var point := Vector2(380,370) if i==1 else Vector2(345,465)
			ui.field.center=map.project(point*map.world_scale)
			ui.field.scale_factor=4.0
			ui.field.reframe()
			ui.refresh()
			for j in 180:
				await process_frame
				if not ui.field.levels.is_processing(): break
			if ui.field.volume:
				check(not ui.field.levels.live.is_empty() and ui.field.volume.terrain.last_level>0,tag+" 3D zoom")
			else:
				check(not ui.field.levels.active.is_empty(),tag+" 2D zoom")
			await capture(tag+"_close")
		# Deterministic simulation on a separate instance, independent of render FPS.
		var battle := Main.Battle.new(190382,ui.session.data)
		battle.pilot[0]=true
		# The basin spans twice the road distance of the other winter maps.
		# Include assembly and allow the two columns to meet on the long route.
		var limit:=maxi(700,roundi(map.extent*.50))
		for tick in limit:
			battle.step()
			if battle.weapons.fired>10: break
		check(battle.weapons.fired>10,tag+" AI engagement")
		print(tag," routes ",paths," live ",battle.living.size()," shots ",battle.weapons.fired," by tick ",battle.time,"/",limit)
	current_scene.act("launch_map",-1)
	await process_frame
	await scene_ready()
	check(Main.map_folder.is_empty() and current_scene.extent==2000,"return to default")
	print("WINTER ERRORS ", errors)
	quit(int(errors>0))
