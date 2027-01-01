extends "res://tests/deck_edit.gd"
const Cards=Main.Battle.Loadout
const Era=Main.Battle.Eras
const OUT:="res://../outputs/SMOG-NATO"

func snap(tag:String):
	if "--shots" not in OS.get_cmdline_user_args(): return
	var dir:=ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(dir)
	check(root.get_texture().get_image().save_png(dir.path_join(tag+".png"))==OK,tag)

func run():
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await settle()
	var m=current_scene
	var d=m.deck
	d.open(OS.get_user_data_dir().path_join("qa-nato"))
	d.cards=d.initial()
	await button("main2")
	await button("faction0")
	await button("land")
	await button("era1")
	await button("slot0")
	await button("unit63")
	await button("slot2")
	await button("unit65")
	await hover_at("unit65")
	snap("ground")
	await button("air")
	await button("slot3")
	var jet:=Cards.aircraft(0,1,true)
	await button("unit"+str(jet))
	await hover_at("unit"+str(jet))
	snap("air")
	check(d.cards[0]==63 and d.cards[2]==65 and d.cards[3]==jet,"mixed deck")
	check(m.overflow.is_empty(),"labels fit "+str(m.overflow))
	await button("swap")
	await button("map0")
	await button("go")
	await settle(8)
	var ui=current_scene
	await button("card",63)
	await settle(6)
	check(ui.player().roster==[63],"purchase NATO infantry")
	await button("tab",3)
	await settle(4)
	check(ui.buttons.any(func(hit):return hit[1]=="jet_buy" and hit[2]==jet-Cards.JET),"NATO jet in air tab")
	await button("jet_buy",jet-Cards.JET)
	await settle(6)
	check(ui.frame.air.crews.size()==1 and ui.frame.air.crews[0].nato,"NATO jet purchase")
	await button("tab",1)
	await settle(4)
	check(ui.buttons.any(func(hit):return hit[1]=="card" and hit[2]==65),"NATO tank in armor tab")
	ui.set_process(false)
	var s=ui.session
	var b=s._battle
	b.pilot=[false,false]
	var p:Vector2=b.map.safe_point(b.points[2],false)
	var g=b.groups[0]
	for i in 6:
		var role:int=[0,2,1,6,7,8][i]
		var sku:=Era.sku(role,1,true)
		g.roster.append(sku)
		g.size+=1
		b.spawn(g,sku,p+Vector2((i%3-1)*14,(i/3-.5)*18))
	ui.frame=s._snapshot(false)
	ui.field.scale_factor=14.
	ui.field.center=ui.field.project(p)
	ui.field.reframe()
	ui.live=true
	ui.interp=1.
	ui.refresh()
	await settle(12)
	snap("field")
	ui.show_service=true
	ui.queue_redraw()
	await settle()
	snap("orders")
	check(ui.frame.cars.size()>=3,"three organic cars")
	check(ui.field.volume!=null and ui.field.volume.actors.escorts.batches.has("atv1"),"3D batch")
	print("NATO UI ",not failed)
	quit(int(failed))
