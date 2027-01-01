extends RefCounted
## Ground samples in presentation space. Never query live battle objects.
const Geometry=preload("res://sim/fire_geometry.gd")
const Hex=preload("res://sim/hex_grid.gd")
const Compute=preload("res://sim/compute.gd")
const Terrain=preload("res://sim/terrain.gd")
var native:=Compute.enabled and ClassDB.class_has_method(&"SmogKernel",&"fog_rows")
var incremental:=native and ClassDB.class_has_method(&"SmogKernel",&"fog_owners") \
	and ClassDB.class_has_method(&"SmogKernel",&"fog_sources") and ClassDB.class_has_method(&"SmogKernel",&"fog_image")
var parallel:=Compute.parallel
var workers:=clampi(OS.get_processor_count()-2,2,12)
var sensors:=PackedFloat64Array()
var marks:=PackedVector2Array()
var strips:Array[PackedByteArray]=[]
var owner_strips:Array[PackedInt32Array]=[]
var owners:=PackedInt32Array()
var changes:=PackedInt32Array()
var old_sensors:=PackedFloat64Array()
var old_tiles:=PackedByteArray()
var old_obscurity:=PackedByteArray()
var old_smoke:=PackedByteArray()

func add(p:Vector2,h:float,room:int,radius:float):
	marks.append(p)
	sensors.append(p.x)
	sensors.append(p.y)
	sensors.append(h)
	sensors.append(room)
	sensors.append(radius*radius)

func collect(frame:Dictionary):
	sensors=PackedFloat64Array()
	marks.clear()
	for plane in frame.get("air",{}).get("planes",[]):
		if plane.team==0 and plane.get("sight",0.)>0.:
			add(plane.pos,maxf(2.,plane.get("alt",108.)),-1,plane.sight)
	var lingering:Dictionary=frame.get("lingering",{})
	var observers:Dictionary=frame.get("observers",{})
	var indoor:Dictionary=frame.get("indoor",{})
	var special:Dictionary=frame.get("special",{})
	for i in frame.pos.size():
		var id:int=frame.squads[i]
		if frame.sprites[i]>=576:
			if not lingering.has(id): marks.append(frame.pos[i])
			continue
		if frame.sight[i]<=0: continue
		var pos:Vector2=observers.get(id,frame.pos[i])
		var house:int=indoor[id].house if indoor.has(id) else -1
		var altitude:float=special[i].z if special.has(i) else 0.
		var model:int=frame.sprites[i]/32
		var h:=Geometry.eye_height(observers.has(id),model in [2,10,11],house,altitude)
		add(pos,h,house,frame.sight[i])

# A facade may be seen even if the hex centre lies inside its footprint.
# Static footprints are shared across damage states. Rubble is transparent.
var layout:Terrain.Structures
var rooms:=PackedInt32Array()
var cached:=PackedByteArray()
var previous:=[]
var rebuilds:=0

# Only the static building footprints are common to both LAN views.
# Detach on a layout change so the old index remains valid for its owner.
func share_rooms(other):
	if layout==other.layout: return
	layout=other.layout
	rooms=other.rooms
	previous.clear()
	cached=PackedByteArray()

func prepare_rooms(map:Terrain,size:Vector2i):
	if layout==map.structures: return
	layout=map.structures
	previous.clear()
	cached=PackedByteArray()
	rooms=PackedInt32Array()
	if layout.boxes.is_empty(): return
	rooms.resize(size.x*size.y)
	rooms.fill(-1)
	for id:int in layout.boxes:
		var box:=layout.envelope(id,0.)
		for y in range(maxi(0,floori(box.position.y/Hex.DY)),mini(size.y,ceili(box.end.y/Hex.DY)+1)):
			for x in range(maxi(0,floori(box.position.x/Hex.DX)-1),mini(size.x,ceili(box.end.x/Hex.DX)+1)):
				if layout.contains(id,Hex.center(x,y)): rooms[y*size.x+x]=id

func raster(i:int,map:Terrain,size:Vector2i,n:int,track:bool):
	var first:=size.y*i/n
	var end:=size.y*(i+1)/n
	if track:
		owner_strips[i]=ClassDB.class_call_static(&"SmogKernel",&"fog_owners",sensors,Geometry.INFANTRY_HEIGHT,Geometry.WOOD_SIGHT_SQ,map.heights,
			map.width,map.pitch,map.has_relief,map.planes,map.relief_area,map.tiles,map.obscurity,map.smoke,
			layout.stride,layout.BIN,layout.rows,layout.bounds_data,layout.standing,size.x,first,end,Hex.DX,Hex.DY,rooms,changes,owners)
	elif native:
		strips[i]=ClassDB.class_call_static(&"SmogKernel",&"fog_rows",sensors,Geometry.INFANTRY_HEIGHT,Geometry.WOOD_SIGHT_SQ,map.heights,
			map.width,map.pitch,map.has_relief,map.planes,map.relief_area,map.tiles,map.obscurity,map.smoke,
			layout.stride,layout.BIN,layout.rows,layout.bounds_data,layout.standing,size.x,first,end,Hex.DX,Hex.DY,rooms)
	else:
		strips[i]=script_rows(map,first,end,size.x)

func script_rows(map:Terrain,first:int,end:int,width:int) -> PackedByteArray:
	var pixels:=PackedByteArray()
	if pixels.resize((end-first)*width*4)!=OK: return pixels
	for j in range(0,sensors.size(),5): reveal(map,pixels,j,first,end,width)
	return pixels

func assemble(size:Vector2i,n:int,track:bool) -> PackedByteArray:
	var pixels:=PackedByteArray()
	owners=PackedInt32Array()
	for i in n:
		var cells:=(size.y*(i+1)/n-size.y*i/n)*size.x
		if track:
			if owner_strips[i].size()!=cells: break
			owners.append_array(owner_strips[i])
		else:
			if strips[i].size()!=cells*4: break
			pixels.append_array(strips[i])
	if track:
		owner_strips.clear()
		if owners.size()==size.x*size.y:
			pixels=ClassDB.class_call_static(&"SmogKernel",&"fog_image",owners)
	else: strips.clear()
	return pixels

func project(frame:Dictionary,map:Terrain) -> PackedByteArray:
	var size:=Vector2i(map.hex.width,map.hex.rows)
	var bytes:=size.x*size.y*4
	collect(frame)
	prepare_rooms(map,size)
	var env:Dictionary=frame.get("environment",{})
	# Buildings and relief invalidate the whole view. For the three mutable
	# rasters, keep private snapshots so even in-place edits are detectable.
	var track:=native and incremental and not env.is_empty()
	var state:=[layout.revision,map.craters,map.has_relief,native,track]
	var terrain_changed:=old_tiles!=map.tiles
	var cover_changed:=old_obscurity!=map.obscurity
	var smoke_changed:=old_smoke!=map.smoke
	changes=PackedInt32Array()
	if not env.is_empty() and previous==state and cached.size()==bytes:
		if old_sensors==sensors and not terrain_changed and not cover_changed and not smoke_changed: return cached
		if track and not owners.is_empty():
			changes=ClassDB.class_call_static(&"SmogKernel",&"fog_sources",sensors,old_sensors,map.width,map.pitch,
				map.tiles,old_tiles if terrain_changed else map.tiles,
				map.obscurity,old_obscurity if cover_changed else map.obscurity,
				map.smoke,old_smoke if smoke_changed else map.smoke)
	# Publish the new key only once every strip and the final image are valid.
	previous.clear()
	old_sensors=sensors
	if terrain_changed: old_tiles=map.tiles.duplicate()
	if cover_changed: old_obscurity=map.obscurity.duplicate()
	if smoke_changed: old_smoke=map.smoke.duplicate()
	rebuilds+=1
	var pixels:=PackedByteArray()
	if not sensors.is_empty():
		# Observers tend to cluster near a few objectives. Small strips let
		# idle workers take over the expensive rows around those objectives.
		var n:=mini(8*workers,size.y) if parallel and (sensors.size()>=15 or not native) else 1
		var status:=owner_strips.resize(n) if track else strips.resize(n)
		if status==OK:
			if n>1:
				var task:=WorkerThreadPool.add_group_task(raster.bind(map,size,n,track),n,mini(n,workers),true,"Terrain visibility")
				WorkerThreadPool.wait_for_group_task_completion(task)
			else: raster(0,map,size,n,track)
			pixels=assemble(size,n,track)
	else:
		owners=PackedInt32Array()
		pixels.resize(bytes)
	if pixels.size()!=bytes:
		# Discard partial owners and redraw from current sensors. Retry the
		# normal path on the very next frame, even if nobody has moved.
		owners=PackedInt32Array()
		changes=PackedInt32Array()
		pixels=PackedByteArray()
		pixels=script_rows(map,0,size.y,size.x)
		if pixels.size()!=bytes: return cached if cached.size()==bytes else PackedByteArray()
	elif not env.is_empty():
		previous=state
	cached=pixels
	return pixels

func snapshot(frame:Dictionary,map:Terrain) -> PackedByteArray:
	var pixels:=project(frame,map).duplicate()
	if pixels.is_empty(): return pixels
	var size:=Vector2i(map.hex.width,map.hex.rows)
	var bounds:=Rect2i(Vector2i.ZERO,size)
	# Contacts are point reports, never additional observers. Last-known
	# echoes must not reveal a new tile or refresh its memory.
	for p in marks:
		var c:=Hex.at(p)
		if not bounds.has_point(c): continue
		var at:=(c.y*size.x+c.x)*4
		if not pixels[at]:
			for channel in 4: pixels[at+channel]=255
	return pixels

func paint(frame:Dictionary,eyes:Image,map:Terrain):
	var pixels:=snapshot(frame,map)
	if pixels.size()==eyes.get_width()*eyes.get_height()*4:
		eyes.set_data(eyes.get_width(),eyes.get_height(),false,Image.FORMAT_RGBA8,pixels)

func reveal(map:Terrain,pixels:PackedByteArray,i:int,first:int,end:int,width:int):
	var p:=Vector2(sensors[i],sensors[i+1])
	var radius:=sqrt(sensors[i+4])
	var h:=sensors[i+2]
	var room:=int(sensors[i+3])
	for y in range(maxi(first,floori((p.y-radius)/Hex.DY)),mini(end,ceili((p.y+radius)/Hex.DY)+1)):
		for x in range(maxi(0,floori((p.x-radius)/Hex.DX)-1),mini(width,ceili((p.x+radius)/Hex.DX)+1)):
			var at:=((y-first)*width+x)*4
			if pixels[at]: continue
			var q:=Hex.center(x,y)
			var d:=p.distance_squared_to(q)
			if d>sensors[i+4] or (d>sensors[i+4]*Geometry.WOOD_SIGHT_SQ and Geometry.in_woods(map,q,0.)): continue
			var target:=-1 if rooms.is_empty() else rooms[y*width+x]
			var clear:=map.air_clear(p,h,q,Geometry.INFANTRY_HEIGHT,room,target) if h>4. else map.clear(p,q,true,room,target,h,Geometry.INFANTRY_HEIGHT)
			if clear:
				for channel in 4: pixels[at+channel]=255
