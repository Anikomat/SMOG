extends SceneTree
# Rebuild the 100 km² fixture with metric_fixture.gd before the first run.
# Compare identical local encounters, then isolate frame presentation by
# freezing the battle and panning with native resolution, no generated frames.
const Main=preload("res://view/main.gd")
const Maps=Main.Maps
var ui:Main

func _init(): call_deferred("run")

func stats(a:Array) -> String:
	a.sort()
	return "%.2f/%.2f/%.2f"%[a[a.size()/2],a[int(a.size()*.95)],a[-1]]

func run():
	Engine.max_fps=0
	for large in [false,true]:
		if not large and "--trace" in OS.get_cmdline_user_args(): continue
		Main.map_folder=ProjectSettings.globalize_path("res://../work/metric/100km") if large else Maps.folder("freight")
		var before:=Time.get_ticks_msec()
		ui=Main.new()
		root.add_child(ui)
		ui.set_process(false)
		ui.set_process_input(false)
		var field=ui.field
		var b=ui.session._battle
		if not field.volume or field.extent!=(5000 if large else 1000):
			printerr("FAIL unexpected battlefield ",field.extent)
			quit(1)
			return
		field.scaler.set_mode(0)
		field.frames.configure(field,false)
		Engine.max_fps=0
		print("MAP km ",Maps.Pace.map_km(field.extent)," objects ",field.volume.districts.props," grid ",b.map.tiles.size()," hex ",b.map.land.get_point_count()," load_ms ",Time.get_ticks_msec()-before," internal ",field.scaler.internal)
		b.pilot=[false,false]
		b.air.auto_enabled=false
		var center:Vector2=Vector2.ONE*field.extent*.5
		for count in [0,80,240]:
			var times:=[]
			var views:=[]
			var first:int=b.living.size()
			for i in range(first,count):
				var t:=i%2
				var g=b.groups[t] if i<40 else (b.create(t,"测试群",1) if i%40<2 else b.groups[b.groups.size()-2+t])
				g.replenish=false
				var pos:Vector2=center+Vector2((-135. if t==0 else 135.)+(i/40)*8,(i%40-20)*9.)
				var sku:int=[0,1,2,8,3,6,7,5][(i/2)%8]
				g.roster.append(sku)
				g.size=g.roster.size()
				if g.team!=t or g.size>20:
					printerr("FAIL invalid group")
					quit(1)
					return
				var u=b.spawn(g,sku,pos)
				u.seen=b.time+180
				u.cooldown.fill(999.)
				if u.people.foot: u.people.reload_at.fill(99999)
			for i in 65:
				var at:=Time.get_ticks_usec()
				b.step()
				var snap:=Time.get_ticks_usec()
				ui.frame=ui.session._snapshot(true)
				if i>=5:
					times.append((snap-at)*.001)
					views.append((Time.get_ticks_usec()-snap)*.001)
			print("TICK ",b.living.size()," step ",stats(times)," snapshot ",stats(views))
		ui.refresh()
		for zoom in [5.6,1.2,650./field.extent]:
			var wall:=[]
			var cpu:=[]
			var calls:=[]
			var prim:=[]
			var last:=0
			var cold:=Time.get_ticks_usec()
			for i in range(-24,90):
				var at:=Time.get_ticks_usec()
				field.scale_factor=zoom
				field.center=field.project(center+Vector2(1.,.17)*sin(i*.08)*40./zoom)
				field.reframe()
				var camera:=Time.get_ticks_usec()
				field.present(ui.frame,float(posmod(i,10))*.1)
				ui.queue_redraw()
				if i>=0:
					cpu.append((Time.get_ticks_usec()-at)*.001)
					if cpu.back()>15 and "--trace" in OS.get_cmdline_user_args(): print("TRACE ",i," camera ",camera-at," present ",Time.get_ticks_usec()-camera)
				await process_frame
				await RenderingServer.frame_post_draw
				var now:=Time.get_ticks_usec()
				if i==-24: print("ZOOM ",zoom," first_ms ",(now-cold)*.001)
				if i>=0:
					wall.append((now-last)*.001)
					calls.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
					prim.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
				last=now
			print("FRAME zoom ",zoom," wall ",stats(wall)," prepare ",stats(cpu)," calls ",calls[45]," tris ",prim[45]," visible ",field.volume.districts.count," vramMB ",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)/1048576," staticMB ",OS.get_static_memory_usage()/1048576)
		# Separate live fire from the fixed-population rendering run.
		for g in b.groups:
			if g.units.is_empty(): continue
			g.size=g.units.size()
			for u in g.units:
				u.cooldown.fill(0.)
				if u.people.foot: u.people.reload_at.fill(0)
			b.issue(g,b.ADVANCE,PackedVector2Array([center+Vector2(0,-180),center+Vector2(0,180)]))
		var ticks:=[]
		var fighting:=[]
		var fronts:=[]
		var total:=[]
		var fired:int=b.weapons.fired
		for tick in 100:
			var at:=Time.get_ticks_usec()
			b.step()
			var snap:=Time.get_ticks_usec()
			ui.frame=ui.session._snapshot(true)
			if tick>=5:
				ticks.append((snap-at)*.001)
				fighting.append(b.timings[2]*.001)
				if b.front_us: fronts.append(b.front_us*.001)
				total.append((Time.get_ticks_usec()-at)*.001)
		print("CONTACT step ",stats(ticks)," front ",stats(fronts)," combat ",stats(fighting)," including snapshot ",stats(total)," alive ",b.living.size()," shots ",b.weapons.fired-fired)
		if large:
			# Resume the normal worker/render loop after the isolated samples.
			# Do not inspect live simulation objects while the worker is active.
			field.scale_factor=1.2
			field.center=field.project(center)
			field.reframe()
			ui.refresh()
			ui.live=true
			ui.paused=false
			ui.set_process(true)
			for rate in [1,2,5]:
				ui.speed=rate
				await create_timer(1.).timeout
				if rate==1 and "--capture" in OS.get_cmdline_user_args():
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/metric/contact.png"))
				var intervals:=[]
				var begin:=Time.get_ticks_usec()
				var last:=begin
				var start_tick:int=ui.frame.tick
				while last-begin<5000000:
					await process_frame
					await RenderingServer.frame_post_draw
					var now:=Time.get_ticks_usec()
					intervals.append((now-last)*.001)
					last=now
				var elapsed:float=(last-begin)*.000001
				print("LIVE ",rate,"x achieved %.2fx meanFPS %.1f"%[(ui.frame.tick-start_tick)*.2/elapsed,intervals.size()/elapsed]," frame_ms ",stats(intervals))
		ui.queue_free()
		await process_frame
		await process_frame
	print("METRIC BENCH OK")
	quit()
