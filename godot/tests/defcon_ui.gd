extends "res://tests/ingame_ui.gd"
## Drive the real controls. Fast-forward DEFCON only in this visual fixture.
## defcon_match.gd measures natural timing without this shortcut.
var path:=""
var recording:=false
var serial:=0
func click(p:Vector2,which:=MOUSE_BUTTON_LEFT):
	mouse(p,true,which)
	mouse(p,false,which)

func second_click(p:Vector2):
	var e:=InputEventMouseButton.new()
	e.position=p
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=true
	e.double_click=true
	ui._input(e)
	mouse(p,false)

func capture_view(tag:String):
	ui.queue_redraw()
	await frame()
	if capture:
		var im:=root.get_texture().get_image()
		check(im.save_png(path+tag+".png")==OK,tag)

func show_field(b):
	ui.frame=ui.session._snapshot(true)
	ui.interp=1.
	ui.refresh(false)
	var f=ui.field
	f.reveal(ui.frame)
	if "--fog" not in OS.get_cmdline_user_args():
		f.eyes.fill(Color.WHITE)
		f.fog.fill(Color.WHITE)
		f.fog_texture.update(f.fog)
	f.present(ui.frame,ui.interp)
	ui.queue_redraw()

func roll(alpha:float):
	ui.interp=alpha
	ui.field.present(ui.frame,alpha)
	ui.queue_redraw()
	await frame()
	if recording:
		var im:=root.get_texture().get_image()
		check(im.save_jpg(path+"movie/%04d.jpg"%serial,.97)==OK,"movie")
		serial+=1

func deploy(b,p:Vector2):
	for side in 2:
		var g=b.groups[side]
		g.feed=false
		g.replenish=false
		for i in 14:
			var id:int=[0,1,2,3,6,7,1][i%7]
			g.roster.append(id)
			g.size+=1
			var d:=float(1 if side else -1)*(14.+i*9.)
			var axis:=Vector2(.83,-.55)
			var pos:=p+axis*d+axis.orthogonal()*(((i*17)%43)-21)
			var u=b.spawn(g,id,pos)
			u.heading=axis.angle()+PI*side
			u.face=u.heading
			u.gun_yaw=u.heading
			u.gun_before=u.heading
			u.gun_from=u.heading
			u.turn_before=u.heading
			u.turn_from=u.heading
		g.center=p+Vector2(48 if side else -48,0)

func run():
	var args:=OS.get_cmdline_user_args()
	recording="--record" in args
	var classic:="--world2d" in args
	var label:="2d" if classic else "3d"
	if "--fog" in args: label+="-fog"
	path=ProjectSettings.globalize_path("res://../work/ingame/local/defcon-"+label+"/").simplify_path()+"/"
	DirAccess.make_dir_recursive_absolute(path+"movie")
	Main.map_folder=Main.Maps.folder("freight")
	ui=load("res://main.tscn").instantiate()
	ui.world_3d=not classic
	root.add_child(ui)
	current_scene=ui
	await frame()
	await frame()
	check((ui.field.volume==null)==classic,"correct view")
	var b=ui.session._battle
	var e=b.escalation
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var f=ui.field
	var p:Vector2=b.points[2]
	var trigger:Vector2=ui.support.row(ui,3).get_center()
	f.center=f.project(p)-Vector2(0,125)
	f.scale_factor=1.48
	f.reframe()
	ui.live=true
	ui.selected.clear()
	ui.cursor=Vector2(1050,645)
	if "--defcon-test" in args:
		# Standalone developer exercise. No overrides in the normal game.
		b.time=3345
		e.engage(5)
		e.level=1
		e.pressure=620.
		e.changed=b.time
		deploy(b,p)
		if "--last-point" in args:
			for i in b.points.size():
				if i!=2: b.disable_point(i)
			# Keep survivors clear so the exercise always reaches playable
			# sudden death even if both groups remain inside the core.
			for side in 2:
				var g=b.groups[side]
				g.size+=1
				g.roster.append(2)
				b.spawn(g,2,g.entry+Vector2(12 if side==0 else -12,0))
		ui.frame=ui.session._snapshot(false)
		ui.interp=1.
		ui.refresh()
		ui.notify("死斗演练   选核打击，双击 C 点圈内后按空格" if "--last-point" in args else "测试场   选核打击，双击据点圈内后按空格")
		print("DEFCON EXERCISE ready ",ui.frame.defcon.ready," units ",b.living.size()," paused ",ui.paused," flags ",b.point_masks.size()-b.point_masks.count(0))
		return
	show_field(b)
	for i in 20: await frame()
	await capture_view("locked")
	click(trigger)
	check(not ui.support.aiming and b.strike.due<0,"D5 lock")
	e.engage(5)
	b.time=832
	e.pressure=115.
	show_field(b)
	ui.message=""
	await capture_view("progress")
	e.pressure=619.9
	e.level=2
	b.time=3345
	b.heat=.92
	deploy(b,p)
	e.step(b)
	show_field(b)
	await capture_view("unlocked")
	check(ui.frame.defcon.ready,"D1 permission")
	click(trigger)
	click(f.screen(p))
	check(ui.support.lock==f.world(f.screen(p)) and ui.pending.is_empty(),"acquire only")
	var outside:Vector2=f.screen(p+Vector2(ui.frame.ranges.point*1.5,0))
	click(outside)
	second_click(outside)
	check(not ui.support.lock.is_finite() and ui.pending.is_empty() and b.strike.due<0,"invalid double click never fires the previous target")
	key(KEY_ESCAPE)
	check(not ui.support.aiming and ui.pending.is_empty(),"escape")
	click(trigger)
	click(f.screen(p),MOUSE_BUTTON_RIGHT)
	check(not ui.support.aiming and ui.pending.is_empty(),"right cancel")
	click(trigger)
	var flag:Vector2=f.screen(p)-Vector2(0,30)
	var ground:Vector2=f.world(flag)
	click(flag)
	ui.cursor=Vector2(890,665)
	await capture_view("target")
	check(ui.support.lock==ground and ground.distance_to(p)>1.,"raised flag preserves terrain coordinate")
	click(trigger)
	check(ui.pending.size()==1 and ui.pending[0]==["nuclear",ground],"panel confirms the selected ground")
	await sync()
	check(b.strike.due==b.time+40 and b.strike.target==ground and not ui.support.aiming,"accepted")
	for i in 6: await frame()
	check(ui.frame.tick==3345 and b.strike.impact<0,"paused warning")
	ui.cursor=Vector2(1135,620)
	await capture_view("warning")
	ui.set_process(false)
	ui.paused=false
	for i in 193:
		if i<40: b.heat=.9
		b.step()
		show_field(b)
		ui.effects.queue_shots(ui.frame,.2)
		if recording:
			for sub in 6:
				ui.effects.advance(.2/6.)
				await roll(float(sub)/6.)
		else:
			ui.effects.advance(.2)
			await frame()
		if i==47:
			var cloud:=ui.support.layer
			check(cloud!=null and cloud.visible and cloud.multimesh.visible_instance_count>200,"instanced cloud")
			check((cloud.camera!=null)==classic,"shared world depth or classic viewport")
		if i in [109,145,163]:
			var mesh:MultiMesh=ui.support.layer.multimesh
			var low:=INF
			var density:=0.
			for j in mesh.visible_instance_count:
				low=minf(low,mesh.get_instance_transform(j).origin.y)
				density+=mesh.get_instance_custom_data(j).b
			print("PLUME ",i," base ",low," density ",density)
			check(low>(50. if i==109 else 220.),"stem lifts and clears ground")
			check(density>170. if i<163 else (density>15. and density<160.),"cap lingers then dissipates")
		if i in [38,39]:
			print("TICK ",b.time," live ",b.living.size()," remaining ",b.groups[0].units.size(),"/",b.groups[1].units.size()," remains ",b.environment.remains.serial)
		if i in [38,39,42,47,53,64,80,109,130,145,163,178,192]:
			await capture_view("t%03d"%i)
	check(b.strike.impact==3385 and b.strike.disabled.contains("C"),"impact removed C")
	check(not ui.support.layer.visible and ui.support.scar,"fade and lasting scar")
	check(not ui.frame.point_masks[2],"snapshot lost C")
	click(trigger)
	check(ui.pending.is_empty() and not ui.support.aiming,"in cooldown")
	await frame()
	print("DEFCON UI ",label," checks ",checks," errors ",errors," frames ",serial," props destroyed ",b.environment.total_losses)
	quit(int(errors>0))
