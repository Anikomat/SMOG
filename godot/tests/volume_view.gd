extends SceneTree
# GPU integration, including projection parity, elevation-aware input, shadows
# and damage. The camera in the game always stays on the same ortho basis.
const Main=preload("res://tests/fixtures/field_view.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const Props=preload("res://sim/field_objects.gd")
var ui:Main
var path:=ProjectSettings.globalize_path("res://../work/relief/screens/")
var errors:=0
var checks:=0
var args:=OS.get_cmdline_user_args()

func _init(): call_deferred("run")

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		errors+=1
		push_error(why)

func rest(label:String,save:=true):
	var f:=ui.field
	var v=f.volume
	for k in 480:
		await process_frame
		if k>=5 and not f.levels.is_processing(): break
	v.redraw()
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	check(not f.levels.is_processing() and f.levels.live.size()<=40,"page queue "+label)
	check(v.window.size==f.scaler.internal,"viewport "+label)
	check(v.terrain.count>0 and v.terrain.triangles>0,"terrain patch "+label)
	print("VOLUME ",label," pages ",f.levels.live.size()," visible ",f.visible_count,"  ",v.statistics())
	if save: check(root.get_texture().get_image().save_png(path+label+".png")==OK,"save "+label)

func camera(at:Vector2,z:float):
	var f:=ui.field
	f.center=f.project(at)
	f.scale_factor=z
	f.reframe()
	f.present(ui.frame,ui.interp)
	ui.queue_redraw()

func rays(label:String):
	var f:=ui.field
	var v=f.volume
	var high:=0.
	var hover:=0.
	var samples:=0
	for y in 13:
		for x in 17:
			var p:=Vector2(46+73*x,44+66*y)
			var hit:=f.world(p)
			if hit.x<=1.01 or hit.y<=1.01 or hit.x>=f.extent-1.01 or hit.y>=f.extent-1.01: continue
			var actual:Vector2=v.screen_of(v.spatial_point(hit))
			var expected:Vector2=f.project(hit)*f.scale_factor+f.ground.position
			high=maxf(high,actual.distance_to(expected))
			hover=maxf(hover,expected.distance_to(p))
			samples+=1
	check(samples>=22 and high<1.1,"projection mismatch "+label+" "+str(high))
	check(hover<.15,"ray missed "+label+" "+str(hover))
	print("CAMERA ",label," n ",samples," projection ",snappedf(high,.001)," ray ",snappedf(hover,.001))

func span_test():
	var f:=ui.field
	var v=f.volume
	for id in v.terrain.bridges:
		var span:Dictionary=v.terrain.bridges[id]
		var p:Vector2=span.p
		var water:float=f.map.lift(p)
		var h:float=f.floor_map.lift(p)
		check(h>water and absf(h-span.level)<.025,"elevated span")
		var good:=0
		for y in range(-3,4):
			for x in range(-18,19,3):
				var at:=p+Vector2(x,y)
				if at.distance_to(f.world(f.screen(at)))<.29: good+=1
		check(good==91,"bridge mouse grid %d/91"%good)
		check(v.pick(f.screen(p))==id,"Alt on crossing")
		var ops:int=v.districts.operations
		f.landscape.write_prop(id,3,1)
		v.districts.update(v.rect,f.scale_factor,f.landscape.known)
		check(f.floor_map.lift(p)==water and v.districts.current[id].ends_with("_3"),"missing centre after break")
		check(v.districts.operations==ops+2,"only one replacement")
		check(f.world(f.screen(p)).distance_to(p)<.24,"reach the water through the gap")
		f.landscape.write_prop(id,0,2)
		v.districts.update(v.rect,f.scale_factor,f.landscape.known)
		check(f.map.lift(p)==water and f.floor_map.lift(p)==h and v.districts.current[id].ends_with("_0"),"repair without changing water")
		break

func paging():
	var f:=ui.field
	var v=f.volume
	var d=v.districts
	for k in 12:
		var at:=preload("res://tests/fixtures/battlefield.gd").FOCUS+Vector2(k-5,3.*sin(k*.5))*24.
		camera(at,6.25 if k>4 else 2.)
		var total:=0
		var ok:=true
		for key:String in d.members:
			var ids:Array=d.members[key]
			var batch:Geometry.Batch=d.geometry.batches[key]
			total+=batch.count
			if batch.count!=ids.size() or batch.count!=batch.table.visible_instance_count: ok=false
			for index in ids.size():
				var j:int=ids[index]
				if d.indices[j]!=index or d.current[j]!=key: ok=false
				if index==0 or index==ids.size()-1:
					var at3:Vector3=d.transforms[j].origin
					var gpu:Vector3=batch.table.get_instance_transform(index).origin
					if not at3.is_equal_approx(gpu): ok=false
		check(ok and total==d.current.size() and total==d.count,"scenery after incremental pan "+str(k))

func stale_map():
	# A/B custom map folders are reused across launches. Two tiny test images
	# distinguish valid pages from the current map's fallback material.
	var path_a:=ProjectSettings.globalize_path("res://../work/relief/page-check")
	var sub:=path_a+"/surface3d"
	DirAccess.make_dir_recursive_absolute(sub)
	var top:=Image.create(8,8,false,Image.FORMAT_RGBA8)
	top.fill(Color.RED)
	top.save_png(path_a+"/top.png")
	top.fill(Color.BLUE)
	top.save_png(sub+"/region.png")
	var meta:=FileAccess.open(sub+"/layout.json",FileAccess.WRITE)
	meta.store_string(JSON.stringify({"surface_build":"new","count":2,"tile":8}))
	meta.close()
	for matching in [true,false]:
		var source:=FileAccess.open(path_a+"/levels.json",FileAccess.WRITE)
		source.store_string(JSON.stringify({"surface_build":"new" if matching else "old"}))
		source.close()
		var loader=preload("res://view/volume/pages.gd").new()
		var material:=ShaderMaterial.new()
		material.shader=preload("res://view/volume/surface.gdshader")
		loader.setup(path_a,1000,material)
		var pixel:Color=loader.overview.get_image().get_pixel(2,2)
		check((pixel.b>.9 and loader.span>0.) if matching else (pixel.r>.9 and loader.span==0.),"map generation ID "+str(matching))
		loader.free()

func shadows():
	var v=ui.field.volume
	check(v.sun.shadow_enabled and v.sun.visible,"daylight shadows enabled")
	var before:Image=v.window.get_texture().get_image()
	v.sun.shadow_enabled=false
	await rest("no_shadow","--shade" in args)
	var after:Image=v.window.get_texture().get_image()
	var pixels:=0
	var difference:=0.
	for y in range(2,before.get_height(),4):
		for x in range(2,before.get_width(),4):
			var amount:float=after.get_pixel(x,y).get_luminance()-before.get_pixel(x,y).get_luminance()
			if amount>.01: pixels+=1
			difference=maxf(difference,amount)
	print("VOLUME shadow pixels ",pixels," peak ",difference)
	check(pixels>100,"real projected shadows")
	v.sun.shadow_enabled=true
	v.redraw()

func inspect_world(key:String,dir:String):
	Main.map_folder=dir
	ui=Main.new(Main.Layout.BRIDGE if key=="crossing" else Main.Layout.EMPTY)
	root.add_child(ui)
	ui.set_process_input(false)
	ui.set_process(false)
	ui.cursor=Vector2(-50,-50)
	ui.message=""
	var f:=ui.field
	var v=f.volume
	if not v:
		check(false,"No 3D world")
		ui.queue_free()
		await process_frame
		return
	check(v is Node3D and v.camera.projection==Camera3D.PROJECTION_ORTHOGONAL and v.camera.is_current(),"orthographic 3D camera")
	check(v.actors.moving.root==v and v.districts.geometry.root==v,"shared depth")
	check(not f.batch.texture and not f.ground.texture and not f.landscape.have_depth,"old projections disabled")
	check(v.districts.props==ui.session.scenery.positions.size() and v.districts.props>0,"scenery coverage")
	check(f.levels.span>0,"detailed material "+key)
	await rest(key+"_start")
	rays(key+"_start")
	if key=="crossing":
		span_test()
		if not ui.frame.pos.is_empty():
			camera(ui.frame.pos[0],13.)
			await rest("near")
			check(v.actors.moving.instances>=f.visible_count and f.visible_count>0,"real hulls and people")
			check(v.actors.moving.groups<f.visible_count*2,"batches")
			rays("units")
			await shadows()
		camera(preload("res://tests/fixtures/battlefield.gd").FOCUS,7.4)
		await rest("bridge")
		rays("bridge")
		camera(preload("res://tests/fixtures/battlefield.gd").FOCUS,2.4)
		await rest("wide")
		rays("wide")
		paging()
	else:
		var point:Vector2=Vector2.ONE*float(f.extent)*.5
		if not ui.frame.pos.is_empty(): point=ui.frame.pos[0]
		elif not ui.frame.get("points",[]).is_empty(): point=ui.frame.points[0]
		camera(point,6.7)
		await rest(key+"_detail")
		rays(key+"_detail")
		camera(point,2.4)
		await rest(key+"_middle",false)
		rays(key+"_middle")
	check(v.terrain.last_level>0 and f.levels.live.size()>0,"high-detail pages "+key)
	ui.queue_free()
	await process_frame
	await process_frame

func run():
	DirAccess.make_dir_recursive_absolute(path)
	stale_map()
	if "--custom-test" in args:
		await inspect_world("generated",ProjectSettings.globalize_path("res://../work/relief/custom"))
	if "--all" in args:
		await inspect_world("home","")
		for i in Main.WINTER.size():
			await inspect_world(Main.WINTER[i][0],Main.winter_folder(i))
	await inspect_world("crossing",Main.crossing_folder())
	print("VOLUME checks ",checks," failures ",errors)
	quit(1 if errors else 0)
