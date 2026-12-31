extends RefCounted
## Spatial index of blast clearances in simulation coordinates.
const Crater=preload("res://sim/crater.gd")
const BIN:=128.
const FLAT:=0.7071067811865476

var revision:=0
var empty:=true
var bins:={}
var changed:=PackedVector3Array()
var _zones:=PackedVector3Array()
var _craters:=PackedVector4Array()
var _marks_revision:=-1
var _time:=-1

func sync(env:Dictionary) -> bool:
	var craters:PackedVector4Array=env.get("craters",PackedVector4Array())
	var marks:Dictionary=env.get("marks",{})
	var marks_revision:int=marks.get("revision",-1)
	var time:int=env.get("time",_time)
	var rewind:=time<_time
	_time=time
	if not rewind and craters==_craters and marks_revision==_marks_revision: return false
	_craters=craters.duplicate()
	_marks_revision=marks_revision
	var zones:=PackedVector3Array()
	for c in craters:
		if c.z>0.: zones.append(Vector3(c.x,c.y,c.z*Crater.CLEAR))
	for m:Dictionary in marks.get("scars",[]):
		if int(m.type) not in [0,1,5]: continue
		var p:Vector2=m.p
		var radius:=float(m.size_m)*Crater.PIT_RADIUS
		if radius>0.: zones.append(Vector3(p.x,p.y,radius))
	if zones==_zones: return false
	# Include old footprints on rewind, eviction or replacement.
	var before:={}
	var after:={}
	changed=PackedVector3Array()
	for z in _zones: before[z]=true
	for z in zones:
		after[z]=true
		if not before.has(z): changed.append(z)
	for z in _zones:
		if not after.has(z): changed.append(z)
	_zones=zones
	bins.clear()
	for z in zones:
		var center:=Vector2(z.x,z.y)
		var reach:=Vector2.ONE*z.z
		var lo:=Vector2i(((center-reach)/BIN).floor())
		var hi:=Vector2i(((center+reach)/BIN).floor())
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var key:=Vector2i(x,y)
				if not bins.has(key): bins[key]=[]
				bins[key].append(z)
	empty=bins.is_empty()
	revision+=1
	return true

func contains(p:Vector2,extra:=0.) -> bool:
	if empty: return false
	# Extra clearance can extend beyond the bins occupied by a circle.
	var margin:=maxf(0.,extra)
	var reach:=Vector2.ONE*margin
	var lo:=Vector2i(((p-reach)/BIN).floor())
	var hi:=Vector2i(((p+reach)/BIN).floor())
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			for z:Vector3 in bins.get(Vector2i(x,y),[]):
				var r:=z.z+margin
				if p.distance_squared_to(Vector2(z.x,z.y))<=r*r: return true
	return false

static func _flat(v:Vector3) -> Vector2:
	return Vector2(v.x,v.z)*FLAT

static func _touches(p:Vector2,r:float,poly:PackedVector2Array) -> bool:
	var positive:=false
	var negative:=false
	var nearest:=INF
	for i in range(poly.size()):
		var a:=poly[i]
		var b:=poly[(i+1)%poly.size()]
		var edge:=b-a
		var side:=edge.cross(p-a)
		positive=positive or side>0.
		negative=negative or side<0.
		var length2:=edge.length_squared()
		var t:=clampf((p-a).dot(edge)/length2,0.,1.) if length2>0. else 0.
		nearest=minf(nearest,p.distance_squared_to(a+edge*t))
		if nearest<=r*r: return true
	# A nondegenerate convex polygon contains points with consistent sides.
	return positive != negative

func intersects(t:Transform3D,bounds:AABB) -> bool:
	if empty: return false
	var center:=_flat(t*bounds.get_center())
	var half:=bounds.size*.5
	var a:=_flat(t.basis.x)*half.x
	var b:=_flat(t.basis.z)*half.z
	var h:=_flat(t.basis.y)*half.y
	var extent:=a.abs()+b.abs()+h.abs()
	var lo:=Vector2i(((center-extent)/BIN).floor())
	var hi:=Vector2i(((center+extent)/BIN).floor())
	var poly:=PackedVector2Array()
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			for z:Vector3 in bins.get(Vector2i(x,y),[]):
				var p:=Vector2(z.x,z.y)
				if absf(p.x-center.x)>extent.x+z.z or absf(p.y-center.y)>extent.y+z.z: continue
				if poly.is_empty():
					if h.length_squared()<0.00000001:
						poly=PackedVector2Array([center-a-b,center+a-b,center+a+b,center-a+b])
					else:
						# Tilted bounds project to a convex hull of all eight corners.
						var corners:=PackedVector2Array()
						for u in [-1.,1.]:
							for v in [-1.,1.]:
								for w in [-1.,1.]: corners.append(center+a*u+b*v+h*w)
						poly=Geometry2D.convex_hull(corners)
				if _touches(p,z.z,poly): return true
	return false
