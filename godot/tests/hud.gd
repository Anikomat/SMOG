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

func check_card_pixels():
	if DisplayServer.get_name()=="headless": return
	var screen:=root.get_texture().get_image()
	if screen.get_size()!=Vector2i(ui.Hud.WINDOW): return
	var exact:=0
	var banded:=0
	var pixels:=0
	# The centre strip excludes the price, caption, quantity and frame.
	for i in 8:
		var at:=Vector2i(ui.Hud.tile(i).position)
		for y in range(16,32,2):
			for x in range(4,60,2):
				var pos:=at+Vector2i(x,y)
				var color:=screen.get_pixelv(pos)
				pixels+=1
				var lower:=screen.get_pixelv(pos+Vector2i.DOWN)
				if color==screen.get_pixelv(pos+Vector2i.RIGHT) and lower==screen.get_pixelv(pos+Vector2i.ONE): exact+=1
				var contrast:=color.get_luminance()-lower.get_luminance()
				if contrast>.007 and contrast<.185: banded+=1
	print("HUD paired pixels ",exact," / ",pixels," scanlines ",banded)
	verify(exact==pixels and pixels>0,"native two-pixel art grid")
	verify(banded>pixels*.85,"thin scanlines with bounded contrast")

func test():
	ui = Main.new()
	root.add_child(ui)
	await shot("hud")
	check_card_pixels()
	verify(ui.field.screen(Vector2.ONE*ui.extent*.5).distance_to(ui.Hud.VIEW.get_center())<2,"initial map centered")
	var startup_scale:=ui.field.scale_factor
	for key in [KEY_O,KEY_J,KEY_T,KEY_G,KEY_K]:
		var event := InputEventKey.new()
		event.pressed=true
		event.keycode=key
		ui._input(event)
	verify(ui.popup.is_empty() and not ui.control and ui.field.scale_factor==startup_scale,"removed hotkeys")
	var rail:=Rect2(ui.field.SIZE.x,0,ui.Hud.BAR,ui.Hud.WINDOW.y)
	verify(rail.end==ui.Hud.WINDOW and ui.Hud.BAR==140 and ui.field.SIZE==ui.field.scaler.LOGICAL,"shared view boundary")
	for rect in [ui.RADAR_RECT,ui.CARD_LIST,ui.OPENING_RECT,ui.RATE_RECT,ui.Hud.BALANCE]:
		verify(rail.encloses(rect),"all sidebar controls stay inside the narrower rail")
	for sku in ui.session.data.units.size():
		var model:String=ui.session.data.units[sku].name
		verify(ui.font.get_string_size(model,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=ui.Hud.TILE-5,"model fits "+model)
	for names in ui.Market.Catalog.JET_NAMES:
		for model in names:
			verify(ui.font.get_string_size(model,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=ui.Hud.TILE-5,"jet name fits "+model)
	for ch in "0123456789×²✕⛶℃步兵装甲支援空军战损":
		verify(ui.font.has_char(ch.unicode_at(0)),"font coverage "+ch)
	var ratio:=ui.Hud.tile(0).size.aspect()
	verify(ratio>=1.25 and ratio<=1.35,"horizontal purchase cards")
	var all_models := {}
	var all_jets:={}
	for tab in [0,1,3,2]:
		ui.act("tab",tab)
		await process_frame
		await process_frame
		verify(ui.air_mode==(tab==3),"air layer follows category")
		var seen := 0
		var tabs:=0
		for hit in ui.buttons:
			verify(hit[1] not in ["drop","choice","era","air"],"no nested selection")
			if hit[1]=="tab":
				verify(hit[0].end.y<ui.CARD_LIST.position.y,"branch icons clear the grid")
				tabs+=1
			if hit[1] in ["card","jet_buy"]:
				verify(hit[0]==ui.Hud.tile(seen) and ui.CARD_LIST.encloses(hit[0]),"painted and clickable areas agree")
				seen+=1
				if hit[1]=="card": all_models[hit[2]]=true
				else: all_jets[hit[2]]=true
		if DisplayServer.get_name()!="headless":
			verify(tabs==4,"four branch icons")
			verify(seen==[18,18,20,15][tab],"visible cards")
	if DisplayServer.get_name()!="headless": verify(all_jets.size()==12,"twelve separate jets")
	var zoom := ui.field.scale_factor
	for i in 3:
		mouse(ui.CARD_LIST.get_center(),MOUSE_BUTTON_WHEEL_DOWN,true)
	verify(ui.card_row==2 and ui.field.scale_factor==zoom,"wheel isolation")
	await shot("more_cards")
	if DisplayServer.get_name()!="headless":
		var bottom := ui.buttons.filter(func(hit):return hit[1]=="card")
		verify(bottom.size()==20 and bottom[-1][2]==ui.Market.Era.sku(17,2),"scroll to last model")
		for hit in bottom: all_models[hit[2]]=true
		verify(all_models.size()==63,"all ground and rotary variants")
		var prints:={}
		var atlas:Image=ui.skin.CHIPS.get_image()
		for epoch in 3:
			for role in 24:
				var tile:=atlas.get_region(Rect2i(ui.skin.card_source(epoch,role)))
				verify(tile.get_size()==Vector2i(60,46),"same pixel pitch on every thumbnail")
				prints[hash(tile.get_data())]=true
		verify(prints.size()==72,"72 distinct portraits")
	ui.act("tab",3)
	ui.air_panel.toggle(ui,false)
	verify(ui.page==2 and ui.card_row==2,"air exit restores previous category position")
	ui.act("tab",0)
	mouse(ui.radar.get_center(),MOUSE_BUTTON_LEFT,true)
	mouse(ui.radar.get_center(),MOUSE_BUTTON_LEFT,false)
	verify(ui.field.world(ui.Hud.VIEW.get_center()).distance_to(Vector2.ONE*ui.extent*.5)<10,"radar positioning")
	if DisplayServer.get_name()!="headless":
		await shot("slots")
		var items:=ui.buttons.filter(func(hit):return hit[1]=="card" and hit[2]==7)
		verify(items.size()==1,"alternate directly available")
		if items.size()==1:
			var motion:=InputEventMouseMotion.new()
			motion.position=items[0][0].get_center()
			ui._input(motion)
			await shot("compare")
			verify(ui.pending.is_empty() and ui.page==0,"preview leaves selection intact")
			var screen:=root.get_texture().get_image()
			var origin:=Vector2i(1092,ui.Market.detail_top(ui,ui.session.data.units[7])+7)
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
		await shot("purchase_ready")
		mouse(ui.Hud.tile(1).get_center(),MOUSE_BUTTON_LEFT,true)
		verify(ui.pending.size()==1 and ui.pending[0][1]==2,"purchase on mouse down")
		var held:=InputEventMouseMotion.new()
		held.position=ui.group_boxes[0].get_center()
		held.relative=held.position-ui.Hud.tile(1).get_center()
		held.button_mask=MOUSE_BUTTON_MASK_LEFT
		ui._input(held)
		verify(ui.drag==-1 and ui.pending.size()==1,"moving held pointer does not drag a card")
		await drain()
		await shot("purchase_held")
		mouse(ui.group_boxes[0].get_center(),MOUSE_BUTTON_LEFT,false)
		await drain()
		verify(ui.player().id==2 and ui.player().pending[0]==1 and ui.group(0).pending[0]==0,"release cannot retarget purchase")
		ui.selected.clear()
		mouse(ui.Hud.tile(1).get_center(),MOUSE_BUTTON_LEFT,true)
		mouse(ui.group_boxes[0].get_center(),MOUSE_BUTTON_LEFT,false)
		verify(ui.pending.is_empty() and ui.selected.is_empty(),"no purchase without a selected group")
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
