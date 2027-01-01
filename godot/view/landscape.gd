extends Node2D
# One sorted instance table drives albedo, contact, projected shadows and
# dynamic depth. Panning only changes four canvas transforms. Damage patches
# the affected instances without redrawing the terrain or rebuilding a tile.
const Props=preload("res://sim/field_objects.gd")
const Hex=preload("res://sim/hex_grid.gd")
const ATLAS_PREFIX:=[0,28,55,56,62]
const LAYER_SIZE:=68
const MAP_ASSETS:="res://assets/lod/"
const PROGRAM=preload("res://view/scenery.gdshader")
const ClassicLots=preload("res://view/classic_lots.gd")
var field
var traces=preload("res://view/battle_traces.gd").new()
var aftermath=preload("res://view/aftermath.gd").new()
var data:Dictionary
var quad:=QuadMesh.new()
var instances:=MultiMesh.new()
var normals:Texture2D
var lot_profiles:Texture2D
var classic_lots:ClassicLots
var deck:Texture2D
var sky:Texture2D
var sheets:=[]
var shadow_layers:=[]
var materials:Array[ShaderMaterial]=[]
var camera_materials:Array[ShaderMaterial]=[]
var zview:SubViewport
var atmosphere:=ColorRect.new()
var rain_mat:=ShaderMaterial.new()
var depth_layer:MultiMeshInstance2D
var ordering:=PackedInt32Array()
var known:=PackedByteArray()
const Crater=preload("res://sim/crater.gd")
var original_relief:={}
var craters:=PackedVector4Array()
var crater_texture:ImageTexture
var clearings:=preload("res://view/volume/clearings.gd").new()
var last_tick:=-1
var last_update:=-20.
var sim_clock:=0.
var dirty:=true
var enhanced:=true
var have_depth:=false
# Compact CPU silhouettes support Alt inspection without reading the GPU.
var silhouette:=BitMap.new()
var bridge_mask:=BitMap.new()
var boxes:Array[Rect2]=[]
var hit_bins:={}
const HIT_SIDE:=60.
var wind_state:={}
var lighting:=Vector4.ZERO
var drift:=Vector2.ZERO
var air_center:=Vector2.INF
var air_pan:=Vector2.ZERO
var air_scale:=1.
var props_count:=0
var last_weather:={}
var last_revision:=-1
var pending:={}
var soil_lit:=false
const CoveredAllies=preload("res://view/covered_allies.gd")
var veil:CoveredAllies

static func read_map(path:String,mips:=false) -> ImageTexture:
	var im:=Image.load_from_file(ProjectSettings.globalize_path(path))
	if im==null or im.is_empty(): return null
	if mips: im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func setup(f,catalogue:Dictionary,folder:String):
	field=f
	data=catalogue
	if data.get("city_blocks",false):
		veil=CoveredAllies.new()
		field.add_child(veil)
	original_relief={"heights":f.map.heights,"planes":f.map.planes,"steep":f.map.steep,
		"area":f.map.relief_area,"ray_height":f.map.ray_height,"has_relief":f.map.has_relief}
	quad.size=Vector2.ONE
	sky=read_map(MAP_ASSETS+"clouds.png")
	materials.append(field.land)
	if field.volume:
		materials.append(field.volume.structures)
		materials.append(field.volume.moving)
		materials.append(field.volume.edge)
	else:
		materials.append(field.batch.material)
		field.batch.material.set_shader_parameter("canvas",field.SIZE)
	if FileAccess.file_exists(folder+"/illumination.png") and FileAccess.file_exists(folder+"/horizon.png"):
		soil_lit=true
		field.land.set_shader_parameter("relief",read_map(folder+"/illumination.png"))
		field.land.set_shader_parameter("horizons",read_map(folder+"/horizon.png"))
		field.land.set_shader_parameter("baked",true)
	traces.setup(field)
	aftermath.setup(field,data)
	add_child(aftermath)
	if field.volume:
		field.volume.districts.build(data)
		field.volume.build_city(data)
		props_count=field.volume.districts.props
		known.resize(props_count)
	elif not data.is_empty() and not data.positions.is_empty():
		build_table()
		var objects:=read_map(MAP_ASSETS+"objects.png",true)
		deck=read_map(MAP_ASSETS+"bridge.png",true)
		silhouette.create_from_image_alpha(Image.load_from_file(ProjectSettings.globalize_path(MAP_ASSETS+"objects.png")),.4)
		bridge_mask.create_from_image_alpha(Image.load_from_file(ProjectSettings.globalize_path(MAP_ASSETS+"bridge.png")),.4)
		normals=read_map(MAP_ASSETS+"object_surface.png")
		shadow_layers.append(add_sheet(2,read_map(MAP_ASSETS+"contact.png",true)))
		shadow_layers.append(add_sheet(1,objects))
		add_sheet(0,objects)
		zview=SubViewport.new()
		zview.size=Vector2i(field.SIZE)
		zview.disable_3d=true
		zview.transparent_bg=true
		zview.render_target_update_mode=SubViewport.UPDATE_DISABLED
		zview.world_2d=World2D.new()
		add_child(zview)
		depth_layer=add_sheet(3,objects,zview)
		field.batch.material.set_shader_parameter("canopy",zview.get_texture())
		have_depth=true
	# Placed after the unit mesh and below all command controls.
	rain_mat.shader=preload("res://view/precipitation.gdshader")
	atmosphere.material=rain_mat
	atmosphere.mouse_filter=Control.MOUSE_FILTER_IGNORE
	atmosphere.size=field.SIZE
	atmosphere.visible=false
	field.add_child(atmosphere)
	rain_mat.set_shader_parameter("canvas",field.SIZE)
	materials.append(rain_mat)
	camera_materials.append(rain_mat)
	for mat in materials: mat.set_shader_parameter("sky_noise",sky)
	traces.bind_lighting()

func add_sheet(pass_index:int,texture:Texture2D,parent:Node=self) -> MultiMeshInstance2D:
	var sheet:=MultiMeshInstance2D.new()
	var mat:=ShaderMaterial.new()
	mat.shader=PROGRAM
	mat.set_shader_parameter("pass_id",pass_index)
	if lot_profiles:
		mat.set_shader_parameter("lots",lot_profiles)
		mat.set_shader_parameter("lot_metres",Vector2(ClassicLots.METRES,ClassicLots.HEIGHT_METRES))
	mat.set_shader_parameter("surface_map",normals)
	mat.set_shader_parameter("bridge",deck)
	mat.set_shader_parameter("fog",field.fog_texture)
	mat.set_shader_parameter("period",Hex.PERIOD)
	materials.append(mat)
	camera_materials.append(mat)
	sheet.texture=texture
	sheet.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	sheet.multimesh=instances
	sheet.material=mat
	parent.add_child(sheet)
	sheets.append(sheet)
	return sheet

# Profiled urban lots and rotated parcels share one immutable table for
# colour, both shadows, depth and picking. Ordinary sprites use the atlas.
func angled(j:int) -> bool:
	return classic_lots.active[j]!=0

func build_table():
	var xy:PackedVector2Array=data.positions
	var types:PackedByteArray=data.kind
	var size:PackedVector3Array=data.dimensions
	props_count=xy.size()
	classic_lots=ClassicLots.new(props_count)
	var city:bool=data.get("city_blocks",false)
	known.resize(props_count)
	boxes.resize(props_count)
	ordering.resize(props_count)
	instances.transform_format=MultiMesh.TRANSFORM_2D
	instances.use_custom_data=true
	instances.mesh=quad
	var sorted:=[]
	var pp:=PackedVector2Array()
	pp.resize(props_count)
	for j in props_count:
		if types[j]==Props.ROCK: continue
		pp[j]=field.map.project(xy[j])
		var base:=pp[j].y
		if types[j]==Props.HOUSE:
			classic_lots.add(field.map,j,xy[j],size[j],data.style[j],data.yaw[j] if data.has("yaw") else 0.,city)
		if angled(j):
			var size3:=size[j]
			var angle:float=data.yaw[j] if data.has("yaw") else 0.
			var axis:=Vector2.from_angle(angle)
			base+=(absf(axis.x+axis.y)*size3.x+absf(axis.x-axis.y)*size3.y)*.25
		elif types[j]==Props.HOUSE: base+=(size[j].x+size[j].y)*.25
		if types[j]==Props.BRIDGE: base-=22.
		sorted.append(Vector2(base,j))
	if classic_lots.image: lot_profiles=ImageTexture.create_from_image(classic_lots.image)
	sorted.sort()
	instances.instance_count=sorted.size()
	for idx in sorted.size():
		var j:=int(sorted[idx].y)
		ordering[j]=idx
		var dims:=size[j]
		var span:=Vector2.ONE
		match types[j]:
			Props.TREE: span=Vector2.ONE*dims.z*1.60
			Props.HOUSE:
				var w:=dims.x+dims.y
				span=Vector2(w*1.55,(w*.50+dims.z*1.19)*1.46)
				if angled(j):
					var axis:=Vector2.from_angle(data.yaw[j] if data.has("yaw") else 0.)
					var c:=absf(axis.x-axis.y)
					var s:=absf(axis.x+axis.y)
					var depth:=(s*dims.x+c*dims.y)*.25+1.
					span.x=c*dims.x+s*dims.y+2.
					span.y=maxf(depth/.265625,(depth+dims.z)/.734375)
			Props.BRIDGE: span=Vector2.ONE*dims.x*(128./96.)
			Props.SERVICE:
				span=Vector2.ONE*dims.z*[2.36,1.82,3.50,3.4,7.2,1.69][data.style[j]]
		var tf:=Transform2D.IDENTITY.scaled(span)
		tf.origin=pp[j]-Vector2(0.,span.y*.234375)
		var r:=Rect2(tf.origin-span*.5,span)
		boxes[j]=r
		var low:=Vector2i((r.position/HIT_SIDE).floor())
		var high:=Vector2i((r.end/HIT_SIDE).floor())
		for y in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				var cell:=Vector2i(x,y)
				if not hit_bins.has(cell): hit_bins[cell]=[]
				hit_bins[cell].append(j)
		instances.set_instance_transform_2d(idx,tf)
		write_prop(j,0,-200)

func write_prop(j:int,stage:int,tick:int):
	field.map.structures.set_closed(j,stage<3)
	if field.volume:
		known[j]=stage
		field.volume.districts.set_stage(j)
		dirty=true
		return
	if data.kind[j]==Props.ROCK: return
	# State 4 is a display-only absence. Never address a fourth damage
	# sprite, and remove the same instance from depth and shadow passes.
	if stage==4 or known[j]==4:
		var tf:=Transform2D.IDENTITY.scaled(Vector2.ZERO if stage==4 else boxes[j].size)
		tf.origin=boxes[j].get_center()
		instances.set_instance_transform_2d(ordering[j],tf)
		if stage==4:
			known[j]=stage
			dirty=true
			return
	var p:Vector2=data.positions[j]
	var tile:int=ATLAS_PREFIX[data.kind[j]]+data.style[j]+LAYER_SIZE*stage
	if angled(j): tile=-tile
	var flip:bool=tile>=0 and data.kind[j]==Props.HOUSE and data.dimensions[j].y>data.dimensions[j].x
	instances.set_instance_custom_data(ordering[j],Color(tile,(p.x+p.y)*.5,float(-j-1 if flip else j),tick))
	known[j]=stage
	dirty=true

func reframe():
	traces.reframe()
	aftermath.reframe()
	# Atmospheric particles live in display pixels. Integrate the camera's
	# translation only. Zooming in place must not move them half a map.
	if air_center.is_finite():
		air_pan+=(field.center-air_center)*minf(air_scale,field.scale_factor)
	air_scale=field.scale_factor
	air_center=field.center
	rain_mat.set_shader_parameter("pan",air_pan)
	for sheet in sheets:
		sheet.position=field.ground.position
		sheet.scale=Vector2.ONE*field.scale_factor
	for mat in camera_materials:
		mat.set_shader_parameter("origin",field.ground.position)
		mat.set_shader_parameter("zoom",field.scale_factor)
	var active:bool=have_depth and field.scale_factor*field.map.world_scale>=.56
	if field.volume:
		field.volume.reframe()
	else: field.batch.material.set_shader_parameter("use_canopy",active)
	if active:
		zview.render_target_update_mode=SubViewport.UPDATE_ONCE
	for s in shadow_layers: s.visible=enhanced
	dirty=true

func visible_here(p:Vector2) -> bool:
	var a:=Hex.at(p)
	return a.x>=0 and a.y>=0 and a.x<field.fog.get_width() and a.y<field.fog.get_height() and field.eyes.get_pixelv(a).a>.75

# The sight tool uses the player's last observation of structural damage.
# Moving smoke has no memory and is never projected through the fog.
func sync_sight(env:Dictionary):
	var map=field.map
	map.visibility=env.climate.vision
	map.atomic_visibility=1.-float(env.climate.get("dust",0.))
	var soil:Dictionary=env.ground
	var pitch:float=map.pitch
	var w:int=map.width
	for k in soil.cells:
		if map.tiles[k]==soil.soil[k] and map.obscurity[k]==soil.obscurity[k]: continue
		var center:=(Vector2(k%w,k/w)+Vector2.ONE*.5)*pitch
		if not visible_here(center) and not (map.deformation and map.deformation.cleared(center)): continue
		map.tiles[k]=soil.soil[k]
		map.obscurity[k]=soil.obscurity[k]
	var mask:=PackedByteArray()
	for k in env.smoke_cells:
		var corner:=Vector2(k%w,k/w)*pitch
		if not visible_here(corner+Vector2.ONE*(pitch*.5)): continue
		if mask.is_empty(): mask.resize(map.tiles.size())
		mask[k]=env.smoke[k]
	if mask!=map.smoke: map.put_smoke(mask,env.smoke_cells)

func sync_props(env:Dictionary):
	if props_count==0: return
	if env.revision!=last_revision:
		for j in env.changes:
			if j>=known.size(): continue
			if env.cleared.has(j):
				pending.erase(j)
				if known[j]!=4: write_prop(j,4,env.time)
			elif known[j]!=env.stages[j]: pending[j]=true
		last_revision=env.revision
	# A newly collapsed roof is not an enemy contact through the fog.
	for j:int in pending.keys():
		if not visible_here(data.positions[j]) and not (field.map.deformation and field.map.deformation.cleared(data.positions[j])): continue
		if env.stages[j]>=2: traces.announce(data.positions[j],data.kind[j],env.at[j],env.time)
		write_prop(j,env.stages[j],env.at[j])
		pending.erase(j)

func set_quality(value:bool):
	enhanced=value
	for mat in materials: mat.set_shader_parameter("fine",value)
	last_tick=-1
	reframe()

func sync_relief(env:Dictionary):
	if craters==env.craters: return
	craters=env.craters
	var shape:Dictionary=original_relief if craters.is_empty() else env.relief
	field.map.show_relief(craters,shape)
	if not craters.is_empty() and not field.map.deformation: field.map.sync_deformation(craters)
	var atlas:Crater=field.map.deformation
	if field.floor_map!=field.map: field.floor_map.show_relief(craters,shape,atlas)
	field.frames.key_zoom=-1.
	if field.volume:
		field.volume.districts.invalidate()
	var targets:=[field.land]
	if field.volume: targets.append_array([field.volume.moving,field.volume.edge])
	else: targets.append(field.batch.material)
	if atlas:
		if not crater_texture: crater_texture=ImageTexture.create_from_image(atlas.image)
		else: crater_texture.update(atlas.image)
	else: crater_texture=null
	for mat:ShaderMaterial in targets:
		mat.set_shader_parameter("crater_map",crater_texture)
		mat.set_shader_parameter("crater_pitch",atlas.pitch if atlas else 0.)
	traces.changed=true
	dirty=true

func present(frame:Dictionary,alpha:float):
	if not frame.has("environment"): return
	var env:Dictionary=frame.environment
	var climate:Dictionary=env.climate
	var cleared_ground:=clearings.sync(env)
	var now:float=maxf(0.,frame.tick+alpha-1.)*.2
	var tick:int=frame.tick
	var new_tick:bool=last_tick!=tick or last_weather!=climate or wind_state.get("hour",-1.)!=env.hour
	if new_tick or craters!=env.craters or (props_count>0 and last_revision!=env.revision):
		sync_relief(env)
		if tick<last_tick:
			# Excavated props are absent from the current draw list. A rewind
			# must reinsert them even if the camera stays in the same bucket.
			if field.volume:
				field.volume.districts.invalidate()
			for i in known.size():
				if known[i]!=0: write_prop(i,0,-200)
			field.map.tiles=field.map.ground_type.duplicate()
			field.map.obscurity.fill(0)
			pending.clear()
			last_revision=-1
		last_tick=tick
		last_weather=climate
		wind_state=env
		sync_sight(env)
		sync_props(env)
		var angle:float=(env.hour-6.)*PI/12.
		var height:=sin(angle)
		var day:=smoothstep(-.22,.25,height)
		lighting=Vector4(-cos(angle),maxf(.025,height*(.70 if climate.cold else .94)),day,(1.-smoothstep(.04,.62,height))*day)
		var air:=Vector4(climate.clouds,climate.mist,climate.rain,climate.snow)
		var flash:=maxf(0.,1.-(tick-climate.flash)/2.)*.43 if enhanced else 0.
		var soil:=Vector4(climate.wet,climate.pack,flash,float(climate.cold))
		var wind:Vector2=climate.wind
		drift=field.flat(climate.drift)
		var cloud_velocity:Vector2=field.flat(wind/preload("res://sim/pace.gd").METRES)
		for mat in materials:
			mat.set_shader_parameter("weather",air)
			mat.set_shader_parameter("surface_state",soil)
			mat.set_shader_parameter("sun",lighting)
			mat.set_shader_parameter("breeze",wind)
			mat.set_shader_parameter("cloud_offset",drift)
			mat.set_shader_parameter("cloud_velocity",cloud_velocity)
			mat.set_shader_parameter("climate_seconds",tick*.2)
		atmosphere.visible=enhanced and (air.y>.12 or air.z+air.w>.005)
	if cleared_ground and field.volume: field.volume.refresh_clearings()
	if new_tick or dirty: traces.present(frame,env,now)
	aftermath.present(frame,now)
	if sim_clock!=now or new_tick:
		sim_clock=now
		if traces.on: traces.lamps.material.set_shader_parameter("seconds",now)
		for mat in materials: mat.set_shader_parameter("seconds",now)
	if have_depth and (dirty or absf(now-last_update)>.175) and field.scale_factor*field.map.world_scale>=.56:
		if not frame.pos.is_empty():
			zview.render_target_update_mode=SubViewport.UPDATE_ONCE
			last_update=now
	dirty=false

func reveal_friendly(c):
	if veil:
		veil.present(self,c.frame,c.selected,c.cursor,not c.air_mode and not c.big_map and c.popup=="")

func pick(screen:Vector2) -> int:
	if field.volume: return field.volume.pick(screen)
	var q:Vector2=(screen-field.ground.position)/field.scale_factor
	var cell:=Vector2i((q/HIT_SIDE).floor())
	if not hit_bins.has(cell): return -1
	var list:Array=hit_bins[cell]
	for k in range(list.size()-1,-1,-1):
		var i:int=list[k]
		if known[i]>=4: continue
		var r:=boxes[i]
		if not r.has_point(q): continue
		if angled(i):
			var offset:=q-(r.position+r.size*Vector2(.5,.734375))
			if classic_lots.hit(i,offset,known[i]): return i
			continue
		var uv:Vector2=(q-r.position)/r.size
		if data.kind[i]==Props.BRIDGE:
			var texel:=Vector2i(uv*512.)+Vector2i(0,known[i]*512)
			if bridge_mask.get_bitv(texel): return i
			continue
		var slot:int=ATLAS_PREFIX[data.kind[i]]+data.style[i]+LAYER_SIZE*known[i]
		var texel:=Vector2i(uv*128.)
		if data.kind[i]==Props.HOUSE and data.dimensions[i].y>data.dimensions[i].x: texel.x=127-texel.x
		var pixel:=texel+Vector2i(slot%16,slot/16)*128
		if silhouette.get_bitv(pixel): return i
	return -1
