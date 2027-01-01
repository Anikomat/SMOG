extends RefCounted
## Immutable map geometry, shared by the worker and the local view. Footprints
## use offsets from the current objective; scenario drills can relocate a point.
static var plans:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/sectors.json"))
var preset:=""
var outlines:Array[PackedVector2Array]=[]
var bounds:Array[Rect2]=[]
var gates:Dictionary={}

static func terrain(data:Dictionary,p:Vector2,scale:float) -> int:
	var width:=int(data.get("extent",1600)/(8.*scale))
	var cell:=Vector2i(p/(8.*scale)).clampi(0,width-1)
	return int(data.grid[cell.y*width+cell.x])

func _init(data:Dictionary,scale:float,points:PackedVector2Array,radius:float):
	var extent:=float(data.get("extent",1600))
	if not points.is_empty():
		for key in plans:
			var row:Dictionary=plans[key]
			var at:=Vector2(row.anchor[0],row.anchor[1])*scale
			if points.size()==row.points.size() and at.distance_squared_to(points[0])<.01:
				preset=key
				break
	for i in points.size():
		var shape:=PackedVector2Array()
		if preset!="":
			var spec:Array=plans[preset].points[i]
			for pair in spec: shape.append(Vector2(pair[0],pair[1])*scale)
		else:
			# Generated terrain: stop short of rivers and nearby objectives.
			var center:=points[i]
			var r:=radius
			for other in points:
				if other!=center: r=minf(r,center.distance_to(other)*.46)
			var tile:int=terrain(data,center,scale)
			for k in 8:
				var axis:=Vector2.from_angle(k*PI/4.).snappedf(.00001)
				var end:=center+axis*r
				for step in [0.55,0.75,1.]:
					var q:Vector2=center+axis*r*step
					if terrain(data,q,scale)==5 and tile!=5:
						end=q-axis*r*.12
						break
				shape.append(end.clampf(0.,extent)-center)
		outlines.append(shape)
		var box:=Rect2(Vector2.ZERO,Vector2.ZERO)
		for v in shape: box=box.expand(v)
		bounds.append(box.grow(.001))
	for side in 2:
		for j in data.entries[side].size():
			var a:Array=data.entries[side][j]
			var p:=Vector2(a[0],a[1])
			var dims:Array=plans[preset].gates[side*3+j] if preset!="" else [radius*1.4,radius*.62,radius*.62,0.]
			var unit:=scale if preset!="" else 1.
			var depth:=float(dims[0])*unit
			var north:=float(dims[1])*unit
			var south:=float(dims[2])*unit
			var skew:=float(dims[3])*unit
			var dir:=1. if p.x<extent*.5 else -1.
			var poly:=PackedVector2Array()
			for v in [Vector2(0,-north),Vector2(depth*.72,-north+skew),Vector2(depth,skew),Vector2(depth*.72,south+skew),Vector2(0,south)]:
				poly.append((p+Vector2(v.x*dir,v.y)).clampf(0.,extent))
			gates[p]=poly

func contains(i:int,offset:Vector2) -> bool:
	if i<0 or i>=bounds.size() or not bounds[i].has_point(offset): return false
	var shape:=outlines[i]
	if Geometry2D.is_point_in_polygon(offset,shape): return true
	# A position can lose a fraction of a millimetre on a round trip through
	# world coordinates. Include edges regardless of winding or float rounding.
	for j in shape.size():
		if offset.distance_squared_to(Geometry2D.get_closest_point_to_segment(offset,shape[j-1],shape[j]))<=.000001:
			return true
	return false

func objective(points:PackedVector2Array,masks:PackedByteArray,p:Vector2) -> int:
	if not p.is_finite(): return -1
	for i in points.size():
		if masks[i] and contains(i,p-points[i]): return i
	return -1
