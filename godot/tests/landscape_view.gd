extends SceneTree
const Main=preload("res://view/main.gd")
var ui:Main
var save:=false
var seen:=0
var errors:=0
var folder:=""
func _init():
	call_deferred("run")

func snap(tag:String,p:Vector2,scale:float):
	var field=ui.field
	field.center=field.project(p)
	field.scale_factor=scale
	field.reframe()
	ui.refresh()
	field.fog.fill(Color.WHITE)
	field.fog_texture.update(field.fog)
	field.landscape.last_tick=-1
	field.present(ui.frame,1.)
	for k in 120:
		await process_frame
		if not field.levels.is_processing() and k>=4: break
	ui.queue_redraw()
	await RenderingServer.frame_post_draw
	seen+=1
	if save: root.get_texture().get_image().save_png(folder+tag+".png")

func run():
	var args:=OS.get_cmdline_user_args()
	save="--save" in args
	folder=ProjectSettings.globalize_path("res://../work/battlefield/shots/")
	DirAccess.make_dir_recursive_absolute(folder)
	change_scene_to_file("res://main.tscn")
	for k in 180:
		await process_frame
		if current_scene!=null: break
	ui=current_scene
	ui.set_process(false)
	ui.paused=true
	var land=ui.field.landscape
	if land.props_count<100 or not land.soil_lit: errors+=1
	print("scenery ",land.props_count," baked ",land.soil_lit)
	await snap("town",Vector2(977,965),8.6)
	if "--fsr" in args:
		for mode in [1,2,3,4,5,6,0]:
			ui.field.scaler.set_mode(mode)
			await snap("fsr"+str(mode),Vector2(977,965),8.6)
			print("SCALE ",mode," input ", ui.field.scaler.internal," output ",ui.field.scaler.pixels)
	await snap("home",Vector2(1000,1000),.3435)
	await snap("village",Vector2(687,611),6.35)
	await snap("grove",Vector2(971,1110),6.1)
	if "--short" in args:
		quit(errors)
		return
	var e=ui.session._battle.environment
	var b=ui.session._battle
	e.climate.reset("squall")
	e.climate.wet=.86
	e.clock_hour=17.6
	ui.frame=ui.session._snapshot(false)
	await snap("storm",Vector2(977,965),8.6)
	e.climate.reset("clear")
	e.clock_hour=18.33
	ui.frame=ui.session._snapshot(false)
	await snap("dusk",Vector2(977,965),8.6)
	e.strike(Vector2(977,965),33.,195.)
	e.wreck(Vector2(980,947),2,1,.4,1.32)
	e.wreck(Vector2(1001,965),1,0,2.35,1.32)
	e.flush(b)
	ui.frame=ui.session._snapshot(false)
	await snap("destroyed",Vector2(977,965),8.6)
	e.start_hour=e.clock_hour
	for j in 19:
		b.time+=1
		e.step(b)
	ui.frame=ui.session._snapshot(false)
	await snap("burn",Vector2(977,965),8.6)
	ui.conditions.expanded=true
	await snap("menu",Vector2(977,965),7.2)
	print("LANDSCAPE VIEW shots ",seen," errors ",errors)
	quit(errors)
