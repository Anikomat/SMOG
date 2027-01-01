extends Node2D
const ActorBatch=preload("res://view/volume/actors.gd")
const Altimetry=preload("res://sim/terrain.gd")
const AirDisplay=preload("res://view/air_display.gd")
const Rhythm=preload("res://view/rhythm.gd")
const Geo = preload("res://view/model_geo.gd")
const DT := preload("res://sim/battle.gd").DT
const MODEL_SCALE := .79
const MAX_ZOOM := 48.
const METRE := sqrt(2.)/preload("res://sim/pace.gd").METRES
const PERSON_MIN := 3.72*MODEL_SCALE
const HULL_MIN := 2.21*MODEL_SCALE
const HUMAN_SPAN := 4.8
const HULL_SPAN := 18.4
const Hud:=preload("res://view/hud_layout.gd")
const SIZE:=Hud.FIELD
const FIT_HEIGHT:=minf((Hud.VIEW.size.x-140.)*.5,Hud.VIEW.size.y-110.)
var map
var flight_levels:AirDisplay.FlightLevels
var floor_map:Altimetry # Surface actors stand on, including intact bridge decks.
var spatial_requested:=false
var volume
var center := Vector2(0,800)
var scale_factor := 0.43
var ground := Sprite2D.new()
var batch := MultiMeshInstance2D.new()
var mesh := MultiMesh.new()
var visible_count := 0
var hover_count:=0
var weapon_positions:Dictionary={}
var hover_ids:=PackedInt32Array()
var hover_points:=PackedVector2Array()
var hover_poses:=PackedInt32Array()
var extent := 1600
# Only the display basis changes. Positions, heights and orders are always
# expressed in the host's coordinates. North remains the same map edge.
var view_sign:=1.

func flat(p:Vector2) -> Vector2:
	return Vector2(p.x-p.y,(p.x+p.y)*.5)*view_sign

func chart_point(p:Vector2) -> Vector2:
	# A half turn is its own inverse, including for off-map aircraft.
	return Vector2.ONE*extent-p if view_sign<0. else p
var detail: Texture2D
var overhead: Texture2D
var depth: Texture2D
const Hex = preload("res://sim/hex_grid.gd")
var hex: Hex
var scaler:=preload("res://view/fsr/upscaler.gd").new()
var ground_art:=preload("res://view/ground_materials.gd").new()
var landscape:=preload("res://view/landscape.gd").new()
var frames:=preload("res://view/motion_frames.gd").new()
var levels := preload("res://view/levels.gd").new()
var fog: Image
# A fading display trail must not grant vision of newly destroyed objects.
# Each mask comes from one simulation step regardless of presentation FPS.
const FADE_TICKS:=6
var eyes:Image
var seen_frames:Array[Image]=[]
var shade:Array[Image]=[]
var stamps:=PackedInt32Array()

var memory: Image
var fog_texture: ImageTexture
var owners: ImageTexture
var land := ShaderMaterial.new()
var seen_tick := -10
var last_vision:=-1.
var vision_mask:=preload("res://view/vision_mask.gd").new()

func reveal(frame: Dictionary):
	if frame.tick < seen_tick:
		memory.fill(Color.BLACK)
		stamps.fill(-100)
		seen_tick = -10
	var vision:float=frame.environment.climate.vision if frame.has("environment") else 1.
	if frame.tick==seen_tick and vision==last_vision: return
	last_vision=vision
	seen_tick=frame.tick
	var frame_slot:=posmod(seen_tick,FADE_TICKS+1)
	eyes=seen_frames[frame_slot]
	stamps[frame_slot]=seen_tick
	fog.copy_from(memory)
	var full:=Rect2i(Vector2i.ZERO,fog.get_size())
	for age in range(FADE_TICKS,0,-1):
		var index:=posmod(seen_tick-age,FADE_TICKS+1)
		if stamps[index]!=seen_tick-age: continue
		fog.blit_rect_mask(shade[age-1],seen_frames[index],full,Vector2i.ZERO)
	vision_mask.paint(frame,eyes,memory,map)
	fog.blit_rect_mask(eyes,eyes,full,Vector2i.ZERO)
	fog_texture.update(fog)
	owners.update(Image.create_from_data(hex.width,hex.rows,false,Image.FORMAT_R8,frame.zones))

func project(p: Vector2) -> Vector2:
	return flat(p)-Vector2(0.,floor_map.lift(p))


func setup(terrain, folder := "", scenery:={}, world_3d:=false,reverse_view:=false):
	map = terrain
	floor_map = map
	extent = map.extent
	center = Vector2(0,extent*.5)
	scale_factor = FIT_HEIGHT/extent
	var dir := ("res://assets" if folder.is_empty() else folder)+"/lod"
	map.load_surface(dir)
	flight_levels=AirDisplay.FlightLevels.new(map)
	# The main scene uses 3D. Standalone test harnesses can opt in explicitly.
	var args:=OS.get_cmdline_user_args()
	spatial_requested="--world3d" in args or (world_3d and "--world2d" not in args)
	if spatial_requested and map.surface and ActorBatch.Geometry.available():
		view_sign=-1. if reverse_view else 1.
		volume=load("res://view/volume/stage.gd").new()
		levels.free()
		levels=load("res://view/volume/pages.gd").new()
		overhead=ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(dir+"/top.png")))
	elif folder.is_empty():
		detail = load("res://assets/detail.png")
		depth = load("res://assets/depth.png")
		overhead = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path("res://assets/lod/top.png")))
	else:
		detail = ImageTexture.create_from_image(Image.load_from_file(folder+"/detail.png"))
		depth = ImageTexture.create_from_image(Image.load_from_file(folder+"/depth.png"))
		overhead = ImageTexture.create_from_image(Image.load_from_file(folder+"/lod/top.png" if FileAccess.file_exists(folder+"/lod/top.png") else folder+"/overhead.png"))
	hex=Hex.new(extent)
	fog=Image.create(hex.width,hex.rows,false,Image.FORMAT_RGBA8)
	memory=fog.duplicate()
	stamps.resize(FADE_TICKS+1)
	stamps.fill(-100)
	for i in FADE_TICKS+1:
		seen_frames.append(fog.duplicate())
		if i==0: continue
		var fade:Image=fog.duplicate()
		var light:=lerpf(1.,.38,smoothstep(0.,FADE_TICKS+1.,i))
		fade.fill(Color(light,light,light,1.))
		shade.append(fade)
	eyes=seen_frames[0]
	fog_texture=ImageTexture.create_from_image(fog)
	owners=ImageTexture.create_from_image(Image.create(hex.width,hex.rows,false,Image.FORMAT_R8))
	land.shader = load("res://view/volume/surface.gdshader") if volume else preload("res://view/terrain.gdshader")
	land.set_shader_parameter("extent",extent)
	land.set_shader_parameter("world_scale",map.world_scale)
	land.set_shader_parameter("fog",fog_texture)
	land.set_shader_parameter("ownership",owners)
	if not volume:
		land.set_shader_parameter("depthmap",depth)
		ground.material=land
	add_child(scaler)
	scaler.world.add_child(ground)
	land.set_shader_parameter("period",Hex.PERIOD)
	levels.setup(dir,extent,land)
	ground_art.apply(land,map.source_extent,levels.alignments)
	levels.tile_loaded.connect(scaler.refresh_tiles)
	scaler.world.add_child(levels)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.use_custom_data = true
	mesh.mesh = quad
	batch.multimesh = mesh
	batch.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS

	var mat := ShaderMaterial.new()
	batch.material=mat
	if volume:
		mat.shader=preload("res://view/volume/contact_shadow.gdshader")
		volume.attach(self)
		add_child(landscape)
	else:
		mat.shader=preload("res://view/units.gdshader")
		mat.set_shader_parameter("extent",extent)
		mat.set_shader_parameter("depthmap",depth)
		mat.set_shader_parameter("marchers",load("res://assets/marchers.png"))
		mat.set_shader_parameter("mounts",load("res://assets/mounts.png"))
		mat.set_shader_parameter("generations",load("res://assets/era_mounts.png"))
		mat.set_shader_parameter("defence",load("res://assets/air_defence.png"))
		mat.set_shader_parameter("pivots",PackedVector4Array(Geo.MOUNTS))
		scaler.world.add_child(landscape)
		batch.texture=load("res://assets/army.png")
	mat.set_shader_parameter("world_scale",map.world_scale)
	if not volume: add_child(batch)
	landscape.setup(self,scenery,dir)
	# The city's placers consume the same decoded alignments as the ground
	# shader during setup. Release the manifest once all spatial bins exist.
	levels.alignments={}
	ground.centered=false
	fit_map()

func fit_map():
	scale_factor=FIT_HEIGHT/extent
	focus_on(Vector2.ONE*extent*.5)

func focus_on(p:Vector2):
	center=project(p)+(SIZE*.5-Hud.VIEW.get_center())/scale_factor
	reframe()

func reframe():
	var target:Vector2=contact(center)
	if target.x<=1 or target.y<=1 or target.x>=extent-1 or target.y>=extent-1: center=project(target)
	ground.position = (SIZE * .5-center*scale_factor).round()
	if not volume:
		ground.texture=levels.overview if scale_factor<.88 and levels.overview else detail
		ground.offset=Vector2(-ground.texture.get_width()*.5,0)
		ground.scale = Vector2.ONE * (extent*scale_factor/ground.texture.get_height())
		land.set_shader_parameter("origin",ground.position)
		land.set_shader_parameter("zoom",scale_factor)
	levels.update_view(ground.position if view_sign>0 else SIZE-ground.position,scale_factor,SIZE,extent)
	if not volume: batch.material.set_shader_parameter("origin",ground.position)
	batch.material.set_shader_parameter("zoom",scale_factor)
	landscape.reframe()

func zoom_at(cursor: Vector2, factor: float):
	var offset := (cursor - SIZE * 0.5) / scale_factor
	scale_factor = clampf(scale_factor * factor, 520.0/extent, MAX_ZOOM)
	center += offset - (cursor - SIZE * 0.5) / scale_factor
	reframe()

func screen(p: Vector2) -> Vector2:
	return (project(p)*scale_factor+ground.position).round()

func contact(q:Vector2) -> Vector2:
	return volume.terrain.contact(q) if volume else floor_map.unproject(q)

func world(p: Vector2) -> Vector2:
	return contact((p-ground.position)/scale_factor)

func hover_pixel(index:int) -> Vector2:
	return frames.hover(self,index) if frames.intermediate else hover_points[index]

func weapon_origin(id:int,fallback:Vector2) -> Vector2:
	if frames.intermediate and frames.sources.has(id):
		return frames.position(frames.sources[id],frames.current_alpha)
	return weapon_positions.get(id,fallback)

func person_at(cursor:Vector2) -> int:
	var metre:=scale_factor*METRE
	var bound:=metre*6.
	var radius:=maxf(8,metre*1.06)
	var best:=INF
	var picked:=-1
	for index in hover_count:
		var d:=cursor-hover_pixel(index)
		var distance:=d.length_squared()
		if distance>=best or distance>bound*bound: continue
		if distance>radius*radius:
			var pose:=hover_poses[index]
			var size:Vector2=Geo.HALF_SIZE[pose>>10]
			if size==Vector2.ZERO: continue
			# Compare the cursor to the projected length and width of this
			# hull. Include its upper sides, but not the shadow or barrel.
			var col:=pose&31
			if volume and frames.intermediate:
				var f:Dictionary=frames.snapshot
				var j:=hover_ids[index]
				var pair:Vector3=f.motion[j]
				var t:=frames.phase(j,frames.current_alpha)
				col=facing_col(lerp_angle(f.history[j].z,pair.x,t) if frames.base_alpha<0. else lerp_angle(pair.x,pair.y,t))
			var a:=Vector2.from_angle((col+4)*PI/16)
			d.y*=2.
			if absf(a.dot(d))>metre*(size.x+.25): continue
			if absf(a.cross(d))>metre*(size.y+.65): continue
		picked=hover_ids[index]
		best=distance
	return picked

static func facing_col(angle: float) -> int:
	return roundi(angle*16/PI)&31

static func axis(angle: float) -> Vector2:
	var a:=(facing_col(angle)+4)*PI/16
	return Vector2(cos(a),sin(a)*.5)

static func foot_kit(code:int,slot:int) -> int:
	if code==6: return 1
	if code==7: return 3 if (slot/8)%21==7 else 2
	return 4 if (slot&7)>0 else 0

# Match the active mount pivot. Sprite headings are quantized, 3D yaw is continuous.
static func west_height(sku:int) -> float:
	var era:int=ActorBatch.West.YEARS[sku/21%3]
	return ActorBatch.West.pivot(sku%21,era).y+ActorBatch.West.deployed_tip(sku%21,era).y

func shot_offset(source:Vector4,kind:String,sku:=-1) -> Vector2:
	var id:=int(source.x)
	if view_sign<0.:
		source.w+=PI
		if id<18 and Geo.BODY[id]>=0: source.z+=PI
	var direction:=axis(source.w) if not volume else Vector2.from_angle(source.w+PI*.25)*Vector2(1.,.5)
	var metre:=maxf(HULL_MIN,scale_factor*METRE)
	if id>=18:
		if id==18: return direction*(5.1 if source.y==0 else 1.35)*metre-Vector2(0,AirDisplay.height(60.,scale_factor,false))
		return (direction*3.76-Vector2(0,2.45))*metre
	if Geo.BODY[id]<0:
		var length:=1.22 if kind=="mg" else 1.07
		var height:=1.43-.42*source.z
		var lateral:=axis(source.w+PI*.5)*(.17 if kind in ["rocket","missile"] else .07)
		return (direction*length+lateral-Vector2(0,height*.8660254))*maxf(PERSON_MIN,metre)
	if volume and sku>=ActorBatch.Era.SIDE_SIZE and source.y==0. and id not in ActorBatch.West.TRUCKS:
		var era:int=ActorBatch.West.YEARS[sku/21%3]
		var ring:=ActorBatch.West.pivot(id,era)
		var barrel:=ActorBatch.West.deployed_tip(id,era)
		var displacement:=Vector2(ring.x,ring.z).rotated(source.z+PI*.25)
		displacement+=Vector2(barrel.x,barrel.z).rotated(source.w+PI*.25)
		return (displacement*Vector2(1.,.5)-Vector2(0.,(barrel.y+ring.y)*.8660254))*metre
	var pivot:Vector4=Geo.MOUNTS[id]
	var tip:Vector4=Geo.MUZZLES[id]
	# Secondary guns have a shorter barrel at the turret rather than the
	# long recoil tube of the main weapon.
	if source.y>0:
		tip.x=1.26 if kind!="auto" else 3.5
		tip.y=pivot.y+(.95 if kind in ["hmg","missile"] else .47)
	var chassis:=axis(source.z) if not volume else Vector2.from_angle(source.z+PI*.25)*Vector2(1.,.5)
	return (chassis*pivot.x+direction*tip.x-Vector2(0,tip.y*.8660254))*metre

func present(frame: Dictionary, alpha: float):
	reveal(frame)
	landscape.present(frame,alpha)
	var intermediate:bool=frames.enabled and frames.begin(self,frame,alpha)
	var actors:ActorBatch=volume.actors if volume else null
	if volume: volume.begin(frame,alpha,intermediate)
	if intermediate: return
	var positions: PackedVector2Array = frame.pos
	var previous: PackedVector2Array = frame.prev
	var sprites: PackedInt32Array = frame.sprites
	var motion: PackedVector3Array = frame.motion
	var history: PackedVector3Array = frame.history
	var segment_t := alpha+1 if alpha<0 else alpha
	var segment_tick:int=frame.tick-int(alpha<0.)
	var starts:Dictionary=frame.get("starts",{})
	if mesh.instance_count < positions.size():
		mesh.instance_count = maxi(128, nearest_po2(positions.size()))
		hover_ids.resize(mesh.instance_count)
		hover_points.resize(mesh.instance_count)
		hover_poses.resize(mesh.instance_count)
	visible_count = 0
	weapon_positions.clear()
	hover_count=0
	if not positions.is_empty():
		var actions: PackedVector4Array = frame.actions
		var gear: PackedInt32Array = frame.equipment
		var squads:PackedInt32Array=frame.squads
		var carriages:Dictionary=frame.carriages
		var members:PackedInt32Array=frame.members
		var metre:=maxf(HULL_MIN,scale_factor*METRE)
		# Shared display scale. Preserve a tiny readable silhouette at overview zoom.
		var person_metres:=maxf(PERSON_MIN,metre)
		var rect := Rect2(Vector2.ZERO, SIZE).grow(HULL_SPAN*metre*.6)
		var body := Transform2D.IDENTITY.scaled(Vector2.ONE * HULL_SPAN*metre)
		var man := Transform2D.IDENTITY.scaled(Vector2.ONE * HUMAN_SPAN*person_metres)
		var display_tick:float=frame.tick+alpha-1.
		if not actors and not frame.get("special",{}).is_empty():
			batch.material.set_shader_parameter("sweep",floorf(display_tick*.55))
		var poses:=not actors or scale_factor>=2.6
		var indoor:Dictionary=frame.get("indoor",{})
		var cars:Dictionary=frame.get("cars",{})
		for i in positions.size():
			if not indoor.is_empty() and indoor.has(squads[i]): continue
			var mounted:bool=actors!=null and members[i]>=0 and cars.has(squads[i]) and cars[squads[i]][ActorBatch.Car.Row.MODE]==ActorBatch.Car.MOUNTED
			var a := previous[i]
			var b := positions[i]
			var yaw := motion[i]
			if alpha<0:
				var last_roll:=a.distance_to(b)
				if members[i]<0 and (b-a).dot(Vector2.from_angle(yaw.x))<0.: last_roll=-last_roll
				yaw=Vector3(history[i].z,yaw.x,yaw.z-last_roll)
				b=a
				a=Vector2(history[i].x,history[i].y)
			var key:=squads[i]*8+members[i]+1
			var wait:=0.
			var t:=segment_t
			if not starts.is_empty() and starts.get(i,-100)==segment_tick:
				wait=Rhythm.delay(key,segment_tick)
				t=Rhythm.phase(t,wait)
			var pos := a.lerp(b,t)
			var p := flat(pos)*scale_factor+ground.position
			if p.x<rect.position.x or p.x>rect.end.x: continue
			var height_at:float=floor_map.lift(pos)
			p.y-=height_at*scale_factor
			if not rect.has_point(p): continue
			var row := sprites[i]/32
			var slot:=gear[i]/8
			var base:=slot%21
			if base==18:
				weapon_positions[8*squads[i]]=pos
				if frames.enabled: frames.sources[8*squads[i]]=i
				if scale_factor>=2.6 and row<18:
					var altitude:Vector3=frame.special[i]
					var height:=lerpf(altitude.x,altitude.y,t) if alpha<0 else lerpf(altitude.y,altitude.z,t)
					hover_poses[hover_count]=(1<<10)|facing_col(lerp_angle(yaw.x,yaw.y,t))
					hover_ids[hover_count]=i
					hover_points[hover_count]=AirDisplay.position(self,pos,height,false) if volume else p-Vector2(0,AirDisplay.height(height,scale_factor,false))
					hover_count+=1
				continue
			var id := row%18
			var soldier:bool=Geo.BODY[id]<0
			var tr:=man if soldier else body
			tr.origin=p-Vector2(0,.88*person_metres if soldier else 1.5*metre)
			var angle:=lerp_angle(yaw.x,yaw.y,t)
			var column:=facing_col(angle) if poses else 0
			var travel := a.distance_to(b)
			var moving:=travel>.01 and (wait==0. or segment_t>=wait)
			var action:=actions[i]
			var elapsed:=(display_tick-action.w)*DT
			if elapsed>-.1 and elapsed<1.4: elapsed+=Rhythm.lead(key,int(action.w))
			if not soldier or elapsed<.85:
				weapon_positions[8*squads[i]+members[i]+1]=pos
				if frames.enabled: frames.sources[8*squads[i]+members[i]+1]=i
			var roll:=travel
			if not soldier and (b-a).dot(Vector2.from_angle(yaw.x))<0.: roll=-roll
			var progress:=(yaw.z-roll*(1.-t))*1.41421356/METRE
			var phase:=0
			var extra:=0
			var gun:=angle
			if soldier:
				extra=foot_kit(id,gear[i])
				progress=Rhythm.stride(progress,key,Geo.STRIDE)
				phase=Rhythm.foot_pose(moving,(b-a).dot(Vector2.from_angle(angle))<0.,elapsed,progress,action.x>.5,action.y>.5,extra,display_tick*DT,Geo.STRIDE,action.z*DT)
			else:
				gun=lerp_angle(action.x,action.y,t) if alpha<0 else lerp_angle(action.y,action.z,t)
				if not actors: extra=facing_col(gun)
				if moving:
					phase=floori(progress*4./Geo.AXLE_CYCLE[id])&3
					# Chassis movement is slower than the passing track links.
					if scale_factor>3.6:
						tr.origin.y+=.036*metre*sin(progress*1.55)*minf(1.,travel/.45)
				if elapsed>=0. and elapsed<.27:
					phase+=8 if elapsed<.106 else 4
				elif id==4 or id==14 or id==15:
					var lift:Vector3=carriages.get(squads[i],Vector3.ZERO)
					var step:=roundi(lerpf(lift.x,lift.y,t) if alpha<0 else lerpf(lift.y,lift.z,t))
					if step>0: phase+=4*(2+step)
			if base>=19:
				var kind:=0 if base==19 else (1 if slot/21%3==1 else (3 if slot/21%3==2 else 2))
				phase=32+kind*4+(phase&3)
			# Retain exactly the same heading and pose for CPU-side picking.
			var pose:=column+32*phase
			if scale_factor>=2.6 and row<18:
				hover_poses[hover_count]=(id<<10)|(pose&1023)
				hover_ids[hover_count]=i
				hover_points[hover_count]=tr.origin
				hover_count+=1
			# Both renderers consume the same decoded pose.
			if mounted: continue
			if actors:
				actors.unit(visible_count,pos,height_at,p,row,slot,angle,gun,phase,extra,elapsed,progress,key)
			else:
				mesh.set_instance_transform_2d(visible_count,tr)
				mesh.set_instance_custom_data(visible_count,Color(pose,row+36*extra,(2 if moving else 0)+4*(slot/21%3),(pos.x+pos.y)*.5))
			if frames.enabled:
				frames.motion[visible_count]=Vector4(a.x,a.y,b.x,b.y)
				var sweep:=0.
				if actors and not soldier:
					sweep=angle_difference(action.x,action.y) if alpha<0. else angle_difference(action.y,action.z)
				frames.motion[frames.yaw_base+visible_count]=Vector4(angle_difference(yaw.x,yaw.y),sweep,wait,0.)
			visible_count += 1
	if volume: volume.actors.moving.finish()
	mesh.visible_instance_count = visible_count
	if frames.enabled: frames.commit(self)
