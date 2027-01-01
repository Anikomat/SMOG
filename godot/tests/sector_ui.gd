extends "res://tests/ingame_ui.gd"

func shot(tag:String,at:Vector2,z:float):
	var f=ui.field
	f.scale_factor=z
	f.focus_on(at)
	f.present(ui.frame,1.)
	ui.queue_redraw()
	for i in 60:
		await frame()
		if i>=5 and not f.levels.is_processing(): break
	if capture: check(Capture.save(root,"sectors",tag),tag)

func run():
	Main.map_folder=Main.Maps.folder("moscow")
	ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	current_scene=ui
	await frame()
	await frame()
	ui.live=true
	ui.cursor=Vector2(1200,711)
	ui.message=""
	var f=ui.field
	var p:Vector2=ui.frame.points[2]
	check(ui.session.sectors.preset=="moscow","authored map")
	await shot("overview",p,.123)
	await shot("districts",p,.218)
	await shot("boulevard",p,.34)
	await shot("square",p,.76)
	await shot("street",p,4.5)
	check(ui.sector_overlay.opacity(f.scale_factor)==0.,"close view hides overlays")
	var a:Array=ui.session.data.entries[0][0]
	var gate:=Vector2(a[0],a[1])
	await shot("gate",gate+Vector2(230,0),.69)
	var pixel:Vector2=f.screen(gate+Vector2(62,0))
	mouse(pixel,true)
	mouse(pixel,false)
	check(ui.gate==0 and ui.pending.has(["gate",0,0]),"click through gate interior")
	await sync()
	ui.session._battle.escalation.level=1
	ui.frame=ui.session._snapshot(false)
	ui.support.select(ui,3)
	await shot("strike",p,1.5)
	var edge:=p+Vector2(135,0)
	var saved:PackedByteArray=ui.frame.point_masks
	ui.frame.point_masks=PackedByteArray([0,0,3,0,0,0,0,0,0])
	check(ui.support.last_target(ui,edge),"outer edge warns of last sector")
	ui.frame.point_masks=saved
	ui.cursor=f.screen(edge)
	check(ui.support.aimed(ui).distance_to(edge)<1.,"offset beyond old circle remains a legal target")
	ui.cursor=f.screen(p+Vector2(0,160))
	check(not ui.support.aimed(ui).is_finite(),"outside new outline")
	print("SECTOR UI checks ",checks," failures ",errors)
	quit(int(errors>0))
