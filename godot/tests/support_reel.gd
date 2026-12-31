extends "res://tests/support_ui.gd"
## Optional real-time, 30 fps capture from the actual Moscow renderer.
## Skip only the waiting time between demonstrations. The HUD, projectiles,
## damage, terrain, and interpolation use the normal gameplay implementations.

func film(b,ticks:int):
	for i in ticks:
		b.step()
		show_field(b)
		ui.effects.queue_shots(ui.frame,.2)
		for sub in 6:
			ui.effects.advance(.2/6.)
			await roll(float(sub)/6.)

func shot_view(b,p:Vector2,zoom:float):
	show_field(b)
	var f=ui.field
	f.center=f.project(p)-Vector2(0.,120./zoom)
	f.scale_factor=zoom
	f.reframe()
	f.present(ui.frame,1.)
	for tick in 96:
		await frame()
		if tick>=8 and f.levels.jobs.is_empty() and f.levels.pending.is_empty(): break

func run():
	Main.map_folder=Main.Maps.folder("moscow")
	ui=load("res://main.tscn").instantiate()
	ui.world_3d=not "--world2d" in OS.get_cmdline_user_args()
	root.add_child(ui)
	current_scene=ui
	await frame()
	await frame()
	ui.set_process(false)
	ui.live=true
	ui.paused=false
	ui.selected.clear()
	ui.cursor=Vector2(1180,795)
	var b=ui.session._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.time=500
	recording=capture
	path=ProjectSettings.globalize_path("res://../work/ingame/local/flight-reel/").simplify_path()+"/"
	if recording: DirAccess.make_dir_recursive_absolute(path+"movie")
	var approach:Vector2=Vector2(1341.,1823.)*b.map.world_scale
	await shot_view(b,approach,1.8)
	check(b.support.request(b,0,"artillery",approach),"barrage accepted")
	await film(b,33)
	check(b.support.batteries[0].landed>=5,"first salvo reached the neighbourhood")
	# Let the scattered barrage finish before moving to the square.
	for tick in 115: b.step()
	b.escalation.level=1
	var square:Vector2=b.points[2]
	check(b.support.request(b,1,"nuclear",square),"in-circle warning")
	for tick in 22: b.step()
	await shot_view(b,square,1.49)
	await film(b,32)
	check(not b.point_masks[2] and b.map.craters.size()==1,"visible strike resolved at C")
	check(serial==(390 if recording else 0),"no skipped frames")
	print("SUPPORT REEL frames ",serial," errors ",errors)
	quit(int(errors>0))
