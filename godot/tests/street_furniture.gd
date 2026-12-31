extends SceneTree
const Streets=preload("res://view/volume/streets.gd")
class MapStub:
	var source_extent:=4000
	var world_scale:=1.25
	var tiles:=PackedByteArray([0])
	func index(_p:Vector2) -> int: return 0
	func lift(_p:Vector2) -> float: return 0.
class LevelsStub:
	var folder:="res://assets/moscow/lod/surface3d"
class LandscapeStub:
	var data:={}
class ViewStub:
	const METRE:=.70710678
	var map:=MapStub.new()
	var floor_map:=map
	var levels:=LevelsStub.new()
	var landscape:=LandscapeStub.new()
	var extent:=5000
	func project(p:Vector2) -> Vector2: return Vector2(p.x-p.y,(p.x+p.y)*.5)
func _initialize():
	call_deferred("run_test")
func run_test():
	var root3:=Node3D.new()
	root.add_child(root3)
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/moscow/lod/levels.json"))
	var street:=Streets.new(root3,ViewStub.new(),ShaderMaterial.new(),data.ground)
	print("STREETS roads=",street.road_count," segments=",street.segments.size()," junctions=",street.junction_count," model counts=",street.model_counts)
	var ok:bool=street.road_count>0 and street.junction_count>0 and street.model_counts[0]>0 and street.model_counts[5]>0 and street.model_counts[6]>0
	# Check both ends, including the sidewalk opposite the stem of a T.
	var obstacles:={}
	var signals:=0
	for row in street.entries:
		if row.kind>=2 and row.kind<=4: signals+=1
		if row.kind>=10 and row.kind!=22: continue
		var p:Vector2=row.p/1.25
		var key:=Vector2i((p/8.).floor())
		if not obstacles.has(key): obstacles[key]=[]
		obstacles[key].append(p)
	var blocked:=0
	for walk in data.ground.walks:
		var dir:=Vector2(walk[2],walk[3])
		for side:float in [-1.,1.]:
			var at:Vector2=Vector2(walk[0],walk[1])+dir.orthogonal()*side*(walk[4]+1.8)
			var key:=Vector2i((at/8.).floor())
			for y in range(key.y-1,key.y+2):
				for x in range(key.x-1,key.x+2):
					for p:Vector2 in obstacles.get(Vector2i(x,y),[]):
						if absf((p-at).dot(dir))<1.24 and absf((p-at).cross(dir))<2.1: blocked+=1
	print("CROSSWALKS ",data.ground.walks.size()," blocked exits ",blocked," signals ",signals)
	ok=ok and blocked==0 and signals>street.junction_count
	street.update(Rect2(-100,1900,250,200),8.)
	street.light(Vector4(0,0,0,0),true)
	print("STREETS visible=",street.count," triangles=",street.triangles," batches=",street.groups)
	ok=ok and street.count>0 and street.triangles>0 and street.groups<=Streets.MODEL_COUNT and not street.model_counts.has(0)
	street.update(Rect2(-100,1900,250,200),.1)
	ok=ok and street.count==0 and street.groups==0
	root3.queue_free()
	quit(0 if ok else 1)
