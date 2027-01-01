extends SubViewport
## One physical set. Each live screen has a local coordinate system for picking.
var lens:Camera3D
var surfaces:={}
var board=Rect2()
var model:Node3D
var station:="home"
var moving:=false
var elapsed:=0.
var duration:=0.
var start:Transform3D
var goal:Transform3D
var start_lens:float
var focal:=27.5
var goal_lens:float
var lift:=0.
var window:Vector2
const MODEL="res://assets/briefing.bin"

func build()->bool:
	world_3d=World3D.new()
	msaa_3d=Viewport.MSAA_DISABLED
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	var gltf=GLTFDocument.new()
	var state=GLTFState.new()
	var err=gltf.append_from_buffer(FileAccess.get_file_as_bytes(MODEL),"res://assets",state)
	if err!=OK:
		push_error("Briefing room import error %d"%err)
		return false
	model=gltf.generate_scene(state)
	if not model:return false
	paint_model()
	add_child(model)
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("111619")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("afc3d7")
	env.ambient_light_energy=.14
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure=1.
	world_3d.environment=env
	lens=Camera3D.new()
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
	occlusion.material_override.shader=preload("res://view/briefing/recess.gdshader")
	lens.add_child(occlusion)
	# These positions use Blender coordinates. Light the board from its
	# upper rail, the table from the screen and a small pool of warm light.
	key(Vector3(1.57,-1.55,2.81),Vector3(1.57,.08,1.91),"ffebcb",1.53,48,3.9,true)
	key(Vector3(-1.22,-.29,1.98),Vector3(-.51,-2.38,.88),"91d6ff",1.03,57,4.5,true)
	key(Vector3(1.16,-1.78,2.45),Vector3(.23,-2.23,.75),"ffcf9a",.89,43,3.8,true)
	key(Vector3(-.36,-2.37,1.),Vector3(-1.44,.02,1.88),"afdaff",.64,39,4.05,false)
	key(Vector3(-3.6,-3.3,2.38),Vector3(-.2,-2.2,.9),"83b5f6",.45,51,5.8,false)
	key(Vector3(.12,-4.85,2.98),Vector3(.5,-4.2,.32),"9abcd7",.23,57,5.2,false)
	return true

func paint_model():
	var shader=preload("res://view/briefing/paint.gdshader")
	var materials={}
	for part in model.find_children("*","MeshInstance3D",true,false):
		for i in part.mesh.get_surface_count():
			var src=part.mesh.surface_get_material(i) as StandardMaterial3D
			if not src:continue
			if src.emission_enabled:
				if src.resource_name.begins_with("Fluorescent") and part.name.begins_with("Diffuser"):
					var dim=src.duplicate()
					dim.emission_enabled=false
					dim.albedo_color=Color("364555")
					part.set_surface_override_material(i,dim)
				continue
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
	l.light_energy=energy*(.52 if RenderingServer.get_current_rendering_method()=="gl_compatibility" else 1.)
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

func mount(id:String,texture:Texture2D):
	var face:=MeshInstance3D.new()
	var quad:=QuadMesh.new()
	face.mesh=quad
	face.name=id
	face.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.albedo_texture=texture
	face.material_override=mat
	add_child(face)
	surfaces[id]=face
	match id:
		"screen":
			quad.size=Vector2(2.648,1.912)
			face.position=Vector3(-1.445,1.869,-.004)
		"terminal":
			# Left-hand tube on the equipment rack, in the cabinet's local frame.
			quad.size=Vector2(.376,.284)
			face.rotation.y=deg_to_rad(-12)
			face.position=Vector3(2.23,1.041,.166)+face.basis*Vector3(-.037,0,.255)
		"maps","deck":
			var chart:=id=="maps"
			quad.size=Vector2(1.024,.64)
			face.position=Vector3(.14,.795,3.16) if chart else Vector3(-.09,.795,4.26)
			face.basis=Basis(Vector3.UP,deg_to_rad(5. if chart else -6.))*Basis(Vector3.RIGHT,-PI/2.)
			quad.subdivide_width=15
			quad.subdivide_depth=11
			var stock:=ShaderMaterial.new()
			stock.shader=preload("res://view/briefing/stock.gdshader")
			stock.set_shader_parameter("page",texture)
			stock.set_shader_parameter("chart",chart)
			face.material_override=stock
			bind_folder(face,chart)

func block(parent:Node3D,at:Vector3,extent:Vector3,color:String):
	var piece:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=extent
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(color)
	mat.roughness=.72
	box.material=mat
	piece.mesh=box
	parent.add_child(piece)
	piece.position=at

func frame_for(id:String,zoom:float):
	goal_lens=27.5
	match id:
		"home":
			goal=Transform3D(Basis.IDENTITY,Vector3(0,1.46,4.55))
		"board":
			goal=Transform3D(Basis.IDENTITY,Vector3(.808,1.924,2.63)).looking_at(Vector3(1.55,1.855,-.13))
			goal_lens=30.
		"wide":
			goal=Transform3D(Basis.IDENTITY,Vector3(2.826,2.184,6.485)).looking_at(Vector3(-.313,1.272,1.149))
			goal_lens=24.
		"settings","quit":
			var center:Vector3=surfaces.screen.position
			var side:=.55 if id=="settings" else -.47
			goal=Transform3D(Basis.IDENTITY,center+Vector3(side,-.09,3.32)).looking_at(center)
			goal_lens=29.5+(zoom-1.)*10.
		"maps","deck":
			var card:MeshInstance3D=surfaces[id]
			# The viewing axis is close to vertical. Set the roll explicitly so
			# looking down never flips the camera or levels the folders abruptly.
			var turn:=Basis(Vector3.UP,atan2(-card.basis.x.z,card.basis.x.x))
			var axes:=turn*Basis(Vector3.RIGHT,deg_to_rad(-78. if id=="maps" else -81.))
			goal=Transform3D(axes,card.position+axes.z*1.19-axes.y*.017)
			goal_lens=31.4+(zoom-1.)*6.
		"lan":
			var crt:MeshInstance3D=surfaces.terminal
			goal=crt.transform.translated(crt.basis*Vector3(.028,.033,.56)).looking_at(crt.position)
			goal_lens=31.+(zoom-1.)*6.

func travel(id:String,zoom:float,snap:=false):
	station=id
	frame_for(id,zoom)
	start=lens.transform
	start_lens=focal
	var distance:=start.origin.distance_to(goal.origin)
	var turn:=start.basis.get_rotation_quaternion().angle_to(goal.basis.get_rotation_quaternion())
	duration=clampf(.34+distance*.102+turn*.27,.42,1.03)
	lift=clampf(distance*.09,0.,.38)
	if id in ["maps","deck"] or start.basis.z.y>.65:lift+=.14
	elapsed=0.
	moving=not snap and not start.is_equal_approx(goal)
	if not moving:advance(duration)

func advance(delta:float):
	elapsed=minf(elapsed+delta,duration)
	var t:=smoothstep(0.,1.,elapsed/duration)
	moving=elapsed<duration
	var pose:=start.interpolate_with(goal,t) if moving else goal
	pose.origin.y+=4.*t*(1.-t)*lift
	lens.transform=pose
	focal=lerpf(start_lens,goal_lens,t)
	reframe()

func resize_view(dim:Vector2):
	window=dim
	size=Vector2i(dim)
	reframe()

func reframe():
	lens.fov=rad_to_deg(2.*atan(maxf(20.25,36.*window.y/window.x)/(2.*focal)))
	if station=="home" and not moving:
		var a:=lens.unproject_position(Vector3(.37,2.65,-.09))
		var b:=lens.unproject_position(Vector3(2.88,1.07,-.09))
		board=Rect2(a,b-a).abs()
	render_target_update_mode=SubViewport.UPDATE_ONCE

func project_box(id:String,box:Rect2,dim:Vector2)->Rect2:
	var face:MeshInstance3D=surfaces[id]
	var result:Rect2
	for corner in [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]:
		var local:Vector2=(corner/dim-Vector2(.5,.5))*face.mesh.size
		var point:=lens.unproject_position(face.to_global(Vector3(local.x,-local.y,0)))
		result=Rect2(point,Vector2.ZERO) if corner==box.position else result.expand(point)
	return result

func pick(id:String,point:Vector2,dim:Vector2)->Vector2:
	var face:MeshInstance3D=surfaces[id]
	var ray:=face.basis.inverse()*lens.project_ray_normal(point)
	var eye:=face.to_local(lens.position)
	if ray.z>=-.001 or eye.z<=0.:return Vector2(-1,-1)
	var p:=eye-ray*(eye.z/ray.z)
	return (Vector2(p.x,-p.y)/face.mesh.size+Vector2(.5,.5))*dim


# Dimensions for the binder hardware are in the same units as the print.
func fitting(face:Node3D,x:float,y:float,z:float,w:float,h:float,d:float,paint:String):
	var at:=Vector3(x-800.,500.-y,z)*.00064
	block(face,at,Vector3(w,h,d)*.00064,paint)

func pin(face:Node3D,at:Vector3,r:float,tip:float,length:float,paint:String,angle:=0.):
	var part:=MeshInstance3D.new()
	var cyl:=CylinderMesh.new()
	cyl.radial_segments=8
	cyl.rings=0
	cyl.top_radius=tip*.00064
	cyl.bottom_radius=r*.00064
	cyl.height=length*.00064
	var steel:=StandardMaterial3D.new()
	steel.albedo_color=Color(paint)
	steel.roughness=.58
	cyl.material=steel
	part.mesh=cyl
	part.position=at*.00064
	part.rotation.x=angle
	face.add_child(part)

func bind_folder(face:Node3D,chart:bool):
	var cloth:="53553b" if chart else "404748"
	fitting(face,800,500,-32,1644,1040,32,"372d21")
	fitting(face,800,500,-14,1630,1026,17,cloth)
	fitting(face,281,500,-5,511,952,10,"a88953")
	fitting(face,1084,500,-4,991,968,9,"bfad80")
	fitting(face,553,500,7,26,982,13,"272b25")
	fitting(face,551,500,15,9,967,6,"999586")
	for y in [158,220,768,830]:
		fitting(face,555,y,21,100,12,11,"66645c")
		fitting(face,555,y-3,27,94,4,3,"ded2b5")
		for x in [506,604]:
			pin(face,Vector3(x-800,500-y,12),11,9,22,"3e403e",PI/2.)
	fitting(face,281,48,13,254,86,12,"464942")
	fitting(face,281,74,22,260,25,10,"898b7d")
	fitting(face,281,66,28,263,6,4,"d1cbb4")
	fitting(face,281,12,29,168,24,16,"242724")
	for x in [180,382]:pin(face,Vector3(x-800,464,24),11,9,8,"c8b998",PI/2.)
	fitting(face,1533,33,15,73,90,20,"292d31")
	fitting(face,1533,61,26,79,14,8,"7b827d")
	for x in [1510,1556]:fitting(face,x,2,31,6,76,5,"c1bbad")
	fitting(face,1533,-34,32,46,6,6,"b6aea2")
	# Hexagonal grease pencil on the desk next to the map case.
	var pen:=Node3D.new()
	face.add_child(pen)
	pen.position=Vector3(.55,-.051,-.037)
	pen.rotation.z=-.086 if chart else .073
	var lacquer:="bb3525" if chart else "c78b32"
	pin(pen,Vector3.ZERO,14,14,443,lacquer)
	pin(pen,Vector3(0,242,0),14,4,41,"deb779")
	pin(pen,Vector3(0,270,0),4,0,15,"85211c" if chart else "22201c")
	pin(pen,Vector3(0,-228,0),14,14,18,"867a57")
	pin(pen,Vector3(0,-247,0),13,13,20,"232825")
