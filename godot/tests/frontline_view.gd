extends SceneTree
const Capture=preload("res://tests/capture.gd")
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
	g.roster=[0,6,0,0,1]
	g.size=g.roster.size()
	var at:=b.points[2]
	g.center=at+Vector2(-43,0)
	for i in g.size:
		b.spawn(g,g.roster[i],g.center+Vector2(-8,24*(i-2)))
	for tick in 30: b.step()
	ui.frame=session._snapshot(false)
	ui.interp=1.
	ui.live=true
	ui.field.scale_factor=5.
	ui.field.center=b.map.project(at)
	ui.field.reframe()
	ui.refresh()
	for tick in 180:
		await process_frame
		if not ui.field.levels.is_processing(): break
	var group:Dictionary=ui.frame.groups[0]
	var pin:=g.capture_position()
	var aligned:bool=group.anchor_row>=0 and ui.frame.pos[group.anchor_row]==pin and ui.badge_point(group)==ui.field.screen(pin)
	print("objective ",g.objective," occupation ",b.occupation," badge aligned ",aligned)
	if Capture.enabled():
		await RenderingServer.frame_post_draw
		if not Capture.save(root,"frontline","occupation"):
			printerr("FAIL capture occupation")
			quit(1)
			return
	quit(int(not aligned or b.occupation[2]!=6 or g.objective!=2))
