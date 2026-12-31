extends "res://view/volume/street_furniture.gd"
## Play equipment and service furniture, in physical metres.
const PIPE:=Color("507b70")
const YELLOW:=Color("c69b43")
const VERMILION:=Color("a94e38")
const RUBBER:=Color("363f3d")
const SAND:=Color("b6a27c")
const CONCRETE:=Color("888b80")

func upright(x:float,z:float,h:float,c:Color):
	box(x,-.10,z,.34,.19,.34,CONCRETE)
	tube(Vector3(x,.06,z),Vector3(x,h,z),.067,.060,c,8)

func swing():
	# Two A frames, crossbeam, chain pairs and suspended seats.
	for x:float in [-1.62,1.62]:
		for z:float in [-1.04,1.04]:
			box(x,-.09,z,.32,.18,.32,CONCRETE)
			tube(Vector3(x,.02,z),Vector3(x,2.48,0),.070,.061,PIPE)
		tube(Vector3(x,.98,-.64),Vector3(x,.98,.64),.037,.037,YELLOW)
	tube(Vector3(-1.78,2.48,0),Vector3(1.78,2.48,0),.075,.075,YELLOW)
	for x:float in [-.78,.78]:
		for dx:float in [-.24,.24]:
			tube(Vector3(x+dx,2.44,0),Vector3(x+dx,.57,.08),.013,.013,STEEL,5)
		box(x,.51,.08,.62,.075,.33,RUBBER)
		box(x,.56,.08,.53,.024,.27,VERMILION)

func slide():
	# Ladder rises to a small platform. Bent sheet chute has raised edges.
	for x:float in [-.52,.52]:
		for z:float in [-.47,.47]: upright(x,z,1.38,PIPE)
	box(0,1.33,0,1.16,.10,1.04,YELLOW)
	for x:float in [-.53,.53]:
		tube(Vector3(x,1.4,-.48),Vector3(x,2.11,-.48),.043,.043,PIPE)
		tube(Vector3(x,2.11,-.48),Vector3(x,2.11,.46),.043,.043,PIPE)
		tube(Vector3(x,2.11,.46),Vector3(x,1.4,.46),.043,.043,PIPE)
		tube(Vector3(x,.05,-1.90),Vector3(x,1.42,-.48),.052,.052,VERMILION)
	for i in 6:
		var t:=float(i+1)/6.
		tube(Vector3(-.53,1.4*t,-1.9+1.42*t),Vector3(.53,1.4*t,-1.9+1.42*t),.036,.036,YELLOW)
	var points:=[Vector3(0,1.43,.45),Vector3(0,1.29,.79),Vector3(0,.38,2.12),Vector3(0,.24,2.58)]
	for i in range(1,points.size()):
		var a:Vector3=points[i-1]
		var b:Vector3=points[i]
		var side:=Vector3.RIGHT*.40
		face(a-side,a+side,b+side,b-side,STEEL,38)
		for sign_dir:float in [-1.,1.]:
			var s:=side*sign_dir
			face(a+s,b+s,b+s+Vector3.UP*.18,a+s+Vector3.UP*.18,VERMILION)
	tube(Vector3(0,.02,2.18),Vector3(0,.35,2.18),.055,.055,PIPE)

func seesaw():
	for z:float in [-.25,.25]:
		tube(Vector3(-.48,0,z),Vector3(0,.83,z),.066,.060,PIPE)
		tube(Vector3(.48,0,z),Vector3(0,.83,z),.066,.060,PIPE)
	tube(Vector3(0,.81,-.38),Vector3(0,.81,.38),.10,.10,STEEL)
	box(0,.79,0,3.35,.13,.20,YELLOW)
	for x:float in [-1.37,1.37]:
		box(x,.92,0,.52,.08,.46,VERMILION)
		tube(Vector3(x*.78,.91,0),Vector3(x*.78,1.29,0),.041,.041,PIPE)
		tube(Vector3(x*.78,1.29,-.23),Vector3(x*.78,1.29,.23),.042,.042,PIPE)

func sandbox():
	box(0,-.08,0,2.45,.12,2.45,CONCRETE)
	box(0,.04,0,2.18,.12,2.18,SAND)
	for side:float in [-1.,1.]:
		box(side*1.16,.04,0,.18,.27,2.48,PIPE)
		box(0,.04,side*1.16,2.18,.27,.18,VERMILION)
		box(side*1.16,.30,0,.26,.065,2.50,YELLOW)
		box(0,.30,side*1.16,2.08,.065,.26,YELLOW)

func bin():
	tube(Vector3(0,-.07,0),Vector3(0,.14,0),.24,.22,CONCRETE)
	tube(Vector3(0,.14,0),Vector3(0,.78,0),.20,.26,PIPE,10)
	tube(Vector3(0,.77,0),Vector3(0,.83,0),.28,.28,STEEL,10)
	tube(Vector3(0,.83,0),Vector3(0,.85,0),.20,.20,RUBBER,10)
	for i in 8:
		var v:=Vector3(cos(TAU*i/8),0,sin(TAU*i/8))
		tube(v*.209+Vector3.UP*.22,v*.251+Vector3.UP*.71,.014,.014,STEEL,4)

func cabinet():
	box(0,-.10,0,1.32,.21,.70,CONCRETE)
	box(0,.11,0,1.12,1.36,.52,PIPE)
	box(0,1.47,0,1.23,.10,.63,STEEL)
	for x:float in [-.27,.27]:
		box(x,.22,.265,.49,1.13,.035,STEEL)
		for j in 4: box(x,1.04+j*.064,.286,.32,.024,.014,RUBBER)
		box(x+.13,.63,.299,.042,.17,.045,RUBBER)
	box(-.27,.80,.291,.16,.16,.012,YELLOW)

func drying():
	for x:float in [-1.85,1.85]:
		upright(x,0,1.98,PIPE)
		tube(Vector3(x,1.94,-.86),Vector3(x,1.94,.86),.050,.050,PIPE)
		for z:float in [-.74,.74]:
			tube(Vector3(x,1.47,0),Vector3(x,1.94,z),.028,.028,PIPE)
	for z:float in [-.72,0.,.72]:
		tube(Vector3(-1.85,1.94,z),Vector3(1.85,1.94,z),.009,.009,STEEL,4)

func make_court(kind:int) -> ArrayMesh:
	match kind:
		0: swing()
		1: slide()
		2: seesaw()
		3: sandbox()
		4: bench()
		5: bin()
		6: cabinet()
		7: drying()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh
