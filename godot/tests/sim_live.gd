extends SceneTree
## Development benchmark for the rendered battlefield and actual session loop.
## Run with --world3d and Vulkan. --normal, --large and --moscow use AI after warmup.
## Optional --from N chooses the starting tick for an AI match. --stats shows F3.
## --seconds N records N wall-clock seconds per speed (5 by default).
const Main=preload("res://view/main.gd")
const Profile=preload("res://tests/sim_profile.gd")
const Capture=preload("res://tests/capture.gd")
const Battle=Main.Battle
var ui:Main

func _init(): call_deferred("run")

static func stats(samples:Array) -> String:
	if samples.is_empty(): return "n/a"
	samples.sort()
	return "%.2f/%.2f/%.2f"%[samples[samples.size()/2],samples[int(samples.size()*.95)],samples[-1]]

func run():
	var args:=OS.get_cmdline_user_args()
	var city:bool="--moscow" in args
	var large:bool="--large" in args
	var normal:bool=city or large or "--normal" in args
	var rates:=[5] if "--fast" in args else [1,2,5]
	var warmup:=8000 if city else (4400 if large else 2000)
	var seconds:=5
	var duration_index:=args.find("--seconds")
	if duration_index>=0:
		if duration_index+1>=args.size() or not args[duration_index+1].is_valid_int() or int(args[duration_index+1])<=0:
			printerr("Expected --seconds <positive integer>")
			quit(1)
			return
		seconds=int(args[duration_index+1])
	var at_index:=args.find("--from")
	if at_index>=0:
		if not normal or at_index+1>=args.size() or not args[at_index+1].is_valid_int() or int(args[at_index+1])<0:
			printerr("Expected --moscow, --large or --normal and --from <tick>")
			quit(1)
			return
		warmup=int(args[at_index+1])
	var preset:="moscow" if city else ("four_lakes" if large else ("plains" if normal else "freight"))
	Main.map_folder=Main.Maps.folder(preset)
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var field:=ui.field
	if not field.volume or ui.session.busy or ui.session.data.get("map_id","")!=preset:
		printerr("FAIL expected idle 3D client")
		quit(1)
		return
	# Set the same initial state before issuing the first threaded request.
	var b:=ui.session._battle
	# Capture only outside the measurement windows. Keep the same fog,
	# timing, AI and controls as an ordinary match in the game.
	var capture:=city and Capture.enabled()
	if normal:
		b.pilot=[true,true]
		var epoch:=b.map.routing_epoch
		for i in warmup:
			b.step()
			if b.winner>=0:
				printerr("Match ended at ",b.time," before live test")
				quit(1)
				return
			if b.map.routing_epoch!=epoch:
				epoch=b.map.routing_epoch
				print("WARMUP terrain ",epoch," tick ",b.time," craters ",b.map.craters.size()," live ",b.living.size())
			if b.time%1000==0: print("WARMUP ",b.time," live ",b.living.size())
			if capture and b.time==3200:
				ui.frame=ui.session._snapshot(false)
				ui.live=true
				field.scale_factor=1.2
				field.focus_on(Vector2.ONE*ui.extent*.5)
				ui.refresh()
				for j in 30: await process_frame
				await RenderingServer.frame_post_draw
				if not Capture.save(root,"city","contacts"):
					quit(1)
					return
	else:
		Profile.deploy(b,240)
	ui.frame=ui.session._snapshot(false)
	field.scale_factor=1.2
	if city: field.focus_on(Vector2.ONE*ui.extent*.5)
	else:
		field.center=field.project(Vector2.ONE*ui.extent*.5)
		field.reframe()
	ui.refresh()
	ui.debug="--stats" in args
	print("LIVE setup ",b.data.get("map_id","?")," units ",b.living.size()," start ",b.time,
		" native ",b.map.native," workers ",b.parallel," state ",Profile.digest(b)," seconds per rate ",seconds)
	b=null
	for i in 30: await process_frame
	ui.live=true
	ui.paused=false
	ui.set_process(true)
	var failed:=false
	for rate in rates:
		ui.speed=rate
		await create_timer(.8).timeout
		var frames:=[]
		var steps:=[]
		var arrivals:=[]
		var times:=[]
		var start:=Time.get_ticks_usec()
		var last:=start
		var prior:=start
		var first:int=ui.frame.tick
		var tick:=first
		var at:=tick+ui.interp
		var stopped:=0
		var backward:=0
		while last-start<seconds*1000000:
			await process_frame
			var began:=Time.get_ticks_usec()
			await RenderingServer.frame_pre_draw
			var draw:=Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			if now-last>80000:
				print("LONG ",rate,"x tick ",ui.frame.tick," frame %.2f gap %.2f update %.2f draw %.2f last_sim %.2f"%[
					(now-last)*.001,(began-last)*.001,(draw-began)*.001,(now-draw)*.001,ui.sim_ms])
			frames.append((now-last)*.001)
			last=now
			if ui.frame.tick!=tick:
				if ui.frame.tick!=tick+1: failed=true
				tick=ui.frame.tick
				steps.append(ui.sim_ms)
				arrivals.append((now-prior)*.001)
				prior=now
			var delta:=tick+ui.interp-at
			if delta<-.000001: backward+=1
			if absf(delta)<.000001: stopped+=1
			times.append(delta)
			at=tick+ui.interp
		var duration:=(last-start)*.000001
		print("LIVE ",rate,"x ticks ",tick-first," rate %.2fx fps %.1f"%[(tick-first)*Battle.DT/duration,frames.size()/duration],
			" sim_ms ",stats(steps)," arrival_ms ",stats(arrivals)," frame_ms ",stats(frames),
			" pose_ticks ",stats(times)," frozen %.1f%%"%(stopped*100./frames.size())," reverse ",backward)
		if ui.debug:
			var avg:=ui.presentation.average
			print("F3 ",rate,"x stage avg ms MOVE %.2f FRONT %.2f FIRE %.2f SNAP %.2f"%[avg.x,avg.y,avg.z,avg.w])
			if avg.w<=0.: failed=true
		if steps.is_empty() or backward>0: failed=true
		if capture and rate==rates[0]:
			if ui.debug and not ui.conditions.meter_status(ui).is_empty(): failed=true
			if not Capture.save(root,"city","late"): failed=true
	ui.paused=true
	ui.queue_free()
	await process_frame
	await process_frame
	print("LIVE COMPLETE failures ",int(failed))
	quit(int(failed))
