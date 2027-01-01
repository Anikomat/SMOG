extends "res://tests/briefing.gd"
const L=Main.Battle.Loadout
const Deck=preload("res://view/briefing/deck.gd")

func snap(tag:String):
	if not "--shots" in OS.get_cmdline_user_args():return
	var dir=ProjectSettings.globalize_path("res://../outputs/SMOG-DeckOnly")
	DirAccess.make_dir_recursive_absolute(dir)
	check(root.get_texture().get_image().save_png(dir.path_join(tag+".png"))==OK,tag)

func offered() -> Array:
	var result:=[]
	for hit in current_scene.buttons:
		if hit[1]=="card":result.append(hit[2])
		if hit[1]=="jet_buy":result.append(hit[2]+L.JET)
		if hit[1]=="faction":check(false,"no faction toggle")
	return result

func wait_orders():
	for i in 240:
		await process_frame
		if current_scene.pending.is_empty() and not current_scene.session.busy:break
	await settle()

func simulation():
	var b=Main.Battle.new()
	var slots:=Deck.initial()
	slots.fill(-1)
	slots[23]=63
	b.loadouts[0]=slots
	b.pilot[0]=true
	b.strategy(0)
	var roster:=[]
	for g in b.groups:
		if g.team==0:roster.append_array(g.roster)
	check(not roster.is_empty() and roster.count(63)==roster.size(),"AI delegation uses the sole NATO card")
	check(b.buy(b.groups[1],[0]),"opponent has separate procurement")
	var invalid:=slots.duplicate()
	invalid[1]=L.JET-1
	check(not L.valid(invalid) and L.valid(slots),"reject invalid saved SKU")

func run():
	simulation()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await settle()
	var menu=current_scene
	menu.deck.open(OS.get_user_data_dir().path_join("deck-only-test"))
	await button("main2")
	await button("remove")
	await button("faction1")
	await button("era1")
	var order:=[0,65,1,4,27,11,5,44,20,18,63,7]
	for i in order.size():
		menu.deck.cards[i]=order[i]
	await button("slot17")
	await button("air")
	await button("unit1003")
	await button("slot23")
	await button("faction0")
	await button("unit1017")
	await button("save")
	var copy:=Deck.new()
	copy.open(OS.get_user_data_dir().path_join("deck-only-test"))
	check(copy.cards[17]==1003 and copy.cards[23]==1017 and copy.cards==menu.deck.cards,"air cards saved with exact faction and era")
	snap("aviation")
	await button("swap")
	await button("map0")
	await button("go")
	await settle(8)
	var u=current_scene
	var all:=order+[1003,1017]
	check(offered()==all,"all cards in slot order")
	snap("all")
	var pages:=[[0,1,27,63,7],[65,11,44],[4,5,20],[18,1003,1017]]
	for i in 4:
		await button("tab",i)
		check(offered()==pages[i],"page "+str(i)+" "+str(offered()))
		u.act("cards_scroll",1)
		u.act("faction")
		await settle()
		check(offered()==pages[i],"no variants from scroll or faction")
		snap(["infantry","armour","support","air"][i])
	var cash=u.frame.money
	u.act("jet_buy",5)
	u.act("buy",2)
	check(u.pending.is_empty(),"UI blocks missing models")
	u.pending.append_array([["buy",0,[0,2]],["fresh",[2],0,"X"],["air_buy",2,1]])
	await wait_orders()
	check(u.frame.money==cash and u.frame.groups.size()==1 and u.player().roster.is_empty() and u.frame.air.crews.is_empty(),"reject mixed pack, fresh group and off-deck air before charging")
	await button("jet_buy",17)
	await wait_orders()
	check(u.frame.air.crews.size()==1 and u.frame.air.crews[0].nato,"buy NATO fixed wing")
	await button("quick")
	check(offered()==all,"restore original order")
	await button("jet_buy",3)
	await wait_orders()
	check(u.frame.air.crews.size()==2,"buy fixed wing from all")
	await button("tab",1)
	await button("card",65)
	await wait_orders()
	check(u.player().roster==[65],"exact armour purchased")
	await button("quick")
	await key(KEY_B)
	check(u.buttons.all(func(h):return h[1]!="kit_era"),"no era picker in preset")
	for i in u.group_panel.F.COUNT:
		var pack=u.group_panel.pack(u,i)
		check(L.permits(copy.cards,pack),"preset "+str(i))
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	await button("home")
	await settle()
	await button("main2")
	await button("remove")
	await button("go")
	await settle(7)
	u=current_scene
	check(offered().is_empty(),"24 blanks stay locked")
	for i in 4:
		await button("tab",i)
		check(offered().is_empty(),"empty tab "+str(i))
	await button("tab",1)
	snap("empty-armour")
	u.act("kit_add")
	u.act("kit_new")
	check(u.pending.is_empty(),"cannot use preset on empty deck")
	await key(KEY_ESCAPE)
	await button("home")
	await settle()
	await button("main2")
	var full:=[]
	for i in 24:full.append(L.JET+i)
	current_scene.deck.cards=full
	await button("go")
	await settle(7)
	check(offered()==full,"24 aircraft on overview")
	await button("tab",3)
	check(offered()==full.slice(0,18),"air cards above queue")
	for i in 3:await button("cards_scroll",1)
	check(offered()==full.slice(6),"24th aircraft visible")
	snap("full-air")
	await button("quick")
	check(offered()==full,"scroll reset on overview")
	print("DECK ONLY DONE ",not failed)
	quit(int(failed))
