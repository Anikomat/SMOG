extends SceneTree
## Render one fixed simulation step per frame. Playback at 25 fps is 5x.
const Main=preload("res://view/main.gd")
const FIRST:=2680
const COUNT:=3000
var folder:=ProjectSettings.globalize_path("res://../work/moscow-native/frames/")
var ui:Main

func _init():
	call_deferred("run")

func run():
	DirAccess.make_dir_recursive_absolute(folder)
	Main.map_folder=Main.Maps.folder("moscow")
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.session.finish()
	var sim:=ui.session
	var b:=sim._battle
	sim._apply(["pilot",true])
	ui.paused=false
	ui.live=true
	ui.speed=5
	ui.interp=1.
	ui.cursor=Vector2(-20,-20)
	ui.message=""
	ui.popup=""
	if not b.pilot[0] or not b.pilot[1] or b.map.extent!=5000:
		quit(1)
		return
	while b.time<FIRST-1:
		b.step()
		if b.time%200==0: print("Seek ",b.time)
		if b.time%50==0: await process_frame
	ui.frame=sim._snapshot(false)
	# Set one ordinary map view before recording. Keep the entire player HUD.
	ui.field.center=ui.field.project(Vector2(2610,2740))
	ui.field.scale_factor=.245
	ui.field.reframe()
	var origin:=ui.field.ground.position
	ui.refresh()
	for i in 32:
		await process_frame
		await RenderingServer.frame_post_draw
	for i in COUNT:
		b.step()
		ui.frame=sim._snapshot(true)
		ui.effects.advance(Main.Battle.DT)
		ui.effects.queue_shots(ui.frame,0.)
		ui.refresh()
		assert(ui.field.ground.position==origin and ui.field.scale_factor==.245)
		for n in b.support.nukes:
			if n.impact==b.time: print("Impact ",i," point ",n.disabled," at ",ui.field.screen(n.target))
		await process_frame
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		if img.save_jpg(folder+"%04d.jpg"%i,.94)!=OK:
			quit(1)
			return
		if i%50==0 or i==COUNT-1:
			print("MOSCOW frame ",i," tick ",b.time," forces ",b.living.size()," shots ",b.weapons.fired," scores ",b.scores," pilots ",b.pilot," speed ",ui.speed)
	quit()
