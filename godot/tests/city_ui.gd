extends "res://tests/ingame_ui.gd"
# Use the shipping scene, its default map and the same input router as the game.
const Chart=preload("res://view/map_frame.gd")
const Hud=preload("res://view/hud_layout.gd")

func tap(p:Vector2):
	mouse(p,true)
	mouse(p,false)

func snap(name:String):
	ui.cursor=Vector2(1160,703)
	ui.queue_redraw()
	await frame()
	await frame()
	if capture: check(Capture.save(root,"city",name),"save "+name)

func check_inset():
	# Compare an independent, regularly sampled forward projection with
	# the clipped inset. Skip the thin band affected by terrain sampling.
	var f=ui.field
	var loop:=Chart.footprint(f)
	var miss:=0
	var probes:=0
	for i in range(1,81):
		for j in range(1,81):
			var p:=Vector2(i,j)*float(ui.extent)/81.
			var pixel:Vector2=f.screen(p)
			if not Hud.VIEW.grow(-7.).has_point(pixel) and Hud.VIEW.grow(7.).has_point(pixel): continue
			probes+=1
			if Geometry2D.is_point_in_polygon(p,loop)!=Hud.VIEW.has_point(pixel): miss+=1
	print("VIEW scale ",f.scale_factor," samples ",probes," mismatch ",miss," corners ",loop.size())
	check(miss==0 and probes>5800,"visible terrain and minimap agree")
	for p in loop:
		check(Rect2(0,0,ui.extent,ui.extent).grow(.01).has_point(p),"clipped to map")
	check(loop.size()>=3,"nonempty inset")
	var image:=root.get_texture().get_image()
	var r:Rect2=ui.radar
	var missing:=0
	for p in loop:
		var where:Vector2=(r.position+p*r.size/ui.extent).clamp(r.position+Vector2.ONE,r.end-Vector2.ONE)
		var found:=false
		for i in range(-1,2):
			for j in range(-1,2):
				var col:=image.get_pixelv(Vector2i(where.round())+Vector2i(i,j))
				if col.r>.78 and col.g>.84 and col.b>.79: found=true
		if not found: missing+=1
	check(missing==0,"camera outline remains legible over the chart and markers")

func check_close_inset():
	# At maximum zoom the field covers barely two pixels on a 10 km chart.
	# Sample locally and check the actual composited result over point C.
	var f=ui.field
	var half:float=ui.extent*.5
	f.scale_factor=f.MAX_ZOOM
	for ref in [Vector2(.5,.5),Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]:
		var at:Vector2=ref*(2.*half-8.)+Vector2(4,4)
		f.focus_on(at)
		ui.refresh()
		await frame()
		var poly:=Chart.footprint(f)
		var tested:=0
		var wrong:=0
		for i in range(-34,35):
			for j in range(-34,35):
				var p:Vector2=at+Vector2(i,j)
				if p.x<=0 or p.y<=0 or p.x>=2.*half or p.y>=2.*half: continue
				var q:Vector2=f.screen(p)
				if not Hud.VIEW.grow(-7.).has_point(q) and Hud.VIEW.grow(7.).has_point(q): continue
				tested+=1
				if Geometry2D.is_point_in_polygon(p,poly)!=Hud.VIEW.has_point(q): wrong+=1
		check(wrong==0 and tested>1160,"close camera outline "+str(ref))
		var image:=root.get_texture().get_image()
		var anchor:=Vector2i((ui.radar.position+ref*ui.radar.size).round())
		var light:=0
		for x in range(-3,4):
			for y in range(-3,4):
				var px:=anchor+Vector2i(x,y)
				if not ui.radar.has_point(px): continue
				var rgb:=image.get_pixelv(px)
				if rgb.r>.78 and rgb.g>.84 and rgb.b>.79: light+=1
		check(light>0,"camera remains visible on point or edge "+str(ref))
		print("CLOSE ",ref," samples ",tested," mismatch ",wrong," outline pixels ",light)

func run():
	ui=load("res://main.tscn").instantiate()
	root.add_child(ui)
	current_scene=ui
	await snap("overview")
	check(ui.conditions.meter_status(ui)=="等待开战","F3 and F6 pregame status")
	check(ui.session.data.map_id=="moscow" and ui.extent==5000,"Moscow is the 100 km² startup map")
	check(ui.frame.time_limit==9000 and ui.frame.opening==B.OPENING_DEFAULT,"initial duration and budget")
	var f=ui.field
	for p in [Vector2.ZERO,Vector2.DOWN,Vector2.ONE,Vector2.RIGHT]:
		check(Hud.VIEW.grow(-32.).has_point(f.screen(p*ui.extent)),"all corners visible")
	check_inset()
	var center:=Hud.VIEW.get_center()
	var base:float=f.scale_factor
	f.zoom_at(center,2.25)
	tap(ui.radar.position+ui.radar.size*Vector2(.16,.41))
	await snap("edge")
	check_inset()
	check(f.world(center).distance_to(Vector2(.16,.41)*ui.extent)<8.,"correct western radar position")
	tap(ui.radar.get_center())
	f.zoom_at(center,3.)
	await snap("city")
	check_inset()
	await check_close_inset()
	f.scale_factor=base*2.25*3.
	f.focus_on(Vector2.ONE*ui.extent*.5)
	ui.act("expand")
	await snap("large_radar")
	check(ui.big_map and ui.radar.size.x==650.,"large radar")
	tap(ui.radar.position+ui.radar.size*Vector2(.63,.44))
	check(f.world(center).distance_to(Vector2(.63,.44)*ui.extent)<5.,"enlarged map positioning")
	ui.act("expand")
	ui.act("fit")
	await frame()
	check(is_equal_approx(f.scale_factor,base) and f.screen(Vector2.ONE*ui.extent*.5).distance_to(center)<2.,"fit restores overview")
	tap(Vector2(Hud.X+5,252))
	await sync()
	check(ui.frame.time_limit==4500,"short game via sidebar")
	tap(Vector2(Hud.X+Hud.WIDTH-5,252))
	await sync()
	check(ui.frame.time_limit==0,"unlimited game via sidebar")
	key(KEY_F6)
	await snap("options")
	check(ui.conditions.expanded,"match and display controls")
	button("match_time",45)
	button("multiplier",1)
	button("funds",B.OPENING_STEP)
	await sync()
	check(ui.frame.time_limit==13500 and ui.frame.income==1.25 and ui.frame.opening==B.OPENING_DEFAULT+B.OPENING_STEP,"options round trip")
	var original:bool=ui.conditions.trim
	button("trim")
	check(ui.conditions.trim!=original,"ruler toggle")
	button("trim")
	button("zones")
	button("diagnostics")
	await snap("diagnostics")
	check(ui.conditions.expanded and ui.control and ui.debug,"live diagnostics")
	button("diagnostics")
	button("zones")
	tap(Vector2(720,461))
	check(not ui.conditions.expanded and ui.drag<0 and ui.pending.is_empty(),"dismissing settings does not give an order")
	ui.live=true
	key(KEY_F6)
	await frame()
	check(ui.buttons.all(func(x):return x[1] not in ["funds","multiplier","match_time"]),"opening parameters locked")
	key(KEY_SPACE)
	check(ui.conditions.meter_status(ui)=="采样中","no false zero rates on startup")
	var limit:=Time.get_ticks_msec()+6000
	while ui.presentation.p95<=0. and Time.get_ticks_msec()<limit: await frame()
	check(ui.conditions.expanded and not ui.debug and ui.presentation.p95>0. and ui.presentation.average.w>0.,"F6 samples a live battle with standalone F3 turned off")
	check(ui.conditions.meter_status(ui).is_empty(),"measurement ready")
	await snap("performance")
	key(KEY_SPACE)
	await sync()
	check(ui.paused and ui.presentation.requested==0 and ui.conditions.meter_status(ui)=="暂停","paused battle stops measuring")
	ui.queue_free()
	await frame()
	print("CITY UI checks ",checks," failures ",errors)
	quit(int(errors>0))
