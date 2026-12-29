extends SceneTree
# Live, repeatable A/B. The normal session thread and the ordinary HUD run
# together. Recreate from the same seed for each trial and check the results.
const Main=preload("res://tests/fixtures/field_view.gd")
const TARGET:=110
var summary:=[]
var failures:=0
var reference:=0

func _init(): call_deferred("run")

func populate(b):
	for k in 16:
		var g=b.create(k%2,"test",0)
		g.size=20
		var signx:=1 if k%2==0 else -1
		var y:=382.+(k/2)*34.
		for j in 20:
			var site:=Vector2(504.-signx*(68+(j%5)*9),y+6*(j/5))
			var m:int=b.data.formations[(k/2)%9].kinds[j]
			g.roster.append(m)
			b.spawn(g,m,b.map.dry(site))
		g.replenish=false
		b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(504+signx*62,y-11.),Vector2(504+signx*62,y+21.)]))

func trial(interpolate:bool,mode:=0):
	var ui=Main.new(Main.Layout.BRIDGE)
	root.add_child(ui)
	ui.set_process_input(false)
	var field=ui.field
	ui.message=""
	ui.cursor=Vector2(-40,-40)
	# The exercise is initially paused. No commands are outstanding.
	var b=ui.session._battle
	populate(b)
	ui.frame=ui.session._snapshot(false)
	if (field.volume!=null)!=("--world3d" in OS.get_cmdline_user_args()): failures+=1
	field.scaler.set_mode(mode)
	field.frames.configure(field,interpolate)
	field.center=field.project(Vector2(504,499))
	field.scale_factor=2.55
	field.reframe()
	ui.refresh()
	for j in 150:
		await process_frame
		if j>15 and not field.levels.is_processing(): break
	if summary.is_empty():
		var readback:=root.get_texture().get_image().get_size()
		print("Live view ",readback," logical panel ",root.size)
		if readback!=root.size: failures+=1
	if field.scaler.mode!=mode or (mode>0 and field.scaler.internal.x>=field.scaler.pixels.x): failures+=1
	ui.speed=2
	ui.paused=false
	var stat:=[]
	var steps:=[]
	var counts:=[]
	var last:=-1
	var begin:=Time.get_ticks_usec()
	var t0:=begin
	var drawn:=0
	var mids:=0
	while ui.frame.tick<TARGET:
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if ui.frame.tick>=10:
			stat.append((now-t0)*.001)
			counts.append(field.visible_count)
			if field.frames.intermediate: mids+=1
			if ui.frame.tick!=last:
				steps.append(ui.sim_ms)
				last=ui.frame.tick
			drawn+=1
		t0=now
		if now-begin>60000000:
			failures+=1
			break
	ui.paused=true
	ui.set_process(false)
	ui.session.finish()
	if stat.is_empty() or steps.is_empty():
		failures+=1
		ui.queue_free()
		return
	stat.sort()
	counts.sort()
	steps.sort()
	var mean:float=stat.reduce(func(a,v): return a+v,0.)/stat.size()
	var checksum:=hash([ui.frame.pos,ui.frame.hp,ui.frame.zones,ui.frame.environment.stages,ui.frame.environment.smoke])
	if summary.is_empty(): reference=checksum
	if reference!=checksum or interpolate!=(mids>0): failures+=1
	var result:={"mode":mode,"name":field.scaler.NAMES[mode],"paired":interpolate,"tick":ui.frame.tick,"total":drawn,"generated":mids,"mean_ms":mean,"p95_ms":stat[floori(stat.size()*.95)],
		"visible_median":counts[counts.size()/2],"sim_median_ms":steps[steps.size()/2],"checksum":checksum}
	print("LIVE ",result)
	summary.append(result)
	ui.queue_free()
	await process_frame
	await process_frame

func run():
	Main.map_folder=Main.crossing_folder()
	var tag:=RenderingServer.get_current_rendering_driver_name()
	var args:=OS.get_cmdline_user_args()
	if "--panel-quality" in args or "--panel-size" in args:
		root.borderless=true
		root.size=DisplayServer.screen_get_size()
		await process_frame
		await RenderingServer.frame_post_draw
		if root.size!=DisplayServer.screen_get_size():
			printerr("Panel size unavailable ",root.size)
			quit(2)
			return
		tag+="-%dx%d"%[root.size.x,root.size.y]
	if "--panel-quality" in args:
		tag+="-quality"
		# Each method is compared with both states. Reverse the order of the
		# modes and the toggles in the second pass.
		for pass_id in 2:
			for mode in ([0,1,3,5] if pass_id==0 else [5,3,1,0]):
				for enabled in ([false,true] if pass_id==0 else [true,false]):
					await trial(enabled,mode)
	else:
		for enabled in [false,true,true,false]:
			await trial(enabled)
	var dir:="relief" if "--volume-test" in OS.get_cmdline_user_args() or "--world3d" in OS.get_cmdline_user_args() else "battlefield"
	if dir=="relief": tag=("3d-" if "--world3d" in OS.get_cmdline_user_args() else "2d-")+tag
	var file:=FileAccess.open("res://../work/combined/live-current-"+tag+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify(summary,"  "))
	print("LIVE trials ",summary.size()," failures ",failures)
	quit(1 if failures else 0)
