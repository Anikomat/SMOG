extends RefCounted
# World-locked plants. Tiles contain only the plants rooted inside them, so
# overlapping camera views reuse the same transforms and wind phases.
const TILE:=12.
const STEP:=.6
const SIDE:=20
const SQ:=1.41421356237
const UP:=1.15470053838
const CACHE_LIMIT:=240
const PROGRAM=preload("res://view/volume/meadow.gdshader")
var material:=ShaderMaterial.new()
var triangles:=0
var groups:=0
var field
var root:Node3D
var meshes:Array[ArrayMesh]=[]
var active:Dictionary={}
var cache:Dictionary={}
var age:=0
var ready_data:=false
var enabled:=false
var last_bounds:=Rect2i()
var last_zoom:=-1.
var last_sky:=Vector4.INF
var last_full:=false
var last_rect:=Rect2()
var craters:=PackedVector4Array()
const Clearings=preload("res://view/volume/clearings.gd")
var clearings:Clearings
var buildings:Dictionary={}
var chart:=PackedByteArray()
var chart_side:=0
var soil:=PackedByteArray()
var soil_size:=Vector2i.ZERO
var soil_stride:=0

func _init(node:Node3D,view):
	root=node
	field=view
	material.shader=PROGRAM
	material.set_shader_parameter("view_sign",field.view_sign)
	material.set_shader_parameter("fog",field.fog_texture)
	material.set_shader_parameter("period",preload("res://sim/hex_grid.gd").PERIOD)
	for i in 4: meshes.append(make_plant(i))

# A small triangle builder keeps the thin leaves, petals and seed heads
# genuinely three dimensional. UV.x is the height-dependent bend weight.
class Leaves:
	var verts:=PackedVector3Array()
	var norms:=PackedVector3Array()
	var colors:=PackedColorArray()
	var uv:=PackedVector2Array()
	func tri(a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color,wa:float,wb:float,wc:float):
		var normal:=(b-a).cross(c-a).normalized()
		verts.append_array(PackedVector3Array([a,b,c]))
		norms.append_array(PackedVector3Array([normal,normal,normal]))
		colors.append_array(PackedColorArray([ca,cb,cc]))
		uv.append_array(PackedVector2Array([Vector2(wa,0),Vector2(wb,0),Vector2(wc,0)]))
	func mesh() -> ArrayMesh:
		var a:=[]
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=verts
		a[Mesh.ARRAY_NORMAL]=norms
		a[Mesh.ARRAY_COLOR]=colors
		a[Mesh.ARRAY_TEX_UV]=uv
		var m:=ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		return m

	func blade(base:Vector3,axis:Vector3,height:float,width:float,lean:float,root_c:Color,tip_c:Color):
		var side:=Vector3(-axis.z,0.,axis.x)*width
		var mid:=base+Vector3.UP*height*.55+axis*lean*.32
		var tip:=base+Vector3.UP*height+axis*lean
		var middle:=root_c.lerp(tip_c,.64)
		tri(base-side,base+side,mid+side*.62,root_c,root_c,middle,0.,0.,.52)
		tri(base-side,mid+side*.62,mid-side*.62,root_c,middle,middle,0.,.52,.52)
		tri(mid-side*.62,mid+side*.62,tip,middle,middle,tip_c,.52,.52,1.)

static func make_plant(kind:int) -> ArrayMesh:
	var b:=Leaves.new()
	var rng:=RandomNumberGenerator.new()
	rng.seed=57201+kind*179
	var base:=Color("384520")
	var green:=Color("94a854")
	var gold:=Color("b1a064")
	# Grass is uneven in both height and orientation, with an open centre.
	var blades:=11 if kind==0 else (6 if kind==1 else (7 if kind==2 else 0))
	for j in blades:
		var angle:=j*2.399963+rng.randf_range(-.36,.36)
		var dir:=Vector3(cos(angle),0.,sin(angle))
		var root_p:=dir*rng.randf_range(.015,.105)
		var tall:=rng.randf_range(.22,.55) if kind!=2 else rng.randf_range(.38,.76)
		var tint:=green.lerp(gold,rng.randf_range(0.,.38))
		b.blade(root_p,dir,tall,rng.randf_range(.018,.034),rng.randf_range(.10,.27),base,tint)
	if kind==1:
		# Clover and small yellow meadow flowers.
		for j in 3:
			var angle:=j*2.39996
			var dir:=Vector3(cos(angle),0.,sin(angle))
			var end:=dir*(.07+j*.025)+Vector3.UP*(.35+j*.069)
			b.blade(Vector3.ZERO,dir,end.y,.008,.09,base,green)
			var petal:=Color("e5ce72") if j%2==0 else Color("c5a5be")
			for k in 5:
				var d:=Vector3(cos(k*TAU/5.+angle),0.,sin(k*TAU/5.+angle))
				var s:=Vector3(-d.z,0.,d.x)*.017
				var inner:=end+d*.006
				var outer:=end+d*.048+Vector3.UP*.013
				b.tri(inner,outer-s,outer,petal,petal,petal,.8,1.,1.)
				b.tri(inner,outer,outer+s,petal,petal,petal,.8,1.,1.)
			var center:=Color("9e712d")
			b.tri(end+Vector3(-.014,.008,-.01),end+Vector3(.014,.008,-.01),end+Vector3(0.,.013,.016),center,center,center,.9,.9,.9)
	if kind==2:
		# Reed stems and slender seed heads, only on the water margin.
		for j in 4:
			var angle:=j*2.39996
			var dir:=Vector3(cos(angle),0.,sin(angle))
			var h:=rng.randf_range(.72,1.22)
			var p:=dir*.11
			b.blade(p,dir,h,.009,.10,base,gold)
			var tip:=p+dir*.10+Vector3.UP*h
			var s:=Vector3(-dir.z,0.,dir.x)*.021
			var low:=tip-Vector3.UP*.13
			var high:=tip+Vector3.UP*.046
			var head:=Color("856444")
			b.tri(low,tip-s,high,head,head,gold,.82,.95,1.)
			b.tri(low,high,tip+s,head,gold,head,.82,1.,.95)
			var t:=dir*.018
			b.tri(low,tip-t,high,head,head,gold,.82,.95,1.)
			b.tri(low,high,tip+t,head,gold,head,.82,1.,.95)
	if kind==3:
		# A low, layered shrub. Every twig carries several pairs of folded
		# leaves, leaving gaps between the branches and between the tiers.
		for j in 15:
			var angle:=j*2.39996
			var d:=Vector3(cos(angle),0.,sin(angle))
			var s:=Vector3(-d.z,0.,d.x)
			var h:=.35+float(j%4)*.105
			var reach:=.25+float(3-j%4)*.069
			var end:=d*reach+Vector3.UP*h
			b.blade(Vector3.ZERO,d,h,.016,reach,Color("493f27"),green)
			for k in 3:
				var at:=end*(.54+float(k)*.20)
				for sign_side in [-1.,1.]:
					var leaf_dir:Vector3=(d*.40+s*sign_side*.84).normalized()
					var w:=Vector3(-leaf_dir.z,0.,leaf_dir.x)*.044
					var tip:=at+leaf_dir*.145+Vector3.UP*.055
					var ridge:=at.lerp(tip,.52)+Vector3.UP*.022
					var tint:=green.lerp(gold,float(j%3)*.13)
					b.tri(at,ridge-w,ridge,base,tint,tint,.48,.76,.76)
					b.tri(at,ridge,ridge+w,base,tint,tint,.48,.76,.76)
					b.tri(ridge-w,tip,ridge,tint,tint,tint,.76,1.,.76)
					b.tri(ridge,tip,ridge+w,tint,tint,tint,.76,1.,.76)
	return b.mesh()

# Share the CPU copy of the ground mask, avoiding GPU readback on zoom.
# The chart contains exact path segments, including railway lines. Building
# footprints are indexed separately because they may be rotated.
func prepare():
	if ready_data: return
	ready_data=true
	var art=field.ground_art
	chart_side=art.side
	chart=art.urban_chart
	soil=art.urban_cover
	if art.cover:
		soil_size=art.cover.get_size()
		soil_stride=soil_size.x*2
	var data:Dictionary=field.landscape.data
	if not data.has("positions"): return
	var positions:PackedVector2Array=data.positions
	var dims:PackedVector3Array=data.dimensions
	for j in positions.size():
		if data.kind[j] not in [1,2,3]: continue
		var p:=positions[j]
		var dim:=dims[j]
		var angle:float=data.yaw[j] if data.has("yaw") else 0.
		var axis:=Vector2.from_angle(angle)
		var half:=Vector2(dim.x,dim.y)*.5+Vector2.ONE*.6
		var radius:=axis.abs()*half.x+axis.orthogonal().abs()*half.y
		var lo:=Vector2i(((p-radius)/TILE).floor())
		var hi:=Vector2i(((p+radius)/TILE).floor())
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var key:=Vector2i(x,y)
				if not buildings.has(key): buildings[key]=[]
				buildings[key].append([p,axis,half])

func blocked(p:Vector2,key:Vector2i,planted_only:=false) -> bool:
	if buildings.has(key):
		for box:Array in buildings[key]:
			var d:Vector2=p-box[0]
			var axis:Vector2=box[1]
			var half:Vector2=box[2]
			if absf(d.dot(axis))<half.x and absf(d.cross(axis))<half.y: return true
	if chart.is_empty() or chart_side<=0: return planted_only
	var q:Vector2=p/field.map.world_scale
	if q.distance_squared_to(Vector2(2000,1847))<21.*21.: return true
	var cell:=Vector2i((q/8.).floor()).clampi(0,chart_side-1)
	var idx:=(cell.x+cell.y*chart_side)*16
	if idx+15>=chart.size(): return true
	var first:=int(chart.decode_float(idx))
	var count:=mini(32,int(chart.decode_float(idx+4)))
	var planted:=false
	var plot_count:=int(chart.decode_float(idx+12))
	if plot_count>0:
		var start:=int(chart.decode_float(idx+8))
		for i in plot_count:
			var pos:=(start+i*2)*16
			var delta:=q-Vector2(chart.decode_float(pos),chart.decode_float(pos+4))
			var forward:=Vector2(chart.decode_float(pos+8),chart.decode_float(pos+12))
			if absf(delta.dot(forward))<chart.decode_float(pos+16) and absf(delta.cross(forward))<chart.decode_float(pos+20):
				if chart.decode_float(pos+24)!=4.: return true
				if absf(delta.dot(forward))>chart.decode_float(pos+16)-.18 or absf(delta.cross(forward))>chart.decode_float(pos+20)-.18: return true
				planted=true
				break
	for i in count:
		var at:=(first+i*2)*16
		if at<0 or at+27>=chart.size(): continue
		var a:=Vector2(chart.decode_float(at),chart.decode_float(at+4))
		var b:=Vector2(chart.decode_float(at+8),chart.decode_float(at+12))
		var typ:=chart.decode_float(at+16)
		var nearest:=Geometry2D.get_closest_point_to_segment(q,a,b)
		var width:=chart.decode_float(at+28)
		if width<=0.: width=1.60 if typ==3. else 1.85+typ*.935
		var border:=q.distance_to(nearest)-width
		if typ==4.:
			# Project the paved landing beyond each curb.
			var axis:Vector2=a.direction_to(b)
			if q.distance_to(Geometry2D.get_closest_point_to_segment(q,a-axis*3.9,b+axis*3.9))<1.78: return true
		elif typ==3.:
			if border<.44: return true
		elif border<(3.8 if width>=5.5 else 2.6):
			var along:=a.distance_to(nearest)+chart.decode_float(at+20)
			if width<3.45 or border<.55 or border>1.51 or absf(fposmod(along+1.6,11.2)-5.6)>3.66: return true
			planted=true
	return planted_only and not planted

func habitat(p:Vector2) -> int:
	var map=field.map
	var tile:int=map.ground_type[map.index(p)]
	if tile in [1,4,5,6]: return -1
	if not soil.is_empty():
		var uv:Vector2=(p/float(map.extent)).clampf(0.,.999999)
		var xy:=Vector2i(uv*Vector2(soil_size))
		var k:=xy.y*soil_stride+xy.x*2
		if soil[k+1]<=128: return -1
		if soil[k+1]<163 and tile!=3: return 2
		return 0 if soil[k] in [54,130] else -1
	elif tile==3: return -1
	for dir:Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		if map.ground_type[map.index(p+dir*2.1)]==5: return 2
	return 0

static func common_divisor(a:int,b:int) -> int:
	while b!=0:
		var remainder:=a%b
		a=b
		b=remainder
	return a

func build_tile(key:Vector2i) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(key)^0x41a70c
	var transforms:Array[Array]=[[],[],[],[]]
	var origin:=Vector2(key)*TILE
	for y in SIDE:
		for x in SIDE:
			var p:=origin+(Vector2(x,y)+Vector2(rng.randf_range(.08,.92),rng.randf_range(.08,.92)))*STEP
			if p.x<1. or p.y<1. or p.x>=field.map.extent-1. or p.y>=field.map.extent-1.: continue
			var land:=habitat(p)
			# Small lawns and planted kerbs can sit inside a paved 20 m cell.
			# Require an exact planting bed to override the coarse soil mask.
			if land<0 and (chart.is_empty() or field.map.ground_type[field.map.index(p)] in [4,5,6]): continue
			if blocked(p,key,land<0): continue
			var patch:=.5+.25*sin(p.x*.29+sin(p.y*.13)*2.)+.25*sin(p.y*.34-p.x*.11)
			if rng.randf()>.21+patch*.70: continue
			var roll:=rng.randf()
			var kind:=0
			if land<0: kind=0
			elif land==2 and roll<.31: kind=2
			elif roll<.019*patch: kind=3
			elif roll<.13*patch: kind=1
			var scale:=rng.randf_range(.90,1.48)
			if kind==3: scale*=1.76
			elif land<0: scale*=.68
			var basis:=Basis(Vector3.UP,rng.randf_range(0.,TAU))*Basis.from_scale(Vector3.ONE*scale)
			var h:float=field.map.lift(p)
			var pos:=Vector3(p.x*SQ,h*UP-.034,p.y*SQ)
			# Consume the same random stream outside a new pit.
			if clearings and not clearings.empty and clearings.contains(p,.32 if kind!=3 else 1.1): continue
			transforms[kind].append(Transform3D(basis,pos))
	var nodes:Array[MultiMeshInstance3D]=[]
	var faces:=0
	for kind in 4:
		if transforms[kind].is_empty(): continue
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=meshes[kind]
		mm.instance_count=transforms[kind].size()
		var buf:=PackedFloat32Array()
		buf.resize(mm.instance_count*12)
		# Candidates are generated in rows. Interleave those rows in the
		# instance buffer so a visible prefix covers the tile at every LOD.
		# A coprime stride visits every existing transform exactly once.
		var n:=mm.instance_count
		var stride:=maxi(1,int(float(n)*.61803398875))
		while common_divisor(stride,n)!=1: stride+=1
		var start:=posmod(hash(Vector3i(key.x,key.y,kind)),n)
		for i in mm.instance_count:
			var t:Transform3D=transforms[kind][(start+i*stride)%n]
			var b:=t.basis.transposed()
			var p:=t.origin
			var o:=i*12
			buf[o]=b.x.x
			buf[o+1]=b.x.y
			buf[o+2]=b.x.z
			buf[o+3]=p.x
			buf[o+4]=b.y.x
			buf[o+5]=b.y.y
			buf[o+6]=b.y.z
			buf[o+7]=p.y
			buf[o+8]=b.z.x
			buf[o+9]=b.z.y
			buf[o+10]=b.z.z
			buf[o+11]=p.z
		mm.buffer=buf
		var node:=MultiMeshInstance3D.new()
		node.name="Meadow%d_%d_%d"%[key.x,key.y,kind]
		node.multimesh=mm
		node.material_override=material
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin=1.
		var face_count:=meshes[kind].surface_get_array_len(0)/3
		node.set_meta("plant_faces",face_count)
		node.visible=false
		root.add_child(node)
		nodes.append(node)
		faces+=mm.instance_count*face_count
	return {"nodes":nodes,"faces":faces,"age":age}

func update(rect:Rect2,zoom:float):
	last_rect=rect
	material.set_shader_parameter("zoom",zoom)
	var on:bool=field.landscape.data.get("city_blocks",false) and zoom>8.
	if not on:
		if enabled:
			for entry:Dictionary in active.values():
				for node:MultiMeshInstance3D in entry.nodes: node.visible=false
			active.clear()
		enabled=false
		triangles=0
		groups=0
		last_zoom=zoom
		return
	prepare()
	# Invert the orthographic projection at the lowest and highest terrain
	# elevations, then reject tiles using their projected ground bounds.
	var low:=Vector2(INF,INF)
	var high:=Vector2(-INF,-INF)
	for x in [rect.position.x,rect.end.x]:
		for y in [rect.position.y,rect.end.y]:
			for h in [0.,field.map.ray_height]:
				var p:Vector2=Vector2(y+x*.5+h,y-x*.5+h)*field.view_sign
				low=low.min(p)
				high=high.max(p)
	var lo:=Vector2i((low/TILE).floor()).maxi(0)
	var hi:=Vector2i((high/TILE).floor()).mini(ceili(field.map.extent/TILE)-1)
	var bounds:=Rect2i(lo,hi-lo+Vector2i.ONE)
	enabled=true
	last_bounds=bounds
	last_zoom=zoom
	age+=1
	var next:Dictionary={}
	triangles=0
	groups=0
	var area:=rect.grow(4.)
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var key:=Vector2i(x,y)
			var center:Vector2=(Vector2(key)+Vector2.ONE*.5)*TILE
			var h:float=field.map.lift(center)
			var q:Vector2=field.flat(center)-Vector2(0.,h)
			if not area.intersects(Rect2(q-Vector2(TILE,TILE*1.15),Vector2(TILE*2.,TILE*2.3))): continue
			if not cache.has(key): cache[key]=build_tile(key)
			var entry:Dictionary=cache[key]
			entry.age=age
			next[key]=entry
			# The same deterministic prefix grows into view as detail becomes
			# resolvable. This also limits the cost at the onset of close view.
			var density:=smoothstep(8.,15.,zoom)
			for node:MultiMeshInstance3D in entry.nodes:
				var mm:=node.multimesh
				var count:=ceili(mm.instance_count*density)
				mm.visible_instance_count=count
				node.visible=count>0
				if count>0:
					triangles+=count*int(node.get_meta("plant_faces"))
					groups+=1
	for key in active:
		if next.has(key): continue
		for node:MultiMeshInstance3D in active[key].nodes: node.visible=false
	active=next
	if cache.size()>CACHE_LIMIT:
		var expired:Array[Vector2i]=[]
		for key in cache:
			if not active.has(key): expired.append(key)
		expired.sort_custom(func(a:Vector2i,b:Vector2i): return cache[a].age<cache[b].age)
		for i in mini(expired.size(),cache.size()-CACHE_LIMIT):
			var key:=expired[i]
			for node:MultiMeshInstance3D in cache[key].nodes: node.queue_free()
			cache.erase(key)

func invalidate_ground():
	craters=field.map.craters
	if cache.is_empty(): return
	for key:Vector2i in cache.keys():
		var center:=(Vector2(key)+Vector2.ONE*.5)*TILE
		for z in clearings.changed:
			if center.distance_squared_to(Vector2(z.x,z.y))>pow(z.z+TILE,2.): continue
			for node:MultiMeshInstance3D in cache[key].nodes:
				node.visible=false
				node.queue_free()
			cache.erase(key)
			active.erase(key)
			break

func light(sky:Vector4,full:bool):
	# Impacts change the display height field. Re-root the cached plants
	# against it when that happens, including while the camera is stationary.
	if ready_data and field.map.craters!=craters:
		craters=field.map.craters
		for entry:Dictionary in cache.values():
			for node:MultiMeshInstance3D in entry.nodes:
				node.visible=false
				node.queue_free()
		cache.clear()
		active.clear()
		if enabled: update(last_rect,last_zoom)
	if sky==last_sky and full==last_full: return
	last_sky=sky
	last_full=full
	material.set_shader_parameter("sun",sky)
	material.set_shader_parameter("fine",full)
