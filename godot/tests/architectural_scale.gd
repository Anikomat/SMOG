extends SceneTree
## Measure generated surfaces on the actual Moscow lots, after instance
## scaling. Include medium and close LOD, plus all damage states.
const Sites=preload("res://view/volume/city_sites.gd")
const Districts=preload("res://view/volume/districts.gd")
const Battle=preload("res://sim/battle.gd")
const Field=preload("res://view/field.gd")
const Maps=Battle.Maps
const Geometry=Sites.Geometry
var checks:=0
var errors:=0
var seen:={}
var doors:=0

func check(condition:bool,why:String):
	checks+=1
	if condition: return
	errors+=1
	if errors<=14: printerr("FAIL ",why)

func audit(code:int,metres:Vector3,state:int,near:bool):
	var key:=Sites.ensure(code,state,near,metres)
	if seen.has(key): return
	seen[key]=true
	var mesh:ArrayMesh=Geometry.models[key]
	var kind:=code/1000
	var tag:=Sites.title(code)+" "+key
	var bounds:=mesh.get_aabb()
	check(bounds.end.y<=1.06 and bounds.position.y>=-.02 and bounds.end.x<=.54 and bounds.position.x>=-.54,"shell "+tag)
	check(Geometry.weights[key]<=(2100 if near else 560),"faces "+tag+" "+str(Geometry.weights[key]))
	if state>0 or kind not in [Sites.Kind.MARKET,Sites.Kind.OFFICE,Sites.Kind.SHOP,Sites.Kind.SCHOOL,Sites.Kind.CLINIC,Sites.Kind.COTTAGE,Sites.Kind.POST,Sites.Kind.SUPERSTORE,Sites.Kind.LIBRARY,Sites.Kind.CINEMA]: return
	var arrays:=mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var paint:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var openings:=0
	for i in range(0,indices.size(),3):
		var id:=indices[i]
		if paint[id].to_html(false)!="262e30": continue
		var a:=vertices[id]
		var b:=vertices[indices[i+1]]
		var c:=vertices[indices[i+2]]
		if a.y!=b.y or a.z<.25: continue
		var size:=(c-a).abs()*metres
		check(size.x>=1.4 and size.x<=2.4 and size.y>=2.07 and size.y<=2.44,"pedestrian opening "+tag+" "+str(size))
		openings+=1
		doors+=1
	check(openings>0,"entry missing "+tag)

func _init():
	var b:=Battle.new(552,Maps.load_map(Maps.folder("moscow"),true,false))
	var props:=b.environment.props
	var lots:=0
	for i in props.kind.size():
		if props.kind[i]!=props.HOUSE: continue
		var s:=props.sizes[i]
		var code:=Sites.profile(s,props.style[i],props.pos[i],b.map.extent)
		if not code: continue
		var metres:=Vector3(maxf(s.x,s.y)*Districts.SQ,s.z*Districts.UP,minf(s.x,s.y)*Districts.SQ)/Field.METRE
		lots+=1
		for stage in 4:
			for near in [true,false]: audit(code,metres,stage,near)
	print("ARCHITECTURE lots ",lots," meshes ",seen.size()," openings ",doors," checks ",checks," failures ",errors)
	quit(int(errors>0))
