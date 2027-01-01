extends SceneTree
const Capture=preload("res://tests/capture.gd")
# Drive the real controls and threaded session on a hardware viewport.
const Main=preload("res://view/main.gd")
var ui:Main
var checks:=0
var errors:=0
var save:=false

func _init():
	# This test changes persistent display settings and assumes a fresh
	# profile, including disabled interpolation at the first assertion.
	var base:=ProjectSettings.globalize_path("res://../work/ingame/local/test-preferences").simplify_path()
	Main.profile_dir=base.path_join("%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()])
	call_deferred("run")

func check(ok:bool,description:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(description)

func key(k:Key,down:=true):
	var e:=InputEventKey.new()
	e.keycode=k
	e.pressed=down
	ui._input(e)

func click(x:int,y:int):
	var e:=InputEventMouseButton.new()
	e.position=Vector2(x,y)
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	ui._input(e)
	e.pressed=false
	ui._input(e)

func choose_map(id:String):
	for hit in ui.buttons:
		if hit[1]=="map_choice" and ui.picker.cards[hit[2]].id==id:
			var at:Vector2=hit[0].get_center()
			click(roundi(at.x),roundi(at.y))
			return
	check(false,"missing map "+id)

func settle(name:=""):
	for j in 240:
		await process_frame
		if j>=4 and ui.pending.is_empty() and not ui.session.busy and not ui.field.levels.is_processing(): break
	await RenderingServer.frame_post_draw
	if save and name!="":
		check(Capture.save(root,"battlefield_ui",name),"capture "+name)

func load_screen():
	for j in 300:
		await process_frame
		if current_scene!=null and current_scene!=ui:
			ui=current_scene
			ui.cursor=Vector2(-30,-30)
			await settle()
			return
	check(false,"map not loaded")

func check_knowledge():
	var layer=ui.field.landscape
	var field=ui.field
	var frame:Dictionary=ui.frame
	var env:Dictionary=frame.environment
	var b=ui.session._battle
	var idx:int=b.environment.props.lookup("crossing")
	var at:Vector2=layer.data.positions[idx]
	var cell:int=b.environment.props.spans[idx][0]
	var damaged:=env.duplicate(true)
	damaged.revision+=1
	damaged.changes.append(idx)
	damaged.stages[idx]=3
	damaged.ground.soil[cell]=5
	damaged.ground.cells.append(cell)
	damaged.smoke_cells=PackedInt32Array([cell])
	damaged.smoke=PackedByteArray()
	damaged.smoke.resize(damaged.ground.soil.size())
	damaged.smoke[cell]=12
	var fog=field.fog.duplicate()
	var eyes=field.eyes.duplicate()
	# A fading image is not a fresh observation of a bridge or smoke.
	field.fog.fill(Color.WHITE)
	field.eyes.fill(Color.TRANSPARENT)
	layer.sync_props(damaged)
	layer.sync_sight(damaged)
	check(layer.known[idx]==0 and field.map.tiles[cell]==6,"last sight through fog")
	check(field.map.smoke.is_empty(),"hidden smoke doesn't leak")
	field.eyes.fill(Color.WHITE)
	layer.sync_props(damaged)
	layer.sync_sight(damaged)
	check(layer.known[idx]==3 and field.map.tiles[cell]==5,"reacquire bridge")
	check(field.map.smoke.size()>cell and field.map.smoke[cell]==12,"visible smoke")
	check(env.stages[idx]==0 and b.map.tiles[cell]==6 and b.map.smoke.is_empty(),"display isolated from simulation")
	field.eyes.fill(Color.TRANSPARENT)
	var restored:=env.duplicate(true)
	restored.revision+=2
	restored.changes.append(idx)
	restored.ground.cells.append(cell)
	layer.sync_props(restored)
	layer.sync_sight(restored)
	check(layer.known[idx]==3 and field.map.tiles[cell]==5 and field.map.smoke.is_empty(),"hidden repair stays unknown")
	field.eyes.fill(Color.WHITE)
	layer.sync_props(restored)
	layer.sync_sight(restored)
	field.fog.copy_from(fog)
	field.eyes.copy_from(eyes)
	check(layer.known[idx]==0 and field.map.tiles[cell]==6,"reacquire repaired bridge")
	var p:=Vector2.INF
	var point:Vector2=field.screen(at)
	for offset in range(-40,41):
		if layer.pick(point+Vector2(0,offset))==idx:
			p=point+Vector2(0,offset)
			break
	check(p.is_finite(),"bridge pixel lookup")
	if p.is_finite(): ui.cursor=p
	key(KEY_ALT)
	await settle("inspect")
	check(ui.conditions.inspect,"Alt inspection")
	key(KEY_ALT,false)
	check(not ui.conditions.inspect,"release Alt")

func run():
	# Sample live gameplay on real time. Uncapped Vulkan can complete the
	# entire loop before even two 200 ms simulation steps have elapsed.
	Engine.max_fps=165
	save=Capture.enabled()
	change_scene_to_file("res://main.tscn")
	await load_screen()
	check(ui.frame.tick==0 and ui.frame.pos.is_empty() and not ui.live,"normal empty start")
	key(KEY_F6)
	await settle("panel")
	check(ui.conditions.expanded and ui.conditions.editable(ui),"pregame options")
	var modes:=[]
	for btn in ui.buttons:
		if btn[1]=="display":
			modes.append(btn[2])
			check(ui.conditions.AREA.encloses(btn[0]),"display option inside settings")
	check(modes==[0,1],"windowed and fullscreen controls")
	check(ui.get_window().title=="SMOG","game title")
	check(ui.conditions.limit_choices(165.)==PackedInt32Array([-1,30,60,82]),"half refresh cap")
	check(ui.conditions.limit_choices(-1.)==ui.conditions.limit_choices(120.),"missing and duplicate rates")
	var step:=int(196./ui.conditions.limits.size())
	click(77+step,333)
	check(Engine.max_fps==30 and ui.conditions.expanded,"30 fps cap")
	await settle()
	var start:=Time.get_ticks_usec()
	for k in 15: await RenderingServer.frame_post_draw
	var span:=(Time.get_ticks_usec()-start)*.001/15.
	print("LIMIT 30 mean ",snappedf(span,.01)," ms")
	check(span>=26.,"throttling applied to presented frames")
	click(77+2*step,333)
	check(Engine.max_fps==60 and not ui.field.frames.enabled,"60 fps cap independent of interpolation")
	if ui.conditions.limits.size()>3:
		click(77+3*step,333)
		check(Engine.max_fps==ui.conditions.limits[3],"physical screen rate")
	click(77,333)
	check(Engine.max_fps==165,"restore original process cap")
	click(18+4*35+15,104)
	click(190,132)
	await settle("panel-rain")
	check(ui.frame.environment.climate.rain>.6 and is_equal_approx(ui.frame.environment.hour,17.6),"threaded rain and dusk")
	check(is_equal_approx(ui.field.map.visibility,ui.frame.environment.climate.vision),"sight overlay weather")
	key(KEY_F8)
	await settle()
	var scaler=ui.field.scaler
	check(scaler.mode==1 and scaler.input_view.size.x<scaler.pixels.x,"FSR first pass enabled")
	var expected:Vector2i=Vector2i((Vector2(scaler.pixels)/1.5).round())
	check(scaler.input_view.size==expected and scaler.restored.size==scaler.pixels,"FSR resolution")
	click(201,190)
	await settle()
	check(scaler.mode==2 and absi(scaler.internal.x*2-scaler.pixels.x)<=1,"performance input")
	key(KEY_F9)
	await settle()
	check(not ui.field.landscape.enhanced and not ui.field.landscape.atmosphere.visible,"low cost toggle")
	key(KEY_F9)
	key(KEY_F8)
	await settle()
	check(scaler.mode==3 and not scaler.restored and scaler.output.material.shader==scaler.SGSR,"single-pass SGSR")
	click(172,218)
	await settle()
	check(scaler.mode==4 and scaler.internal.x<expected.x,"SGSR performance")
	key(KEY_F7)
	await settle("sgsr-menu")
	# The 3D pass always refreshes depth. Only 2D can pair a cached background.
	check((ui.field.volume!=null)==("--world2d" not in OS.get_cmdline_user_args() or "--world3d" in OS.get_cmdline_user_args()),"selected renderer")
	if ui.field.volume:
		check(ui.field.volume and not scaler.paired and ui.field.frames.enabled,"interpolate geometry without a frozen background")
		check(ui.field.volume.window.size==scaler.internal and ui.field.volume.camera.is_current(),"resized 3D framebuffer")
	else:
		check(ui.field.frames.enabled and scaler.paired,"enable GPU interpolation")
	click(75,274)
	await settle()
	check(not ui.field.frames.enabled and not scaler.paired,"disable GPU interpolation")
	key(KEY_F8)
	await settle()
	check(scaler.mode==5 and not scaler.restored and scaler.output.material.shader==scaler.NIS,"NIS shader")
	click(202,244)
	await settle("nis-menu")
	check(scaler.mode==6 and scaler.internal.x<expected.x,"NIS performance")
	key(KEY_F8)
	await settle()
	check(ui.field.landscape.enhanced and ui.field.landscape.atmosphere.visible and scaler.mode==0 and scaler.world.get_parent()==scaler,"restore native")
	key(KEY_ESCAPE)
	check(not ui.conditions.expanded,"dismiss panel")
	key(KEY_SPACE)
	for i in 600:
		await process_frame
		if ui.frame.tick>0: break
	key(KEY_SPACE)
	await settle()
	check(ui.frame.tick>0 and ui.paused and not ui.conditions.editable(ui),"normal weather locked")
	click(59,53)
	await settle()
	check(ui.conditions.expanded,"weather strip")
	key(KEY_N)
	await settle("theatres")
	check(ui.popup=="newMap","theatre menu")
	choose_map("freight")
	await settle("freight_scale")
	var freight:Dictionary=ui.picker.cards[ui.picker.selected]
	check(freight.id=="freight" and freight.km==2 and freight.extent==800,"freight 2 km")
	choose_map("crossing")
	await settle()
	check(ui.picker.cards[ui.picker.selected].id=="crossing","crossing preview")
	click(981,707)
	await settle()
	check(ui.picker.confirming and ui.live,"first click preserves active game")
	click(981,707)
	await load_screen()
	check(ui.map_folder==Main.crossing_folder() and not ui.live and ui.paused and ui.frame.pos.is_empty(),"crossing starts empty")
	if ui.map_folder!=Main.crossing_folder():
		quit(1)
		return
	check(ui.session._battle.environment.timeline.is_empty(),"no scripted damage")
	var focus:=Vector2(491.,499.)
	ui.field.center=ui.field.project(focus)
	ui.field.scale_factor=6.45
	ui.field.reframe()
	ui.field.present(ui.frame,ui.interp)
	await settle()
	await check_knowledge()
	key(KEY_F6)
	await settle()
	click(18+6*35+12,104)
	click(238,130)
	await settle("panel-snow")
	check(ui.conditions.editable(ui) and ui.frame.environment.climate.snow>.8 and ui.frame.environment.hour==20.,"snow at night")
	key(KEY_F8)
	key(KEY_F7)
	key(KEY_F6)
	# Start empty, purchase through the normal queue and follow the entry.
	ui.act("buy",2)
	await settle()
	check(ui.player().pending[2]==1,"paid unit in queue")
	ui.field.center=ui.field.project(ui.session._battle.groups[0].entry)
	ui.field.scale_factor=4.
	ui.field.reframe()
	ui.field.present(ui.frame,ui.interp)
	key(KEY_SPACE)
	for j in 1200:
		await process_frame
		if ui.frame.tick>=7 and ui.field.frames.filled>0: break
	key(KEY_SPACE)
	await settle()
	check(ui.frame.tick>=7 and ui.player().deployed[2]==1 and ui.field.scaler.mode==1,"threaded FSR live play")
	check(ui.field.frames.filled>0 and ui.field.frames.prepared>0,"worker with generated frames")
	print("BATTLEFIELD UI checks ",checks," failures ",errors," tick ",ui.frame.tick," key ",ui.field.frames.prepared," filled ",ui.field.frames.filled)
	quit(1 if errors else 0)
