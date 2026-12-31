extends SceneTree
## Validate exactly the profile families used by the Moscow instance map.
const Sites=preload("res://view/volume/city_sites.gd")
const Builder=preload("res://view/volume/apartments.gd")
const Battle=preload("res://sim/battle.gd")
const Maps=Battle.Maps
var checks:=0
var failures:=0
func check(ok:bool,msg:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<=28: printerr("FAIL ",msg)

func test_mesh(code:int,stage:int,near:bool) -> Vector2i:
	var builder:=Builder.new()
	var kind:=code/1000
	var tag:="%s %s/%s/%s"%[Sites.title(code),code,stage,near]
	Sites.MODELS[kind].build(builder,code/10%100,code%10,stage,near)
	var vertices:=builder.vertices
	var paint:=builder.paint
	var idx:=builder.indices
	check(vertices.size()>0 and vertices.size()==paint.size() and idx.size()%3==0,"streams "+tag)
	var low:=Vector3.INF
	var high:=-Vector3.INF
	var glazed:=0
	var sane:=true
	for i in vertices.size():
		low=low.min(vertices[i])
		high=high.max(vertices[i])
		if not vertices[i].is_finite(): sane=false
		var mat:=roundi(paint[i].a*255.)
		if mat>=64 and mat<128: glazed+=1
	for k in range(0,idx.size(),3):
		var a:=vertices[idx[k]]
		var b:=vertices[idx[k+1]]
		var c:=vertices[idx[k+2]]
		if (a-b).cross(c-b).length_squared()<1.e-18: sane=false
	check(sane,"degenerate face or nonfinite coordinate "+tag)
	check(low.y>=-.02 and low.y<.05 and high.y<=1.06 and minf(low.x,low.z)>=-.54 and maxf(high.x,high.z)<=.54,
		"mesh bounds "+tag+" "+str(low)+" to "+str(high))
	if not stage:
		check(high.y>=.70 and high.x-low.x>=.78 and high.z-low.z>=.72,"undersized shell "+tag)
		if near:
			check(glazed>0,"missing night window material "+tag)
			check(low.x<=Sites.door_offset(code) and high.x>=Sites.door_offset(code),"door offset "+tag)
	if stage==3: check(high.y<=.25 and not glazed,"ruins "+tag)
	var tris:=idx.size()/3
	check(tris<=(2100 if near else 560),"mesh cost "+tag+" "+str(tris))
	return Vector2i(tris,glazed)

func _init():
	var data:=Maps.load_map(Maps.folder("moscow"),true,false)
	var b:=Battle.new(870912,data)
	var p:=b.environment.props
	var kinds:={}
	var counts:=PackedInt32Array()
	counts.resize(Sites.MODELS.size())
	for i in p.pos.size():
		if p.kind[i]!=p.HOUSE: continue
		var code:=Sites.profile(p.sizes[i],p.style[i],p.pos[i],b.map.extent)
		if not code: continue
		counts[code/1000]+=1
		kinds[code]=true
		check(code==Sites.profile(p.sizes[i],p.style[i],p.pos[i],b.map.extent),"stable type")
	var totals:={}
	check(Sites.MODELS.size()==Sites.LABELS.size() and Sites.LABELS.size()==Sites.DOORS.size(),"site registry")
	for i in range(1,counts.size()):
		check(counts[i]>0,"missing "+Sites.LABELS[i])
		totals[Sites.LABELS[i]]=Vector2i.ZERO
	for code:int in kinds:
		var label:=Sites.title(code)
		for stage in 4:
			var far:=test_mesh(code,stage,false)
			var near:=test_mesh(code,stage,true)
			totals[label]=totals[label].max(Vector2i(far.x,near.x))
			check(far.x<=near.x,"distant mesh larger than near "+label)
			var a:=Sites.ensure(code,stage,false)
			var bkey:=Sites.ensure(code,stage,true)
			var far_box:AABB=Sites.Geometry.models[a].get_aabb()
			var near_box:AABB=Sites.Geometry.models[bkey].get_aabb()
			check(a!=bkey and bkey==Sites.ensure(code,stage,true),"mesh cache "+label)
			check(absf(far_box.end.y-near_box.end.y)<=.095,"roof jumps between zoom levels "+str(code)+"/"+str(stage))
	print("DISTRICT MODELS ",counts," profiles ",kinds.size()," max far/near ",totals)
	print("DISTRICT MODEL checks ",checks," failures ",failures)
	quit(int(failures>0))
