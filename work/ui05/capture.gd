extends SceneTree
const Main=preload("res://view/main.gd")
class MapView extends "res://view/main.gd":
	func _draw():
		if not frame.is_empty(): draw_fire()
func _init():
	call_deferred("run")
func run():
	Main.map_folder=Main.Maps.folder("freight")
	var ui=MapView.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	for node in ui.get_children():
		if node is ColorRect: node.hide()
	var sim=Main.Session.new(Main.Maps.load_map(Main.map_folder))
	var b=sim._battle
	b.pilot=[true,true]
	ui.live=true
	ui.paused=false
	ui.cursor=Vector2(-20,-20)
	ui.frame=sim._snapshot(false)
	ui.refresh()
	for n in [575,646,719,945]:
		while b.time<n:
			b.step()
			ui.frame=sim._snapshot(true)
			ui.effects.queue_shots(ui.frame,Main.Battle.DT*.66)
			ui.effects.advance(Main.Battle.DT)
		ui.interp=1.
		ui.field.center=ui.field.project(Vector2(419,389))
		ui.field.scale_factor=2.5
		ui.field.reframe()
		ui.refresh()
		for i in 20: await process_frame
		await RenderingServer.frame_post_draw
		var target=ProjectSettings.globalize_path("res://../work/ui05/map%d.png"%n)
		print(target," ",root.get_texture().get_image().save_png(target))
		for pt in ui.frame.points: print(ui.field.screen(pt))
		for g in ui.frame.groups: print(g.id," ",g.team," ",g.count," ",ui.field.screen(ui.display_center(g)))
	quit()
