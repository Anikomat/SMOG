extends Control
## The menu and battle have separate scene roots. Never create a session for
## previews. Release the room and restore the battlefield canvas on launch.
const Main=preload("res://view/main.gd")
const Maps=Main.Maps
const Era=Main.Era
const MARK="""<svg xmlns="http://www.w3.org/2000/svg" width="326" height="86" viewBox="0 0 326 86" fill="white" role="img" aria-label="SMOG">
 <path d="M0 12 12 0H34V17H22V33L62 40 73 51V74L61 86H39V69H51V55L10 47 0 37ZM39 0H61L73 12V26H51V17H39ZM0 60H22V69H34V86H12L0 74Z"/>
 <path d="M82 0H103L125 41 146 0H167V86H146V38L130 70H120L103 38V86H82Z"/>
 <path d="M176 12 188 0H210V17H198V69H210V86H188L176 74ZM215 0H237L249 12V74L237 86H215V69H227V17H215Z"/>
 <path d="M258 12 270 0H290V17H280V69H290V86H270L258 74ZM295 0H314L326 12V28H305V17H295ZM292 37H326V86H295V69H305V54H292Z"/>
 </svg>"""
const BATTLE="res://main.tscn"
static var chosen_map="moscow"
static var faction:=Deck.WARSAW
static var era=Era.MID
var air_catalogue:=false
var profile_dir=Main.profile_dir
var display=preload("res://view/display_options.gd").new()
var initial_mode:int
var initial_size:Vector2i
var initial_minimum:Vector2i
var launching=false
var map_id=0
var choice=0
var user_scale=1.
var scanlines=true
var hover=""
var overflow:={}
var lan:=Main.LanRoom.new()
const Station=preload("res://view/briefing/station.gd")
var pages:={}
var page:="home"
var slide:="home"
var changing_slide:=false
var shutter:ShaderMaterial
var tube:ShaderMaterial
var view:=0
var backdrop:TextureRect
var finish_pass:SubViewport
var resolve:TextureRect
const Deck=preload("res://view/briefing/deck.gd")
var deck:=Deck.new()
var units:Array
var editor:LineEdit
var editing:=false
var logo:Texture2D
var markers=preload("res://view/console.gd").new()
const Room=preload("res://view/briefing/room.gd")
var room:Room
func _ready():
	for arg in OS.get_cmdline_user_args():
		if not Main.cli_applied and (arg.begins_with("--map=") or arg in ["--battle","--siting-trial"]):
			deck.open(profile_dir)
			Main.quick_skus=deck.cards.duplicate()
			launching=true
			get_tree().call_deferred("change_scene_to_file",BATTLE)
			return
	deck.open(profile_dir)
	units=Main.Battle.Scenario.catalogue(Main.Battle.DT)
	if Main.cli_applied:
		var last=Maps.at(Main.map_folder)
		if not last.is_empty():chosen_map=last.id
		if Deck.valid(Main.quick_skus): deck.cards=Main.quick_skus.duplicate()
	var win=get_window()
	initial_mode=win.content_scale_mode
	initial_size=win.content_scale_size
	initial_minimum=win.min_size
	win.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	win.content_scale_size=Vector2i.ZERO
	win.min_size=Vector2i(1152,720)
	display.restore(self)
	var preferences=display.configuration()
	scanlines=preferences.get_value("display","projector_scan",true)==true
	var level=preferences.get_value("display","menu_scale",0)
	if level is int and level in [0,1,2]:user_scale=[1.,1.15,1.25][level]
	for i in Maps.presets.size():
		if Maps.presets[i].id==chosen_map:map_id=i
	room=Room.new()
	finish_pass=SubViewport.new()
	finish_pass.disable_3d=true
	add_child(finish_pass)
	finish_pass.add_child(room)
	if not room.build():
		push_error("Briefing room unavailable. Loading battlefield.")
		# Restore the native battle canvas even on a missing asset.
		_restore_window()
		launch()
		return
	var mask = Image.new()
	mask.load_svg_from_string(MARK,0.5)
	for y in mask.get_height():
		for x in mask.get_width():
			mask.set_pixel(x,y,Color.WHITE if mask.get_pixel(x,y).a>.5 else Color.TRANSPARENT)
	logo = ImageTexture.create_from_image(mask)
	make_surface("screen",Vector2i(852,616))
	make_surface("terminal",Vector2i(880,664))
	make_surface("maps",Vector2i(1600,1000))
	make_surface("deck",Vector2i(1600,1000))
	# Retain the native-resolution finish when the camera comes to rest.
	resolve=TextureRect.new()
	resolve.texture=room.get_texture()
	resolve.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	resolve.material=ShaderMaterial.new()
	resolve.material.shader=preload("res://view/briefing/ink.gdshader")
	finish_pass.add_child(resolve)
	backdrop=TextureRect.new()
	backdrop.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	backdrop.texture=finish_pass.get_texture()
	backdrop.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	# Keep native clipboard, selection and IME support. The visible text is
	# rendered onto the binder through the same bitmap face as the cards.
	editor=LineEdit.new()
	editor.max_length=Deck.MAX_NAME
	editor.mouse_filter=Control.MOUSE_FILTER_IGNORE
	editor.modulate.a=0.
	editor.visible=false
	editor.text_changed.connect(func(_value):refresh("deck"))
	editor.text_submitted.connect(func(_value):end_name(true))
	add_child(editor)
	sync_layout()
	room.travel("home",user_scale,true)
	resized.connect(sync_layout)
	print("BRIEFING active")

func make_surface(id:String,dim:Vector2i):
	var panel:=SubViewport.new()
	panel.disable_3d=true
	panel.size=dim
	panel.render_target_update_mode=SubViewport.UPDATE_ONCE
	room.add_child(panel)
	var sheet:=Station.new()
	sheet.menu=self
	sheet.surface=id
	sheet.size=Vector2(panel.size)
	sheet.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_child(sheet)
	pages[id]=sheet
	if id in ["screen","terminal"]:
		var gate:=ColorRect.new()
		gate.size=sheet.size
		gate.material=ShaderMaterial.new()
		gate.material.shader=preload("res://view/briefing/projection.gdshader")
		gate.material.set_shader_parameter("scan",1. if scanlines else 0.)
		gate.material.set_shader_parameter("tube",id=="terminal")
		if id=="screen":shutter=gate.material
		else:tube=gate.material
		panel.add_child(gate)
	room.mount(id,panel.get_texture())

func sync_layout():
	if size.x<1 or size.y<1:return
	backdrop.size=size
	finish_pass.size=Vector2i(size)
	resolve.size=size
	finish_pass.render_target_update_mode=SubViewport.UPDATE_ONCE
	room.resize_view(size)

func focus()->String:
	if page in ["maps","deck"]:return page
	return "terminal" if page=="lan" else "screen"

func refresh(id:String):
	var sheet:Station=pages[id]
	sheet.queue_redraw()
	sheet.get_viewport().render_target_update_mode=SubViewport.UPDATE_ONCE
	room.render_target_update_mode=SubViewport.UPDATE_ONCE
	finish_pass.render_target_update_mode=SubViewport.UPDATE_ONCE

func visit(next:String):
	if editing:end_name(true)
	deck.cancel()
	page=next
	hover=""
	mouse_default_cursor_shape=Control.CURSOR_ARROW
	view=1 if page=="board" else (2 if page=="wide" else 0)
	room.travel(page,user_scale)
	if page=="lan":lan.scan_ips()
	var target:=page if page in ["settings","quit"] else "home"
	changing_slide=room.moving and slide!=target
	if not changing_slide:
		slide=target
		shutter.set_shader_parameter("lamp_power",1.)
	refresh("screen")
	refresh(focus())

func _process(delta:float):
	if launching or not room:return
	if room.moving:
		room.advance(delta)
		finish_pass.render_target_update_mode=SubViewport.UPDATE_ONCE
		# Change the transparency in the projector as its mechanical gate closes.
		var target:=page if page in ["settings","quit"] else "home"
		var progress:=room.elapsed/room.duration
		if changing_slide:
			if progress>=.5:slide=target
			shutter.set_shader_parameter("lamp_power",0. if absf(progress-.5)<.065 else 1.)
			refresh("screen")
			if progress>=.72:changing_slide=false
	if page=="lan" and lan.link:poll_terminal()

func _exit_tree():
	if lan.link and not lan.loading:lan.link.fail("")
	if logo:
		resized.disconnect(sync_layout)
		_restore_window()

func _restore_window():
	var win=get_window()
	win.content_scale_size=initial_size
	win.content_scale_mode=initial_mode
	win.min_size=initial_minimum

func launch():
	if launching:return
	launching=true
	chosen_map=Maps.presets[map_id].id
	Main.cli_applied=true
	Main.map_folder=Maps.folder(chosen_map)
	Main.match_options={}
	Main.open_room=false
	Main.quick_skus=deck.cards.duplicate()
	get_tree().call_deferred("change_scene_to_file",BATTLE)

func poll_terminal():
	lan.link.poll()
	while not lan.link.received.is_empty():
		var id:=lan.negotiate(lan.link.received.pop_front(),Maps.presets[map_id].id,deck.cards)
		if id.is_empty():continue
		for i in Maps.presets.size():
			if Maps.presets[i].id==id:map_id=i
		lan.loading=true
		lan.from_menu=true
		lan.active=true
		Main.LanRoom.transfer=lan
		launch()
		return
	if not lan.link.error.is_empty():
		lan.status=lan.link.error
		lan.link=null
		refresh("terminal")

func terminal_key(e:InputEventKey):
	if lan.link:return
	lan.status=""
	match e.keycode:
		KEY_BACKSPACE:Main.LanRoom.address=Main.LanRoom.address.left(maxi(0,Main.LanRoom.address.length()-1))
		KEY_ENTER,KEY_KP_ENTER:route("join")
		KEY_V:
			if e.ctrl_pressed:Main.LanRoom.address=DisplayServer.clipboard_get().strip_edges().left(15)
		_:
			if e.unicode in range(48,58) or e.unicode==46:
				Main.LanRoom.address=(Main.LanRoom.address+String.chr(e.unicode)).left(15)
	refresh("terminal")

func route(id:String):
	if launching:return
	hover=""
	if id.begins_with("main"):
		choice=int(id.right(1))
		visit(["maps","lan","deck","settings","quit"][choice])
	elif id=="board":visit("board")
	elif id=="inspect":visit("wide")
	elif id=="back":
		if lan.link:
			lan.link.fail("")
			lan.link=null
			lan.status=""
		else:
			lan.status=""
			visit("home")
	elif id=="swap":visit("maps" if page=="deck" else "deck")
	elif id.begins_with("faction"):
		faction=int(id.right(1))
	elif id.begins_with("era"):
		era=int(id.right(1))
	elif id.begins_with("file"):
		deck.select_file(int(id.right(1)))
	elif id=="land" or id=="air":air_catalogue=id=="air"
	elif id=="name":begin_name()
	elif id=="save":deck.save()
	elif id=="load":deck.restore()
	elif id=="remove":deck.clear_all()
	elif id.begins_with("map"):map_id=int(id.trim_prefix("map"))
	elif id.begins_with("scale"):
		var level=int(id.right(1))
		user_scale=[1.,1.15,1.25][level]
		display.save({"menu_scale":level})
		if not room.moving:room.travel(page,user_scale)
		for name in pages:refresh(name)
	elif id=="scan":
		scanlines=not scanlines
		display.save({"projector_scan":scanlines})
		for gate in [shutter,tube]:gate.set_shader_parameter("scan",1. if scanlines else 0.)
		refresh("screen")
		refresh("terminal")
	elif id=="full":display.select(get_window(),not display.full(get_window()))
	elif id=="confirm":get_tree().quit()
	elif id=="go":launch()
	elif id=="host" or id=="join":
		if not lan.link:lan.begin(id=="host")
	elif id=="allies":lan.allies=not lan.allies
	elif id=="clear":Main.LanRoom.address=""
	elif id=="ip":
		DisplayServer.clipboard_set(lan.ips[0])
		lan.status="已复制本机地址   "+lan.ips[0]
	elif id=="next_ip":
		lan.ips.append(lan.ips[0])
		lan.ips.remove_at(0)
	refresh(focus())
	if page in ["maps","deck"]:refresh("maps" if page=="deck" else "deck")

# Convert the current ray to the physical page before testing the local
# controls. Only keyboard navigation may retarget a travelling lens.
func hit(at:Vector2)->String:
	if room.moving:return ""
	if page=="board":return "inspect"
	if page=="wide":
		for id in ["maps","deck","terminal"]:
			if Rect2(0,0,1,1).has_point(room.pick(id,at,Vector2.ONE)):
				return {"maps":"main0","deck":"main2","terminal":"main1"}[id]
		return "back"
	if page=="home" and Rect2(0,0,1,1).has_point(room.pick("terminal",at,Vector2.ONE)):return "main1"
	if page=="home" and room.board.has_point(at):return "board"
	var sheet:Station=pages[focus()]
	var local:=room.pick(focus(),at,sheet.size)
	for entry in sheet.items:
		if entry[0].has_point(local):return entry[1]
	return ""

func begin_name():
	editing=true
	deck.notice=""
	var bounds:=room.project_box("deck",Station.NAME_RECT,pages.deck.size)
	editor.position=bounds.position
	editor.size=bounds.size
	editor.text=deck.title
	editor.show()
	editor.grab_focus()
	editor.caret_column=editor.text.length()
	editor.select_all()

func end_name(commit:bool):
	if not editing:return
	editing=false
	if commit:deck.title=editor.text.strip_edges()
	editor.release_focus()
	editor.hide()
	refresh("deck")

func deck_event(e:InputEventMouse,id:String) -> bool:
	if e is InputEventMouseButton:
		if e.pressed and e.button_index==MOUSE_BUTTON_RIGHT and (deck.source!="" or id.begins_with("slot")):
			if deck.source!="": deck.cancel()
			else: deck.clear_slot(int(id.trim_prefix("slot")))
		elif e.button_index!=MOUSE_BUTTON_LEFT: return false
		elif e.pressed and (id.begins_with("slot") or id.begins_with("unit")):
			deck.source=id
			deck.origin=e.position
			deck.notice=""
			if id.begins_with("slot"):deck.selected=int(id.trim_prefix("slot"))
		elif not e.pressed and deck.source!="":
			deck.release(id)
		else: return false
		refresh("maps")
	elif e is InputEventMouseMotion and deck.source!="":
		deck.pointer=room.pick("deck",e.position,pages.deck.size)
		if deck.held_sku()!=Deck.EMPTY and deck.origin.distance_to(e.position)>5.: deck.dragging=true
	else: return false
	hover=id
	mouse_default_cursor_shape=Control.CURSOR_DRAG if deck.dragging else (Control.CURSOR_POINTING_HAND if id!="" else Control.CURSOR_ARROW)
	refresh("deck")
	return true

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and deck and deck.source!="":
		deck.cancel()
		refresh("deck")

func _input(e):
	if launching or not logo:return
	if editing:
		if e is InputEventKey:
			if e.pressed and e.keycode==KEY_ESCAPE:
				end_name(false)
				get_viewport().set_input_as_handled()
			else: refresh.call_deferred("deck")
			return
		if e is InputEventMouseButton and e.pressed:end_name(true)
	if e is InputEventKey and e.pressed and not e.echo:
		var code=e.keycode
		if deck.source!="":
			deck.cancel()
			refresh("deck")
			if code==KEY_ESCAPE:return
		if code==KEY_F11 or (e.alt_pressed and code in [KEY_ENTER,KEY_KP_ENTER]):
			route("full")
		elif code==KEY_F4 and not e.alt_pressed and page in ["home","board","wide"]:
			route(["board","inspect","back"][view])
		elif code==KEY_ESCAPE:route("main4" if page=="home" else "back")
		elif e.ctrl_pressed and code in [KEY_EQUAL,KEY_MINUS,KEY_0]:
			var level=[1.,1.15,1.25].find(user_scale)
			route("scale"+str(0 if code==KEY_0 else clampi(level+(1 if code==KEY_EQUAL else -1),0,2)))
		elif page=="home":
			var keys=[KEY_N,KEY_F2,KEY_B,KEY_F6]
			if keys.has(code):route("main"+str(keys.find(code)))
			if code in [KEY_UP,KEY_DOWN]:
				choice=posmod(choice+(1 if code==KEY_DOWN else -1),5)
				refresh("screen")
			if code in [KEY_ENTER,KEY_KP_ENTER]:route("main"+str(choice))
		elif page=="lan":
			if code==KEY_F2:route("back")
			else:terminal_key(e)
		elif page in ["maps","deck"]:
			if code in [KEY_ENTER,KEY_KP_ENTER]:route("go")
			elif code==KEY_TAB:route("swap")
			elif code in [KEY_UP,KEY_DOWN]:
				var delta=1 if code==KEY_DOWN else -1
				if page=="maps":route("map"+str(posmod(map_id+delta,Maps.presets.size())))
				else:route("faction"+str(posmod(faction+delta,Deck.FACTIONS.size())))
			elif page=="deck" and code in [KEY_LEFT,KEY_RIGHT]:
				route("era"+str(posmod(era+(1 if code==KEY_RIGHT else -1),3)))
		return
	if not e is InputEventMouse or room.moving:return
	var id=hit(e.position)
	if page=="deck" and deck_event(e,id):return
	if e is InputEventMouseMotion and hover!=id:
		hover=id
		mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if id!="" else Control.CURSOR_ARROW
		if page=="home" and id.begins_with("main"):choice=int(id.right(1))
		refresh(focus())
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT and id!="":route(id)
		elif e.button_index==MOUSE_BUTTON_RIGHT and page!="home":route("back")
