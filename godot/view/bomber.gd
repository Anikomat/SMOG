extends RefCounted
## Local axes are nose, height, span. Same planform for the airfield cards,
## low-detail map, aircraft, falling hulls and 3D wrecks.
const C=preload("res://sim/air_catalog.gd")
const PAINT:=[Color("b4b4a6"),Color("b2bfbe"),Color("adbdce")]
const TIP:=[-4.,-6.,-7.]
const SPAN:=[15.,12.,11.]
const CANOPY:=Color("263e4d")
const FLASH:=Color("b24b38")

static func key(era:int,role:int) -> String:
	return "bomber"+str(era) if role==C.BOMBER else "jet"+str(era*3+role)

static func wing(era:int,side:float) -> PackedVector2Array:
	var tip:float=TIP[era]
	var span:float=side*SPAN[era]
	return PackedVector2Array([Vector2(4.,0.),Vector2(tip,span),Vector2(tip-1.4,span),Vector2(-4.2,side*2.),Vector2(-5.,0.)])

static func tail(side:float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-9.,0.),Vector2(-14.,4.6*side),Vector2(-15.,4.5*side),Vector2(-13.,0.)])

var vertices:=PackedVector3Array()
var colors:=PackedColorArray()

func face(a:Vector3,b:Vector3,d:Vector3,col:Color):
	for p:Vector3 in [a,b,d]:
		vertices.append(p)
		colors.append(Color(col,0.))

func foil(points:PackedVector2Array,h:float,col:Color):
	var apex:=Vector3(points[0].x,h,points[0].y)
	for j in range(2,points.size()):
		var a:=Vector3(points[j-1].x,h,points[j-1].y)
		var d:=Vector3(points[j].x,h,points[j].y)
		face(apex,a,d,col)
		face(apex-Vector3.UP*.32,a,d,col.darkened(.24))

func shell(rings:Array,z:float,y:float,col:Color):
	var previous:=PackedVector3Array()
	for r in rings:
		var row:=PackedVector3Array()
		for j in 8:
			var a:=TAU*j/8.
			row.append(Vector3(r[0],y+cos(a)*r[1],z+sin(a)*r[1]))
		if not previous.is_empty():
			for j in 8:
				var k:=(j+1)%8
				var tone:Color=col if j in [0,7] else col.darkened(.13)
				face(row[j],row[k],previous[k],tone)
				face(row[j],previous[k],previous[j],tone)
		previous=row

func build(era:int) -> ArrayMesh:
	var paint:Color=PAINT[era]
	shell([[16.,0.],[12.,.75],[7.,1.16],[-6.,1.34],[-13.,.74],[-15.,0.]],0.,0.,paint)
	shell([[12.,0.],[10.,.73],[8.,.63],[7.,0.]],0.,.83,CANOPY)
	for s in [-1.,1.]:
		foil(wing(era,s),.38,paint.darkened(.14))
		foil(tail(s),.6,paint)
		var z:float=s*(2.8 if era==0 else 1.55)
		var x:=4. if era==0 else 0.
		shell([[x+1.,.81],[x-3.,.96],[x-11.,.75]],z,-.16,paint.darkened(.22))
		shell([[x-10.9,.77],[x-11.6,.72],[x-11.7,0.]],z,-.16,CANOPY)
		shell([[x+1.1,0.],[x+1.,.8]],z,-.16,CANOPY)
	face(Vector3(-7,1,0),Vector3(-13,5,0),Vector3(-14,1,0),paint.darkened(.16))
	face(Vector3(-13,5,0),Vector3(-14,5,0),Vector3(-14,1,0),FLASH)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_COLOR]=colors
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

static func plane(c,at:Vector2,era:int,yaw:float,scale:Vector2,tint:Color):
	var x:=Vector2.from_angle(yaw)*scale
	var y:=Vector2.from_angle(yaw+PI*.5)*scale
	var tf:=Transform2D(x,y,at)
	var paint:Color=PAINT[era]*tint
	for s in [-1.,1.]:
		c.draw_colored_polygon(tf*wing(era,s),paint.darkened(.23))
		c.draw_colored_polygon(tf*tail(s),paint.darkened(.08))
		var z:float=s*(2.8 if era==0 else 1.55)
		var start:=4. if era==0 else 0.
		c.draw_line(tf*Vector2(start-11.,z),tf*Vector2(start+1.,z),CANOPY*tint,scale.x*1.8)
		c.draw_line(tf*Vector2(start-10.,z),tf*Vector2(start,z),paint.darkened(.33),scale.x*1.4)
		var tip:=Vector2(TIP[era],s*SPAN[era])
		c.draw_line(tf*tip,tf*(tip*.86),FLASH*tint,scale.x)
	c.draw_colored_polygon(tf*PackedVector2Array([Vector2(16,0),Vector2(8,-1.2),Vector2(-8,-1.3),Vector2(-15,0),Vector2(-8,1.3),Vector2(8,1.2)]),paint)
	c.draw_line(tf*Vector2(11,0),tf*Vector2(8,0),CANOPY*tint,scale.x*1.35)
	c.draw_line(tf*Vector2(-7,0),tf*Vector2(-14,0),paint.lightened(.32),scale.x)

static func portrait(c,box:Rect2,era:int):
	var k:=box.size.x/60.
	var center:=box.get_center()+Vector2(0,1)
	c.draw_rect(box,Color("263947"))
	for j in 7:
		c.draw_rect(Rect2(box.position+Vector2(0,box.size.y*j/7.),Vector2(box.size.x,box.size.y/7.)),Color("425967").darkened(.065*j))
	var scale:=Vector2(1.7*k,box.size.y/32.)
	plane(c,center+Vector2(1,2)*k,era,PI+.30,scale,Color("394553"))
	plane(c,center,era,PI+.30,scale,Color.WHITE)
