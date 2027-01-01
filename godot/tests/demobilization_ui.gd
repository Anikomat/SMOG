extends "res://tests/field_orders.gd"
## Click the actual widgets, including pause, confirmation and interruption.
const Menu=preload("res://view/briefing/menu.gd")

func shot(tag:String):
	if not "--shots" in OS.get_cmdline_user_args(): return
	ui.cursor=Vector2(870,300)
	ui.queue_redraw()
	await flush()
	var dir=ProjectSettings.globalize_path("res://../outputs/SMOG-Demobilization")
	DirAccess.make_dir_recursive_absolute(dir)
	check(root.get_texture().get_image().save_png(dir.path_join(tag+".png"))==OK,tag)

func available(key_name:String) -> bool:
	return ui.buttons.any(func(hit):return hit[1]==key_name)

func play():
	Main.quick_skus=Menu.Deck.initial()
	Main.map_folder=Main.Maps.folder("freight")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	ui=current_scene
	await flush()
	check(ui.paused and not ui.frame.pilot,"manual paused opening")
	# Leave the other commander idle to isolate the UI from enemy fire.
	ui.session._battle.pilot[1]=false
	await button("create")
	var initial=ui.frame.money
	await button("card",1)
	await button("card",2)
	var id=ui.player().id
	var paid=ui.player().cancel_paid
	check(paid>0 and ui.frame.money+paid==initial,"gross fees")
	await key(KEY_L)
	check(ui.show_service and available("disband"),"single selection can disband")
	await shot("service")
	await button("disband")
	check(ui.popup=="disband" and available("confirm_disband"),"confirmation required")
	await button("close")
	check(ui.popup.is_empty() and ui.player().id==id and ui.frame.money+paid==initial,"cancel leaves everything intact")
	await button("disband")
	await key(KEY_ESCAPE)
	check(ui.popup.is_empty() and ui.player().size==2,"escape is safe")
	await button("disband")
	await button("confirm_disband")
	check(ui.frame.money==initial and ui.selected.is_empty() and not ui.show_service and ui.group(id).is_empty(),"full cancellation clears stale selection")
	await button("create")
	await button("card",1)
	var g=ui.player()
	check(g.id>id,"no reused group id")
	var dest=g.entry.move_toward(Vector2.ONE*ui.session.data.extent*.5,300.)
	ui.pending.append(Main.Session.Commands.order([g.id],Main.Battle.MOVE,PackedVector2Array([dest])))
	await flush()
	# The UI is paused. Advance through the real threaded session until the
	# vehicle has actually left its own gate.
	for i in 360:
		ui.session.request([],true)
		while ui.session.busy: await process_frame
		if ui.player().is_empty():
			printerr("FAIL lost selection ",[ui.frame.tick,ui.selected,g.id,ui.frame.groups.map(func(row):return [row.id,row.team,row.get("size",-1)])])
			quit(1)
			return
		if ui.player().front and ui.player().center.distance_to(g.entry)>120. and not Geometry2D.is_point_in_polygon(ui.player().center,ui.session.sectors.gates[g.entry]): break
	check(ui.player().front==1 and not Geometry2D.is_point_in_polygon(ui.player().center,ui.session.sectors.gates[g.entry]),"vehicle deployed outside gate")
	if failures:
		printerr("FAIL departure ",[g.entry,ui.player().center,dest,ui.player().line,ui.player().size,ui.player().losses,ui.player().front,ui.player().incoming,ui.frame.tick])
		quit(1)
		return
	await key(KEY_L)
	await button("disband")
	await shot("confirm")
	await button("confirm_disband")
	var before=ui.frame.money
	check(ui.player().get("disbanding",false) and ui.player().refund==0 and ui.player().estimate>0 and available("keep_group"),"show physical withdrawal")
	if failures:
		quit(1)
		return
	check(not available("roster_add") and not available("roster_sub") and not available("disband"),"lock roster during return")
	await shot("withdraw")
	await key(KEY_A)
	check(ui.mode==0 and ui.player().disbanding,"no move overlay while disbanding")
	await button("keep_group")
	check(not ui.player().disbanding and ui.player().size==1 and ui.frame.money==before,"keep unsettled vehicle")
	await button("disband")
	await button("confirm_disband")
	for i in 310:
		ui.session.request([],true)
		while ui.session.busy: await process_frame
		if ui.group(g.id).is_empty(): break
	await flush()
	check(ui.group(g.id).is_empty() and ui.selected.is_empty() and ui.frame.ledger.disbanded==2 and ui.frame.ledger.returned>0,"actual exit removes badge and credits ledger")
	check(not ui.show_service and ui.popup.is_empty() and ui.message.contains("裁撤"),"completion notification")
	await shot("completed")
	# Set up an unfunded roster while the worker is idle. Use the actual
	# hotkey, strategy phase, warning and takeover path for the rest.
	var b=ui.session._battle
	var h=b.groups[0]
	check(ui.paused and not ui.session.busy and b.buy(h,[1,1,1,1]),"vacancy fixture")
	for i in 4:
		var u=b.spawn(h,1,h.entry+Vector2(90,8*i),h.arrivals[0])
		u.hp=0.
	b.recover()
	b.money[0]=0.
	b.income=0.
	ui.session.request([],false)
	await flush()
	await button("select",0)
	await key(KEY_L)
	check(ui.player().funded==0. and ui.player().readiness==.5 and ui.player().disband_review<0,"manual warning absent on depleted group")
	await key(KEY_P)
	for i in 20:
		ui.session.request([],true)
		while ui.session.busy: await process_frame
		if ui.player().disband_review>=0: break
	check(ui.frame.pilot and ui.player().disband_review==20,"AI grace countdown")
	await shot("warning")
	await key(KEY_P)
	check(not ui.frame.pilot and ui.player().disband_review<0 and ui.player().id==0,"P takes control before cut")
	await button("disband")
	await button("confirm_disband")
	check(ui.selected.is_empty() and ui.frame.ledger.disbanded==3 and ui.frame.money==0.,"manual removal of final unfunded group")
	await button("create")
	check(ui.player().size==0 and ui.player().id>g.id,"can rebuild from empty strip")
	print("DEMOBILIZATION UI checks ",checks," failures ",failures)
	quit(int(failures>0))
