extends SceneTree
# Measure real presented frame intervals, including the extra viewports.
# Freeze the simulation at the same damaged crossing and play the same pan.
const Main=preload("res://tests/fixtures/field_view.gd")
const Drill=preload("res://tests/fixtures/battlefield.gd")
const WARMUP:=24
const SAMPLES:=120
const ORDER:=[0,1,2,3,4,5,6,6,5,4,3,2,1,0]
var ui:Main
var stats:=[[],[],[],[],[],[],[]]
var draw_calls:=[[],[],[],[],[],[],[]]
var prepare:=[[],[],[],[],[],[],[]]
var samples:=[]
var partial:=[[],[],[],[],[],[],[]]
var complete:=[[],[],[],[],[],[],[]]
var compare:="--compare" in OS.get_cmdline_user_args()
var paired:="--paired" in OS.get_cmdline_user_args()
var dense:="--dense" in OS.get_cmdline_user_args()
var light:="--lite" in OS.get_cmdline_user_args()
var bench_folder:=ProjectSettings.globalize_path("res://../work/battlefield/")
var errors:=0

func _init():
	call_deferred("run")

func show(i:int):
	var x:=sin(TAU*i/SAMPLES)*9.5
	ui.field.center=ui.field.project(Vector2(493.+x,499.))
	ui.field.scale_factor=2.36 if dense else 5.6
	ui.field.reframe()
	ui.interp=float(i%12)/12.
	ui.field.present(ui.frame,ui.interp)
	ui.queue_redraw()

func run():
	if "--world3d" in OS.get_cmdline_user_args(): bench_folder=ProjectSettings.globalize_path("res://../work/relief/")
	if "--panel-size" in OS.get_cmdline_user_args():
		# Re-apply the physical size after the startup clamp to the Windows
		# work area. Never infer the resolution from the stretched texture.
		root.borderless=true
		root.size=DisplayServer.screen_get_size()
		await process_frame
		await RenderingServer.frame_post_draw
		if root.size!=DisplayServer.screen_get_size():
			printerr("Panel size unavailable ",root.size)
			quit(2)
			return
	Main.map_folder=Drill.folder()
	ui=Main.new(Main.Layout.BRIDGE)
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.live=true
	ui.message=""
	ui.cursor=Vector2(-30,-30)
	# The worker is paused and there are no pending requests.
	var b:=ui.session._battle
	var slow:=[]
	var bridge:=0
	for t in 137:
		var before:=Time.get_ticks_usec()
		b.step()
		var dt:=Time.get_ticks_usec()-before
		slow.append(dt)
		if b.time==78:
			bridge=dt
			print("bridge tick ",dt," us")
	slow.sort()
	print("simulation median ",slow[68]," us p95 ",slow[130]," us max ",slow.back()," us")
	if dense:
		# Stress the view separately, so a CPU-heavy battle cannot be
		# mistaken for GPU upscaling time. Every mode uses the same poses.
		for group in 40:
			var g=b.create(group%2,"pan",0)
			g.size=20
			var all:=Vector2.ZERO
			for j in 20:
				var x:=355+(199 if group%2 else 0)+(j%10)*10
				var site:=Vector2(x,324+(group/2)*18+(j/10)*8)
				var u=b.spawn(g,[0,6,8,2,0,12,0,1,5,6][j%10],site)
				var delta:=Vector2(1. if g.team==0 else -1.,.19*sin(group+j))
				u.prev=u.pos-delta
				if u.people.foot:
					for who in u.people.pos.size():
						u.people.prev[who]=u.people.pos[who]-delta*.48
				u.seen=b.time+4
				all+=u.pos
			g.center=all/20.
	if light: ui.field.landscape.set_quality(false)
	ui.field.frames.configure(ui.field,paired)
	ui.frame=ui.session._snapshot(true)
	ui.refresh()
	var field=ui.field
	show(0)
	for i in 160:
		await process_frame
		if not field.levels.is_processing() and i>4: break
	print("window ",root.size," physical ",DisplayServer.window_get_size()," texture ",root.get_texture().get_size()," readback ",root.get_texture().get_image().get_size()," canvas ",field.get_global_transform_with_canvas().get_scale()," screen ",DisplayServer.screen_get_size())
	print("objects ",field.landscape.props_count," units ",field.visible_count," fires ",b.environment.fires.size()," scars ",b.environment.scars.size())
	var passes:=[]
	if compare:
		for data in [stats,draw_calls,partial,complete,prepare]:
			for j in 7: data.append([])
	for j in ORDER.size():
		var ix:int=ORDER[j]
		if compare:
			# Reverse both algorithm order and A/B order in the second pass.
			if j<7: passes.append_array([ix,ix+7])
			else: passes.append_array([ix+7,ix])
		else: passes.append(ix)
	if "--native-pair" in OS.get_cmdline_user_args() and compare:
		passes=[0,7,7,0]
	for mode:int in passes:
		field.scaler.set_mode(mode%7)
		field.frames.configure(field,mode>=7 if compare else paired)
		field.reframe()
		var before_complete:int=field.frames.prepared
		var before_partial:int=field.frames.filled
		var start:=0
		var size:Vector2i=field.scaler.internal
		if mode%7>0 and size.x>=field.scaler.pixels.x: errors+=1
		for i in range(-WARMUP,SAMPLES):
			var begin:=Time.get_ticks_usec()
			show(posmod(i,SAMPLES))
			if i>=0: prepare[mode].append((Time.get_ticks_usec()-begin)*.001)
			await process_frame
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			if i>=0:
				stats[mode].append((now-start)*.001)
				if field.frames.intermediate: partial[mode].append((now-start)*.001)
				else: complete[mode].append((now-start)*.001)
				draw_calls[mode].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			start=now
		var elapsed:=0.
		for x in stats[mode].slice(-SAMPLES): elapsed+=x
		print("pass ",mode," input ",size," mean ",snappedf(elapsed/SAMPLES,.001)," ms  full/partial ",field.frames.prepared-before_complete,"/",field.frames.filled-before_partial)
	for k in stats.size():
		var a:Array=stats[k]
		if a.is_empty(): continue
		var calls:Array=draw_calls[k]
		a.sort()
		calls.sort()
		prepare[k].sort()
		var med:float=a[a.size()/2]
		var p95:float=a[floori(a.size()*.95)]
		var caption:String=field.scaler.NAMES[k%7]
		var e:={"name":caption,"wall_ms_median":med,"wall_ms_p95":p95,"draw_calls":calls[calls.size()/2],"samples":a.size(),"prepare_ms":prepare[k][a.size()/2]}
		e.wall_ms_mean=a.reduce(func(x,y): return x+y,0.)/a.size()
		e.complete_count=complete[k].size()
		e.intermediate_count=partial[k].size()
		e.paired=k>=7 if compare else paired
		if e.paired:
			if partial[k].is_empty(): errors+=1
			complete[k].sort()
			partial[k].sort()
			if not partial[k].is_empty(): e.intermediate_ms=partial[k][partial[k].size()/2]
			if not complete[k].is_empty(): e.complete_ms=complete[k][complete[k].size()/2]
		print("BENCH ",e)
		samples.append(e)
	var resolution:=root.get_texture().get_image().get_size()
	var filename:="bench-%dx%d"%[resolution.x,resolution.y]
	if RenderingServer.get_current_rendering_driver_name() in ["vulkan","d3d12"]: filename+="-"+RenderingServer.get_current_rendering_driver_name()
	if dense: filename+="-dense"
	if light: filename+="-lite"
	if compare: filename+="-compare"
	elif paired: filename+="-paired"
	if "--native-pair" in OS.get_cmdline_user_args(): filename+="-probe"
	var out:=FileAccess.open(bench_folder+filename+".json",FileAccess.WRITE)
	out.store_string(JSON.stringify({"resolution":resolution,"dense":dense,"on_screen":field.visible_count,"fine":not light,"interleaved":compare,"results":samples,"bridge_us":bridge,"max_us":slow.back(),"simulation_median_us":slow[68],"simulation_p95_us":slow[130]}, "  "))
	quit(errors)
