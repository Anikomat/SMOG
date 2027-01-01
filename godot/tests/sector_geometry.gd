extends SceneTree
const B=preload("res://sim/battle.gd")
const Maps=B.Maps
var errors:=0
var checks:=0
var count:=0
var gates:=0

func check(ok:bool,why:String):
	checks+=1
	if ok: return
	if errors<12: printerr("FAIL ",why)
	errors+=1

func verify(id:String):
	var data:=Maps.load_map(Maps.folder(id),true,false)
	var paper:=Maps.chart_geometry(data)
	var b:=B.new(71,data)
	var regions:=b.sectors
	check(regions.preset==id and paper.preset==id,id+" authored")
	check(regions.gates.size()==6,id+" entrances")
	for p:Vector2 in regions.gates:
		gates+=1
		var poly:PackedVector2Array=regions.gates[p]
		check(Geometry2D.triangulate_polygon(poly).size()==9 and Geometry2D.is_point_in_polygon(p,poly),id+" gate "+str(p))
	for i in b.points.size():
		count+=1
		var tag:=id+" "+b.point_ids[i]
		var p:=b.points[i]
		var poly:=regions.outlines[i]
		check(Geometry2D.triangulate_polygon(poly).size()==(poly.size()-2)*3 and regions.contains(i,Vector2.ZERO),tag+" polygon")
		for j in poly.size():
			var q:=p+poly[j]
			check(q.x>=0 and q.y>=0 and q.x<=b.map.extent and q.y<=b.map.extent,tag+" bounds")
			check((paper.outlines[i][j]*b.map.world_scale).is_equal_approx(poly[j]),tag+" projection")
			check(regions.objective(b.points,b.point_masks,q)==i,tag+" vertex "+str(j))
			check(regions.objective(b.points,b.point_masks,p+poly[j].lerp(poly[j-1],.5))==i,tag+" edge "+str(j))
		for j in i:
			var nearby:=Transform2D(0.,b.points[j]-p)*regions.outlines[j]
			check(Geometry2D.intersect_polygons(poly,nearby).is_empty(),tag+" overlaps "+b.point_ids[j])
	if id!="moscow": return
	b.escalation.level=1
	b.time=500
	for i in b.points.size():
		if i!=2: b.disable_point(i)
	var location:=b.points[2]+Vector2(135,0)
	check(location.distance_to(b.points[2])>b.ranges.core and b.strike.request(b,location),"outer corner accepted")
	b.time=b.strike.due
	b.strike.step(b)
	check(b.deathmatch and b.strike.disabled=="C","peripheral hit on final sector triggers deathmatch")

func _init():
	for item in Maps.presets: verify(item.id)
	print("SECTORS ",count," objectives ",gates," gates ",checks," checks failures ",errors)
	quit(int(errors>0))
