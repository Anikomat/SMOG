extends SceneTree
# Exercise the real settings panel and map replacement flow in a private
# profile. The optional --generate leg additionally requires Node and Edge.
const Main=preload("res://view/main.gd")
const Maps=Main.Maps
var ui:Main
var checks:=0
var errors:=0
var generate:=false
const TEST_DIR:="res://../work/ingame/local/test-preferences"

func _init():
	generate="--generate" in OS.get_cmdline_user_args()
	var root_path:=ProjectSettings.globalize_path(TEST_DIR).simplify_path()
	Main.profile_dir=root_path.path_join(str(OS.get_process_id())+"-"+str(Time.get_ticks_usec()))
	DirAccess.make_dir_recursive_absolute(Main.profile_dir)
	call_deferred("run")

func check(ok:bool,key:String):
	checks+=1
	if not ok:
		printerr("PREFERENCES failure ",key)
		errors+=1

func settle():
	for i in 240:
		await process_frame
		if i>3 and not ui.session.busy and ui.pending.is_empty(): return
	check(false,"queue did not drain")

func loaded():
	for j in 240:
		await process_frame
		if current_scene!=null and current_scene!=ui:
			ui=current_scene
			await settle()
			return
	check(false,"new scene")

func display_settings():
	check(ui.field.scaler.mode==2 and not ui.conditions.rich and ui.field.frames.enabled,"display options current")
	check(Engine.max_fps==60,"saved cap")
	var cfg=ui.conditions.screen.configuration()
	check(cfg.get_value("display","upscale",-1)==2 and cfg.get_value("display","interpolate",false) and not cfg.get_value("display","lighting",true),"display on disk")

func run():
	change_scene_to_file("res://main.tscn")
	await loaded()
	var graphics:=DisplayServer.get_name()!="headless"
	if graphics:
		ui.act("atmosphere")
		ui.act("graphics",2)
		ui.act("interpolate")
		ui.act("lighting")
		ui.act("frame_limit",60)
		ui.act("atmosphere")
	ui.pending.append(["opening",1500])
	ui.pending.append(["rate",1.5])
	ui.act("sky",3)
	ui.act("hour",0)
	await settle()
	check(ui.frame.start_weather=="rain" and is_equal_approx(ui.frame.start_hour,6.5),"weather at setup")
	check(ui.frame.opening==1500 and is_equal_approx(ui.frame.income,1.5),"economy setup")
	if graphics:
		display_settings()
		# A fresh process cannot rely on static state left by the old scene.
		ui.conditions.scale_mode=0
		ui.conditions.paired=false
		ui.conditions.rich=true
		ui.conditions.screen.initialized=false
		Engine.max_fps=ui.conditions.startup_limit
	ui.act("buy",2)
	await settle()
	check(ui.player().queued==1,"queue before reset")
	ui.act("reset")
	await loaded()
	if graphics: display_settings()
	check(ui.frame.tick==0 and ui.frame.money==1500 and ui.player().queued==0 and ui.frame.income==1.5,"reset keeps economy and refunds")
	check(ui.frame.start_weather=="rain" and is_equal_approx(ui.frame.start_hour,6.5),"reset keeps hour and weather")
	ui.act("newMap")
	var i:=-1
	for k in ui.picker.cards.size():
		if ui.picker.cards[k].id=="lake": i=k
	check(i>=0,"find snow map")
	if i<0: quit(1);return
	ui.act("map_choice",i)
	ui.act("map_start")
	await loaded()
	check(ui.frame.money==1500 and ui.frame.income==1.5,"different map keeps economy")
	check(ui.frame.start_weather=="auto" and ui.session._battle.environment.climate.cold,"new weather follows map")
	if graphics: display_settings()
	ui.act("buy",2)
	await settle()
	ui.act("newMap")
	ui.act("map_choice",0)
	ui.act("map_start")
	await settle()
	check(ui.picker.confirming and Main.map_folder==Maps.folder("lake") and ui.player().queued==1,"no accidental reset with paid units")
	ui.act("map_choice",i)
	check(not ui.picker.confirming,"changing target revokes confirmation")
	ui.act("map_tab",1)
	Main.map_seed="invalid"
	ui.act("generate")
	check(not ui.generating and not ui.map_status.is_empty(),"reject bad seed")
	if generate:
		Main.map_seed="753102"
		Main.size_km=8
		Main.style=1
		ui.act("generate")
		check(ui.generating,"worker launched")
		var start:=Time.get_ticks_msec()
		while ui.generating and Time.get_ticks_msec()-start<150000:
			await process_frame
		await settle()
		var folder:String=ui.pending_map
		print("generated ",folder," ",ui.map_status," in ",Time.get_ticks_msec()-start)
		check(not ui.generating and ui.map_status.is_empty() and not ui.custom_tab,"returned to picker")
		for spatial in [false,true]:
			var m:=Maps.load_map(folder,spatial)
			check(not m.has("error") and m.seed==753102 and m.extent==800,"valid both renderers "+m.get("error",""))
		check(not ui.picker.cards.is_empty() and ui.picker.cards[ui.picker.selected].folder==folder,"focus new map")
		ui.act("map_start")
		await settle()
		check(ui.picker.confirming and Main.map_folder==Maps.folder("lake"),"generated map waits for confirmation")
		ui.act("map_start")
		await loaded()
		check(Main.map_folder==folder and ui.frame.opening==1500 and ui.frame.pos.is_empty(),"launch custom")
		check(ui.next_map_path()!=folder,"next generation preserves active map")
		check(ui.session.data.seed==753102 and ui.extent==1000,"custom dimensions")
	if graphics: display_settings()
	print("PREFERENCES checks ",checks," failures ",errors)
	quit(int(errors>0))
