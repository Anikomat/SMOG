extends RefCounted
# Models are immutable. Only one compressed slice is decoded on first use.
# Avoid .obj import copies, material-per-face splits and per-person nodes.
const ROOT:="res://assets/relief/"
static var keys:Dictionary={}
static var raw:PackedByteArray
static var models:Dictionary={}
static var weights:Dictionary={}

static func available() -> bool:
	return FileAccess.file_exists(ROOT+"geometry.json") and FileAccess.file_exists(ROOT+"geometry.bin")

static func open():
	if not keys.is_empty(): return
	raw=FileAccess.get_file_as_bytes(ROOT+"geometry.bin")
	keys=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"geometry.json"))

static func model(key:String) -> ArrayMesh:
	if models.has(key): return models[key]
	var data:Array=keys[key]
	var off:=int(data[0])
	var p:=int(data[2])
	var c:=p+int(data[3])
	var end:=c+int(data[4])
	var extra:=int(data[6]) if data.size()>6 else 0
	var decoded:=raw.slice(off,off+int(data[1])).decompress(end+extra,FileAccess.COMPRESSION_DEFLATE)
	var streams:=[]
	streams.resize(Mesh.ARRAY_MAX)
	streams[Mesh.ARRAY_VERTEX]=bytes_to_var(decoded.slice(0,p))
	streams[Mesh.ARRAY_COLOR]=bytes_to_var(decoded.slice(p,c))
	streams[Mesh.ARRAY_INDEX]=bytes_to_var(decoded.slice(c,end))
	if extra:
		var axles:Array=bytes_to_var(decoded.slice(end))
		streams[Mesh.ARRAY_TEX_UV]=axles[0]
		streams[Mesh.ARRAY_TEX_UV2]=axles[1]
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,streams)
	mesh.resource_name=key
	models[key]=mesh
	weights[key]=int(data[5])
	return mesh

class Batch:
	var node:=MultiMeshInstance3D.new()
	var table:=MultiMesh.new()
	var count:=0
	var buffer:=PackedVector4Array()
	var stride:=4
	var faces:=0
	var dirty:=false

	func _init(root:Node,mat:ShaderMaterial,geometry:Mesh,triangles:int):
		faces=triangles
		node.material_override=mat
		table.transform_format=MultiMesh.TRANSFORM_3D
		# On the compatibility renderer a custom-only stream can also
		# modulate vertex paint. Supply an explicit neutral tint there.
		if RenderingServer.get_current_rendering_method()=="gl_compatibility":
			table.use_colors=true
			stride=5
		table.use_custom_data=true
		table.mesh=geometry
		node.multimesh=table
		# Clipping by bucket already happened before submission. The extra
		# margin covers pitch of long guns, wind and the in-between pose.
		node.extra_cull_margin=15.
		root.add_child(node)

	func grow():
		var first:=buffer.size()
		buffer.resize(maxi(stride*4,first*2))
		if stride==5:
			for i in range(first+3,buffer.size(),stride): buffer[i]=Vector4.ONE

	func add(t:Transform3D,custom:Color):
		dirty=true
		var n:=count*stride
		if n>=buffer.size(): grow()
		var b:=t.basis.transposed()
		var at:=t.origin
		buffer[n]=Vector4(b.x.x,b.x.y,b.x.z,at.x)
		buffer[n+1]=Vector4(b.y.x,b.y.y,b.y.z,at.y)
		buffer[n+2]=Vector4(b.z.x,b.z.y,b.z.z,at.z)
		buffer[n+stride-1]=Vector4(custom.r,custom.g,custom.b,custom.a)
		count+=1

	# Distant models have upright bases. Pack the basis just once, without
	# creating or transposing a full Transform3D per person and turret.
	func upright(at:Vector3,fwd:Vector2,height:float,metadata:Vector4):
		dirty=true
		var n:=count*stride
		if n>=buffer.size(): grow()
		buffer[n]=Vector4(fwd.x,0.,-fwd.y,at.x)
		buffer[n+1]=Vector4(0.,height,0.,at.y)
		buffer[n+2]=Vector4(fwd.y,0.,fwd.x,at.z)
		buffer[n+stride-1]=metadata
		count+=1

	func swap_remove(index:int):
		# Static props use a dense prefix. Only the vacated slot changes.
		count-=1
		if index<count:
			var a:=index*stride
			var b:=count*stride
			for k in stride: buffer[a+k]=buffer[b+k]
			dirty=true

	func flush():
		if dirty and count>0:
			var capacity:=buffer.size()/stride
			# A full-map pass may reserve hundreds of thousands of slots.
			# Release excess storage on zoom-in before the next buffer upload.
			if capacity>=4096 and count*4<capacity:
				capacity=nearest_po2(maxi(256,count*2))
				buffer.resize(capacity*stride)
			if table.instance_count!=capacity: table.instance_count=capacity
			table.buffer=buffer.to_byte_array().to_float32_array()
		if table.visible_instance_count!=count: table.visible_instance_count=count
		dirty=false

var root:Node3D
const Clearings=preload("res://view/volume/clearings.gd")
var clearings:Clearings
var mat:ShaderMaterial
var batches:Dictionary={}
var groups:=0
var instances:=0
var triangles:=0

func _init(parent:Node3D,shader:ShaderMaterial):
	open()
	root=parent
	mat=shader

func begin():
	for batch:Batch in batches.values(): batch.count=0

func bucket(key:String) -> Batch:
	var batch:Batch=batches.get(key)
	if not batch:
		var geo:=model(key)
		batch=Batch.new(root,mat,geo,weights[key])
		batch.node.name=key
		batches[key]=batch
	return batch

func add(key:String,t:Transform3D,c:Color):
	if clearings and not clearings.empty and clearings.intersects(t,model(key).get_aabb()): return
	bucket(key).add(t,c)

func finish():
	groups=0
	instances=0
	triangles=0
	for batch:Batch in batches.values():
		batch.flush()
		if batch.count:
			groups+=1
			instances+=batch.count
			triangles+=batch.count*batch.faces
