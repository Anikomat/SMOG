extends "res://tests/briefing.gd"

func snap(tag:String):
	if not "--shots" in OS.get_cmdline_user_args():return
	var dir=ProjectSettings.globalize_path("res://../outputs/SMOG-Deck24")
	DirAccess.make_dir_recursive_absolute(dir)
	check(root.get_texture().get_image().save_png(dir.path_join(tag+".png"))==OK,tag)

func center(id:String) -> Vector2:
	var m=current_scene
	for item in m.pages.deck.items:
		if item[1]==id:
			var p=m.room.project_box("deck",item[0],m.pages.deck.size).get_center()
			check(m.hit(p)==id,"projected "+id)
			return p
	check(false,"missing "+id)
	return Vector2.ZERO

func drag(start:String,finish:String,photo:=false):
	var p:=center(start)
	var q:=center(finish) if not finish.is_empty() else Vector2.ZERO
	var e:=InputEventMouseButton.new()
	e.position=p
	e.pressed=true
	e.button_index=MOUSE_BUTTON_LEFT
	root.push_input(e,true)
	var move:=InputEventMouseMotion.new()
	move.position=q
	move.relative=q-p
	move.button_mask=MOUSE_BUTTON_MASK_LEFT
	root.push_input(move,true)
	await settle()
	check(current_scene.deck.dragging,"drag active")
	if photo:snap("drag")
	var up:=InputEventMouseButton.new()
	up.position=q
	up.button_index=MOUSE_BUTTON_LEFT
	root.push_input(up,true)
	await settle()
	check(current_scene.deck.source.is_empty(),"drag released")

func hover_at(id:String):
	var move:=InputEventMouseMotion.new()
	move.position=center(id)
	root.push_input(move,true)
	await settle()

func run():
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await settle()
	var m=current_scene
	var d=m.deck
	var path=OS.get_user_data_dir().path_join("qa-deck24")
	DirAccess.make_dir_recursive_absolute(path)
	var legacy:=ConfigFile.new()
	legacy.set_value("3","era",0)
	legacy.set_value("3","cards",[0,1,2,7,11,3,4,19,20,5,8,-1])
	legacy.save(path.path_join("decks.cfg"))
	d.open(path)
	check(d.saved[3].cards.size()==24 and d.saved[3].cards[0]==21 and d.saved[3].cards[11]==-1 and d.saved[3].cards[23]==-1,"legacy 12-slot archive")
	await button("main2")
	snap("deck")
	var original=d.cards.duplicate()
	await button("faction0")
	await button("era0")
	await button("faction2")
	await button("file3")
	check(d.cards==original,"filters never modify slots")
	await button("faction1")
	await button("slot4")
	check(d.selected==4,"select destination")
	await button("unit38")
	check(d.cards[4]==38,"click replace")
	await drag("unit27","slot1",true)
	check(d.cards[1]==27,"catalogue to slot")
	await drag("slot1","slot23")
	check(d.cards[1]==-1 and d.cards[23]==27,"swap")
	var before=d.cards.duplicate()
	await drag("unit22","")
	check(d.cards==before,"outside drop cancels")
	await button("era2")
	await drag("unit44","slot22")
	await button("file2")
	await button("name")
	check(m.editing and m.editor.has_focus(),"edit name")
	m.editor.insert_text_at_caret("近卫装甲群")
	await settle()
	snap("editing")
	await key(KEY_ENTER)
	check(not m.editing and d.title=="近卫装甲群" and m.page=="deck","name committed")
	await button("save")
	var stored=d.cards.duplicate()
	check(d.saved.has(2) and d.saved[2].name=="近卫装甲群","saved file")
	snap("saved")
	await button("remove")
	check(d.cards.count(-1)==24 and d.saved[2].cards==stored,"clear current only")
	snap("empty")
	await button("file0")
	await button("save")
	d.open(path)
	check(d.saved[0].cards.count(-1)==24 and d.saved[3].cards[0]==21,"empty and legacy survive")
	await button("file2")
	check(d.cards.count(-1)==24,"select without load")
	await button("load")
	check(d.cards==stored and d.title=="近卫装甲群","name mixed eras and order restored")
	var reload=m.Deck.new()
	reload.open(path)
	check(reload.cards==stored and reload.file_id==2,"restart retains working sheet")
	await hover_at("unit44")
	snap("hover")
	await hover_at("slot23")
	snap("early")
	await hover_at("unit61")
	snap("anti-air")
	await button("era1")
	await hover_at("unit5")
	snap("truck")
	await hover_at("file2")
	snap("restored")
	check(m.overflow.is_empty(),"labels fit "+str(m.overflow))
	var units=m.units
	await button("swap")
	await button("map0")
	await button("go")
	await settle(7)
	var ui=current_scene
	var cards=ui.buttons.filter(func(b):return b[1]=="card")
	check(cards.size()==24-stored.count(-1) and Main.quick_skus==stored,"mixed roster deployed")
	for sku in units.size():
		var t=ui.session.data.units[sku]
		check(t.price==units[sku].price and t.name==units[sku].name and t.hp==units[sku].hp and t.range==units[sku].range,"battle stats "+str(sku))
	for i in stored.size():
		var tile=Main.Hud.deck_tile(i)
		var hit=cards.filter(func(b):return b[0]==tile)
		check(Main.Hud.MARKET.encloses(tile) and (hit.is_empty() if stored[i]<0 else hit.size()==1 and hit[0][2]==stored[i]),"tile "+str(i))
	await button("card",27)
	await settle(6)
	check(ui.player().roster==[27],"slot 24 purchased")
	snap("deployed")
	await key(KEY_ESCAPE)
	await button("home")
	await settle()
	check(current_scene.deck.cards==stored,"return preserves slots")
	print("DECK EDIT DONE ",not failed)
	quit(int(failed))
