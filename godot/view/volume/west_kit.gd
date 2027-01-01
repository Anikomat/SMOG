extends "res://view/volume/street_furniture.gd"
## Small gear in metres, +X forward / Y up / Z right. The offline packer
## shares these sections between the dismounts and their open patrol car.
const Shape=preload("res://view/volume/street_furniture.gd")
const FLANK:=[-1.,1.]

func join(part:Shape,at:Vector3,axes:=Basis.IDENTITY):
	var first:=vertices.size()
	for p in part.vertices: vertices.append(at+axes*p)
	for k in part.indices: indices.append(first+k)
	colors.append_array(part.colors)

# Convex side profile extruded towards the observer. Used for stocks, braces
# and the rise in the bonnet line over the front wheel arches.
func profile(points:Array,z:float,width:float,tone:Color,tag:=0):
	var ends:=[PackedVector3Array(),PackedVector3Array()]
	for i in 2:
		for xy in points: ends[i].append(Vector3(xy[0],xy[1],z+FLANK[i]*width*.5))
		var ring:PackedVector3Array=ends[i]
		for j in range(2,ring.size()): face(ring[0],ring[j-1],ring[j],ring[0],tone,tag)
	for i in points.size(): face(ends[0][i-1],ends[0][i],ends[1][i],ends[1][i-1],tone,tag)

# Each ring is [height, x offset, radius x, radius z]. Different ring
# heights create an overhanging helmet rim and a squared-off back.
func oval(p:Vector3,rows:Array,c:Color,tag:=5,n:=9):
	var prev:=PackedVector3Array()
	for row in rows:
		var edge:=PackedVector3Array()
		for i in n:
			var a:=TAU*(i+.5)/n
			edge.append(p+Vector3(row[1]+cos(a)*row[2],row[0],sin(a)*row[3]))
		if prev.is_empty():
			for i in range(2,n): face(edge[0],edge[i-1],edge[i],edge[0],c,tag)
		else:
			for i in n: face(prev[i-1],prev[i],edge[i],edge[i-1],c,tag)
		prev=edge
	for i in range(2,n): face(prev[0],prev[i-1],prev[i],prev[0],c,tag)

func trim(start:int,pivot:Vector3,rotation:Basis):
	for i in range(start,vertices.size()): vertices[i]=pivot+rotation*(vertices[i]-pivot)
