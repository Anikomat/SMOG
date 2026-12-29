extends SceneTree
const Main=preload("res://tests/fixtures/field_view.gd")

func _init():
	call_deferred("test")

func capture(tag:String):
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/migration/exercise_"+tag+".png"))

func test():
	var ui:=Main.new(Main.Layout.SERVICE)
	root.add_child(ui)
	await process_frame
	if not ui.show_service or ui.player().casualties!=4:
		printerr("Missing casualties in service test")
		quit(1)
		return
	for i in 60:
		if not ui.field.levels.is_processing(): break
		await process_frame
	await capture("opening")
	ui.act("pause")
	var queue:=false
	var repaired:=false
	var contact:=false
	var cost:float=ui.player().quote
	var last:=0
	var cutoff:=Time.get_ticks_msec()+35000
	while ui.frame.tick<500 and Time.get_ticks_msec()<cutoff:
		ui.credit=.2
		await process_frame
		if last==ui.frame.tick: continue
		last=ui.frame.tick
		var g:=ui.player()
		if g.backlog[2]>0 and not queue:
			queue=true
			print("queue tick ",last," ",g.backlog)
			await capture("queue")
		if g.front==9 and g.people==g.seats and absf(g.spent-cost)<.01 and not repaired:
			repaired=true
			print("rejoined tick ",last," paid ",g.spent)
			await capture("return")
		if ui.frame.shots.size()>0:
			contact=true
			print("contact tick ",last)
			await capture("contact")
			break
	print("EXERCISE queue ",queue," repaired ",repaired," contact ",contact)
	quit(int(not (queue and repaired and contact)))
