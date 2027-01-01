extends Node3D
# A single world, orthographic camera, and depth attachment for all scene
# geometry. UI coordinates stay identical at every window size and zoom.
const Geom=preload("res://view/volume/geometry.gd")
const Landforms=preload("res://view/volume/landforms.gd")
const Districts=preload("res://view/volume/districts.gd")
const Particles=preload("res://view/volume/particles.gd")
const Actors=preload("res://view/volume/actors.gd")
const Meadow=preload("res://view/volume/meadow.gd")
const Streets=preload("res://view/volume/streets.gd")
const Forts=preload("res://view/volume/forts.gd")
const Sports=preload("res://view/volume/sports.gd")
const FreightYards=preload("res://view/volume/freight_yards.gd")
const Courts=preload("res://view/volume/courts.gd")
const Promenade=preload("res://view/volume/promenade.gd")
const Quays=preload("res://view/volume/quays.gd")
const Hex=preload("res://sim/hex_grid.gd")
const BASIS:=Basis(Vector3(.70710678,0.,-.70710678),Vector3(-.35355339,.866025404,-.35355339),Vector3(.61237244,.5,.61237244))
const SIZE:=preload("res://view/hud_layout.gd").FIELD
var view
var axes:=BASIS
var camera:=Camera3D.new()
var sun:=DirectionalLight3D.new()
var window:=SubViewport.new()
var reflection:=SubViewport.new()
var mirror:=Camera3D.new()
var occlusion:=MeshInstance3D.new()
var ink:=SubViewport.new()
var display:=TextureRect.new()
var contact:MultiMeshInstance2D
var structures:=ShaderMaterial.new()
var moving:=ShaderMaterial.new()
var edge:=ShaderMaterial.new()
var terrain:Landforms
var districts:Districts
var meadow:Meadow
var streets:Streets
var forts:Forts
var sports:Sports
var freight:FreightYards
var courts:Courts
var quays:Quays
var promenade:Promenade
var city_layers:Array=[]
var focus:MeshInstance3D
var focus_material:ShaderMaterial
var actors:Actors
var particles:Particles
var rect:=Rect2()
var sun_axis:=Vector4(-5.,0.,0.,0.)
var fog_clock:=-1
var shadow_range:=0.
var full:=true

func attach(f):
	view=f
	if f.view_sign<0.: axes=Basis.from_scale(Vector3(-1,1,-1))*BASIS
	ink.name="WheelPrints"
	ink.size=Vector2i(SIZE)
	ink.disable_3d=true
	ink.world_2d=World2D.new()
	ink.transparent_bg=true
	ink.render_target_update_mode=SubViewport.UPDATE_ONCE
	window.add_child(ink)
	window.name="FieldViewport"
	window.world_3d=World3D.new()
	window.size=view.scaler.internal
	window.render_target_update_mode=SubViewport.UPDATE_ONCE
	window.gui_disable_input=true
	window.msaa_3d=Viewport.MSAA_DISABLED
	window.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED
	window.positional_shadow_atlas_size=0
	# Dependencies must render before their consumer, even on a camera cut.
	view.scaler.world.add_child(window)
	window.add_child(self)
	name="Valley"
	camera.name="Ortho"
	camera.keep_aspect=Camera3D.KEEP_HEIGHT
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	var scene:=Environment.new()
	scene.background_mode=Environment.BG_COLOR
	scene.background_color=Color("071921")
	scene.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	scene.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	camera.environment=scene
	add_child(camera)
	camera.make_current()
	# Share the submitted models (including discovery and battle damage).
	# Layer 2 holds terrain, the depth pass and camera-facing effects.
	reflection.name="WaterReflection"
	reflection.world_3d=window.world_3d
	reflection.own_world_3d=false
	reflection.gui_disable_input=true
	reflection.transparent_bg=true
	reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED
	reflection.positional_shadow_atlas_size=0
	window.add_child(reflection)
	mirror.cull_mask=1
	mirror.keep_aspect=camera.keep_aspect
	mirror.environment=scene
	reflection.add_child(mirror)
	mirror.make_current()
	view.land.set_shader_parameter("reflection_map",reflection.get_texture())
	occlusion.name="ContactShade"
	var quad:=QuadMesh.new()
	quad.size=Vector2(2.,2.)
	occlusion.mesh=quad
	occlusion.layers=2
	occlusion.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	occlusion.extra_cull_margin=16384.
	var shade:=ShaderMaterial.new()
	shade.shader=preload("res://view/volume/contact_shade.gdshader")
	shade.render_priority=-120
	occlusion.material_override=shade
	camera.add_child(occlusion)
	occlusion.position.z=-1.
	sun.name="Sun"
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias=.029
	sun.shadow_normal_bias=1.14
	sun.light_angular_distance=0.
	add_child(sun)
	display.name="PixelFinish"
	display.texture=window.get_texture()
	display.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	display.mouse_filter=Control.MOUSE_FILTER_IGNORE
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	display.size=SIZE
	display.material=ShaderMaterial.new()
	display.material.shader=preload("res://view/volume/finish.gdshader")
	view.scaler.world.add_child(display)
	structures.shader=preload("res://view/volume/solid.gdshader")
	structures.set_shader_parameter("scenery",true)
	var grain=view.land.get_shader_parameter("brushes")
	if grain:
		structures.set_shader_parameter("brushes",grain)
		structures.set_shader_parameter("grain_ready",true)
	moving.shader=structures.shader
	edge.shader=preload("res://view/volume/unit_edge.gdshader")
	moving.next_pass=edge
	var heights:=ImageTexture.create_from_image(view.map.surface)
	for mat:ShaderMaterial in [view.land,structures,moving,edge]:
		mat.set_shader_parameter("period",Hex.PERIOD)
		mat.set_shader_parameter("fog",view.fog_texture)
		mat.set_shader_parameter("world_scale",view.map.world_scale)
		mat.set_shader_parameter("heights",heights)
	view.land.set_shader_parameter("decals",ink.get_texture())
	structures.set_shader_parameter("decals",ink.get_texture())
	# Footprints go into the ground texture, never onto the HUD.
	var dim:=PackedVector2Array(Actors.Geo.HALF_SIZE)
	dim[0]=Vector2(.61,.45)
	dim.append_array(PackedVector2Array([Vector2.ZERO,Vector2(3.4,1.62),Vector2(3.6,1.7)]))
	for surface in [view.land,structures,view.batch.material]:
		surface.set_shader_parameter("view_sign",view.view_sign)
	contact=view.batch
	contact.material.set_shader_parameter("footprint",dim)
	contact.material.set_shader_parameter("metre",view.METRE)
	contact.z_index=1
	ink.add_child(contact)
	terrain=Landforms.new(self,view)
	districts=Districts.new(self,view,structures)
	actors=Actors.new(self,view,moving)
	particles=Particles.new(self,view)
	view.levels.tile_loaded.connect(redraw)
	view.scaler.get_viewport().size_changed.connect(resize)

func build_city(data:Dictionary):
	if not data.get("city_blocks",false): return
	meadow=Meadow.new(self,view)
	view.landscape.materials.append(meadow.material)
	var ground:Dictionary=view.levels.alignments
	streets=Streets.new(self,view,structures,ground)
	forts=Forts.new(self,view,structures)
	forts.build(data,ground)
	sports=Sports.new(self,view,structures,ground)
	freight=FreightYards.new(self,view,structures,ground)
	courts=Courts.new(self,view,structures)
	quays=Quays.new(self,view,structures,ground)
	promenade=Promenade.new(self,view,structures)
	city_layers=[streets,forts,meadow,sports,freight,courts,quays,promenade]
	for layer in [forts,sports,freight,courts,quays,promenade]:
		layer.geometry.clearings=view.landscape.clearings
	streets.clearings=view.landscape.clearings
	meadow.clearings=view.landscape.clearings
	focus=MeshInstance3D.new()
	focus.name="MiniatureFocus"
	focus.mesh=occlusion.mesh
	focus.layers=2
	focus.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	focus.extra_cull_margin=16384.
	focus_material=ShaderMaterial.new()
	focus_material.shader=preload("res://view/volume/miniature_focus.gdshader")
	focus_material.render_priority=-121
	focus.material_override=focus_material
	focus.visible=false
	camera.add_child(focus)
	focus.position.z=-1.

func refresh_clearings():
	if not meadow: return
	meadow.invalidate_ground()
	streets.last_area=Rect2i(-1,-1,0,0)
	streets.light_revision=true
	for layer in [forts,sports,freight,courts,quays,promenade]:
		layer.level=-2
	if rect.has_area():
		for layer in city_layers: layer.update(rect,view.scale_factor)

# x mixes two world-locked integer grids. y preserves distant silhouettes.
# z reveals additional material values close up. w is the actual source scale.
static func detail_profile(zoom:float,ratio:float) -> Vector4:
	var z:=zoom*ratio
	var distant:=1.-smoothstep(.85,3.95,z)
	var detail:=smoothstep(2.25,12.25,z)
	# Keep the same onset at a given camera zoom, even on a scaled viewport.
	# Sub-native frames already cover more than one screen pixel per texel.
	var block:=smoothstep(2.15,8.5,zoom)*smoothstep(.42,.97,ratio)*.96
	return Vector4(block,distant,detail,ratio)

func resize():
	if not is_inside_tree(): return
	if window.size!=view.scaler.internal:
		window.size=view.scaler.internal
	if reflection.size!=window.size: reflection.size=window.size
	var scale:=Vector2(window.size)/SIZE
	var profile:=detail_profile(view.scale_factor,scale.y)
	var origin:Vector2=(view.ground.position*scale).round()
	for mat:ShaderMaterial in [view.land,moving,structures,edge,display.material]:
		mat.set_shader_parameter("pixel_profile",profile)
	display.material.set_shader_parameter("phase",origin.posmod(2.))
	occlusion.material_override.set_shader_parameter("pixels_per_unit",view.scale_factor*scale.y)
	ink.render_target_update_mode=SubViewport.UPDATE_ONCE
	redraw()

func reframe():
	resize()
	var z:float=view.scale_factor
	var at:Vector2=(SIZE*.5-view.ground.position)/z
	var distance:=SIZE.y*.912/z+terrain.max_h*2.31+255.
	# Camera translation is derived from the rounded logical origin. A point
	# (sqrt(2)*x, lift/cos(30), sqrt(2)*y) projects to x-y, .5*(x+y)-lift.
	camera.transform=Transform3D(axes,axes.x*at.x-axes.y*at.y+axes.z*(1.73205081*at.y+distance))
	camera.set_orthogonal(SIZE.y/z,.1,distance+SIZE.y/z+256.)
	# Reflect across y=0. Flip the image vertically in the water shader to
	# keep this camera right-handed, with the same horizontal projection.
	var flip:=Vector3(1.,-1.,1.)
	mirror.transform=Transform3D(Basis(axes.x*flip,-axes.y*flip,axes.z*flip),camera.position*flip)
	mirror.set_orthogonal(camera.size,camera.near,camera.far)
	occlusion.material_override.set_shader_parameter("depth_span",camera.far-camera.near)
	rect=Rect2(-view.ground.position/z,SIZE/z)
	terrain.refresh(rect,z)
	districts.update(rect,z,view.landscape.known)
	if meadow:
		for layer in city_layers: layer.update(rect,z)
		var ground:=spatial_point(terrain.contact(at))
		var focal:float=(camera.position-ground).dot(axes.z)
		focus_material.set_shader_parameter("lens",Vector4(camera.far,camera.far-camera.near,focal,1./camera.size))
		focus_material.set_shader_parameter("amount",smoothstep(4.5,12.,z))
	shadow_range=distance+SIZE.y/z+110.
	sun.directional_shadow_max_distance=shadow_range
	for mat:ShaderMaterial in [structures,moving,edge]: mat.set_shader_parameter("zoom",z)
	# The ink atlas is a flat ground projection. Reserve vertical room for
	# every visible hill without reallocating the texture on camera zoom.
	# Only the terrain/bridge shader projects that ink onto the mesh.
	var squash:=SIZE.y/(SIZE.y+z*terrain.max_h)
	ink.canvas_transform=Transform2D.IDENTITY.scaled(Vector2(1.,squash))
	var uv:=Vector4(view.ground.position.x,view.ground.position.y,z,squash)
	for mat:ShaderMaterial in [view.land,structures,moving,edge]:
		mat.set_shader_parameter("stamp_view",uv)
	sun_axis.x=-5.
	light()
	redraw()

func redraw():
	if districts and rect.has_area():
		districts.illuminate(rect,view.scale_factor,sun_axis.z,full)
	if full and view.scale_factor>1.25:
		reflection.render_target_update_mode=SubViewport.UPDATE_ONCE
	window.render_target_update_mode=SubViewport.UPDATE_ONCE

func light():
	var sky:Vector4=view.landscape.lighting
	if sky==sun_axis and full==view.landscape.enhanced:
		if meadow and meadow.craters!=view.map.craters: meadow.light(sky,full)
		return
	sun_axis=sky
	full=view.landscape.enhanced
	if meadow:
		meadow.light(sky,full)
		streets.light(sky,full)
		focus.visible=full and view.scale_factor>4.5
	occlusion.visible=full and view.scale_factor>1.25
	view.land.set_shader_parameter("reflecting",full and view.scale_factor>1.25)
	display.material.set_shader_parameter("day_sun",sky)
	var axis:=Vector3(-.69-sky.x,maxf(.32,.39+sky.y*1.22),-.69+sky.x).normalized()
	sun.look_at(-axis,Vector3.UP)
	sun.shadow_opacity=smoothstep(.80,1.52,view.scale_factor)*smoothstep(.05,.16,sky.z)
	sun.shadow_enabled=full and sun.shadow_opacity>.001
	display.material.set_shader_parameter("fine",full)
	contact.visible=full and view.scale_factor>2.

func begin(frame:Dictionary,alpha:float,intermediate:bool):
	light()
	if districts.changed:
		districts.update(rect,view.scale_factor,view.landscape.known)
	redraw()
	if frame.tick!=fog_clock or contact.visible:
		ink.render_target_update_mode=SubViewport.UPDATE_ONCE
		fog_clock=frame.tick
	for mat:ShaderMaterial in [moving,edge]:
		mat.set_shader_parameter("between",intermediate)
		if intermediate:
			var m=view.frames
			mat.set_shader_parameter("endpoints",m.texture)
			mat.set_shader_parameter("phase_pair",Vector2(m.base_alpha+1. if m.base_alpha<0. else m.base_alpha,m.current_alpha))
	if intermediate:
		actors.update_air(frame,alpha)
		actors.update_cars(frame,alpha,rect)
	else: actors.start(frame,alpha,rect)

func pick(pos:Vector2) -> int:
	var p:=pos*Vector2(window.size)/SIZE
	return districts.pick(camera.project_ray_origin(p),camera.project_ray_normal(p),(pos-view.ground.position)/view.scale_factor,view.landscape.known)

func spatial_point(p:Vector2) -> Vector3:
	return Vector3(p.x*1.41421356,view.floor_map.lift(p)*1.15470054,p.y*1.41421356)

func screen_of(p:Vector3) -> Vector2:
	return camera.unproject_position(p)*SIZE/Vector2(window.size)

func statistics() -> String:
	var faces:=terrain.triangles
	var draws:=1
	var street=view.landscape.aftermath
	if meadow:
		for layer in city_layers:
			faces+=layer.triangles
			draws+=layer.groups
		draws+=int(focus.visible)
	for entry:Geom in [districts.geometry,actors.moving,actors.escorts,actors.wings,actors.burnt,street.debris,street.stills,street.movement]:
		faces+=entry.triangles
		draws+=entry.groups
	for stream:Geom.Batch in [particles.fire,particles.dust,particles.streaks]:
		if stream.count:
			faces+=stream.count*2
			draws+=1
	return "3D   %d TRI    %d BATCH    %d TILE    %d PROP"%[faces,draws,terrain.count,districts.count]
