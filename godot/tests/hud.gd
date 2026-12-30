extends SceneTree
const Capture=preload("res://tests/capture.gd")
const Main = preload("res://view/main.gd")
var ui: Main
var errors := 0
func _init():
	call_deferred("test")

func verify(ok: bool, message: String):
	if not ok:
		errors += 1
		printerr("FAIL ",message)

func shot(name: String):
	await process_frame
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	if Capture.enabled(): verify(Capture.save(root,"hud",name),"capture "+name)

func drain():
	for j in 120:
		await process_frame
		if not ui.session.busy and ui.pending.is_empty(): return
	verify(false,"worker timeout")

func mouse(at: Vector2, key: MouseButton, down: bool):
	var event := InputEventMouseButton.new()
	event.position=at
	event.button_index=key
	event.pressed=down
	ui._input(event)

func test():
	ui = Main.new()
	root.add_child(ui)
	await shot("hud")
	verify(ui.field.screen(Vector2.ONE*ui.extent*.5).distance_to(ui.field.SIZE*.5)<2,"initial map centered")
	for key in [KEY_O,KEY_J,KEY_T,KEY_G,KEY_K]:
		var event := InputEventKey.new()
		event.pressed=true
		event.keycode=key
		ui._input(event)
	verify(ui.popup.is_empty() and not ui.control and ui.field.scale_factor==687.0/ui.extent,"removed hotkeys")
	var rail:=Rect2(ui.field.SIZE.x,0,ui.Hud.BAR,ui.Hud.WINDOW.y)
	verify(rail.end==ui.Hud.WINDOW and ui.Hud.BAR==140 and ui.field.SIZE==ui.field.scaler.LOGICAL,"shared view boundary")
	for rect in [ui.RADAR_RECT,ui.CARD_LIST,ui.OPENING_RECT,ui.RATE_RECT,ui.Hud.BALANCE]:
		verify(rail.encloses(rect),"all sidebar controls stay inside the narrower rail")
	for sku in ui.session.data.units.size():
		var model:String=ui.session.data.units[sku].name
		verify(ui.font.get_string_size(model,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=ui.Hud.TILE-5,"model fits "+model)
	var all_models := {}
	for tab in [1,2,3,4,0]:
		ui.act("tab",tab)
		await process_frame
		await process_frame
		var seen := 0
		for hit in ui.buttons:
			if hit[1]=="card":
				verify(hit[0]==ui.Hud.tile(seen) and ui.CARD_LIST.encloses(hit[0]),"painted and clickable areas agree")
				seen+=1
				all_models[hit[2]]=true
		if DisplayServer.get_name()!="headless": verify(seen==(16 if tab==0 else (3 if tab==4 else 6)),"visible cards")
	if DisplayServer.get_name()!="headless": verify(all_models.size()==21,"all 21 roles exposed")
	var zoom := ui.field.scale_factor
	for i in 3:
		mouse(ui.CARD_LIST.get_center(),MOUSE_BUTTON_WHEEL_DOWN,true)
	verify(ui.card_row==3 and ui.field.scale_factor==zoom,"wheel isolation")
	await shot("more_cards")
	if DisplayServer.get_name()!="headless":
		var bottom := ui.buttons.filter(func(hit):return hit[1]=="card")
		verify(bottom.size()==15 and bottom[-1][2]==20,"scroll to last model")
	ui.act("cards_scroll",-3)
	mouse(ui.radar.get_center(),MOUSE_BUTTON_LEFT,true)
	mouse(ui.radar.get_center(),MOUSE_BUTTON_LEFT,false)
	verify(ui.field.world(ui.field.SIZE*.5).distance_to(Vector2.ONE*ui.extent*.5)<10,"radar positioning")
	if DisplayServer.get_name()!="headless":
		await shot("slots")
		for role in range(6):
			for era in 3:
				for model in ui.session.data.units:
					if model.k==role and model.era==era:
						verify(ui.font.get_string_size(model.name,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=ui.Hud.TILE-10,"deck name clear of arrow "+model.name)
		var target:Vector2=ui.Hud.tile(0).position+Vector2(ui.Hud.TILE-6,8)
		mouse(target,MOUSE_BUTTON_LEFT,true)
		mouse(target,MOUSE_BUTTON_LEFT,false)
		await shot("choices")
		verify(ui.menu==0 and ui.card_drag<0,"click chevron without purchasing")
		var choices:=ui.buttons.filter(func(hit):return hit[1]=="choice")
		verify(choices.size()==3,"infantry equipment options")
		for item in choices:
			verify(ui.Hud.MARKET.encloses(item[0]) and item[0].size.y>=38,"native equipment thumbnails in rail")
		var items:=ui.buttons.filter(func(hit):return hit[1]=="choice" and hit[2]==7)
		verify(items.size()==1,"replacement available")
		if items.size()==1:
			var motion:=InputEventMouseMotion.new()
			motion.position=items[0][0].get_center()
			ui._input(motion)
			await shot("compare")
			verify(ui.deck[0]==0 and ui.card_drag<0 and ui.menu==0,"preview leaves original deck intact")
			var screen:=root.get_texture().get_image()
			var origin:=Vector2i(1092,int(motion.position.y)+7)
			var source:Image=ui.skin.PORTRAITS.get_image()
			var distances:=[0.,0.,0.]
			for j in 3:
				var region:=Vector2i(ui.skin.portrait_source(ui.era,[0,6,7][j],true).position)
				for y in range(4,82,6):
					for x in range(5,144,6):
						var here:=Vector2i(x,y)
						var delta:=screen.get_pixelv(origin+here)-source.get_pixelv(region+here)
						distances[j]+=absf(delta.r)+absf(delta.g)+absf(delta.b)
			verify(distances[2]<minf(distances[0],distances[1]),"hover shows alternate's large portrait")
			mouse(items[0][0].get_center(),MOUSE_BUTTON_LEFT,true)
			mouse(items[0][0].get_center(),MOUSE_BUTTON_LEFT,false)
	else:
		ui.act("drop",0)
		ui.act("choice",7)
	verify(ui.deck[0]==7,"deck model selection")
	ui.act("drop",0)
	ui.act("choice",0)
	for w in ["help","newMap","again"]:
		ui.act(w)
		await shot(w)
		verify(ui.buttons.size()>=1,w)
		if w=="newMap":
			verify(ui.picker.cards.size()>=Main.Maps.presets.size(),"all presets have cards")
			if DisplayServer.get_name()!="headless":
				for hit in ui.buttons:
					if hit[1]=="map_choice" and ui.picker.cards[hit[2]].id=="lake":
						mouse(hit[0].get_center(),MOUSE_BUTTON_LEFT,true)
						break
				verify(ui.picker.cards[ui.picker.selected].id=="lake","lake preview")
				mouse(Vector2(789,176),MOUSE_BUTTON_LEFT,true)
				verify(ui.custom_tab,"custom map tab")
				await shot("custom_generation")
		ui.act("close")
	ui.act("buy",2)
	await drain()
	verify(ui.player().pending[2]==1 and ui.player().deployed[2]==0,"per-model queue")
	await shot("deck")
	ui.act("create")
	await drain()
	verify(ui.player().id==2 and ui.player().size==0,"fresh")
	if DisplayServer.get_name()!="headless":
		await shot("drag_ready")
		mouse(ui.Hud.tile(0).get_center(),MOUSE_BUTTON_LEFT,true)
		mouse(ui.group_boxes[0].get_center(),MOUSE_BUTTON_LEFT,false)
		await drain()
		verify(ui.player().id==0 and ui.player().pending[0]==1,"card drop on first group")
		ui.act("select",2)
	ui.act("columns",1)
	ui.act("gate",0)
	await drain()
	var g := ui.player()
	verify(g.columns==1 and g.entry.y<500,"group controls")
	for tool in ["control","expand"]:
		ui.act(tool)
		await process_frame
	await shot("radar")
	ui.queue_free()
	await process_frame
	var sample := ProjectSettings.globalize_path("res://../work/migration/testmap").simplify_path()
	if "--lod-test" in OS.get_cmdline_user_args():
		sample=ProjectSettings.globalize_path("res://../work/migration/test_lod").simplify_path()
	if "--custom-test" in OS.get_cmdline_user_args(): sample=ProjectSettings.globalize_path("res://../work/relief/custom")
	if FileAccess.file_exists(sample+"/map.json"):
		Main.map_folder=sample
		ui=Main.new()
		root.add_child(ui)
		await shot("generated")
		verify(ui.extent==1000 and ui.frame.points.size()==3,"generated")
		ui.act("ai")
		ui.act("pause")
		for i in 40:
			ui.credit=.2
			await process_frame
		verify(ui.frame.tick>0,"custom simulation")
	print("HUD ERRORS ",errors)
	quit(int(errors>0))
