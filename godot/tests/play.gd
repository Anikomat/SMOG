extends SceneTree
const Main = preload("res://view/main.gd")
var ui: Main
var failed := false

func _init():
	call_deferred("run")

func capture(name: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var file := ProjectSettings.globalize_path("res://../work/migration/") + name + ".png"
	root.get_texture().get_image().save_png(file)

func run():
	ui = Main.new()
	root.add_child(ui)
	await process_frame
	await capture("opening")
	for id in ui.session.data.formations[0].kinds: ui.act("buy",id)
	ui.act("ai")
	ui.act("pause")
	ui.speed = 4
	var cutoff := Time.get_ticks_msec()+60000
	var ticks := 0
	while ui.frame.tick < 650 and Time.get_ticks_msec() < cutoff:
		ui.credit = 0.2
		await process_frame
		if ui.frame.tick == ticks:
			continue
		ticks = ui.frame.tick
		if ticks == 65:
			ui.field.center = ui.field.map.project(ui.player().center)
			ui.field.scale_factor = 2.4
			ui.field.reframe()
			ui.refresh()
			await capture("march")
			ui.field.scale_factor=6
			ui.field.reframe()
			ui.refresh()
			for i in 120:
				if not ui.field.levels.is_processing(): break
				await process_frame
			if ui.field.levels.active.is_empty():
				printerr("missing close terrain")
				quit(1)
				return
			print("near tiles ",ui.field.levels.active.size())
			await capture("close")
			ui.act("control")
			await capture("control_hex")
			ui.act("control")
			ui.drag = 2
			ui.line = PackedVector2Array([ui.field.world(Vector2(363,303)),ui.field.world(Vector2(560,432))])
			ui.cursor=Vector2(796,495)
			await capture("pixel_orders")
			ui.drag = 4
			ui.line = PackedVector2Array([ui.field.world(Vector2(580,432))])
			await capture("pixel_zone")
			ui.drag = -1
			ui.line.clear()
		if ticks > 200 and not ui.frame.shots.is_empty():
			ui.field.center = ui.field.map.project(ui.frame.shots[0][0])
			ui.field.scale_factor = 2.5
			ui.field.reframe()
			ui.refresh()
			await capture("contact")
			for i in 12: await process_frame
			await capture("fire")
			print("contact tick ",ticks," visible ",ui.frame.pos.size()," groups ",ui.frame.groups.size())
			quit()
			return
	printerr("no contact at tick ",ticks)
	quit(1)
