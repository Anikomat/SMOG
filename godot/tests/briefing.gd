extends SceneTree
## Exercise boot, scene handoff and the original battle router with real input.
const Main=preload("res://view/main.gd")
var failed=false

func _initialize():
	run.call_deferred()

func check(ok:bool,what:String):
	if not ok:
		failed=true
		push_error(what)
	else:print("PASS ",what)

func settle(n=3):
	while current_scene and current_scene.name=="Briefing" and current_scene.room and current_scene.room.moving:
		await process_frame
	for i in n:
		await process_frame
		await RenderingServer.frame_post_draw

func snap(tag:String):
	if not "--shots" in OS.get_cmdline_user_args():return
	var dir=ProjectSettings.globalize_path("res://../outputs/SMOG-Field")
	DirAccess.make_dir_recursive_absolute(dir)
	var image=root.get_texture().get_image()
	check(image.save_png(dir.path_join(tag+".png"))==OK,tag+" "+str(image.get_size()))

func key(code:Key):
	for down in [true,false]:
		var e=InputEventKey.new()
		e.keycode=code
		e.pressed=down
		root.push_input(e)
	await settle()

func click(box:Rect2):
	for down in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=box.get_center()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		root.push_input(e,true)
	await settle()

func button(id:String,val=-1):
	if not current_scene is Main:
		var ui=current_scene
		if id=="board":
			await click(ui.room.board)
			return
		var sheet=ui.pages[ui.focus()]
		for entry in sheet.items:
			if entry[1]!=id:continue
			var box=ui.room.project_box(ui.focus(),entry[0],sheet.size)
			check(ui.hit(box.get_center())==id,"3D picking "+id)
			await click(box)
			return
		check(false,"missing surface control "+id)
		return
	var list=current_scene.buttons
	for item in list:
		if item[1]==id and (val==-1 or item[2]==val):
			await click(item[0])
			return
	check(false,"missing control "+id)

func run():
	var mode=root.content_scale_mode
	var size=root.content_scale_size
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await settle()
	var menu=current_scene
	check(menu.name=="Briefing" and menu.room.model!=null,"briefing is the startup scene")
	check(menu.size==Vector2(root.size) and menu.pages.screen.items.size()==5 and menu.room.surfaces.size()==4,"native menu and board")
	snap("game-home")
	if "--layouts" in OS.get_cmdline_user_args():
		var original=root.size
		var scale=menu.user_scale
		menu.display.persistent=false
		for dim in [Vector2i(1280,800),Vector2i(3440,1440),Vector2i(3840,2160)]:
			root.size=dim
			await settle()
			check(menu.size==Vector2(dim) and menu.hit(menu.room.board.get_center())=="board","board at "+str(dim))
			snap("game-home-"+str(dim.x))
			await key(KEY_F6)
			var scan=menu.scanlines
			await button("scan")
			check(menu.scanlines!=scan,"projector toggle")
			await button("scan")
			await button("scale2")
			await key(KEY_ESCAPE)
			await key(KEY_N)
			for i in Main.Maps.presets.size():await button("map"+str(i))
			await key(KEY_TAB)
			check(menu.overflow.is_empty(),"125% dossier "+str(dim)+" "+str(menu.overflow))
			await key(KEY_ESCAPE)
			menu.user_scale=scale
			menu.sync_layout()
		root.size=original
		await settle()
	var lens=menu.room.lens
	var home=lens.transform
	await button("main3")
	snap("game-options")
	var verify_scan="--scan-roundtrip" in OS.get_cmdline_user_args()
	var original_scan=menu.scanlines
	if verify_scan:
		await button("scan")
		check(menu.scanlines!=original_scan,"switch projector mask before deployment")
	await button("back")
	await key(KEY_F2)
	snap("game-lan")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	snap("game-quit")
	await button("back")
	await button("board")
	check(menu.view==1 and menu.room.station=="board","inspect board")
	snap("game-board")
	await key(KEY_F4)
	check(menu.view==2 and menu.room.surfaces.screen.visible,"full room")
	snap("game-wide")
	for prop in ["maps","deck","terminal"]:
		var box=menu.room.project_box(prop,Rect2(0,0,1,1),Vector2.ONE)
		check(menu.hit(box.get_center())=={"maps":"main0","deck":"main2","terminal":"main1"}[prop],"overview "+prop)
	await key(KEY_ESCAPE)
	menu.route("main0")
	check(menu.room.moving and lens.transform==home,"push off from the current lens")
	menu.room.advance(menu.room.duration*.48)
	check(lens.transform!=home and lens.transform!=menu.room.goal,"in flight")
	var midway=lens.transform
	menu.route("swap")
	check(menu.room.start==midway and menu.hit(Vector2.ZERO)=="","interrupt from live pose")
	menu.route("swap")
	await settle()
	check(menu.room.lens==lens and menu.room.lens.transform==menu.room.goal,"same 3D camera")
	check(menu.page=="maps","deployment")
	snap("game-map")
	await key(KEY_TAB)
	await key(KEY_DOWN)
	await key(KEY_RIGHT)
	check(menu.page=="deck" and menu.faction==2 and menu.era==2,"equipment filters")
	snap("game-deck")
	check(menu.overflow.is_empty(),"labels fit "+str(menu.overflow))
	if "--preview" in OS.get_cmdline_user_args():
		quit(int(failed))
		return
	var expected=menu.deck.cards.duplicate()
	await key(KEY_TAB)
	await button("map0")
	await button("go")
	await settle(5)
	var battle=current_scene
	check(battle is Main and battle.field.volume!=null and Main.map_folder=="","native 3D battle on selected map")
	check(battle.font==preload("res://assets/briefing.fnt"),"shared briefing and battlefield typeface")
	if verify_scan:
		check(battle.skin.scans!=original_scan,"battle inherits projector mask")
		await key(KEY_F6)
		await button("scans")
		check(battle.skin.scans==original_scan,"restore display mask in battle")
		await key(KEY_F6)
	check(root.content_scale_mode==mode and root.content_scale_size==size,"battle canvas restored")
	check(battle.quick_page and Main.quick_skus==expected,"selected roster")
	var cards=battle.buttons.filter(func(b):return b[1]=="card")
	check(cards.size()==expected.size()-expected.count(-1) and cards[2][2]==expected[2],"procurement slots keep their era")
	snap("game-play")
	await button("card",cards[2][2])
	for i in 120:
		if battle.player().get("size",0)>0:break
		await process_frame
	check(battle.player().get("size",0)==1,"purchase from selected era")
	await button("tab",3)
	check(battle.air_mode,"aircraft tab")
	await button("tab",1)
	check(not battle.air_mode and not battle.quick_page,"filtered armour")
	await button("quick")
	check(battle.quick_page,"restore original slots")
	await key(KEY_A)
	await key(KEY_ESCAPE)
	check(battle.popup=="" and battle.mode==0,"cancel current command first")
	await key(KEY_ESCAPE)
	check(battle.popup=="leave","leave confirmation")
	snap("game-leave")
	await key(KEY_ESCAPE)
	check(battle.popup=="","resume battle")
	await key(KEY_ESCAPE)
	await button("home")
	await settle()
	check(current_scene.name=="Briefing" and current_scene.map_id==0,"return to briefing")
	if verify_scan:
		check(current_scene.scanlines==original_scan,"briefing inherits battle mask")
	await key(KEY_F2)
	await settle(4)
	check(current_scene.name=="Briefing" and current_scene.page=="lan","LAN terminal in the room")
	await key(KEY_ESCAPE)
	check(current_scene.name=="Briefing","cancel lobby to briefing")
	print("BRIEFING TEST DONE ",not failed)
	quit(int(failed))
