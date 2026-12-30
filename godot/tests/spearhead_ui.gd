extends "res://tests/ingame_ui.gd"

func run():
	Main.map_folder=Main.Maps.folder("freight")
	ui=Main.new()
	root.add_child(ui)
	ui.set_process_input(false)
	await frame()
	var b=ui.session._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var f=ui.field
	f.center=f.project(Vector2(575,580))
	f.scale_factor=1.18
	f.reframe()
	ui.live=true
	ui.selected=[]
	for i in 8:
		var g=b.groups[0] if not i else b.create(0,"先遣群",1)
		g.center=Vector2(260+i*28,477+i*26)
		ui.selected.append(g.id)
		g.roster=[2,1,9,5] if i!=3 else [2,2,2,1]
		g.size=g.roster.size()
		for j in g.size:
			b.spawn(g,g.roster[j],g.center+Vector2(j*6,-j*6))
	ui.frame=ui.session._snapshot(false)
	ui.refresh()
	for i in 12: await frame()
	key(KEY_D)
	var start:=Vector2(485,403)
	mouse(start,true)
	for p in [Vector2(655,354),Vector2(800,325),Vector2(933,351),Vector2(970,415),Vector2(914,476)]:
		var e:=InputEventMouseMotion.new()
		e.position=p
		ui._input(e)
	mouse(Vector2(808,519),false)
	await sync()
	var lead:=0
	var plans:={}
	for g in ui.frame.groups:
		if g.team: continue
		check(g.mode==B.COLUMN and g.has("spear"),"all selected groups participate")
		if g.has("spear"):
			plans[g.spear]=true
			lead+=int(g.tip)
	check(lead==1 and plans.size()==1,"one arrow and one leader")
	ui.cursor=Vector2(1200,620)
	ui.queue_redraw()
	await frame()
	if capture:
		var folder:=ProjectSettings.globalize_path("res://../work/structure/")
		DirAccess.make_dir_recursive_absolute(folder)
		check(root.get_texture().get_image().save_png(folder+"spearhead.png")==OK,"capture")
	print("SPEARHEAD UI ",checks," errors ",errors)
	quit(int(errors>0))
