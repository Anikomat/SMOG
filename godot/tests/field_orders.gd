extends SceneTree
# Play the documented two-group opening through the real UI. The friendly
# commander stays off. No fixtures, privileged visibility or scripted losses.
const Main=preload("res://view/main.gd")
var capture=load("res://tests/capture.gd") if OS.has_feature("editor") else null
var ui:Main
var checks:=0
var failures:=0

func _init(): call_deferred("play")

func check(good:bool,note:String):
	checks+=1
	if not good:
		failures+=1
		printerr("FAIL ",note)

func flush():
	for step in 300:
		await process_frame
		if step>1 and ui.pending.is_empty() and not ui.session.busy: break
	check(ui.pending.is_empty() and not ui.session.busy,"order accepted")
	# Headless runs still build the buttons, but have no post-draw signal.
	if DisplayServer.get_name()=="headless": await process_frame
	else: await RenderingServer.frame_post_draw

func key(code:int):
	var e:=InputEventKey.new()
	e.keycode=code
	e.pressed=true
	var starts:bool=code==KEY_SPACE and ui.paused and not ui.lan.active
	ui._input(e)
	# Unpause is a local toggle. A running 5x simulation may continuously
	# refill the worker queue, especially with a fixed headless frame rate.
	if starts:
		await process_frame
		check(not ui.paused and ui.pending.is_empty(),"resume without pending orders")
		return
	await flush()

func click(at:Vector2,down:bool):
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.position=at
	e.pressed=down
	ui._input(e)

func button(name:String,id:=-1):
	for hit in ui.reversed_buttons():
		if hit[1]!=name or (id>=0 and hit[2]!=id): continue
		click(hit[0].get_center(),true)
		click(hit[0].get_center(),false)
		await flush()
		return
	check(false,"visible control "+name+" "+str(id))

func point(p:Vector2) -> Vector2:
	var pos:=ui.field.screen(p)
	check(Rect2(1,56,ui.field.SIZE.x-2,673).has_point(pos),"drawing area "+str(pos))
	return pos

func draw_order(code:int,route:Array):
	await key(code)
	click(point(route[0]),true)
	for i in range(1,route.size()-1):
		var move:=InputEventMouseMotion.new()
		move.position=point(route[i])
		ui._input(move)
	click(point(route[-1]),false)
	await flush()
	check(ui.player().line.size()>=route.size() and ui.player().mode==(2 if code==KEY_A else 3),"painted order")

func play():
	Main.map_folder=Main.Maps.folder("freight")
	# Use the same resource as a normal launch. Its serialized renderer
	# selection is essential to the 3D-only standalone package.
	if change_scene_to_file("res://main.tscn")!=OK: quit(1);return
	await scene_changed
	ui=current_scene
	await flush()
	check(ui.session.data.map_id=="freight" and ui.paused and not ui.frame.pilot,"manual opening")
	check((ui.field.volume!=null)==("--world2d" not in OS.get_cmdline_user_args()),"scene renderer")
	await key(KEY_B)
	await button("kit_select",3)
	await button("kit_add")
	var one:int=ui.player().id
	check(ui.player().size==Main.Battle.Deployment.Formation.SIZE and ui.player().number==1 and ui.player().lift.y>=ui.player().lift.x,"mechanized roster")
	await key(KEY_L)
	await button("priority",2)
	await button("tempo",1)
	await button("density",0)
	await key(KEY_L)
	await draw_order(KEY_A,[Vector2(480,415),Vector2(495,579)])
	await key(KEY_B)
	await button("kit_select",10)
	await button("kit_new")
	var two:int=ui.player().id
	check(two!=one and ui.player().size==Main.Battle.Deployment.Formation.SIZE and ui.player().number==2,"second group")
	await key(KEY_L)
	await button("tempo",2)
	await button("density",2)
	await key(KEY_L)
	await draw_order(KEY_D,[Vector2(124,665),Vector2(253,706),Vector2(406,680),Vector2(502,631)])
	check(ui.group(one).priority==2 and ui.group(one).tempo==1 and ui.group(two).tempo==2,"separate pace and priority")
	check(ui.group(one).density==0 and ui.group(two).density==2,"separate formation spacing")
	await key(KEY_Y)
	await button("jet_buy",3)
	await button("jet_task",1)
	check(ui.frame.air.crews.size()==1 and ui.frame.air.crews[0].task==1,"four-aircraft patrol")
	await key(KEY_Y)
	click(ui.group_boxes[one].get_center(),true)
	click(ui.group_boxes[one].get_center(),false)
	await flush()
	check(ui.selected==[one],"select by card")
	await key(KEY_F)
	if capture and capture.enabled(): check(capture.save(root,"field_orders","orders"),"orders frame")
	var original1:Dictionary=ui.group(one)
	var original2:Dictionary=ui.group(two)
	for group in [original1,original2]:
		print("ORDER LINE ",group.number," ",group.line," ",var_to_bytes(group.line).hex_encode())
	if "--routes-only" in OS.get_cmdline_user_args():
		ui.queue_free()
		await process_frame
		print("ROUTES checks ",checks," failures ",failures)
		quit(int(failures>0))
		return
	await button("5")
	check(ui.speed==5,"five times")
	if failures: ui.queue_free(); quit(1); return
	await key(KEY_SPACE)
	var start:=Time.get_ticks_msec()
	var status:=[0,0,0,0,0,0]
	var last:=-1
	var faded_guns:=0
	while ui.frame.tick<1350 and Time.get_ticks_msec()-start<210000:
		await process_frame
		var f:Dictionary=ui.frame
		if f.tick==last: continue
		last=f.tick
		var main:Dictionary=ui.group(one)
		var other:Dictionary=ui.group(two)
		if f.pilot or main.label!=original1.label or other.label!=original2.label or main.roster!=original1.roster or other.roster!=original2.roster:
			check(false,"rosters and commander");break
		if main.number!=1 or other.number!=2 or main.priority!=2 or main.tempo!=1 or other.tempo!=2 or main.density!=0 or other.density!=2:
			check(false,"group identity and policies");break
		for j in f.squads.size():
			if f.sprites[j]<18*32 or not f.lingering.has(f.squads[j]): continue
			if f.equipment[j]/8%21 in [4,14,15]:
				faded_guns+=1
				if not f.carriages.has(f.squads[j]): check(false,"fading artillery has a pose")
		status[0]=maxi(status[0],main.staged)
		status[1]=maxi(status[1],main.mounted+other.mounted)
		status[2]=maxi(status[2],main.engaged+other.engaged)
		status[3]=maxi(status[3],main.evading+other.evading)
		status[4]=maxi(status[4],ui.signals.links)
		status[5]=maxi(status[5],f.ledger.rebuild)
		if last%300==0: print("PLAY STEP ",last," ",status," scores ",f.scores)
	await key(KEY_SPACE)
	check(last>=1350 and ui.paused,"manual four and a half minutes")
	check(status[0]>0 and status[1]>0,"assembly and boarding")
	check(status[2]>0 and status[4]>0,"engagement and visible tracking")
	check(status[5]>0 and ui.frame.ledger.air>0,"automatic ground rebuilding with pilot disabled")
	await key(KEY_L)
	if capture and capture.enabled(): check(capture.save(root,"field_orders","rebuild"),"rebuild frame")
	print("FADED GUN FRAMES ",faded_guns)
	print("FIELD ORDERS ",last," peaks [staged, riding, in combat, cover, links, rebuild] ",status," scores ",ui.frame.scores)
	ui.queue_free()
	await process_frame
	# Let the audio driver retire the last stopped WAVs before shutdown.
	# A fixed simulation frame need not advance the real mixer clock.
	if DisplayServer.get_name()=="headless":
		for i in 5:
			OS.delay_msec(16)
			await process_frame
	print("FIELD ORDERS checks ",checks," failures ",failures)
	quit(int(failures>0))
