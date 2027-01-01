extends "res://tests/defcon_ui.gd"
# Exercise real HUD input, paused command dispatch, alarms and both terrain
# renderers. Real gameplay testing belongs in defcon_match.
func focus(p:Vector2,z:float):
	ui.field.center=ui.field.project(p)
	ui.field.scale_factor=z
	ui.field.reframe()
	ui.field.present(ui.frame,1.)
	ui.queue_redraw()

func trigger(i:int) -> Vector2:
	return ui.support.row(ui,i).get_center()

func call_zone(i:int,p:Vector2):
	click(trigger(i))
	check(ui.support.choice==i,"targeting slot "+str(i))
	# Inside the old 13-pixel snap radius, away from the objective centre.
	var pixel:Vector2=ui.field.screen(p)+Vector2(8,3)
	var ground:Vector2=ui.field.world(pixel)
	ui.cursor=pixel
	check(ui.support.aimed(ui)==ground and ground.distance_to(p)>1.,"unsnapped preview")
	click(pixel)
	check(ui.support.lock==ground and ui.pending.is_empty(),"select only")
	if i==3:
		ui.cursor=Vector2(1120,650)
		await capture_view("last-target")
	second_click(pixel)
	check(not ui.support.aiming and ui.pending==[[ui.support.KEYS[i],ground]],"double click confirms once at cursor")
	await sync()
	check(ui.frame.defcon[ui.support.STATES[i]][0].target==ground,"simulation retained the clicked target")

func advance(b,ticks:int):
	for j in ticks:
		b.step()
		show_field(b)
		ui.effects.queue_shots(ui.frame,.2)
		ui.effects.advance(.2)
	await frame()
	await frame()

func run():
	var classic:="--world2d" in OS.get_cmdline_user_args()
	var tag:="2d" if classic else "3d"
	path=ProjectSettings.globalize_path("res://../work/ingame/local/support-"+tag+"/").simplify_path()+"/"
	DirAccess.make_dir_recursive_absolute(path)
	Main.map_folder=Main.Maps.folder("freight")
	ui=load("res://main.tscn").instantiate()
	ui.world_3d=not classic
	root.add_child(ui)
	current_scene=ui
	await frame()
	await frame()
	ui.live=true
	ui.selected.clear()
	var f=ui.field
	var b=ui.session._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.time=480
	var p:Vector2=b.points[2]
	show_field(b)
	focus(p,1.65)
	ui.cursor=trigger(0)
	await capture_view("class5")
	var head:Vector2=ui.support.header(ui).get_center()
	check(trigger(0)==Vector2(91,110),"original support rows")
	click(trigger(0))
	check(ui.support.aiming,"arm before folding")
	click(head)
	check(ui.support.collapsed and not ui.support.aiming and ui.pending.is_empty(),"fold cancels targeting")
	check(not ui.support.panel(ui).has_point(trigger(0)),"hidden rows release pointer area")
	click(head)
	check(not ui.support.collapsed and trigger(0)==Vector2(91,110),"restore slots")
	for i in [1,2,3]:
		click(trigger(i))
		check(ui.pending.is_empty() and not ui.support.aiming,"opening lock "+str(i))
	await call_zone(0,p)
	check(b.support.batteries[0].due==495 and b.time==480,"paused shot accepted")
	click(trigger(0))
	check(ui.pending.is_empty(),"no duplicate shot")
	check(b.support.request(b,1,"artillery",p+Vector2(102,-62)),"red counterbattery")
	b.escalation.level=3
	show_field(b)
	click(trigger(1))
	check(not ui.support.aiming and ui.pending.size()==1,"global has no target")
	await sync()
	check(b.support.holding(0,b.time) and not b.support.holding(1,b.time),"own side only")
	b.escalation.level=2
	show_field(b)
	click(trigger(2))
	click(f.screen(p))
	key(KEY_ESCAPE)
	check(not ui.support.aiming and ui.pending.is_empty(),"snow cancellation")
	await call_zone(2,p)
	check(b.support.blizzards[0].due==495,"storm accepted")
	ui.cursor=Vector2(1155,684)
	ui.message=""
	ui.set_process(false)
	await advance(b,10)
	await capture_view("barrage")
	await advance(b,20)
	await capture_view("storm")
	check(ui.support.storms[0].patch.visible,"active patch")
	check(b.support.batteries[0].landed>0 and b.support.batteries[0].landed<38,"mid-barrage")
	await advance(b,120)
	await capture_view("spread")
	await advance(b,252)
	check(not ui.support.storms[0].patch.visible,"expiry")
	check(not b.support.blizzards[0].ready(b) and b.support.batteries[0].landed==38,"cooldowns")
	# Select a forest near the centre to catch trunk respawns and stale
	# occluders after panning. The second strike hits civilian scenery.
	var env=b.environment
	var tree:=-1
	var score:=INF
	for id in env.props.kind.size():
		var pos:Vector2=env.props.pos[id]
		if env.props.kind[id]!=env.Props.TREE or env.props.flags[id]&env.Props.FIXED: continue
		if pos.distance_to(p)<200. or pos.distance_to(p)>=score: continue
		score=pos.distance_to(p)
		tree=id
	check(tree>=0,"test grove")
	var wood:Vector2=env.props.pos[tree]
	var curb:=p
	var props=env.props
	if not props.catalogue.street.is_empty(): curb=props.catalogue.street[0].p
	b.escalation.level=1
	b.points[0]=wood
	b.points[1]=curb
	env.damage(tree,10000.,false)
	env.wreck(wood+Vector2(4,-6),2,0,.2,.4)
	env.wreck(wood+Vector2(-16,5),5,0,.4,.6)
	env.flush(b)
	show_field(b)
	focus(wood,3.54)
	await frame()
	await capture_view("grove")
	var previous:=ui.frame
	var h:float=f.floor_map.lift(wood)
	print("GROVE ",tree," at ",wood," stage ",env.props.stage[tree]," known ",f.landscape.known[tree]," h ",h)
	check(f.landscape.known[tree]==3,"observed stump")
	check(b.support.request(b,1,"nuclear",wood) and b.support.request(b,0,"nuclear",curb),"joint flight")
	await advance(b,1)
	click(head)
	var alarms:=ui.support.alerts(ui)
	check(alarms.size()==1 and alarms[0][0]==3,"hostile warning only")
	check(ui.support.collapsed and alarms[0][1].position.y==ui.support.header(ui).end.y+4,"folded alert stays visible")
	focus(p,1.75)
	click(alarms[0][1].get_center())
	check(f.center.distance_to(f.project(wood))<1. and ui.pending.is_empty(),"locate without order")
	click(head)
	await advance(b,32)
	await capture_view("flight")
	await advance(b,15)
	check(ui.support.clouds[0].visible and ui.support.clouds[1].visible,"simultaneous plumes")
	check(f.map.craters.size()==2 and f.floor_map.craters.size()==2,"both floor and terrain")
	check(f.floor_map.lift(wood)<h-8. and env.props.cleared.has(tree),"real crater and swept stump")
	check(f.landscape.known[tree]==4,"stump gone")
	print("MOUSE exact error ",f.contact(f.project(wood)).distance_to(wood)," rounded pixels ",f.world(f.screen(wood)).distance_to(wood)*f.scale_factor)
	check(f.contact(f.project(wood)).distance_to(wood)<.01,"analytic projection round trip in bowl")
	check(f.screen(f.world(f.screen(wood)))==f.screen(wood) and f.world(f.screen(wood)).distance_to(wood)*f.scale_factor<1.,"mouse round trip to same pixel in bowl")
	if not classic: check(not f.volume.districts.current.has(tree),"not batched")
	for i in env.props.cleared:
		check(f.landscape.known[i]==4,"no residual prop")
	for item in f.landscape.aftermath.street:
		if item.p.distance_to(curb)>89.: continue
		check(item not in f.landscape.aftermath.bins.get(item.bin,[]),"no civilian wreck")
	await advance(b,175)
	focus(wood,4.2)
	ui.cursor=Vector2(1135,646)
	await capture_view("excavation")
	ui.cursor=f.screen(wood)
	key(KEY_ALT)
	await capture_view("depth")
	check(ui.conditions.inspect and f.landscape.pick(ui.cursor)<0,"swept tree cannot intercept depth inspection")
	var alt_up:=InputEventKey.new()
	alt_up.keycode=KEY_ALT
	alt_up.pressed=false
	ui._input(alt_up)
	check(not ui.conditions.inspect,"close depth inspection")
	focus(curb,2.5)
	await capture_view("second")
	focus(wood,2.5)
	await frame()
	check(f.landscape.known[tree]==4,"off-screen return keeps clearing")
	if not classic: check(not f.volume.districts.current.has(tree),"no reinsert on pan")
	ui.frame=previous
	ui.refresh(false)
	# Match the revealed fixture used before impact. On rewind the normal
	# contact mask is rebuilt and cannot see an empty, unobserved wood.
	f.reveal(previous)
	f.eyes.fill(Color.WHITE)
	f.fog.fill(Color.WHITE)
	f.fog_texture.update(f.fog)
	f.present(previous,1.)
	ui.queue_redraw()
	await frame()
	print("REWIND ",f.landscape.known[tree]," craters ",f.map.craters.size()," h ",f.floor_map.lift(wood))
	check(f.landscape.known[tree]==3 and f.map.craters.is_empty() and absf(f.floor_map.lift(wood)-h)<.01,"rewind terrain and prop")
	if not classic: check(f.volume.districts.current.has(tree),"restored batch")
	show_field(b)
	await frame()
	check(f.landscape.known[tree]==4 and f.map.craters.size()==2,"replay clear")
	# Keep one live flag, then double-click to send a second blue missile.
	# Friendly units stay outside the impact area.
	var final_index:=-1
	for i in b.points.size():
		if b.point_masks[i]: final_index=i
	if b.point_masks[2]: final_index=2
	check(final_index>=0,"one surviving target")
	p=b.points[final_index]
	for i in b.points.size():
		if i!=final_index: b.disable_point(i)
	b.time=b.strike.available
	for side in 2:
		var g=b.groups[side]
		g.feed=false
		for sku in [0,1,2,3,5]:
			g.roster.append(sku)
			g.size+=1
			b.spawn(g,sku,g.entry+Vector2(12 if side==0 else -12,sku*18-45))
	show_field(b)
	focus(p,1.34)
	f.center=f.project(p)-Vector2(0,112)
	f.reframe()
	f.present(ui.frame,1.)
	await frame()
	check(not ui.frame.deathmatch and ui.frame.defcon.nukes[0].ready,"final flag can be targeted after reload")
	check(ui.support.last_target(ui,p) and not ui.support.last_target(ui,p+Vector2(61,0)),"last-target warning uses the sector")
	ui.set_process(true)
	await call_zone(3,p)
	ui.set_process(false)
	check(b.strike.launches==2 and b.strike.impact<0,"real UI relaunch")
	await advance(b,b.strike.WARNING-1)
	check(not ui.frame.deathmatch,"one flag until impact")
	await advance(b,1)
	check(ui.frame.deathmatch and ui.frame.winner<0 and ui.frame.income==0.,"score replaced, survivors continue")
	check(ui.frame.survivors.fighting==4 and not ui.support.last_target(ui,p),"live force summary, no further warning")
	check(not ui.frame.defcon.nukes[0].ready and not ui.frame.defcon.nukes[1].ready,"nuclear lockout")
	check(ui.buttons.all(func(x):return x[1] not in ["gate","buy","new","create","formations","replenish","release","priority"]),"no recruitment controls")
	ui.selected=[b.groups[0].id]
	key(KEY_B)
	for key_name in ["new","create","kit_add","kit_new","buy","gate","replenish","priority","release"]:
		ui.act(key_name,1)
	click(trigger(3))
	check(not ui.support.aiming and ui.pending.is_empty() and ui.popup=="","disabled hotkeys, buttons and stale events")
	ui.message=""
	ui.cursor=Vector2(1150,691)
	await advance(b,33)
	await capture_view("deathmatch")
	key(KEY_L)
	await frame()
	check(ui.show_service and ui.buttons.all(func(x):return x[1] not in ["replenish","priority","release"]),"supply only, attack settings remain")
	await capture_view("deathmatch-service")
	print("SUPPORT UI ",tag," checks ",checks," errors ",errors," erased ",env.props.cleared.size())
	quit(int(errors>0))
