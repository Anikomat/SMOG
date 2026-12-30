extends SceneTree
# A camera-only depth inspection of a frozen exercise. This test is the
# only place the viewpoint can orbit. No orbit command exists in gameplay.
const Main=preload("res://view/main.gd")
const Exercise=preload("res://tests/fixtures/battlefield.gd")
const COUNT:=420
var folder:=ProjectSettings.globalize_path("res://../work/relief/orbit/")
var ui:Main

class ClearView extends Main:
	func _draw(): pass

func _init(): call_deferred("run")

func orbit(t:float):
	var f:=ui.field
	var v=f.volume
	var ease:=t*t*(3.-2.*t)
	var inwards:=sin(PI*ease)
	var around:=sin(TAU*ease)
	var az:=deg_to_rad(45.-38.*around)
	var high:=deg_to_rad(30.-9.*around+3.*inwards)
	var back:=Vector3(cos(az)*cos(high),sin(high),sin(az)*cos(high))
	var focus:=Vector2(487,498).lerp(Vector2(459,492),inwards)
	var at:Vector3=v.spatial_point(focus)
	v.camera.global_position=at+back*340.
	v.camera.look_at(at,Vector3.UP)
	v.camera.set_orthogonal(900./(7.48+10.4*inwards),.1,720.)
	v.sun.directional_shadow_max_distance=650.
	# Keep vertical smoke sheets face-on without changing their world base.
	for node in [v.particles.fire,v.particles.dust]:
		for j in node.count:
			var tf:Transform3D=node.table.get_instance_transform(j)
			var side:Vector3=v.camera.basis.x
			tf.basis=Basis(side*tf.basis.x.length(),tf.basis.y,side.cross(Vector3.UP))
			node.table.set_instance_transform(j,tf)
	v.redraw()

func run():
	var args:=OS.get_cmdline_user_args()
	var record:="--record" in args
	DirAccess.make_dir_recursive_absolute(folder+"frames")
	Main.map_folder=Exercise.folder()
	ui=ClearView.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var f:=ui.field
	var v=f.volume
	if not v:
		push_error("Use --world3d")
		quit(1)
		return
	var sim:=Main.Session.new(JSON.parse_string(FileAccess.get_file_as_string(Main.map_folder+"/map.json")))
	var b=sim._battle
	Exercise.setup(b)
	for tick in 43: b.step()
	ui.frame=sim._snapshot(false)
	ui.interp=1.
	f.scale_factor=4.95
	f.center=f.project(Vector2(470.,496.))
	f.reframe()
	ui.refresh()
	var state:=hash([ui.frame.pos,ui.frame.hp,ui.frame.zones,ui.frame.environment.stages])
	f.batch.visible=false
	# Ground marks, light maps and the directional shadow map stay on.
	# They must continue to agree with the original world-space contacts.
	v.terrain.refresh(v.rect.grow(102.),f.scale_factor)
	v.districts.update(v.rect.grow(102.),f.scale_factor,f.landscape.known)
	for k in 260:
		await process_frame
		if k>6 and not f.levels.is_processing(): break
	var n:=0
	for i in COUNT:
		if not record and i not in [0,124,210,282,337]: continue
		orbit(float(i)/(COUNT-1))
		await process_frame
		await RenderingServer.frame_post_draw
		var screen:=root.get_texture().get_image().get_region(Rect2i(Vector2i.ZERO,Vector2i(preload("res://view/hud_layout.gd").FIELD)))
		if i in [0,124,210,282,337]: screen.save_png(folder+"angle%d.png"%i)
		if record: screen.save_jpg(folder+"frames/%04d.jpg"%i,.98)
		n+=1
	var current:=hash([ui.frame.pos,ui.frame.hp,ui.frame.zones,ui.frame.environment.stages])
	print("VOLUME FINISHED ",n," at tick ",ui.frame.tick," unchanged ",current==state)
	ui.queue_free()
	await process_frame
	quit(0 if state==current and b.time==43 else 1)
