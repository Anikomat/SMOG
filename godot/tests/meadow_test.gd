extends SceneTree
# Run with --headless --path godot --script res://tests/meadow_test.gd
const Meadow=preload("res://view/volume/meadow.gd")

class TestMap:
	var extent:=160
	var world_scale:=1.
	var ray_height:=2.
	var craters:=PackedVector4Array()
	var ground_type:=PackedByteArray()
	func _init():
		ground_type.resize(400)
		ground_type.fill(0)
		for y in 20: ground_type[y*20+14]=5
	func index(p:Vector2) -> int:
		var c:=Vector2i(p/8.).clampi(0,19)
		return c.x+c.y*20
	func lift(p:Vector2) -> float: return p.x*.006+p.y*.003

class TestArt:
	var side:=0
	var cover:Texture2D
	var urban_chart:=PackedByteArray()
	var urban_cover:=PackedByteArray()

class TestLandscape:
	var data:Dictionary={"city_blocks":true,"positions":PackedVector2Array([Vector2(65,65)]),
		"dimensions":PackedVector3Array([Vector3(12,8,5)]),"kind":PackedByteArray([1]),
		"yaw":PackedFloat32Array([.3])}

class TestField:
	var map:=TestMap.new()
	var ground_art:=TestArt.new()
	var landscape:=TestLandscape.new()
	var land:=ShaderMaterial.new()
	var fog_texture:Texture2D
	var view_sign:=1.
	func flat(p:Vector2) -> Vector2: return Vector2(p.x-p.y,(p.x+p.y)*.5)*view_sign

func _initialize():
	var stage:=Node3D.new()
	root.add_child(stage)
	var field:=TestField.new()
	var meadow:=Meadow.new(stage,field)
	assert(meadow.meshes.size()==4)
	meadow.update(Rect2(0.,35.,32.,35.),16.)
	assert(meadow.groups>0 and meadow.triangles>0)
	var count:=meadow.triangles
	var cache_size:=meadow.cache.size()
	meadow.update(Rect2(0.,35.,32.,35.),16.)
	assert(meadow.triangles==count and meadow.cache.size()==cache_size)
	assert(meadow.blocked(Vector2(65,65),Vector2i(Vector2(65,65)/12.)))
	assert(meadow.habitat(Vector2(116,60))==-1)
	meadow.light(Vector4(.2,.6,1.,0.),true)
	meadow.update(Rect2(0.,35.,32.,35.),4.)
	assert(meadow.groups==0 and meadow.triangles==0)
	field.view_sign=-1.
	meadow.update(Rect2(-32.,-70.,32.,35.),16.)
	assert(meadow.groups>0)
	print("Meadow tests passed, ",count," triangles in first view")
	stage.queue_free()
	quit()
