extends Node2D
# The road survey never enters simulation collision bins. A dynamic record is
# indexed by death ID, not seat ID. A replacement can fall again independently.
const Art=preload("res://view/volume/fallen_art.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const Doll=preload("res://view/ragdoll.gd")
const Geo=preload("res://view/model_geo.gd")
const Rhythm=preload("res://view/rhythm.gd")
const Hex=preload("res://sim/hex_grid.gd")
const BIN:=52.
const VEHICLE_ZOOM:=.96
const BODY_ZOOM:=1.87
const SOLVER_BUDGET:=12
var field
var atlas:Texture2D
var contacts:MultiMesh
var sliding:MultiMesh
var debris:Geometry
var stills:Geometry
var movement:Geometry
var bins:={}
var events:={}
var current:Array[Dictionary]=[]
var active:={}
var waiting:Array[Dictionary]=[]
var region:=Rect2()
var level:=-1
var dirty:=true
const Fallen=preload("res://sim/fallen.gd")
var last_serial:=0
var generation:=0
var street:Array=[]
var clearance_revision:=-1
var last_tick:=-1
var last_clock:=-1.
var wrecks:=0
var bodies:=0
var render_count:=0
var moves:=0

func setup(f,data:Dictionary):
	field=f
	var surface:Node=field.volume.ink if field.volume else field.landscape
	contacts=field.landscape.traces.batch(surface,preload("res://view/roadside.gdshader"),32).multimesh
	sliding=field.landscape.traces.batch(surface,preload("res://view/roadside.gdshader"),SOLVER_BUDGET).multimesh
	if field.volume:
		debris=Geometry.new(field.volume,field.volume.structures)
		stills=Geometry.new(field.volume,field.volume.structures)
		movement=Geometry.new(field.volume,field.volume.structures)
	else:
		var path:="res://assets/lod/roadside.png"
		if FileAccess.file_exists(path): atlas=field.landscape.read_map(path,true)
		texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	for spec in data.get("street",[]):
		var item:Dictionary=spec.duplicate()
		item.id=0
		item.team=clampi(item.kind-4,2,4)
		street.append(item)
		index(item)

func index(item:Dictionary):
	var q:Vector2=field.project(item.p)
	var key:=Vector2i((q/BIN).floor())
	item.q=q
	item.bin=key
	if not item.has("known"): item.known=item.kind<6
	if not item.has("joints"): item.joints=PackedVector3Array()
	if not bins.has(key): bins[key]=[]
	bins[key].append(item)

func remove(id:int):
	var item:Dictionary=events[id]
	var bucket:Array=bins[item.bin]
	bucket.erase(item)
	if bucket.is_empty(): bins.erase(item.bin)
	active.erase(id)
	events.erase(id)
	if region.has_point(item.q): dirty=true

func rewind():
	for id in events.keys(): remove(id)
	for bucket in bins.values():
		for item in bucket:
			item.known=item.kind<6
	current.clear()
	active.clear()
	last_serial=0
	generation=0
	last_clock=-1.
	dirty=true

func sync(records:Dictionary):
	var newest:int=records.serial
	var revision:int=records.get("generation",0)
	if newest==last_serial and revision==generation: return
	var rows:Array=records.rows
	if revision!=generation:
		# A blast can erase arbitrary old IDs, leaving holes in the ring.
		var survivors:={}
		for event in rows: survivors[event.id]=true
		for id in events.keys():
			if not survivors.has(id): remove(id)
		generation=revision
	else:
		for id in range(maxi(1,last_serial-Fallen.LIMIT+1),mini(last_serial+1,newest-Fallen.LIMIT+1)):
			if events.has(id): remove(id)
	for i in range(rows.size()-1,-1,-1):
		var event:Dictionary=rows[i]
		if event.id<=last_serial: break
		var item:={"kind":9,"p":event.p,"yaw":event.yaw,"id":event.id,"seed":event.seed,"team":event.team,"event":event}
		events[event.id]=item
		index(item)
		if region.has_point(item.q): dirty=true
	last_serial=newest

func sync_street():
	var clearings=field.landscape.clearings
	if clearance_revision==clearings.revision: return
	clearance_revision=clearings.revision
	# Civilian wrecks and pre-placed bodies are visual map objects.
	# Retain the survey so rewinding to before impact restores it.
	for item in street:
		if bins.has(item.bin):
			bins[item.bin].erase(item)
			if bins[item.bin].is_empty(): bins.erase(item.bin)
		if not clearings.contains(item.p): index(item)
		else: item.known=item.kind<6
	if field.volume: field.volume.actors.wreck_dirty=true
	dirty=true

func reframe():
	var zoom:float=field.scale_factor
	if not field.volume:
		position=field.ground.position
		scale=Vector2.ONE*zoom
	var detail:=0 if zoom<VEHICLE_ZOOM else (1 if zoom<BODY_ZOOM else 2)
	var view:=Rect2(-field.ground.position/zoom,field.SIZE/zoom).grow(9.)
	if detail==level and region.encloses(view): return
	region=view.grow(20.)
	level=detail
	dirty=true

func collect():
	current.clear()
	waiting.clear()
	wrecks=0
	if level==0: return
	var first:=Vector2i((region.position/BIN).floor())
	var last:=Vector2i((region.end/BIN).floor())
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var cell:=Vector2i(x,y)
			if not bins.has(cell): continue
			for item in bins[cell]:
				if not region.has_point(item.q): continue
				if item.kind<6:
					wrecks+=1
				elif level<2: continue
				elif not item.known: waiting.append(item)
				current.append(item)

func animate(item:Dictionary) -> Doll:
	var d:Dictionary=item.event
	var speed:Vector2=d.travel*Art.SQUARE/(field.METRE*field.DT)
	var elapsed:float=(d.tick-d.last_shot)*field.DT+Rhythm.lead(d.pose_key,d.last_shot)
	var progress:float=Rhythm.stride(d.stride*Art.SQUARE/field.METRE,d.pose_key,Geo.STRIDE)
	var reverse:bool=d.travel.dot(Vector2.from_angle(d.yaw))<0.
	var phase:=Rhythm.foot_pose(d.travel.length_squared()>.0001,reverse,elapsed,progress,d.planted,d.alert,d.kit,d.tick*field.DT,Geo.STRIDE,d.get("stance",0)*field.DT)
	var doll:=Doll.new()
	var normal:=Art.slope(field,d.p)
	if active.size()>=SOLVER_BUDGET:
		doll.sampled(d.kit,phase,d.yaw,d.direction,normal)
		return doll
	doll.start(d.kit,phase,d.yaw,speed,d.direction,d.blast,d.seed,normal)
	var structures=field.map.structures
	var factor:float=Art.SQUARE/field.METRE
	for id in structures.nearby(d.p,4.):
		if not structures.closed[id]: continue
		var wall:Rect2=structures.boxes[id]
		var local:Vector2=structures.local_point(id,d.p)
		if wall.has_point(local): continue
		if wall.grow(3.7).has_point(local):
			var axis:Vector2=structures.axes.get(id,Vector2.RIGHT)
			doll.wall_angles.append(axis.angle())
			doll.walls.append(Rect2((wall.position-local)*factor,wall.size*factor))
	return doll

func observe(time:float) -> bool:
	var changed:=false
	for n in range(waiting.size()-1,-1,-1):
		var item:=waiting[n]
		var civilian:bool=item.kind<9
		if (civilian or item.team!=0) and not field.landscape.visible_here(item.p): continue
		item.known=true
		waiting.remove_at(n)
		changed=true
		if not civilian:
			var d:Dictionary=item.event
			var age:float=time-(d.tick-1)*field.DT
			if d.witnessed and age<=.34:
				item.doll=animate(item)
				active[item.id]=item
				moves+=1
				continue
		# Old discoveries do not replay a death or disclose a hidden shooter.
		item.joints=Doll.rest(item.seed,item.yaw,Art.slope(field,item.p),true)
	return changed

func advance(time:float) -> bool:
	var changed:=false
	if field.volume: movement.begin()
	for id in active.keys():
		var item:Dictionary=active[id]
		var d:Doll=item.doll
		var age:float=time-(item.event.tick-1)*field.DT
		item.joints=d.at(maxf(0.,age))
		if d.sleeping:
			item.erase("doll")
			active.erase(id)
			changed=true
		elif field.volume and level>=2 and region.has_point(item.q):
			Art.draw_body(field,movement,item)
	if field.volume: movement.finish()
	return changed

# The depth buffer keeps the model in front of the ground pass. In classic
# mode the same ink is placed below the sprites but above the terrain.
func mark(table:MultiMesh,i:int,item:Dictionary):
	var along:Vector2
	var p:Vector2=item.p
	var length:float
	var width:float
	var strength:=1.
	var vehicle:bool=item.kind<6
	if vehicle:
		along=Vector2.from_angle(item.yaw)
		length=[7.45,7.36,7.1,8.6,9.1,13.7][item.kind]
		width=4.65 if item.kind!=5 else 5.68
	else:
		if item.joints.is_empty(): return
		var q:PackedVector3Array=item.joints
		var mid:=(q[0]+q[1])*.5
		var heading:=q[1]-q[0]
		var axis:=Vector2(heading.x,heading.z)
		if axis.length_squared()<.003: axis=Vector2.from_angle(item.yaw)
		along=axis.normalized()
		p+=Vector2(mid.x,mid.z)*(field.METRE/Art.SQUARE)
		length=1.12+axis.length()*1.61
		width=.944
		strength=clampf(1.13-mid.y*.69,.36,1.)
	var across:=along.orthogonal()
	var x:=Vector2(along.x-along.y,(along.x+along.y)*.5)*length
	var y:=Vector2(across.x-across.y,(across.x+across.y)*.5)*width
	var tr:=Transform2D(x,y,Vector2.ZERO).scaled(Vector2.ONE*(field.METRE/Art.SQUARE))
	tr.origin=field.landscape.traces.stamp(p)
	table.set_instance_transform_2d(i,tr)
	table.set_instance_custom_data(i,Color(float(vehicle),float(item.kind)/5.,item.seed/65536.,strength))

func ink(items:Array,table:MultiMesh,live:bool):
	if items.size()>table.instance_count: table.instance_count=nearest_po2(items.size())
	var n:=0
	for item in items:
		if not item.known or active.has(item.id)!=live or not region.has_point(item.q): continue
		if level<(1 if item.kind<6 else 2): continue
		mark(table,n,item)
		n+=1
	table.visible_instance_count=n

func update_sleepers():
	ink(current,contacts,false)
	bodies=0
	if field.volume: stills.begin()
	for item in current:
		if item.kind<6 or not item.known or active.has(item.id): continue
		bodies+=1
		if field.volume: Art.draw_body(field,stills,item)
	if field.volume: stills.finish()

func present(frame:Dictionary,time:float):
	var tick:int=frame.tick
	var records:Dictionary=frame.environment.get("remains",{})
	if tick<last_tick or records.get("serial",0)<last_serial: rewind()
	sync_street()
	var fresh:=tick!=last_tick
	if not records.is_empty(): sync(records)
	var change:=dirty
	if dirty:
		collect()
		if field.volume:
			debris.begin()
			for item in current:
				if item.kind<6: Art.wreck(field,debris,item)
			debris.finish()
	if (fresh or dirty) and not waiting.is_empty() and observe(time): change=true
	var moving:bool=not active.is_empty() and (time!=last_clock or dirty)
	if moving:
		if advance(time): change=true
		ink(active.values(),sliding,true)
	elif change: sliding.visible_instance_count=0
	if change:
		if field.volume and active.is_empty() and movement.instances:
			movement.begin()
			movement.finish()
		update_sleepers()
	render_count=bodies+active.size()
	if not field.volume and (change or moving or (fresh and not current.is_empty())): queue_redraw()
	last_tick=tick
	last_clock=time
	dirty=false

func _draw():
	if not field or field.volume: return
	var light:Vector4=field.landscape.lighting
	for item in current:
		if not item.known: continue
		var tile:=Hex.at(item.p)
		if tile.x<0 or tile.y<0 or tile.x>=field.fog.get_width() or tile.y>=field.fog.get_height(): continue
		var visibility:float=field.fog.get_pixelv(tile).r
		var brightness:float=(.48+.53*light.z)*(.4+.6*visibility)
		var tint:=Color(brightness,brightness,brightness,1.)
		if item.kind<6:
			if atlas: Art.vehicle_2d(self,atlas,item,item.q,field.METRE,tint)
		elif not item.joints.is_empty(): Art.corpse_2d(self,item,item.q,field.METRE,tint)
