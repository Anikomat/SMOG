extends "res://tests/air_ui.gd"

func test():
	capture=Capture.enabled()
	ui=Main.new()
	root.add_child(ui)
	await frame()
	await frame()
	ui.session._battle.pilot=[false,false]
	ui.session._battle.air.auto_enabled=false
	keypress(KEY_Y)
	await frame()
	hover(ui.Hud.tile(13).get_center())
	await photo("bomber_card")
	button("jet_buy",10)
	await flush()
	check(ui.air_panel.armed and ui.frame.air.crews[0].kind==C.BOMBER,"buy bomber and arm point selection")
	var center:=Vector2.ONE*ui.extent*.50
	ui.field.center=ui.field.project(center)
	ui.field.scale_factor=1.45
	ui.field.reframe()
	ui.refresh()
	var at:Vector2=ui.field.screen(center)
	hover(at)
	await frame()
	await photo("bomber_preview")
	click(at)
	await flush()
	var row:Dictionary=ui.frame.air.crews[0]
	check(not ui.air_panel.armed and row.task==C.CARPET and row.aim.distance_to(center)<6.,"map assignment")
	button("jet_recall")
	await flush()
	check(ui.frame.air.crews[0].task==C.NONE,"cancel queued carpet")
	button("jet_task",C.CARPET)
	await frame()
	click(ui.radar.get_center())
	await flush()
	check(ui.frame.air.crews[0].task==C.CARPET and ui.frame.air.crews[0].aim.distance_to(center)<1.,"radar assignment")
	for i in 150:
		ui.session.request([],true)
		await flush()
		if ui.frame.air.stats.bombs>=20: break
	await photo("bomber_pass")
	check(ui.frame.air.stats.bombs>=20,"physical flight")
	for i in 12:
		ui.session.request([],true)
		await flush()
	await photo("bomber_impacts")
	print("CARPET HUD ",checks," failures ",failures)
	quit(int(failures>0))
