extends SceneTree
# A repeatable camera pass over actual exercise frames. The renderer never
# generates contacts or power-ups. Frame subdivision does not advance Battle.
const Main=preload("res://view/main.gd")
const Demo=preload("res://tests/fixtures/air.gd")
var out:=ProjectSettings.globalize_path("res://../work/air/")
var ui:Main
var record:=false
var counter:=0
const SAMPLES:=6 # 6 frames per 0.2 s simulation step, encoded at 30 fps.
var screens:={67:"demo",94:"engage",104:"duel",118:"helicopter",133:"cas",147:"pass",163:"missile",174:"air_superiority",197:"pursuit"}

func _init():
	call_deferred("run")

func camera(tick:float):
	var at:=Demo.FOCUS
	var zoom:=1.52
	var view:=true
	var choice:=0
	if tick<86:
		choice=0
	elif tick<111:
		var pan:=smoothstep(86.,111.,tick)
		at=Vector2(721.,780.).lerp(Vector2(806,821),pan)
		zoom=3.16
		choice=1
	elif tick<126:
		view=false
		at=Vector2(733,766).lerp(Vector2(755,807),smoothstep(111,126,tick))
		zoom=5.4
	elif tick<163:
		at=Vector2(666,800).lerp(Vector2(791,817),smoothstep(126,165,tick))
		zoom=3.1
	elif tick<184:
		view=false
		at=Vector2(768,806).lerp(Vector2(820,817),smoothstep(163,184,tick))
		zoom=2.35
	else:
		choice=2
		at=Vector2(827,814)
		zoom=1.51
	ui.air_mode=view
	var crew:Dictionary=ui.frame.air.crews[choice]
	ui.air_panel.selected=crew.id
	ui.air_panel.task=crew.task
	ui.air_panel.armed=false
	ui.field.center=ui.field.project(at)
	ui.field.scale_factor=zoom
	ui.field.reframe()

func run():
	if "--world3d" in OS.get_cmdline_user_args():
		out=ProjectSettings.globalize_path("res://../work/relief/air/")
		DirAccess.make_dir_recursive_absolute(out)
	record="--record" in OS.get_cmdline_user_args()
	if record: DirAccess.make_dir_recursive_absolute(out+"reel")
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=Main.Session.new()
	var b:=sim._battle
	Demo.setup(b)
	ui.frame=sim._snapshot(false)
	ui.page=4
	ui.live=true
	ui.paused=false
	ui.selected=[0]
	ui.refresh()
	ui.cursor=Vector2(-30,-30)
	camera(Demo.START_TICK)
	for j in 90:
		if not ui.field.levels.is_processing(): break
		await process_frame
	while b.time<201:
		b.step()
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		ui.effects.queue_shots(ui.frame,Main.Session.Battle.DT*(1.-1./SAMPLES))
		for i in SAMPLES:
			ui.interp=float(i+1)/SAMPLES
			camera(b.time+ui.interp-1.)
			ui.field.present(ui.frame,ui.interp)
			ui.queue_redraw()
			if record or i==SAMPLES-1 and screens.has(b.time):
				await process_frame
				await RenderingServer.frame_post_draw
				if ui.field.volume and i==SAMPLES-1 and screens.has(b.time):
					print("VOLUME air ",b.time," planes/rotors ",ui.field.volume.actors.wings.instances," tracers ",ui.field.volume.particles.streaks.count)
				var img:=root.get_texture().get_image()
				if record:
					if ui.field.volume: img.save_jpg(out+"reel/%04d.jpg"%counter,.98)
					else: img.save_png(out+"reel/%04d.png"%counter)
				if i==SAMPLES-1 and screens.has(b.time): img.save_png(out+screens[b.time]+".png")
				counter+=1
			ui.effects.advance(Main.Session.Battle.DT/SAMPLES)
	print("AIR REEL ",counter," frames | shots ",b.air.stats[0].air_shots," strikes ",b.air.stats[0].strikes," support ",b.air.stats[0].support)
	quit()
