extends SceneTree
const Terrain=preload("res://sim/terrain.gd")
var checks:=0
var mismatches:=0
func compare(dir:String):
	var src:=Image.load_from_file(ProjectSettings.globalize_path(dir+"/height.png"))
	var side:=src.get_width()-1
	var grid:=PackedByteArray()
	grid.resize((side/8)*(side/8))
	var map:=Terrain.new({"grid":grid,"elevation":PackedInt32Array(Array(grid)),"extent":roundi(side*1.25),"source_extent":side})
	map.surface=src
	var points:=PackedVector2Array()
	var old:=PackedFloat64Array()
	var rng:=RandomNumberGenerator.new()
	rng.seed=30501
	for j in 24000:
		var p:=Vector2(rng.randf(),rng.randf())*(map.extent+40.)-Vector2(20.,20.)
		if j%4==0: p=p.snapped(Vector2.ONE*map.world_scale)
		points.append(p)
		old.append(map.lift(p))
	map.load_surface(dir)
	for j in points.size():
		var correct:=old[j]
		var result:=map.lift(points[j])
		checks+=1
		if result!=correct:
			if mismatches<5: printerr("height ",points[j]," ",correct," vs ",result)
			mismatches+=1

func _init():
	for dir in ["","winter/basin/","winter/lake/","winter/west/","crossing/"]:
		compare("res://assets/"+dir+"lod")
	print("HEIGHT SAMPLES ",checks," mismatches ",mismatches)
	quit(1 if mismatches else 0)
