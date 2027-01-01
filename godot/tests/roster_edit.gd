extends "res://tests/field_orders.gd"
const Menu=preload("res://view/briefing/menu.gd")
const Commands=Main.Session.Commands

func shot(tag:String):
	ui.cursor=Vector2(880,300)
	ui.queue_redraw()
	await flush()
	if not "--shots" in OS.get_cmdline_user_args(): return
	var dir=ProjectSettings.globalize_path("res://../outputs/SMOG-Roster")
	DirAccess.make_dir_recursive_absolute(dir)
	check(root.get_texture().get_image().save_png(dir.path_join(tag+".png"))==OK,tag)

func rules():
	var sim=Main.Session.new()
	var b=sim._battle
	var g=b.groups[0]
	b.time=1
	var start=b.money[0]
	check(b.buy(g,[0,1,2,0]),"purchase")
	var sub:=["roster",0,0,-1]
	var add:=["roster",0,0,1]
	check(Commands.allowed(sub,1000) and not Commands.allowed(["roster",0,0,50],1000),"LAN format")
	Commands.apply(b,sub,1)
	check(g.size==4,"wrong account blocked")
	Commands.apply(b,["roster",0,1,-1])
	check(g.roster==[0,2,0] and g.arrivals[1].index==1 and g.arrivals[2].index==2,"cancel middle order")
	check(b.money[0]==start-b.cost(g.roster) and b.land_paid[0]==b.cost(g.roster),"refund")
	for i in 3: b.spawn(g,g.roster[i],g.entry+Vector2(50,10*i),g.arrivals[0])
	var cash=b.money[0]
	Commands.apply(b,sub)
	Commands.apply(b,sub)
	Commands.apply(b,sub)
	check(g.retiring[0]==2 and g.size==3 and b.money[0]==cash and g.units.size()==3,"no despawn or credit")
	var view=sim._snapshot(false)
	Commands.apply(b,add)
	check(g.retiring[0]==1 and b.money[0]==cash and view.groups[0].retiring[0]==2,"undo without purchase")
	g.units[1].hp=0.
	b.recover()
	check(g.vacancies.size()==1 and g.retiring[0]==1,"other model still replenishes")
	g.units[0].hp=0.
	b.recover()
	check(g.size==2 and g.vacancies.size()==1 and g.vacancies[0].index==0 and g.retiring.is_empty(),"loss consumes reduction")
	check(g.units[0].roster_slot==1 and g.units[0].slot==1,"field indices compacted")
	Commands.apply(b,["roster",0,2,-1])
	check(g.roster==[0] and g.vacancies.is_empty() and b.money[0]==cash,"unpaid vacancy")
	check(b.buy(g,[0,2]),"rebuild")
	for i in 2:b.spawn(g,g.arrivals[0].sku,g.entry,g.arrivals[0])
	g.units[0].hp=0.
	b.recover()
	var price=b.Reinforcements.price(b,0)
	g.vacancies[0].paid=price
	g.spent+=price
	b.money[0]-=price
	b.replacements_paid[0]+=price
	g.fund(0)
	cash=b.money[0]
	Commands.apply(b,sub)
	check(b.money[0]==cash+price and g.spent==0 and b.replacements_paid[0]==0 and g.arrivals.is_empty(),"discounted replacement refund")
	check(g.roster==[0,2] and g.units[1].roster_slot==1,"mixed slots")
	b.deathmatch=true
	Commands.apply(b,sub)
	check(g.retiring.is_empty(),"deathmatch block")

func play():
	rules()
	Main.quick_skus=Menu.Deck.initial()
	Main.map_folder=Main.Maps.folder("freight")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	ui=current_scene
	await flush()
	check(ui.buttons.all(func(a):return a[1] not in ["lan","newMap","diagnostics"]),"minimal rail")
	await button("create")
	check(ui.player().number==2 and ui.player().size==0 and not ui.group_roster.folded,"select fresh empty group")
	await button("card",1)
	var cash=ui.frame.money
	await button("roster_add",1)
	check(ui.player().size==2 and ui.frame.money==cash-ui.session.data.units[1].price,"row increase")
	await button("roster_sub",1)
	check(ui.player().size==1 and ui.frame.money==cash,"row decrease")
	await button("roster_sub",1)
	check(ui.player().size==0 and ui.group_roster.rows.is_empty(),"remove final queue ticket")
	for i in 9:await button("create")
	check(ui.player().number==11 and ui.offset==2,"new group visible across pages")
	for hit in ui.buttons:
		if hit[1] in ["select","create","next","prev"] and hit[0].position.y==ui.STRIP_Y:
			check(not hit[0].intersects(ui.group_roster.area) and hit[0].end.x<ui.Hud.FIELD.x,"group fits")
	await button("formations")
	await button("kit_select",3)
	await button("kit_add")
	var initial_size=ui.player().size
	check(initial_size==Main.Battle.Deployment.Formation.SIZE,"full preset")
	await shot("groups")
	var h=ui.support.header(ui).get_center()
	click(h,true)
	click(h,false)
	await shot("collapsed")
	check(ui.support.collapsed,"folded")
	click(h,true)
	click(h,false)
	await flush()
	await key(KEY_F6)
	await shot("settings")
	await key(KEY_F6)
	await key(KEY_H)
	await shot("help")
	await key(KEY_ESCAPE)
	await key(KEY_N)
	await shot("maps")
	await key(KEY_ESCAPE)
	await key(KEY_F3)
	check(ui.debug,"diagnostics key")
	await key(KEY_F3)
	await key(KEY_SPACE)
	for i in 1200:
		await process_frame
		if ui.frame.tick>=45: break
	await key(KEY_SPACE)
	var sku=ui.group_roster.rows[0].sku
	cash=ui.frame.money
	await button("roster_sub",sku)
	check(ui.player().retiring.get(sku,0)==1 and ui.player().size==initial_size and ui.frame.money==cash,"live unit kept")
	await shot("retiring")
	await button("roster_add",sku)
	check(ui.player().retiring.is_empty() and ui.frame.money==cash,"live unit restored")
	print("ROSTER EDIT checks ",checks," failures ",failures)
	quit(int(failures>0))
