extends "ai_window.gd"
const Main=preload("res://view/main.gd")
var ui:Main
func _init():
	call_deferred("run")

func run():
	var args:=OS.get_cmdline_user_args()
	if args.size()<9 or not args[5].is_valid_filename():
		printerr("See work/mixed_command/README.md for recording parameters")
		quit(1)
		return
	var params:Array=Array(args[0].split(","))
	var skip:=int(args[1])
	var last:=int(args[2])
	var zoom:=float(args[3])
	var frames:=int(args[4])
	if params.size()<5 or skip<0 or last<=skip or zoom<=0 or frames<1 or int(args[8])<1:
		quit(1)
		return
	var video:=args.has("--movie")
	var out:=ProjectSettings.globalize_path("res://../work/mixed_command/audits/"+args[5]+"/")
	DirAccess.make_dir_recursive_absolute(out)
	Main.map_folder=Main.Maps.folder("freight")
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.session.finish()
	var sim:=ui.session
	var b:=sim._battle
	var automatic:bool=params[0]=="watch"
	if automatic: setup_ai(b)
	else: setup(b,params)
	if not ui.field.volume or not good:
		printerr("bad rendering or geometry")
		quit(1)
		return
	ui.paused=false
	ui.live=true
	ui.speed=5./frames
	ui.interp=1.
	ui.cursor=Vector2(-10000,-10000)
	ui.message=""
	ui.popup=""
	ui.inspect_actions=args.has("--inspect")
	ui.selected=[0]
	ui.frame=sim._snapshot(false,true)
	ui.field.scale_factor=zoom
	var center:=start+Vector2(float(args[6]),float(args[7]))
	ui.field.focus_on(center)
	var frozen:=ui.field.ground.position
	print("START ",params," origin ",start," aim ",aim," camera ",center," screen ",ui.field.screen(start)," ",ui.field.screen(mark))
	ui.refresh()
	for i in (4 if video else 14):
		await process_frame
		await RenderingServer.frame_post_draw
	var rendered:=0
	for j in last:
		if automatic: step_ai(b)
		else:
			b.step()
			inspect(b)
		if j<skip-18: continue
		ui.frame=sim._snapshot(true,true)
		for sub in frames:
			ui.interp=float(sub+1)/frames
			ui.effects.advance(Main.Battle.DT/frames)
			if sub==0: ui.effects.queue_shots(ui.frame,(1.-ui.interp)*Main.Battle.DT)
			if j<skip: continue
			if video: ui.combat_audio.update(ui.field,ui.big_map,ui.effects.events,ui.frame)
			if not video and (sub<frames-1 or j!=skip and j!=last-1 and j%int(args[8])!=0): continue
			ui.refresh()
			if ui.field.ground.position!=frozen or ui.field.scale_factor!=zoom:
				printerr("camera moved")
				quit(1)
				return
			if rendered==0: print("FRAME START ",Engine.get_frames_drawn()," ",Engine.get_process_frames())
			await process_frame
			await RenderingServer.frame_post_draw
			if not video:
				var img:=root.get_texture().get_image()
				if img.save_jpg(out+"%04d.jpg"%j,.96)!=OK:
					quit(1)
					return
			rendered+=1
		if j%100==0:print("STEP ",j," screen ",ui.field.screen(foot.pos)," shots ",count," hit ",hits," frames ",rendered)
	print("END ",rendered," ",Engine.get_frames_drawn()," ",Engine.get_process_frames()," releases ",count," hits ",hits," in ",sheltered," hit inside ",hits_inside," alive ",foot.people.alive," sound ",ui.combat_audio.played," order ",good)
	print("EVENTS ",logbook)
	if automatic:
		print("WATCH ",landed," ",in_at," ",first.get(foot.id,-1)," ",out_at," ",hits_inside," ",moved_after_exit)
		if last>=STEPS: good=good and success()
	if video:
		for voice in ui.combat_audio.voices:
			voice.stop()
		# Drain the sound mixer before removing the sound buses.
		for i in 4: await process_frame
	ui.queue_free()
	for i in 2: await process_frame
	quit(int(not good))
