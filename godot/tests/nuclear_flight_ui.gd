extends "res://tests/ingame_ui.gd"
## Two simultaneous launches through the actual support projection and HUD.
const Strike=preload("res://sim/nuclear_strike.gd")
const Flight=preload("res://view/nuclear_flight.gd")
var shots:Array[Dictionary]=[]

func check_shell():
	var with_shell:=root.get_texture().get_image()
	var t:float=(ui.frame.tick+ui.interp)/Strike.WARNING
	# Keep the targeting rings, HUD and camera fixed. Rewind only the
	# drawing of the two shells to compare with the same empty sky.
	for state in ui.frame.defcon.nukes: state.start=ui.frame.tick
	ui.queue_redraw()
	await frame()
	var empty:=root.get_texture().get_image()
	for state in shots:
		var arc:=Flight.Arc.new(ui.field,state)
		var p:=Vector2i(arc.point(t).round())
		var body:=0
		var wake:=0
		var wide:=0
		for x in range(-14,15):
			for y in range(-39,5):
				var q:=p+Vector2i(x,y)
				var col:=with_shell.get_pixelv(q)
				var before:=empty.get_pixelv(q)
				if absf(col.r-before.r)+absf(col.g-before.g)+absf(col.b-before.b)<.05: continue
				if absf(x-y*arc.span.x/arc.span.y)>3.: wide+=1
				elif y>=-10: body+=1
				else: wake+=1
		check(body>=6 and wake>=5,"small body and smoke at predicted position")
		check(wide<6 and body+wake<=86,"no broad flare or cone")
	for state in ui.frame.defcon.nukes: state.start=0
	ui.queue_redraw()
	await frame()

func run():
	Main.map_folder=Main.Maps.folder("freight")
	ui=Main.new()
	ui.world_3d=not "--world2d" in OS.get_cmdline_user_args()
	root.add_child(ui)
	await frame()
	await frame()
	ui.set_process(false)
	var b:=ui.session._battle
	b.escalation.level=1
	var f=ui.field
	var center:Vector2=b.points[2]
	ui.live=true
	ui.cursor=Vector2(1150,678)
	for side in 2:
		check(b.support.request(b,side,"nuclear",center+Vector2(36,-36)*(1. if side==0 else -1.)),"scheduled strike")
	ui.frame=ui.session._snapshot(false)
	shots.assign(ui.frame.defcon.nukes)
	for zoom:float in [520./ui.extent,1.48,5.]:
		f.center=f.project(center)-Vector2(0.,110./zoom)
		f.scale_factor=zoom
		f.reframe()
		f.present(ui.frame,1.)
		for state in shots:
			var arc:=Flight.Arc.new(f,state)
			check(arc.point(1.)==f.screen(state.target),"exact impact point")
			check((arc.point(0.).x<arc.end.x)==(state.team==0),"approach from firing side")
			check(arc.point(.82).y<arc.point(.98).y and arc.point(.98).y<arc.end.y,"fall toward target")
		for tick in [0,12,23,33,38]:
			b.time=tick
			ui.frame=ui.session._snapshot(false)
			ui.interp=.5
			ui.queue_redraw()
			await frame()
			if tick==33: await check_shell()
			if capture and tick in [12,23,33,38]:
				check(Capture.save(root,"nuclear_flight","%d_%02d"%[roundi(zoom*100),tick]),"flight capture")
	print("NUCLEAR FLIGHT HUD checks ",checks," failures ",errors)
	quit(1 if errors else 0)
