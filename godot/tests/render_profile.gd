extends SceneTree
## Vulkan-only diagnostic, -- --world3d [--moscow]. Hold a fixed battle
## snapshot and camera. Suppress one draw group at a time only in this test.
const Main=preload("res://view/main.gd")
const Profile=preload("res://tests/sim_profile.gd")
const WARM:=16
const SAMPLES:=36
var ui:Main

func _init(): call_deferred("run")

func median(series:Array) -> float:
	series.sort()
	return series[series.size()/2]

func nodes_for(stage,mode:String) -> Array:
	var nodes:=[]
	var batches:=[]
	match mode:
		"districts": batches=stage.districts.geometry.batches.values()
		"actors": batches=stage.actors.moving.batches.values()
		"particles": batches=[stage.particles.fire,stage.particles.dust,stage.particles.streaks]
		"meadow":
			if stage.meadow:
				for entry:Dictionary in stage.meadow.active.values():
					for node in entry.nodes:
						if node.visible: nodes.append(node)
	for batch in batches:
		if batch.node.visible and batch.count>0: nodes.append(batch.node)
	return nodes

func trial(mode:String):
	var stage=ui.field.volume
	var hidden:=nodes_for(stage,mode)
	var shadows:bool=stage.sun.shadow_enabled
	if mode=="shadows" and not shadows: return
	if hidden.is_empty() and mode not in ["full","shadows","reflection"]: return
	for node in hidden: node.visible=false
	if mode=="shadows": stage.sun.shadow_enabled=false
	var samples:=[[],[],[],[],[],[],[]]
	var world:RID=stage.window.get_viewport_rid()
	var mirror:RID=stage.reflection.get_viewport_rid()
	var start:=Time.get_ticks_usec()
	for i in WARM+SAMPLES:
		await process_frame
		var t0:=Time.get_ticks_usec()
		ui.interp=float(i%12)/12.
		ui.field.present(ui.frame,ui.interp)
		ui.queue_redraw()
		if mode=="reflection": stage.reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED
		var t1:=Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if i>=WARM:
			samples[0].append((now-start)*.001)
			samples[1].append((t1-t0)*.001)
			samples[2].append(RenderingServer.viewport_get_measured_render_time_cpu(world))
			samples[3].append(RenderingServer.viewport_get_measured_render_time_gpu(world))
			samples[4].append(RenderingServer.viewport_get_measured_render_time_gpu(mirror) if mode!="reflection" else 0.)
			samples[5].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			samples[6].append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		start=now
	for node in hidden: node.visible=true
	stage.sun.shadow_enabled=shadows
	print("RENDER %s hidden %d frame %.3f present %.3f world_cpu %.3f world_gpu %.3f reflection_gpu %.3f calls %d primitives %d"%[
		mode,hidden.size(),median(samples[0]),median(samples[1]),median(samples[2]),median(samples[3]),median(samples[4]),median(samples[5]),median(samples[6])])

func run():
	if DisplayServer.get_name()=="headless" or not RenderingServer.get_rendering_device():
		printerr("Requires a rendered Vulkan scene")
		quit(1)
		return
	var city:="--moscow" in OS.get_cmdline_user_args()
	var key:="moscow" if city else "freight"
	Main.map_folder=Main.Maps.folder(key)
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var field=ui.field
	var stage=field.volume
	if not stage or ui.session.data.get("map_id","")!=key:
		printerr("Expected --world3d and map ",key)
		quit(1)
		return
	var b:=ui.session._battle
	Profile.deploy(b,240)
	for i in 12: b.step()
	ui.frame=ui.session._snapshot(true,true)
	ui.live=true
	field.scale_factor=14. if "--close" in OS.get_cmdline_user_args() else 3.2
	field.focus_on(Vector2.ONE*ui.extent*.5)
	ui.refresh()
	for viewport in [stage.window,stage.reflection]:
		RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(),true)
	for i in 80: await process_frame
	print("RENDER setup ",key," ",stage.window.size," zoom ",field.scale_factor," state ",Profile.digest(b)," ",stage.statistics())
	for mode in ["full","shadows","districts","meadow","actors","particles","reflection","full"]:
		await trial(mode)
	ui.queue_free()
	await process_frame
	await process_frame
	quit()
