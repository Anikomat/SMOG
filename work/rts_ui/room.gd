extends SubViewport
## Fixed cameras. Redraw the room only on view or size changes, not on menu hover.
var lens=Camera3D.new()
var mode=0
var screen=Rect2()
var board=Rect2()
var model:Node3D
var imprint=MeshInstance3D.new()
var path="res://../work/rts_ui/briefing.glb"

func build()->bool:
	world_3d=World3D.new()
	msaa_3d=Viewport.MSAA_DISABLED
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	var gltf=GLTFDocument.new()
	var state=GLTFState.new()
	var err=gltf.append_from_file(ProjectSettings.globalize_path(path).simplify_path(),state)
	if err!=OK:
		push_error("Briefing room import error %d"%err)
		return false
	model=gltf.generate_scene(state)
	if not model:return false
	paint_model()
	add_child(model)
	imprint.mesh=QuadMesh.new()
	imprint.mesh.size=Vector2(2.648,1.912)
	imprint.position=room_point(Vector3(-1.445,.004,1.869))
	imprint.material_override=StandardMaterial3D.new()
	imprint.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	imprint.visible=false
	add_child(imprint)
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("111619")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("afc3d7")
	env.ambient_light_energy=.33
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode=Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure=1.
	world_3d.environment=env
	add_child(lens)
	lens.near=.028
	lens.far=23.
	lens.make_current()
	var occlusion=MeshInstance3D.new()
	occlusion.mesh=QuadMesh.new()
	occlusion.mesh.size=Vector2(2.,2.)
	occlusion.extra_cull_margin=32.
	occlusion.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	occlusion.material_override=ShaderMaterial.new()
	occlusion.material_override.shader=room_shader("recess.gdshader")
	lens.add_child(occlusion)
	# Coordinates here use the Blender drawing's +Y towards the board.
	key(Vector3(1.58,-2.19,2.51),Vector3(1.6,.1,1.76),"ffe6c8",.39,46,4.65,true)
	key(Vector3(-1.3,-.28,1.98),Vector3(-.44,-2.45,.87),"8dc7ff",.59,68,5.,true)
	key(Vector3(2.8,-1.64,2.9),Vector3(.4,-2.,.83),"ffcb96",.72,50,5.9,true)
	key(Vector3(-3.5,-3.7,2.29),Vector3(-.13,-2.,1.1),"a3d8ef",.81,56,6.,false)
	key(Vector3(-.13,-4.67,2.96),Vector3(.58,-4.3,.38),"eeebd9",.58,67,5.5,false)
	key(Vector3(-.36,-2.37,1.),Vector3(-1.44,.02,1.88),"b3defb",.63,39,4.05,false)
	key(Vector3(0,-4.,2.75),Vector3(0,.2,1.15),"f8e1cd",.215,65,8.5,false)
	return true

func room_shader(file:String)->Shader:
	var shader=Shader.new()
	shader.code=FileAccess.get_file_as_string(ProjectSettings.globalize_path(path.get_base_dir().path_join(file)).simplify_path())
	return shader

func paint_model():
	var shader=room_shader("paint.gdshader")
	var materials={}
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var src=part.mesh.surface_get_material(i) as StandardMaterial3D
			if not src or src.emission_enabled:continue
			if not materials.has(src):
				var paint=ShaderMaterial.new()
				paint.shader=shader
				var c=src.albedo_color
				paint.set_shader_parameter("pigment",Vector3(c.r,c.g,c.b))
				if src.albedo_texture:
					paint.set_shader_parameter("textured",true)
					paint.set_shader_parameter("stock",src.albedo_texture)
					paint.set_shader_parameter("photograph",src.resource_name.begins_with("Archive"))
				materials[src]=paint
			part.set_surface_override_material(i,materials[src])

func key(from:Vector3,at:Vector3,tint:String,energy:float,angle:float,reach:float,shadows:bool):
	var l=SpotLight3D.new()
	add_child(l)
	l.position=room_point(from)
	l.look_at(room_point(at))
	l.light_color=Color(tint)
	l.light_energy=energy
	l.spot_angle=angle
	l.spot_range=reach
	l.spot_attenuation=1.14
	l.spot_angle_attenuation=.64
	l.shadow_enabled=shadows
	l.shadow_bias=.028
	l.shadow_normal_bias=.22
	l.light_specular=.34

func room_point(v:Vector3)->Vector3:
	return Vector3(v.x,v.z,-v.y)

func keep_slide(source:Viewport):
	# Copy only the last drawn menu slide when leaving the front camera.
	var image=source.get_texture().get_image()
	if image==null:return
	var crop=Rect2i(screen.grow(-2)).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	if not crop.has_area():return
	var frame=image.get_region(crop)
	frame.generate_mipmaps()
	imprint.material_override.albedo_texture=ImageTexture.create_from_image(frame)

func compose(dim:Vector2,idx:int):
	if not model:return
	# Paired source texels resolve to one painted pixel. Keep a finer
	# grid when inspecting the board, with integral scaling up to UHD.
	var pitch=maxi(1,roundi(dim.y/920.)) if idx==1 else maxi(2,roundi(dim.y/512.))
	size=Vector2i((dim/pitch).round())*2
	var native=dim/Vector2(size)
	mode=idx
	imprint.visible=idx==2 and imprint.material_override.albedo_texture!=null
	var aspect=dim.x/dim.y
	var pos=[Vector3(0,-4.55,1.46),Vector3(.808,-2.63,1.924),Vector3(2.826,-6.485,2.184)][idx]
	var target=[Vector3(0,0,1.46),Vector3(1.55,.13,1.855),Vector3(-.313,-1.149,1.272)][idx]
	lens.position=room_point(pos)
	lens.look_at(room_point(target))
	var focal=[27.5,30.,24.][idx]
	lens.fov=rad_to_deg(2.*atan(maxf(20.25,36./aspect)/(2.*focal)))
	if idx==0:
		var a=lens.unproject_position(room_point(Vector3(-2.77,.0105,2.8265)))
		var b=lens.unproject_position(room_point(Vector3(-.12,.0105,.9115)))
		screen=Rect2(a*native,(b-a)*native)
		var corner=lens.unproject_position(room_point(Vector3(.37,.09,2.65)))
		var end=lens.unproject_position(room_point(Vector3(2.88,.09,1.07)))
		board=Rect2(corner*native,(end-corner)*native)
	render_target_update_mode=SubViewport.UPDATE_ONCE
