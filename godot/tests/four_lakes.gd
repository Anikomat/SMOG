extends "res://tests/battlefield_ui.gd"

func shot(tag:String):
	await settle()
	if Capture.enabled():
		check(Capture.save(root,"four_lakes",tag),"capture "+tag)

func run():
	change_scene_to_file("res://main.tscn")
	await load_screen()
	key(KEY_N)
	await settle()
	click(795,172)
	await settle()
	click(900,236)
	await shot("custom")
	check(ui.custom_tab and ui.size_km==40,"10 km generator option")
	click(625,172)
	await settle()
	choose_map("four_lakes")
	await shot("preview")
	var card:Dictionary=ui.picker.cards[ui.picker.selected]
	check(card.id=="four_lakes" and card.km==10 and card.points.size()==9,"10 km preview")
	if errors:
		quit(1)
		return
	click(981,707)
	await load_screen()
	await shot("field")
	var b=ui.session._battle
	check(ui.map_folder==Main.Maps.folder("four_lakes"),"loaded selected preset")
	check(ui.extent==5000 and b.map.extent==ui.extent and b.map.tiles.size()==250000,"500 by 500 terrain")
	check(Main.Battle.Pace.metres(b.map.extent)==10000.0,"10 km playable side")
	check(b.owner.count(0)==2 and b.owner.count(1)==2 and b.owner.count(-1)==5,"starting objectives")
	ui.act("buy",2)
	await settle()
	check(ui.player().pending[2]==1,"purchase")
	ui.field.center=ui.field.project(b.groups[0].entry)
	ui.field.scale_factor=3.
	ui.field.reframe()
	ui.field.present(ui.frame,ui.interp)
	key(KEY_SPACE)
	for i in 1200:
		await process_frame
		if ui.frame.tick>=7: break
	key(KEY_SPACE)
	await shot("deployment")
	check(ui.frame.tick>=7 and ui.player().deployed[2]==1,"real deployment")
	print("FOUR LAKES checks ",checks," failures ",errors," tick ",ui.frame.tick)
	quit(1 if errors else 0)
