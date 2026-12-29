extends SceneTree
# A repeatable, paused scene at several magnifications. Art and presentation
# only. It must not advance time or alter simulation data as the camera moves.
const Stage=preload("res://view/volume/stage.gd")
const Main=preload("res://view/main.gd")
var ui:Main
const LENSES:=[.36,1.5,4.,7.,9.,11.,14.]
var failed:=0
var save:=""
func _init(): call_deferred("run")
func check(ok:bool,m:String):
	if not ok:
		printerr("FAIL ",m)
		failed+=1
func paint():
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
func sample(anchor:Vector2,z:float,offset:=Vector2.ZERO) -> Image:
	ui.field.center=anchor+offset/z
	ui.field.scale_factor=z
	ui.field.reframe()
	ui.refresh()
	for n in 7: await paint()
	return root.get_texture().get_image()
func difference(a:Image,c:Image,dx:=0) -> float:
	var error:=0.
	var n:=0.
	var scale:=a.get_height()/900.
	for y in range(roundi(166*scale),roundi(762*scale),3):
		for x in range(roundi(200*scale),roundi(991*scale),3):
			# Exclude the fixed HUD and the floating group counter.
			if x>556*scale and x<1050*scale and y>250*scale and y<479*scale: continue
			var l:Color=a.get_pixel(x,y)-c.get_pixel(x-dx,y)
			error+=absf(l.r)+absf(l.g)+absf(l.b)
			n+=3.
	return 255.*error/n
func read_silhouette(z:float):
	# Compare the same frame with/without the depth-tested geometry.
	# Do not count an instance hidden under a roof as a visible pixel.
	var v:Stage=ui.field.volume
	var batches:=v.actors.moving.batches.values()
	var paint_on:=root.get_texture().get_image()
	for batch in batches: batch.node.visible=false
	v.redraw()
	ui.field.scaler.refresh_tiles()
	for i in 5: await paint()
	var blank:=root.get_texture().get_image()
	for batch in batches: batch.node.visible=true
	v.redraw()
	ui.field.scaler.refresh_tiles()
	var pixels:=0
	var distinct:=0
	var bright:=0.
	var dark:=0.
	var scale:=Vector2(blank.get_size())/Vector2(1440,900)
	var focus:=Vector2(630,450)*scale
	var half:=Vector2(minf(574.,36.+z*44.),minf(381.,43.+z*34.))*scale
	for y in range(int(focus.y-half.y),int(focus.y+half.y)):
		for x in range(int(focus.x-half.x),int(focus.x+half.x)):
			var d:=paint_on.get_pixel(x,y).get_luminance()-blank.get_pixel(x,y).get_luminance()
			if absf(d)>.08: pixels+=1
			if absf(d)>.18: distinct+=1
			bright=maxf(bright,d)
			dark=minf(dark,d)
	print("CONTRAST ",z," pixels ",pixels," strong ",distinct," extrema ",Vector2(dark,bright).snappedf(.01))
	check(distinct>=9 and bright>.18 and dark<-.14,"readable lit and shaded unit edges "+str(z))

func sweep(anchor:Vector2):
	for ratio:float in [.5,.66667,1.,1.6,2.]:
		var prev:=Stage.detail_profile(.26,ratio)
		for n in range(27,1401):
			var p:=Stage.detail_profile(n*.01,ratio)
			check(p.x>=prev.x and p.y<=prev.y and p.z>=prev.z and p.w==prev.w,"profile direction")
			check((p-prev).length()<.014,"no sudden jumps")
			prev=p
	for z:float in [.85,1.,1.25,2.,2.45,2.499,2.5,2.501,2.6,2.72,3.,4.,5.,7.,9.,12.]:
		var a:=await sample(anchor,z-.00001)
		var prior:Vector2=ui.field.ground.position
		var c:=await sample(anchor,z+.00001)
		print("GROUND ",prior," ",ui.field.ground.position)
		if z==2.5:
			a.save_png(ProjectSettings.globalize_path("res://../work/combined/lower.png"))
			c.save_png(ProjectSettings.globalize_path("res://../work/combined/upper.png"))
		var jump:=difference(a,c)
		print("ZOOM ",z," delta ",snappedf(jump,.01))
		check(jump<2.,"transition "+str(z))
	var first:=await sample(anchor,10.)
	# A logical pixel can span a fractional number of screen texels.
	# Move by the shortest whole offset representable on both grids.
	var scale:=first.get_width()/1440.
	var logical:=1
	while logical<32 and absf(scale*logical-roundf(scale*logical))>.001:
		logical+=1
	var moved:=await sample(anchor,10.,Vector2.RIGHT*logical)
	var last:=await sample(anchor,10.)
	var slide:=difference(first,moved,roundi(scale*logical))
	var drift:=difference(first,last)
	print("SHIFT dx ",roundi(scale*logical)," error ",snappedf(slide,.01)," return error ",snappedf(drift,.01))
	check(slide<3. and drift<.25,"coherent pan")
	for mode in [1,2,3,4,5,6,0]:
		ui.field.scaler.set_mode(mode)
		var image:=await sample(anchor,6.)
		var v:Stage=ui.field.volume
		var profile:Vector4=v.display.material.get_shader_parameter("pixel_profile")
		var ratio:=float(ui.field.scaler.internal.y)/900.
		check(profile.is_equal_approx(Stage.detail_profile(6.,ratio)) and ui.field.scaler.internal==v.window.size,"source resolution "+str(mode))
		check(image.get_pixel(518,481).get_luminance()>.03,"valid frame "+str(mode))
func run():
	var args:=OS.get_cmdline_user_args()
	for i in args:
		if i.begins_with("--save="): save=i.substr(7).get_file()
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	await paint()
	var f:=ui.field
	var sim:=Main.Session.new()
	var b:=sim._battle
	b.air.auto_enabled=false
	b.pilot=[false,false]
	var props=b.environment.props
	var center:=Vector2(b.map.extent,b.map.extent)*.5
	var best:=INF
	var at:=center
	for id in props.pos.size():
		if props.kind[id]!=props.HOUSE: continue
		var p:Vector2=props.pos[id]
		var d:=p.distance_squared_to(center)
		if d>=best: continue
		best=d
		at=p
	center=at+Vector2(9,-13)
	var g=b.groups[0]
	g.size=8
	g.roster=[2,1,0,3,5,9,7,18]
	var places:=[Vector2(-6.,1.),Vector2(2,8),Vector2(5.,-4.),Vector2(-15,-1),Vector2(12.,24.),Vector2(-28,-19),Vector2(23,-28),Vector2(-6,-46)]
	for i in g.size:
		var u=b.spawn(g,g.roster[i],center+places[i])
		u.heading=.19+i*.13
		u.turn_from=u.heading
		u.face=u.heading
		u.gun_yaw=0. if i==0 else u.heading
		u.gun_from=u.gun_yaw
	b.time=2
	ui.frame=sim._snapshot(false)
	ui.selected=[]
	ui.live=true
	ui.interp=1.
	ui.cursor=Vector2(1191,183)
	check(f.volume!=null,"3D field")
	var anchor:Vector2=f.project(center)
	var clock:=b.time
	for z:float in LENSES:
		f.center=anchor
		f.scale_factor=z
		f.reframe()
		ui.refresh()
		for n in 10: await paint()
		print("DETAIL zoom ",z," visible ",f.visible_count," position ",center," scale ",f.scaler.internal)
		check(f.visible_count>=4,"visible at "+str(z))
		check(clock==b.time,"render only")
		if not save.is_empty():
			var dir:=ProjectSettings.globalize_path("res://../work/combined")
			DirAccess.make_dir_recursive_absolute(dir)
			var image:=root.get_texture().get_image()
			check(image.save_png(dir+"/"+save+str(roundi(z*100))+".png")==OK,"capture")
		if "--edges" in args: await read_silhouette(z)
	if "--sweep" in args: await sweep(anchor)
	if "--weather" in args:
		for weather:String in ["night","squall","snow"]:
			b.environment.clock_hour=1.5 if weather=="night" else 10.
			b.environment.climate.set_front("clear" if weather=="night" else weather)
			b.environment.climate.pack=.94 if weather=="snow" else 0.
			b.environment.climate.wet=.86 if weather=="squall" else 0.
			ui.frame=sim._snapshot(false)
			print("LIGHT ",weather)
			for z:float in LENSES:
				var picture:=await sample(anchor,z)
				if not save.is_empty():
					var file:=save+"-"+weather+str(roundi(z*100))+".png"
					check(picture.save_png(ProjectSettings.globalize_path("res://../work/combined/"+file))==OK,"condition capture")
				if "--edges" in args: await read_silhouette(z)
				check(clock==b.time,"weather observation did not step simulation")
	print("CLARITY failures ",failed)
	ui.queue_free()
	await process_frame
	quit(int(failed>0))
