extends SubViewport
## A studio camera on the actual gameplay meshes, with a neutral floor and
## no tactical UI. Everything in this viewport is local to a single viewer.
const West=preload("res://view/volume/expedition.gd")
const Geo=preload("res://view/volume/geometry.gd")
const StudioShader=preload("res://tests/nato_studio.gdshader")
const Deck=preload("res://tests/nato_floor.gdshader")
var camera:=Camera3D.new()
var root3:=Node3D.new()
var model:=Node3D.new()
var skin:=ShaderMaterial.new()
var floor_mat:=ShaderMaterial.new()
var body:MeshInstance3D
var turret:MeshInstance3D
var passengers:Array[MeshInstance3D]=[]
var subject:=2
var era:=2
var span:=1.
var anchor:=Vector3.ZERO
var height:=0.
var faces:=0
var gait:=-1
var deck:=MeshInstance3D.new()
var sun:=DirectionalLight3D.new()
var low:=false

func _init():
	world_3d=World3D.new()
	msaa_3d=Viewport.MSAA_4X
	render_target_update_mode=SubViewport.UPDATE_ALWAYS
	gui_disable_input=true
	add_child(root3)
	skin.shader=StudioShader
	floor_mat.shader=Deck
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.environment=Environment.new()
	camera.environment.background_mode=Environment.BG_COLOR
	camera.environment.background_color=Color("182627")
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	root3.add_child(camera)
	camera.make_current()
	var base:=PlaneMesh.new()
	base.size=Vector2.ONE*120.
	deck.mesh=base
	deck.material_override=floor_mat
	deck.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(deck)
	root3.add_child(model)
	sun.rotation_degrees=Vector3(-56.,-38.,0.)
	sun.shadow_enabled=true
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_normal_bias=.0
	sun.shadow_bias=1.28
	root3.add_child(sun)

func attach(key:String,point:=Vector3.ZERO) -> MeshInstance3D:
	var instance:=MeshInstance3D.new()
	instance.mesh=Geo.model(key)
	instance.position=point
	instance.material_override=skin
	instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	model.add_child(instance)
	faces+=Geo.weights[key]
	return instance

func select(id:int,year:int,distant:=false):
	for child in model.get_children(): child.free()
	turret=null
	face_reset()
	subject=id
	era=year
	low=distant and (id in West.HULLS or id in West.INFANTRY or id==25)
	var prefix:="small_" if low else ""
	if id in West.INFANTRY:
		body=attach(foot_key(0))
		gait=0
	elif id==25:
		body=attach(prefix+"atv1")
		if not low:
			for seat in West.SEATS: passengers.append(attach("passenger",seat))
	elif id in West.HULLS:
		body=attach(prefix+"west%d_%d"%[id,era])
		if id not in West.TRUCKS: turret=attach(prefix+"mount%d_%d"%[id,era],West.pivot(id,era))
	else:
		body=attach("wing%d_%d"%[id,era])
	var box:=body.get_aabb()
	if turret:
		var top:=turret.get_aabb()
		top.position+=turret.position
		box=box.merge(top)
	span=maxf(box.size.x,box.size.z)
	height=box.size.y
	if id in West.INFANTRY: span=2.3
	anchor=box.get_center()
	anchor.y=box.position.y+height*(.42 if id in West.HULLS or id==25 else .5)
	if id==25: anchor.y=.94
	if id in West.INFANTRY: anchor=Vector3(.21,.842,0.)
	var air:=id==18 or id in [21,22,23,24]
	var base_y:=box.position.y-.012*span if air else minf(box.position.y,0.)
	if air: base_y-=.066*span
	deck.position=Vector3(anchor.x,base_y,anchor.z)
	deck.scale=Vector3.ONE*span
	floor_mat.set_shader_parameter("shade_size",Vector2(box.size.x,box.size.z)/span)
	floor_mat.set_shader_parameter("airborne",air)
	camera.near=span*.018
	camera.far=span*13.
	sun.directional_shadow_max_distance=span*6.
	skin.set_shader_parameter("tint",Vector3(1.063,1.025,.97) if year==0 else (Vector3(.963,.991,1.034) if year==2 else Vector3.ONE))

func face_reset():
	passengers.clear()
	faces=0
	gait=-1

func foot_key(phase:int) -> String:
	var kit:=int({0:0,6:1,7:3}[subject])
	if low:
		return "small_rifleman0_%d_%d"%[kit,2 if phase==3 or (kit==3 and phase<=3) else (1 if phase>=4 and phase%4<2 else 0)]
	return "rifleman%d_%d_%d"%[era,kit,phase]

func orbit(azimuth:float,angle:float,magnify:float,shared_span:=0.):
	var target:=anchor
	var factor:=float(size.y)/size.x
	var s:=shared_span if shared_span>0. else span
	var full:=maxf(s*1.27*factor,s*.524+height*.672)
	if subject in West.INFANTRY: full=maxf(full,2.791)
	if subject==25: full=maxf(full,span*1.134)
	if subject>=21 and subject<=24: full=maxf(full,span*1.152)
	if subject==18: full=maxf(full,span*1.004)
	camera.size=full/magnify
	var look:=Vector3(sin(azimuth)*cos(angle),sin(angle),cos(azimuth)*cos(angle))
	camera.position=target+look*span*3.28
	camera.look_at(target)

func update(t:float,turn:float,action:bool,heads:int):
	if turret: turret.rotation.y=turn
	if subject in West.INFANTRY:
		var phase:=0
		if action: phase=4+floori(t*13.)%12
		elif subject==7: phase=3
		elif subject==6: phase=1
		if gait!=phase:
			var key:=foot_key(phase)
			body.mesh=Geo.model(key)
			faces=Geo.weights[key]
			gait=phase
	if subject==25 and not passengers.is_empty():
		faces=Geo.weights.atv1+heads*Geo.weights.passenger
		for i in passengers.size(): passengers[i].visible=i<heads
	var pitch:=.0
	if West.artillery(subject,era): pitch=West.ELEVATION*(.55+.45*sin(t*1.8) if action else .78)
	var kick:=.0
	if action and turret and subject!=20:
		kick=(.079 if subject in [1,3,8,9,12,19] else .284)*(1.-smoothstep(.036,.35,fposmod(t,1.69)))
	skin.set_shader_parameter("travel",t*1.27 if action else 0.)
	skin.set_shader_parameter("drive",Vector3(t,kick,pitch))
