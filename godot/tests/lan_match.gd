extends SceneTree
# Run two copies with -- --host and -- --guest. Exercises the real scene reload,
# TCP handshake, purchases, ownership, orders, time and disconnect handling.
# Add --briefing on both sides to enter via the 3D communications terminal.
const Main=preload("res://view/main.gd")
const PORT:=47629
var host:bool
var deadline:int

func _init():
	host="--host" in OS.get_cmdline_user_args()
	if not host and not "--guest" in OS.get_cmdline_user_args():
		printerr("Pass -- --host or -- --guest")
		quit(2)
		return
	deadline=Time.get_ticks_msec()+90000
	call_deferred("run")

func wait_for(predicate:Callable) -> bool:
	while Time.get_ticks_msec()<deadline:
		await process_frame
		var ui=current_scene
		if not ui is Main:continue
		if predicate.call(ui): return true
		if not ui.lan.status.is_empty() and (not ui.lan.link or not ui.lan.link.error.is_empty()):
			printerr("LAN ERROR ",ui.lan.status)
			break
	printerr("LAN TIMEOUT ",host)
	quit(1)
	return false

func click(ui:Main,at:Vector2):
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	mouse.position=at
	ui._input(mouse)

func run():
	var briefing:="--briefing" in OS.get_cmdline_user_args()
	var allies:="--allies" in OS.get_cmdline_user_args()
	if briefing:
		change_scene_to_file("res://view/briefing/menu.tscn")
		await scene_changed
		current_scene.map_id=0 if host else 1
		current_scene.deck.cards.fill(-1)
		current_scene.deck.cards[23]=0 if host else 63
		current_scene.route("main1")
		if host and allies:current_scene.route("allies")
		if not host:
			for digit in "127.0.0.1":
				var digit_key:=InputEventKey.new()
				digit_key.unicode=digit.unicode_at(0)
				digit_key.pressed=true
				current_scene._input(digit_key)
			await create_timer(1.5).timeout
		current_scene.lan.begin(host,PORT)
	else:
		if not await open_from_battle(allies):return
	if not await wait_for(func(c):return c.lan.synced): return
	var ui:Main=current_scene
	var side:=0 if host else 1
	if ui.field.volume:
		var f:=ui.field
		var entry:Vector2=ui.player().entry
		var point:=Vector2(ui.extent*.24,ui.extent*.44)
		var at:=f.screen(point)
		var actual:Vector2=f.volume.screen_of(f.volume.spatial_point(point))
		var target:=f.world(f.project(point)*f.scale_factor+f.ground.position)
		print("VIEW ",side," ",f.view_sign," ",f.screen(entry)," ",at," ",actual," pick ",target.distance_to(point))
		if f.view_sign!=(1 if host else -1) or f.screen(entry).x>=f.SIZE.x*.5 or at.distance_to(actual)>1.5 or target.distance_to(point)>.4:
			printerr("LAN CAMERA FAILURE")
			quit(1)
			return
	print("SYNC ",side," ",ui.map_folder," ",ui.frame.money)
	ui.act("5")
	if briefing:
		ui.pending.append(["buy",side,[63] if host else [0]])
	ui.pending.append(["buy",side,[0,0] if host else ([63] if briefing else [0])])
	ui.pending.append(["buy",1-side,[0]])
	ui.pending.append(["tempo",[0,1],side*2])
	ui.pending.append(["density",[0,1],2-side*2])
	ui.pending.append(["order",[0,1],Main.Battle.MOVE,PackedVector2Array([Vector2(400+100*side,400)])])
	if not await wait_for(func(c):return c.player().get("size",0)>0 and c.player().mode==Main.Battle.MOVE): return
	if briefing and ui.player().roster[0]!=(0 if host else 63):
		printerr("LAN LOADOUT FAILURE")
		quit(1)
		return
	if ui.player().tempo!=side*2 or ui.player().density!=2-side*2 or ui.player().id!=side or ui.player().size!=2-side or ui.speed!=1 or ui.frame.groups.size()!=(2 if allies else 1) or ui.lan.allies!=allies or ui.player().line[-1].x!=400+100*side:
		printerr("LAN OWNERSHIP FAILURE ",ui.player())
		quit(1)
		return
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../work/lan-%d-prep.png"%int(host))
	if "--buttons" in OS.get_cmdline_user_args(): click(ui,Vector2(105,24))
	else: ui.act("run")
	if not await wait_for(func(c):return c.frame.tick>=6): return
	if allies:
		var friends:Array=ui.frame.groups.filter(func(g):return g.get("ally",false))
		if friends.is_empty() or not friends[0].size:
			printerr("LAN ALLY FAILURE")
			quit(1)
			return
		print("AI ",friends[0].id," ",friends[0].size," D",ui.frame.defcon.ally_level)
	print("BATTLE ",side," ",ui.frame.tick," ",ui.player().size," ",ui.frame.money)
	if host:
		if not await wait_for(func(c):return c.lan.opened and c.paused and not c.lan.link.error.is_empty()): return
	else:
		ui.lan.leave(ui)
		if briefing:
			await scene_changed
			if current_scene.name!="Briefing":
				quit(1)
				return
		elif not await wait_for(func(c):return not c.lan.active and c.paused):return
	print("LAN PASS ",side)
	quit()

func open_from_battle(allies:bool)->bool:
	change_scene_to_file("res://main.tscn")
	if not await wait_for(func(c):return c.frame.has("tick")):return false
	var first:Main=current_scene
	var key:=InputEventKey.new()
	key.keycode=KEY_F2
	key.pressed=true
	first._input(key)
	await process_frame
	if host and allies: click(first,Vector2(485,598))
	if not host:
		for digit in "127.0.0.1":
			key.keycode=KEY_NONE
			key.unicode=digit.unicode_at(0)
			first._input(key)
		await create_timer(1.).timeout
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../work/lan-%d-room.png"%int(host))
	if "--buttons" in OS.get_cmdline_user_args():
		click(first,Vector2(480 if host else 980,450))
	else:
		first.lan.connect_room(first,host,PORT)
	return true
