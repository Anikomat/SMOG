extends SceneTree
const Main=preload("res://view/main.gd")

func _init():
	call_deferred("run")

func run():
	var ui:=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	var session:=Main.Session.new()
	var b:=session._battle
	b.pilot=[true,false]
	b.money=[0.,0.]
	b.income=0
	var g:=b.groups[0]
	g.size=5
	var at:=b.points[2]
	g.center=at+Vector2(-43,0)
	for i in g.size:
		b.spawn(g,[0,6,0,0,1][i],g.center+Vector2(-8,24*(i-2)))
	for tick in 30: b.step()
	ui.frame=session._snapshot(false)
	ui.live=true
	ui.field.scale_factor=5.
	ui.field.center=b.map.project(at)
	ui.field.reframe()
	ui.refresh()
	for tick in 180:
		await process_frame
		if not ui.field.levels.is_processing(): break
	print("objective ",g.objective," occupation ",b.occupation)
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/selfplay/occupation.png"))
	quit(int(b.occupation[2]!=6 or g.objective!=2))
