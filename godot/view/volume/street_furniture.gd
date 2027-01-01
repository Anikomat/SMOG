extends RefCounted
## Street furniture in metres. Local +Z points toward the carriageway.
## Opaque, two-sided surfaces share the scenery shader and its fog treatment.
const Terminal=preload("res://view/volume/terminal_props.gd")
const Utility=preload("res://view/volume/utility_props.gd")
const Industry=preload("res://view/volume/industry_props.gd")
const OldTown=preload("res://view/volume/oldtown_props.gd")
const Suburb=preload("res://view/volume/suburb_props.gd")
const Edge=preload("res://view/volume/fringe_props.gd")
const Play=preload("res://view/volume/playground.gd")
const Cafe=preload("res://view/volume/cafe_props.gd")
const Metro=preload("res://view/volume/metro_props.gd")
const Court=preload("res://view/volume/court_props.gd")
const Retail=preload("res://view/volume/retail_props.gd")
const Kiosk=preload("res://view/volume/kiosk.gd")
const IRON:=Color("435654")
const STEEL:=Color("75827e")
const DARK:=Color("293535")
const BASE:=Color("77796f")
const PALE:=Color("c6c6ae")
const BLUE:=Color("24658a")
const WOOD:=Color("976b43")
const GLASS:=Color("53757d")
const LENS:=Color("f4d79a")
const RED:=Color("a94831")
const AMBER:=Color("b78a39")
const GREEN:=Color("508877")
var vertices:=PackedVector3Array()
var colors:=PackedColorArray()
var indices:=PackedInt32Array()
# Optional per-wheel ranges are only consumed by the offline fleet packer.
var axles:Array

func axle(first:int,center:Vector3,radius:float):
	axles.append([first,vertices.size(),Vector2(center.x,center.y),radius])

func face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tone:Color,kind:=35):
	var n:=vertices.size()
	tone.a=kind/255.
	if d==a or d==c:
		vertices.append_array(PackedVector3Array([a,b,c]))
		for i in 3: colors.append(tone)
		indices.append_array(PackedInt32Array([n,n+1,n+2]))
		return
	vertices.append_array(PackedVector3Array([a,b,c,d]))
	for i in 4: colors.append(tone)
	indices.append_array(PackedInt32Array([n,n+1,n+2,n,n+2,n+3]))

func box(x:float,y:float,z:float,w:float,h:float,d:float,tone:Color,kind:=35):
	var a:=Vector3(x-w*.5,y,z-d*.5)
	var b:=a+Vector3.RIGHT*w
	var c:=b+Vector3.BACK*d
	var e:=a+Vector3.BACK*d
	var u:=Vector3.UP*h
	face(a,b,b+u,a+u,tone,kind)
	face(b,c,c+u,b+u,tone,kind)
	face(c,e,e+u,c+u,tone,kind)
	face(e,a,a+u,e+u,tone,kind)
	face(a+u,b+u,c+u,e+u,tone,kind)

func tube(a:Vector3,b:Vector3,r:float,s:float,tone:Color,sides:=8,kind:=38):
	var axis:=(b-a).normalized()
	var u:=axis.cross(Vector3.RIGHT if absf(axis.x)<.8 else Vector3.BACK).normalized()
	var v:=axis.cross(u)
	for i in sides:
		var t:=TAU*i/sides
		var t1:=TAU*(i+1)/sides
		var d:=u*cos(t)+v*sin(t)
		var e:=u*cos(t1)+v*sin(t1)
		face(a+d*r,a+e*r,b+e*s,b+d*s,tone,kind)
		face(b,b+d*s,b+e*s,b,tone,kind)

func disc(x:float,y:float,z:float,r:float,tone:Color,kind:=35):
	# Round signal lenses face the direction of travel.
	for i in 12:
		var a:=TAU*i/12
		var b:=TAU*(i+1)/12
		face(Vector3(x,y,z),Vector3(x+r*cos(a),y+r*sin(a),z),
			Vector3(x+r*cos(b),y+r*sin(b),z),Vector3(x,y,z),tone,kind)

func lamp(double_arm:bool):
	box(0,-.09,0,.52,.23,.52,BASE)
	box(0,.14,0,.29,.12,.29,STEEL,38)
	tube(Vector3(0,.22,0),Vector3(0,1.05,0),.15,.12,IRON)
	tube(Vector3(0,1.02,0),Vector3(0,8.1,0),.102,.056,STEEL)
	box(0,.53,.119,.105,.32,.029,DARK)
	for sign_dir:float in ([1.,-1.] if double_arm else [1.]):
		var a:=Vector3(0,7.65,0)
		var b:=Vector3(0,8.47,.83*sign_dir)
		var c:=Vector3(0,8.53,1.92*sign_dir)
		tube(a,b,.054,.048,STEEL,6)
		tube(b,c,.048,.042,STEEL,6)
		box(0,8.39,2.05*sign_dir,.34,.15,.78,IRON,38)
		box(0,8.31,2.05*sign_dir,.41,.115,.81,LENS,36)

func signal_head(variant:int):
	box(0,-.08,0,.38,.20,.38,BASE)
	tube(Vector3(0,.1,0),Vector3(0,3.35 if variant==0 else 6.5,0),.103,.071,STEEL)
	if variant>0:
		var arm:=-4.7 if variant==1 else -7.3
		tube(Vector3(0,6.4,0),Vector3(arm,6.4,0),.082,.056,STEEL)
		tube(Vector3(0,5.3,0),Vector3(-1.9,6.4,0),.055,.055,STEEL)
		# The high repeater extends from the right kerb over the lane.
		box(arm,5.04,.0,.63,1.39,.28,DARK)
		for i in 3:
			var color:Color=[RED,AMBER,GREEN][i]
			disc(arm,6.17-i*.43,.15,.152,color,45+i)
			box(arm,6.34-i*.43,.235,.49,.043,.30,IRON,38)
	box(0,2.26,.105,.43,1.08,.20,DARK)
	box(0,2.29,.225,.31,1.02,.07,IRON)
	for i in 3:
		var y:=3.13-i*.31
		var col:Color=[RED,AMBER,GREEN][i]
		disc(0,y,.27,.116,DARK)
		disc(0,y,.278,.086,col,45+i)
		# Sheet metal shades extend over each lens.
		box(0,y+.105,.335,.25,.027,.21,IRON,38)
		box(-.115,y+.048,.335,.024,.105,.18,IRON,38)
		box(.115,y+.048,.335,.024,.105,.18,IRON,38)

func crossing():
	tube(Vector3(0,-.06,0),Vector3(0,2.75,0),.052,.044,STEEL)
	box(0,2.04,.03,.73,.73,.075,PALE)
	box(0,2.075,.071,.65,.65,.022,BLUE)
	face(Vector3(-.265,2.17,.087),Vector3(.265,2.17,.087),Vector3(0,2.68,.087),Vector3(0,2.68,.087),PALE)
	# The walking figure and zebra stripes remain legible at close zoom.
	disc(0,2.52,.092,.049,DARK)
	box(-.005,2.36,.094,.055,.13,.015,DARK)
	face(Vector3(-.03,2.40,.105),Vector3(-.10,2.31,.105),Vector3(-.08,2.29,.105),Vector3(.02,2.39,.105),DARK)
	face(Vector3(0,2.36,.105),Vector3(.04,2.26,.105),Vector3(.07,2.26,.105),Vector3(.03,2.36,.105),DARK)
	for i in 4: box(-.19+i*.125,2.115,.095,.069,.039,.014,PALE)

func bench(x:=0.,z:=0.):
	for sx:float in [-.67,.67]:
		box(x+sx,0,z,.12,.48,.59,IRON,38)
		box(x+sx,.39,z-.28,.068,.64,.07,IRON,38)
	for i in 4:
		box(x,.47,z-.245+i*.16,1.78,.066,.135,WOOD,40)
	for i in 3:
		box(x,.64+i*.14,z-.29,1.78,.11,.068,WOOD,40)

func shelter():
	# Open front, thin panels and a curved, ribbed canopy.
	for x:float in [-2.,2.]:
		for z:float in [-.79,.73]:
			box(x,-.06,z,.25,.16,.25,BASE)
			tube(Vector3(x,.1,z),Vector3(x,2.68,z),.058,.058,IRON)
	box(0,.22,-.79,4.,1.98,.047,GLASS,36)
	for x:float in [-2.,2.]:
		box(x,.28,-.02,.039,1.86,1.49,GLASS,36)
		box(x,1.07,-.02,.065,.052,1.52,STEEL,38)
	box(0,.2,-.8,4.08,.12,.085,IRON,38)
	box(0,2.19,-.8,4.12,.09,.09,IRON,38)
	for i in 6:
		var z:=-1.03+i*.345
		var y:=2.64+.20*sin(PI*(i+.5)/6.)
		box(0,y,z,4.62,.072,.36,BLUE,38)
		if i%2==0:
			box(0,y-.067,z,4.32,.062,.046,STEEL,38)
	bench(0.,-.37)
	# Stop pole and a small timetable case on the end panel.
	box(1.68,.75,-.745,.42,.83,.069,DARK)
	box(1.68,.82,-.70,.34,.67,.018,PALE)
	for i in 6: box(1.68,.89+i*.087,-.683,.25,.014,.013,STEEL)
	tube(Vector3(2.62,-.06,.66),Vector3(2.62,3.17,.66),.047,.037,STEEL)
	box(2.62,2.65,.66,.65,.55,.09,BLUE)
	box(2.62,2.76,.715,.37,.22,.023,PALE)
	box(2.62,2.84,.73,.27,.075,.02,BLUE)

func make(type:int) -> ArrayMesh:
	match type:
		0,1: lamp(type==1)
		2,3,4: signal_head(type-2)
		5: crossing()
		6: shelter()
		7: bench()
		8,9: Kiosk.build(self,type==9)
		10,11,12,13,14: Retail.build(self,0,type-10)
		15,16,17,18,19: Retail.build(self,type-14,0)
		20,21,22: Cafe.build(self,type-20)
		23,24,25: Metro.build(self,type-23)
		26,27,28: Court.build(self,type-26)
		29: Metro.build(self,3)
		30: Cafe.build(self,3)
		31: Court.build(self,3)
		32: Play.slides(self)
		33: Play.swings(self)
		34,35,36,37,38,39: Industry.build(self,type-34)
		40,41,42,43,44,45: OldTown.build(self,type-40)
		46,47,48,49,50,51: Suburb.build(self,type-46)
		52,53,54,55,56,57: Edge.build(self,type-52)
		58,59,60,61,62,63: Terminal.build(self,type-58)
		64,65,66,67: Utility.build(self,type-64)
	return finish()

func finish() -> ArrayMesh:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
