extends SceneTree
# A deterministic recording of the playable exercise. Only the clock and
# annotations are controlled here. All shots come from the battle itself.
const Main=preload("res://tests/fixtures/field_view.gd")
const Battle=Main.Battle
const TICKS:=85
const FPS:=60
const SHOT:=Rect2i(128,65,1024,576)

class Camera extends Main:
	var clean:=true

	func _draw():
		if not clean: super._draw()
		elif not frame.is_empty(): draw_fire()

var ui:Camera
var folder:=ProjectSettings.globalize_path("res://../work/traverse/render/")
var record:=false
var index:=0
var failed:=false

func _init():
	call_deferred("run")

func capture(tag:="",movie:=true):
	ui.field.present(ui.frame,ui.interp)
	ui.queue_redraw()
	if record or tag!="":
		await process_frame
		await RenderingServer.frame_post_draw
		var image:=root.get_texture().get_image()
		if not ui.clean:
			if image.save_png(folder+tag+".png")!=OK: failed=true
		else:
			var shot:=image.get_region(SHOT)
			if tag!="" and shot.save_png(folder+tag+".png")!=OK: failed=true
			if record and movie and shot.save_jpg(folder+"frames/%04d.jpg"%index,.988)!=OK: failed=true
	if movie: index+=1

func run():
	var args:=OS.get_cmdline_user_args()
	record="--record" in args
	DirAccess.make_dir_recursive_absolute(folder+"frames")
	ui=Camera.new()
	ui.layout=Main.Layout.TURRET
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=ui.session
	sim.finish()
	var b:=sim._battle
	if not ui.field.volume or b.living.size()!=2 or root.size!=Vector2i(1440,900):
		printerr("Requires 1440x900 --world3d")
		quit(1)
		return
	var u:Battle.Squad=b.living[0]
	var start:=u.heading
	var off_axis:=0.
	var fired:=0
	var mobile:=0
	var first:=-1
	var key:=InputEventKey.new()
	key.keycode=KEY_SPACE
	key.pressed=true
	if not ui.paused: failed=true
	ui._input(key)
	if ui.paused: failed=true
	ui.message=""
	ui.speed=1
	ui.interp=1.
	ui.cursor=Vector2(-50,-50)
	ui.refresh()
	for i in 120:
		await process_frame
		if not ui.field.levels.is_processing() and i>=5: break
	await capture("start",false)
	for tick in TICKS:
		b.step()
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		var samples:=roundi(FPS*b.time*Battle.DT/Battle.Pace.CLOCK)-index
		var step:=Battle.DT/samples
		ui.effects.queue_shots(ui.frame,Battle.DT-step)
		var still:=""
		off_axis=maxf(off_axis,absf(angle_difference(u.heading,u.gun_yaw)))
		if u.last_shot==b.time:
			still="shot%d"%fired
			fired+=1
			if u.moving: mobile+=1
			if first<0: first=b.time
			print("TRAVERSE shot ",b.time," hull ",snappedf(rad_to_deg(u.heading),.1)," turret ",snappedf(rad_to_deg(u.gun_yaw),.1)," moving ",u.moving)
		elif b.time==11: still="aim"
		elif b.time==31: still="turn"
		elif b.time==TICKS: still="end"
		for i in samples:
			ui.interp=float(i+1)/samples
			await capture(still if i==samples-1 else "")
			ui.effects.advance(step)
		if b.time==11 or b.time==34:
			ui.clean=false
			ui.cursor=ui.field.screen(u.pos)-Vector2(0,14)
			await capture("hud" if b.time==11 else "tracking",false)
			if not ui.frame.sights.has(u.id) or ui.frame.sights.size()!=1: failed=true
			if b.time==11:
				key.keycode=KEY_C
				ui._input(key)
				if ui.inspection_key.x!=u.id: failed=true
				ui.cursor=ui.field.screen(b.living[1].pos)
				await capture("probe",false)
				key.pressed=false
				ui._input(key)
				if ui.inspect_actions: failed=true
			ui.cursor=Vector2(-50,-50)
			ui.clean=true
	var turn:=absf(angle_difference(start,u.heading))
	print("TRAVERSE frames ",index," first ",first," rounds ",fired," mobile ",mobile," hull change ",rad_to_deg(turn)," off axis ",rad_to_deg(off_axis)," remaining ",b.living.size())
	if failed or first<10 or fired<2 or mobile<1 or turn<1. or off_axis<PI*.5 or index!=1200:
		printerr("TRAVERSE exercise failed")
		quit(1)
		return
	quit()
