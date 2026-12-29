extends SceneTree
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
	var destination:="relief/ui" if "--world3d" in OS.get_cmdline_user_args() else "migration"
	var folder:=ProjectSettings.globalize_path("res://../work/"+destination+"/")
	DirAccess.make_dir_recursive_absolute(folder)
	var f:=folder+name+".png"
	root.get_texture().get_image().save_png(f)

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
	for key in [KEY_O,KEY_J,KEY_T,KEY_G,KEY_B,KEY_K]:
		var event := InputEventKey.new()
		event.pressed=true
		event.keycode=key
		ui._input(event)
	verify(ui.popup.is_empty() and not ui.control and ui.field.scale_factor==687.0/ui.extent,"removed hotkeys")
	var all_models := {}
	for tab in [1,2,3,4,0]:
		ui.act("tab",tab)
		await process_frame
		await process_frame
		var seen := 0
		for hit in ui.buttons:
			if hit[1]=="card":
				seen+=1
				all_models[hit[2]]=true
		if DisplayServer.get_name()!="headless": verify(seen==(16 if tab==0 else (3 if tab==4 else 6)),"visible cards")
	if DisplayServer.get_name()!="headless": verify(all_models.size()==21,"all 21 roles exposed")
	var zoom := ui.field.scale_factor
	for i in 3:
		mouse(Vector2(1300,500),MOUSE_BUTTON_WHEEL_DOWN,true)
	verify(ui.card_row==3 and ui.field.scale_factor==zoom,"wheel isolation")
	await shot("more_cards")
	if DisplayServer.get_name()!="headless":
		var bottom := ui.buttons.filter(func(hit):return hit[1]=="card")
		verify(bottom.size()==15 and bottom[-1][2]==20,"scroll to last model")
	ui.act("cards_scroll",-3)
	mouse(ui.radar.get_center(),MOUSE_BUTTON_LEFT,true)
	mouse(ui.radar.get_center(),MOUSE_BUTTON_LEFT,false)
	verify(ui.field.world(ui.field.SIZE*.5).distance_to(Vector2.ONE*ui.extent*.5)<10,"radar positioning")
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
			verify(ui.winter_cards.size()==3,"three winter maps")
			if DisplayServer.get_name()!="headless":
				mouse(Vector2(948,350),MOUSE_BUTTON_LEFT,true)
				verify(ui.winter_index==2,"lake preview")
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
		mouse(Vector2(1290,330),MOUSE_BUTTON_LEFT,true)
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
