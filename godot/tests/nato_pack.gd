extends SceneTree
## Run with --headless before nato_cards.gd. The main game only reads the
## index and geometry requested by visible batches. No mesh building at spawn.
const Shape=preload("res://view/volume/street_furniture.gd")
const West=preload("res://view/volume/expedition.gd")
const Armor=preload("res://view/volume/west_armor.gd")
const Motor=preload("res://view/volume/west_motor.gd")
const Air=preload("res://view/volume/west_air.gd")
const Patrol=preload("res://view/volume/west_patrol.gd")
const Foot=preload("res://view/volume/west_foot.gd")
const Low=preload("res://tests/nato_lod.gd")
var parts:={}
var pivots:=PackedVector3Array()
var tips:=PackedVector3Array()
var packed:=PackedByteArray()
var errors:=0
var faces:=0

func reject(message:String):
	errors+=1
	push_error(message)

func put(key:String,m:Shape,tag:=0):
	if parts.has(key) or m.indices.is_empty() or m.indices.size()%3!=0 or m.colors.size()!=m.vertices.size():
		reject("invalid geometry "+key)
		return
	# Weld only identical pigment + material vertices. Normal discontinuities
	# are recovered from derivatives in the common opaque shader.
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()
	var ids:=PackedInt32Array()
	var cache:={}
	var hubs:=PackedVector2Array()
	var inverse:=PackedVector2Array()
	var axle_index:=0
	for i in m.vertices.size():
		var v:=m.vertices[i]
		var c:=m.colors[i]
		if not v.is_finite():
			reject("non-finite vertex "+key)
			return
		var ink:=roundi(c.a*255.)
		if tag and ink>=8 and ink<16: c.a=(tag+ink-8)/255.
		while axle_index<m.axles.size() and i>=m.axles[axle_index][1]: axle_index+=1
		var wheel:bool=axle_index<m.axles.size() and i>=m.axles[axle_index][0]
		if wheel: c.a=(88+ink%8)/255.
		var palette:=c.to_rgba32()
		if not cache.has(palette): cache[palette]={}
		var table:Dictionary=cache[palette]
		if not table.has(v):
			table[v]=vertices.size()
			vertices.append(v)
			colors.append(c)
			if not m.axles.is_empty():
				hubs.append(m.axles[axle_index][2] if wheel else Vector2.ZERO)
				inverse.append(Vector2(1./m.axles[axle_index][3],0.) if wheel else Vector2.ZERO)
		ids.append(table[v])
	var indices:=PackedInt32Array()
	for j in range(0,m.indices.size(),3):
		var a:=ids[m.indices[j]]
		var b:=ids[m.indices[j+1]]
		var c:=ids[m.indices[j+2]]
		var edge:=vertices[b]-vertices[a]
		if edge.cross(vertices[c]-vertices[a]).length_squared()<=1.e-16: continue
		indices.append(a)
		indices.append(b)
		indices.append(c)
	if indices.is_empty():
		reject("empty "+key)
		return
	var data:=var_to_bytes(vertices)
	var paint:=var_to_bytes(colors)
	var order:=var_to_bytes(indices)
	var p:=data.size()
	data.append_array(paint)
	data.append_array(order)
	var length:=data.size()
	if not hubs.is_empty(): data.append_array(var_to_bytes([hubs,inverse]))
	var chunk:=data.compress(FileAccess.COMPRESSION_DEFLATE)
	parts[key]=[packed.size(),chunk.size(),p,paint.size(),order.size(),indices.size()/3]
	if data.size()>length: parts[key].append(data.size()-length)
	packed.append_array(chunk)
	faces+=indices.size()/3

func muzzle(m:Shape,id:int,era:int) -> Vector3:
	# Moving material bands are the actual barrels. Sample the end ring,
	# independent of antennae and antenna baskets overhanging a short gun.
	var x:=-INF
	for i in m.vertices.size():
		var k:=roundi(m.colors[i].a*255.)
		if k in [8,9]: x=maxf(x,m.vertices[i].x)
	if x==-INF:
		if id!=20: reject("missing barrel "+str([id,era]))
		return Vector3(1.62,1.29,0.)
	if id==14 and era==2: return Vector3(.561,1.533,0)
	var mean:=Vector3.ZERO
	var n:=0
	for i in m.vertices.size():
		var k:=roundi(m.colors[i].a*255.)
		if k in [8,9] and m.vertices[i].x>=x-.034:
			mean+=m.vertices[i]
			n+=1
	mean/=n
	mean.x=x
	return mean

func ground(id:int,era:int):
	var motor:=Motor.RINGS.has(id) or id in West.TRUCKS
	var p:=Motor.pivot(id,era) if motor else Armor.pivot(id,era)
	var hull:=Motor.hull(id,era) if motor else Armor.hull(id,era)
	var slot:=id+21*era
	pivots[slot]=p
	var low:=Low.new()
	low.hull(id,era,p,hull)
	put("west%d_%d"%[id,era],hull)
	put("small_west%d_%d"%[id,era],low)
	if id in West.TRUCKS: return
	var top:=Motor.mount(id,era) if motor else Armor.mount(id,era)
	var point:=muzzle(top,id,era)
	tips[slot]=point
	var tag:=0
	# Only the movable parts of these rigs need special axes in pose.gdshaderinc.
	if id==19: tag=56
	if West.artillery(id,era): tag=64+8*West.ART.find(id)
	low=Low.new()
	low.turret(id,era,point,top)
	put("mount%d_%d"%[id,era],top,tag)
	put("small_mount%d_%d"%[id,era],low,tag)

func _init():
	var start:=Time.get_ticks_msec()
	pivots.resize(63)
	tips.resize(63)
	var car:=Patrol.new()
	car.build()
	put("atv1",car)
	var east:=Patrol.east()
	for i in east.colors.size(): east.colors[i]=east.colors[i].srgb_to_linear()
	put("atv0",east)
	for i in 2:
		var low:=Low.new()
		low.car(i==1)
		put("small_atv"+str(i),low)
	var passenger:=Patrol.new()
	passenger.passenger()
	put("passenger",passenger)
	for era in 3:
		for id in West.HULLS: ground(id,era)
		for id in [18,21,22,23,24]: put("wing%d_%d"%[id,era],Air.aircraft(id,era))
	for kit in 5:
		for era in 3:
			for phase in West.Gait.PHASES:
				var m:=Foot.new()
				m.soldier(kit,phase,era)
				put("rifleman%d_%d_%d"%[era,kit,phase],m)
		for stance in West.Gait.SILHOUETTES:
			var low:=Foot.new()
			low.small(kit,stance)
			put("small_rifleman0_%d_%d"%[kit,stance],low)
	Foot.arms.clear()
	if parts.size()!=206+3*West.Gait.KIT_POSES+5*West.Gait.SILHOUETTES: reject("incomplete pack "+str(parts.size()))
	if not errors:
		var f:=FileAccess.open(West.PATH,FileAccess.WRITE)
		f.store_var({"parts":parts,"pivots":pivots,"tips":tips})
		f.store_buffer(packed)
		f.close()
	print("NATO PACK ",parts.size()," models ",faces," triangles ",packed.size()," bytes ",Time.get_ticks_msec()-start,"ms errors ",errors)
	quit(int(errors>0))
