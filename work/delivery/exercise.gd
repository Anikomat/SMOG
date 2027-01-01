extends SceneTree
const Formations=preload("res://sim/formation_policy.gd")
var target:String
var issues:=0
func _initialize():
	call_deferred("run")
func check(ok:bool,why:String):
	if not ok:
		issues+=1
		printerr("QA_FAIL ",why)
func settle(n:int):
	for i in n: await process_frame
func shot(tag:String):
	await RenderingServer.frame_post_draw
	var picture:=root.get_texture().get_image()
	check(picture!=null and picture.get_width()>400,tag+" readback")
	if picture: check(picture.save_png(target.path_join(tag+".png"))==OK,"save "+tag)
func press(ui,code:int):
	var e:=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	ui._input(e)
func flush_inputs(ui):
	for i in 150:
		await process_frame
		if not ui.session.busy and ui.pending.is_empty(): return
	check(false,"input timeout")

func command_test(ui):
	press(ui,KEY_B)
	await settle(2)
	check(ui.popup=="formations","B opens package selection")
	ui.act("kit_select",3)
	await settle(2)
	await shot("formations")
	ui.act("kit_add")
	await flush_inputs(ui)
	var g:Dictionary=ui.player()
	check(g.number==1 and g.size==Formations.SIZE and g.lift.y>=g.lift.x and g.lift.x>0,"full mechanized package with passenger capacity")
	press(ui,KEY_L)
	ui.act("priority",2)
	ui.act("tempo",0)
	await flush_inputs(ui)
	check(ui.show_service and ui.player().priority==2 and ui.player().tempo==0,"priority and pace")
	await shot("logistics")
	press(ui,KEY_L)
	press(ui,KEY_Y)
	ui.act("jet_buy",0)
	await flush_inputs(ui)
	check(ui.frame.air.crews.size()==1,"buy fixed-wing flight")
	if not ui.frame.air.crews.is_empty():
		var f:Dictionary=ui.frame.air.crews[0]
		check(f.aircraft.size()==4 and f.auto,"four airframes with automatic refits")
		ui.act("jet_priority")
		ui.act("jet_auto")
		await flush_inputs(ui)
		check(ui.frame.air.crews[0].priority==2 and not ui.frame.air.crews[0].auto,"air controls applied")
		await shot("air")
	press(ui,KEY_Y)
	press(ui,KEY_B)
	await settle(2)
	ui.act("kit_new")
	await flush_inputs(ui)
	check(ui.player().number==2 and ui.group(g.id).number==1,"private friendly numbering and stable first group")
	print("QA_COMMANDS slots ",g.size," transport ",g.lift," air ",ui.frame.air.crews.size()," group ",ui.player().number)

# Watch the player's active air support using the displayed snapshot only.
func verify_strike(ui) -> bool:
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	for plane in ui.frame.air.planes:
		if plane.team or plane.flight!=ui.air_panel.selected or not plane.get("flak",false): continue
		var at:Vector2=ui.field.screen(plane.strike)
		if not Rect2(16,75,1260,632).has_point(at): continue
		var gold:=0
		for x in [-8,8]:
			for y in [-8,8]:
				var pixel:=image.get_pixelv(Vector2i(at)+Vector2i(x,y))
				if pixel.r>.77 and pixel.g>.60 and pixel.b<.56: gold+=1
		if gold>=3:
			check(image.save_png(target.path_join("strike.png"))==OK,"save AA target")
			print("QA_TARGET ",ui.frame.tick," selected flight ",plane.flight," AA corners ",gold)
			return true
	return false

# Exercise continuous rendering, including units lost to the fog of war.
# The ordinary UI owns the thread, simulation clock, player orders and reset.
func play_to_victory(ui):
	check(ui.session.data.map_id=="freight" and ui.field.volume!=null,"freight 3D")
	press(ui,KEY_P)
	await flush_inputs(ui)
	check(ui.frame.pilot,"automatic command")
	ui.act("5")
	ui.act("fit")
	press(ui,KEY_SPACE)
	var first:=Time.get_ticks_msec()
	var prior:=-1
	var batches:=0
	var peak:=0
	var waves:=0
	var marked:=false
	var samples:=[]
	var stages:=[400,1100,2000,3000,4000,5000,6000,7000]
	while ui.frame.winner<0 and Time.get_ticks_msec()-first<1980000:
		await process_frame
		var snap:Dictionary=ui.frame
		if prior==snap.tick: continue
		if not snap.pilot or snap.tick<=prior or snap.tick>prior+1:
			check(false,"monotone ticks while playing")
			break
		prior=snap.tick
		peak=maxi(peak,snap.pos.size())
		waves=maxi(waves,snap.ledger.rebuild)
		if prior>0: samples.append(float(snap.ms))
		# Destruction changes later paths and the timing of sorties. Point the
		# normal player camera at a real, reported lock, then check its pixels.
		if not marked:
			for plane in snap.air.planes:
				if plane.team or not plane.get("flak",false) or not plane.has("strike"): continue
				var before_air:bool=ui.air_mode
				var before_center:Vector2=ui.field.center
				var before_scale:float=ui.field.scale_factor
				if not before_air: press(ui,KEY_Y)
				ui.act("jet_select",plane.flight)
				ui.field.center=ui.field.project(plane.strike)
				ui.field.scale_factor=2.55
				ui.field.reframe()
				ui.field.present(snap,ui.interp)
				ui.queue_redraw()
				marked=await verify_strike(ui)
				if not before_air: press(ui,KEY_Y)
				ui.field.center=before_center
				ui.field.scale_factor=before_scale
				ui.field.reframe()
				ui.field.present(ui.frame,ui.interp)
				ui.queue_redraw()
				break
		if stages.is_empty() or prior<stages[0]: continue
		stages.pop_front()
		print("QA_STAGE ",prior," scores ",snap.scores," groups ",snap.groups.size()," visible ",snap.pos.size()," air ",snap.air.crews.size()," rebuilt ",waves," wall ",(Time.get_ticks_msec()-first)/1000.)
		if batches%2==0:
			ui.field.center=ui.field.project(Vector2(493,534))
			ui.field.scale_factor=2.1
			ui.field.reframe()
		else: ui.act("fit")
		if batches in [1,2]: press(ui,KEY_L)
		if batches in [3,4]: press(ui,KEY_Y)
		await shot("stage"+str(prior))
		batches+=1
	await settle(5)
	check(marked,"visible AA lock during live CAS")
	check(ui.frame.air.stats.flak_strikes>0,"actual allied strikes against AA")
	check(ui.frame.winner>=0 and ui.paused and prior==ui.frame.tick,"automatic halt after victory")
	check(peak>0 and waves>0 and batches>0,"opposed play with replacements")
	var deaths:Dictionary=ui.frame.environment.remains
	print("QA_CASUALTIES ",deaths.serial," recorded, ",deaths.rows.size()," retained, ",ui.field.landscape.aftermath.moves," witnessed in close view")
	# Excavation removes decals in its footprint without reusing serials.
	# Compare the retained IDs to the final simulation, including holes.
	var catalogue=ui.session._battle.environment.remains
	var bound:=mini(catalogue.LIMIT,deaths.serial)
	var ids:={}
	for entry in deaths.rows:
		check(entry.id>deaths.serial-bound and entry.id<=deaths.serial and not ids.has(entry.id),"retained casualty serial")
		ids[entry.id]=true
	check(deaths.serial>0 and deaths.serial==catalogue.serial and deaths.generation==catalogue.generation and ids.size()<=bound and (deaths.generation>0 or ids.size()==bound),"bounded casualty catalogue")
	check(ids.size()==catalogue.active.size() and ids.has_all(catalogue.active.keys()),"final retained casualty IDs")
	await shot("result")
	samples.sort()
	if not samples.is_empty():
		print("QA_VICTORY ",prior," winner ",ui.frame.winner," scores ",ui.frame.scores," peak ",peak," rebuilt ",waves," wall ",(Time.get_ticks_msec()-first)/1000.," median ",samples[samples.size()/2]," p95 ",samples[int(samples.size()*.95)])
	press(ui,KEY_SPACE)
	await settle(4)
	check(ui.paused and ui.frame.tick==prior,"space cannot resume completed match")
	ui.act("reset")
	await scene_changed
	await settle(10)
	var fresh=current_scene
	check(fresh.session.data.map_id=="freight" and fresh.paused and fresh.frame.tick==0 and fresh.frame.winner<0 and fresh.frame.pos.is_empty() and fresh.frame.air.crews.is_empty(),"clean rematch")
	await shot("restart")

func run():
	var args:=OS.get_cmdline_user_args()
	target=args[0]
	print("QA_START ",OS.has_feature("editor")," ",RenderingServer.get_current_rendering_method()," ",OS.get_executable_path())
	if change_scene_to_file("res://main.tscn")!=OK: quit(1);return
	await scene_changed
	await settle(12)
	var ui=current_scene
	check(ui.get_window().title=="SMOG","title")
	check(ui.frame.tick==0 and ui.paused,"zero start")
	check(ui.frame.pos.is_empty(),"opening map has no preplaced units")
	await shot("start")
	if "finish" in args:
		await play_to_victory(ui)
		print("QA_DONE issues=",issues)
		quit(1 if issues else 0)
		return
	press(ui,KEY_F6)
	check(ui.conditions.expanded,"graphics panel")
	await settle(2)
	await shot("settings")
	press(ui,KEY_F6)
	if "toggle" in args:
		var before=root.position
		press(ui,KEY_F11)
		check(ui.conditions.screen.full(root),"enter fullscreen")
		press(ui,KEY_F11)
		check(not ui.conditions.screen.full(root),"leave fullscreen")
		root.position=before
		print("QA_WINDOW ",ui.conditions.screen.full(root)," restored")
		await settle(6)
	if "custom" in args:
		await command_test(ui)
		ui.act("reset")
		await scene_changed
		await settle(10)
		ui=current_scene
		check(ui.frame.air.crews.is_empty() and ui.frame.money==ui.frame.opening and ui.player().size==0,"no orders carried into restart")
	press(ui,KEY_N)
	await settle(2)
	var items=JSON.parse_string(FileAccess.get_file_as_string("res://assets/battlefields.json"))
	check(ui.picker.cards.size()>=items.size() and items.size()>=6,"all presets in catalogue")
	await shot("selection")
	ui.act("close")
	# The startup preset need not be the first card in the map picker.
	var startup:=0
	if not ui.initial_map.is_empty():
		startup=items.find_custom(func(item): return item.id==ui.initial_map)
		if startup<0:
			check(false,"startup preset missing from catalogue")
			quit(1)
			return
	var masks=[startup]
	if "quick" not in args:
		for i in range(items.size()):
			if i!=startup: masks.append(i)
	for mode in masks:
		if mode!=startup:
			ui.act("newMap")
			ui.act("map_choice",mode)
			ui.act("map_start")
			if ui.picker.confirming: ui.act("map_start")
			await scene_changed
			await settle(8)
			ui=current_scene
		check(ui.session.data.map_id==items[mode].id,"preset identity")
		await inspect(ui,"scene"+str(mode))
	if "custom" in args:
		ui.act("newMap")
		ui.act("map_tab",1)
		var maximum:="maximum" in args
		ui.act("style",2 if maximum else 3)
		ui.act("size",32 if maximum else 8)
		ui.map_seed="93452" if maximum else "74219"
		ui.act("generate")
		if not ui.generating:
			check(false,"generator unavailable "+ui.map_status)
		else:
			var timeout:=Time.get_ticks_msec()+(530000 if maximum else 150000)
			while is_instance_valid(ui) and ui.generating and Time.get_ticks_msec()<timeout: await process_frame
			await settle(12)
			ui=current_scene
			check(ui.map_status.is_empty() and not ui.custom_tab,"new preview "+ui.map_status)
			if not ui.custom_tab:
				ui.act("map_start")
				if ui.picker.confirming: ui.act("map_start")
				await scene_changed
				await settle(8)
				ui=current_scene
			check(ui.map_folder.ends_with("/mapA") or ui.map_folder.ends_with("/mapB"),"custom map transition "+ui.map_status)
			if ui.map_folder.ends_with("/mapA") or ui.map_folder.ends_with("/mapB"):
				await inspect(ui,"custom")
				if maximum:
					check(ui.extent==4000 and ui.field.map.source_extent==3200,"40 km display scale")
					check(ui.field.ground_art.plots>20000,"large parcel set")
					var f=ui.field
					for xy in [Vector2(1050,850),Vector2(2080,1770),Vector2(3070,3200)]:
						f.center=f.project(xy)
						f.scale_factor=24.
						f.reframe()
						f.present(ui.frame,1.)
						await settle(18)
						check(not f.levels.is_processing(),"max map page streaming")
						await shot("detail"+str(int(xy.x)))
					print("QA_MAXIMUM ",ui.extent," source ",f.map.source_extent," plots ",f.ground_art.plots)
	print("QA_DONE issues=",issues)
	quit(1 if issues else 0)

func inspect(ui,tag:String):
	var field=ui.field
	var sim=ui.session._battle
	check(sim.rotation.available,tag+" rotation")
	check(sim.tactics!=null and sim.tactics.commanders[0]!=null and sim.deployment[0]!=null,tag+" DNNs")
	var policy=sim.deployment[0].formation
	check(policy.label!="rules" and policy.weights.size()==policy.N*policy.COUNT,tag+" trained composition")
	check(field.volume!=null,tag+" 3D")
	if not field.volume: return
	check(field.volume.districts.props>0 and field.landscape.soil_lit,tag+" terrain")
	var atlas=field.land.get_shader_parameter("brushes")
	var detail=field.ground_art
	check(atlas!=null and atlas.get_layers()==9 and atlas.has_mipmaps(),tag+" ground texture array")
	check(detail.lookup!=null and detail.cover!=null,tag+" chart and shoreline")
	check(detail.clipped==0 and detail.spans>0,tag+" path coverage")
	print("QA_GROUND ",tag," paths ",detail.spans," plots ",detail.plots," peak ",detail.busy," clipped ",detail.clipped)
	var street:Array=field.landscape.data.street
	var debris:=0
	var figures:=0
	for item in street:
		if item.kind<6: debris+=1
		else: figures+=1
	check(debris>0 and figures>0,tag+" roadside layer")
	print("QA_STREET ",tag," parked ",debris," remains ",figures)
	for rig in ["rigs","rest","crowd"]:
		check(FileAccess.file_exists("res://assets/relief/geometry."+rig+".bin"),"packaged "+rig)
	check(field.overhead!=null and field.levels.overview!=null and field.levels.count>=8,tag+" streaming")
	press(ui,KEY_P)
	press(ui,KEY_SPACE)
	ui.act("5")
	var limit:=Time.get_ticks_msec()+11000
	while ui.frame.tick<34 and Time.get_ticks_msec()<limit: await process_frame
	check(ui.frame.tick>=12 and ui.frame.pilot,tag+" running")
	check(ui.frame.pos.size()>0,tag+" deployment")
	await shot(tag)
	if ui.frame.pos.size()>0: field.center=field.project(ui.frame.pos[0])
	field.scale_factor=18.0
	field.reframe()
	field.present(ui.frame,1.)
	await settle(30)
	check(field.levels.live.size()>0,tag+" streamed near tiles")
	print("QA_OK ",tag," extent ",ui.extent," scenery ",field.volume.districts.props," groups ",ui.frame.groups.size()," units ",ui.frame.pos.size()," tick ",ui.frame.tick," pages ",field.levels.live.size()," active ",ui.frame.pilot)
	await shot(tag+"_near")
	if "stress" in OS.get_cmdline_user_args():
		ui.act("fit")
		var finish:=Time.get_ticks_msec()+92000
		var thresholds:=[120,360,600]
		var stage:=0
		while ui.frame.tick<640 and Time.get_ticks_msec()<finish:
			await process_frame
			if stage<thresholds.size() and ui.frame.tick>=thresholds[stage]:
				print("QA_LIVE ",ui.frame.tick," ",ui.frame.groups.size()," ",ui.frame.pos.size()," ",ui.frame.heat)
				await shot("play"+str(stage))
				stage+=1
		check(ui.frame.tick>=360 and ui.frame.pos.size()>0,"extended play")
	press(ui,KEY_SPACE)
	await settle(4)
