extends RefCounted
## Terrain-projected weather patch above the field and below commands.
## No screen readback, entity list, fog mutation, or real-time clock.
const Storm=preload("res://sim/blizzard.gd")
const Weather=preload("res://view/blizzard.gdshader")
const CELLS:=40
const Front=Storm.Front
var texture:ImageTexture
var event:=-1
var patch:MeshInstance2D
var mat:ShaderMaterial
var origin:=Vector2.INF
var relief:=PackedVector4Array()

func update(c,state:Dictionary):
	var tick:int=c.frame.tick
	if state.is_empty() or state.impact<0 or tick<state.impact or tick>=state.end or c.big_map:
		if is_instance_valid(patch): patch.visible=false
		return
	var field=c.field
	if not is_instance_valid(patch):
		patch=MeshInstance2D.new()
		mat=ShaderMaterial.new()
		mat.shader=Weather
		patch.material=mat
		field.add_child(patch)
		origin=Vector2.INF
	# Use the renderer's applied terrain revision. A strike can excavate
	# the ground while this storm is still covering the same target.
	if origin!=state.target or relief!=field.floor_map.craters:
		origin=state.target
		relief=field.floor_map.craters
		patch.mesh=surface(field,origin,c.frame.ranges.limit)
	if event!=state.impact or not texture:
		event=state.impact
		var bytes:PackedByteArray=state.get("flow",PackedByteArray())
		if bytes.size()!=Front.SIDE*Front.SIDE: return
		var image:=Image.create_from_data(Front.SIDE,Front.SIDE,false,Image.FORMAT_R8,bytes)
		texture=ImageTexture.create_from_image(image)
		mat.set_shader_parameter("travel",texture)
		var wind:Vector2=state.wind
		var direction:=Vector2(wind.x-wind.y,(wind.x+wind.y)*.5)
		mat.set_shader_parameter("wind",direction.normalized() if direction.length_squared()>.01 else Vector2.RIGHT)
	patch.visible=true
	patch.scale=Vector2.ONE*field.scale_factor
	patch.position=field.ground.position
	var t:=float(tick-state.impact)+clampf(c.interp,0.,1.)
	var left:=float(state.end-state.impact)-t
	mat.set_shader_parameter("phase",t*.2+state.team*13.5)
	mat.set_shader_parameter("strength",smoothstep(-1.,5.,t)*smoothstep(0.,9.,left))
	mat.set_shader_parameter("span",c.frame.ranges.limit*field.scale_factor)
	mat.set_shader_parameter("wave",Front.reach(t/Storm.DURATION,c.frame.ranges.snow,c.frame.ranges.limit)/c.frame.ranges.limit)

static func surface(field,p:Vector2,limit:=Storm.LIMIT) -> ArrayMesh:
	# Bake an indexed patch once per target. Clip to map borders, sampling
	# the same elevation and projection used by order and warning rings.
	var lo:Vector2=(p-Vector2.ONE*limit).max(Vector2.ZERO)
	var hi:Vector2=(p+Vector2.ONE*limit).min(Vector2.ONE*(field.extent-.001))
	var vertices:=PackedVector2Array()
	var uv:=PackedVector2Array()
	var indices:=PackedInt32Array()
	for y in CELLS+1:
		for x in CELLS+1:
			var q:=lo+(hi-lo)*Vector2(x,y)/CELLS
			vertices.append(field.project(q))
			uv.append((q-p)/limit)
			if x==0 or y==0: continue
			var d:=vertices.size()-1
			var a:=d-CELLS-2
			indices.append_array(PackedInt32Array([a,a+1,d,a,d,d-1]))
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=indices
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result
