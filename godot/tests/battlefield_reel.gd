extends SceneTree
# Capture actual fixed-step play, including the regular fog and group HUD.
const Main=preload("res://view/main.gd")
const Exercise=preload("res://tests/fixtures/battlefield.gd")
const SAMPLES:=6
var folder:=ProjectSettings.globalize_path("res://../work/battlefield/capture/")
var ui:Main
var record:=false
var shots:={0:"crossing",15:"arrival",32:"fire",47:"approach",65:"bridge_hit",83:"cut",100:"burning",137:"storm",174:"flood",196:"repaired",238:"end"}
var index:=0

func _init():
	call_deferred("run")

func camera(t:float):
	var focus:=Exercise.FOCUS
	var scale:=Exercise.ZOOM
	if t>1.:
		var first:=smoothstep(1.,42.,t)
		var cross:=smoothstep(44.,82.,t)
		var out:=smoothstep(88.,148.,t)
		var toward:=smoothstep(149.,203.,t)
		var end:=smoothstep(206.,242.,t)
		focus+=Vector2(-34,-6)*first+Vector2(45,6)*cross+Vector2(-24,5)*out+Vector2(22,-5)*toward
		scale+=first*2.12+cross*1.28-out*4.13+toward*3.31-end*3.36
	ui.field.center=ui.field.project(focus)
	ui.field.scale_factor=scale
	ui.field.reframe()

func render(tick:int,last:bool):
	ui.field.present(ui.frame,ui.interp)
	ui.queue_redraw()
	if not record and (not last or not shots.has(tick)): return
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if last and shots.has(tick): img.save_png(folder+shots[tick]+".png")
	if record: img.save_jpg(folder+"frames/%04d.jpg"%index,.98)
	index+=1

func run():
	var args:=OS.get_cmdline_user_args()
	if "--world3d" in args: folder=ProjectSettings.globalize_path("res://../work/relief/capture/")
	record="--record" in args
	DirAccess.make_dir_recursive_absolute(folder+"frames")
	Main.map_folder=Exercise.folder()
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var config=JSON.parse_string(FileAccess.get_file_as_string(Exercise.folder()+"/map.json"))
	var sim:=Main.Session.new(config)
	var b:=sim._battle
	Exercise.setup(b)
	if "--paired" in args: ui.field.frames.configure(ui.field,true)
	if "--sgsr" in args: ui.field.scaler.set_mode(3)
	if "--nis" in args: ui.field.scaler.set_mode(5)
	ui.paused=false
	ui.message=""
	ui.speed=2
	ui.frame=sim._snapshot(false)
	ui.cursor=Vector2(-20,-20)
	ui.refresh()
	camera(0.)
	for i in 90:
		await process_frame
		if not ui.field.levels.is_processing() and i>=3: break
	await render(0,true)
	var e=b.environment
	var id=e.props.lookup("crossing")
	var a:=Vector2(435,499)
	var c:=Vector2(571,499)
	while b.time<240:
		b.step()
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		ui.effects.queue_shots(ui.frame,Main.Battle.DT*(1.-1./SAMPLES))
		for i in SAMPLES:
			ui.interp=float(i+1)/SAMPLES
			camera(b.time+ui.interp-1.)
			await render(b.time,i==SAMPLES-1)
			ui.effects.advance(Main.Battle.DT/SAMPLES)
		if shots.has(b.time):
			print("tick ",b.time," span ",e.props.stage[id]," shown ",ui.field.landscape.known[id]," path ",b.map.traversable(a,c)," wrecks ",e.hulks.size()," fires ",e.fires.size()," known ",ui.field.landscape.traces.known_hulks.size()," units ",ui.field.visible_count)
	print("Generated ",ui.field.frames.filled," frames, full ",ui.field.frames.prepared)
	print("RIVER ",index," shots ",b.weapons.fired," hits ",e.impacts," topology ",b.map.routing_epoch," log ",e.event_log)
	quit()
