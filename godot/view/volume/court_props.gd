extends RefCounted
## Courtyard furnishings, in metres. The street is along local +Z.

const IRON := Color("354d45")
const EDGE := Color("677d64")
const ROOF := Color("416a53")
const ROOF_LIGHT := Color("55795d")
const WOOD := Color("936541")
const GOLD := Color("c3a16a")
const PAPER := Color("e2d6b3")
const STONE := Color("898778")

static func build(m, kind:int) -> void:
	match kind:
		0: bookstall(m)
		1: gazebo(m)
		2: street_clock(m)
		3: cinema_display(m)

static func bookstall(m) -> void:
	# Folding timber counter with slatted front and cross rails.
	for x:float in [-1.05, 1.05]:
		for z:float in [-.40, .40]:
			m.box(x, -.04, z, .09, .94, .09, IRON, 38)
		m.box(x, .18, 0, .065, .065, .88, IRON, 38)
	m.box(0, .21, .40, 2.23, .065, .065, IRON, 38)
	for i in 13:
		m.box(-1.06+i*.177, .32, .43, .158, .49, .066, WOOD, 40)
	m.box(0, .85, 0, 2.42, .12, 1.04, WOOD, 40)
	# Shallow display shelves and a varied run of individually coloured spines.
	m.box(0, .97, -.33, 2.29, .08, .31, WOOD, 40)
	m.box(0, 1.03, -.49, 2.30, .34, .045, WOOD, 40)
	var covers := [Color("a74d36"), Color("4d6877"), Color("b38d45"),
		Color("65734c"), Color("754e56"), Color("b4a586")]
	for i in 18:
		var x := -1.08+i*.124
		var h := .21+float((i*7)%5)*.036
		m.box(x, 1.05, -.32, .103, h, .22, covers[(i*5+i/3)%6], 40)
		m.box(x, 1.05+h*.72, -.204, .067, .017, .012, PAPER, 40)
	for i in 8:
		var x := -.98+i*.28
		m.box(x, .975, .21, .25, .055, .36, covers[(i+2)%6], 40)
		m.box(x, .985, .395, .20, .026, .012, PAPER, 40)
	# Weathered yellow parasol. Faceted cloth hangs in small scallops.
	m.tube(Vector3(0, -.03, 0), Vector3(0, 2.54, 0), .033, .026, IRON, 8, 38)
	var cloth := [Color("c6a34c"), Color("b99642"), Color("cfac55"), Color("bf9d48")]
	for i in 8:
		var a := TAU*float(i)/8.
		var b := TAU*float(i+1)/8.
		var p := Vector3(1.46*cos(a), 2.15, .96*sin(a))
		var q := Vector3(1.46*cos(b), 2.15, .96*sin(b))
		var u := Vector3(.77*cos(a), 2.43, .50*sin(a))
		var v := Vector3(.77*cos(b), 2.43, .50*sin(b))
		var c:Color = cloth[i%4]
		m.face(Vector3(0, 2.57, 0), u, v, Vector3(0, 2.57, 0), c, 35)
		m.face(u, p, q, v, c, 35)
		m.face(p, p+Vector3.DOWN*.12, q+Vector3.DOWN*.12, q, c, 35)
		m.tube(Vector3(0, 2.48, 0), p-Vector3.UP*.025, .012, .012, EDGE, 5, 38)
	m.tube(Vector3(0, 2.55, 0), Vector3(0, 2.66, 0), .058, .026, GOLD, 8, 38)

static func oriented_box(m, center:Vector3, tangent:Vector3, radial:Vector3,
		w:float, h:float, d:float, col:Color, kind:int) -> void:
	var a := center-tangent*w*.5-radial*d*.5
	var b := a+tangent*w
	var c := b+radial*d
	var e := a+radial*d
	var up := Vector3.UP*h
	m.face(a,b,b+up,a+up,col,kind)
	m.face(b,c,c+up,b+up,col,kind)
	m.face(c,e,e+up,c+up,col,kind)
	m.face(e,a,a+up,e+up,col,kind)
	m.face(a+up,b+up,c+up,e+up,col,kind)

static func gazebo(m) -> void:
	# Octagonal steel pavilion with a low stone plinth and an open entrance.
	m.tube(Vector3(0,-.09,0), Vector3(0,.12,0), 2.38, 2.38, STONE, 16, 35)
	m.tube(Vector3(0,.12,0), Vector3(0,.18,0), 2.29, 2.29, Color("a29d8b"), 16, 35)
	for i in 8:
		var a := TAU*float(i)/8.+PI/8.
		var b := TAU*float(i+1)/8.+PI/8.
		var r := Vector3(cos(a),0,sin(a))
		var s := Vector3(cos(b),0,sin(b))
		var foot := r*2.04
		m.tube(foot+Vector3.UP*.18, foot+Vector3.UP*.34, .14, .13, IRON, 8, 38)
		m.tube(foot+Vector3.UP*.34, foot+Vector3.UP*2.92, .072, .06, IRON, 8, 38)
		m.tube(foot+Vector3.UP*2.65, foot+Vector3.UP*2.81, .11, .11, EDGE, 8, 38)
		# Raised seams and two courses of metal roofing.
		var p := r*2.48+Vector3.UP*2.85
		var q := s*2.48+Vector3.UP*2.85
		var u := r*1.08+Vector3.UP*3.48
		var v := s*1.08+Vector3.UP*3.48
		var top := Vector3.UP*3.83
		var col := ROOF if i%2==0 else ROOF_LIGHT
		m.face(p,q,v,u,col,38)
		m.face(u,v,top,top,col,38)
		m.face(p,p-Vector3.UP*.13,q-Vector3.UP*.13,q,IRON,38)
		m.tube(p,u,.025,.022,EDGE,6,38)
		m.tube(u,top,.022,.018,EDGE,6,38)
		# Leave the +Z bay open for entry. Benches follow the other bays.
		var mid := (r+s).normalized()
		var tangent := Vector3(-mid.z,0,mid.x)
		if mid.z < .75:
			m.tube(foot+Vector3.UP*2.8, s*2.04+Vector3.UP*2.8, .055,.055,IRON,8,38)
			var seat := mid*1.52
			for side:float in [-.58,.58]:
				oriented_box(m,seat+tangent*side+Vector3.UP*.18,tangent,mid,.09,.40,.38,IRON,38)
			for j in 3:
				oriented_box(m,seat+mid*((j-1)*.15)+Vector3.UP*.58,tangent,mid,1.58,.065,.125,WOOD,40)
			for side:float in [-.58,.58]:
				oriented_box(m,seat+mid*.23+tangent*side+Vector3.UP*.59,tangent,mid,.06,.53,.06,IRON,38)
			for j in 2:
				oriented_box(m,seat+mid*.23+Vector3.UP*(.80+j*.19),tangent,mid,1.58,.14,.06,WOOD,40)
	m.tube(Vector3.UP*3.78,Vector3.UP*3.98,.095,.035,GOLD,8,38)

static func dial_disc(m, z:float, radius:float, col:Color) -> void:
	for i in 32:
		var a := TAU*float(i)/32.
		var b := TAU*float(i+1)/32.
		var c := Vector3(0,4.02,z)
		m.face(c,c+Vector3(radius*cos(a),radius*sin(a),0),
			c+Vector3(radius*cos(b),radius*sin(b),0),c,col,35)

static func dial_line(m, z:float, a:Vector2, b:Vector2, width:float, col:Color) -> void:
	var n := Vector2(-(b-a).y,(b-a).x).normalized()*width*.5
	var p := a+n
	var q := b+n
	var r := b-n
	var s := a-n
	m.face(Vector3(p.x,4.02+p.y,z),Vector3(q.x,4.02+q.y,z),
		Vector3(r.x,4.02+r.y,z),Vector3(s.x,4.02+s.y,z),col,35)

static func dial_digit(m, z:float, center:Vector2, digit:int, mirror:float) -> void:
	var segments := [
		[Vector2(-1,1),Vector2(1,1)], [Vector2(1,1),Vector2(1,0)],
		[Vector2(1,0),Vector2(1,-1)], [Vector2(-1,-1),Vector2(1,-1)],
		[Vector2(-1,0),Vector2(-1,-1)], [Vector2(-1,1),Vector2(-1,0)],
		[Vector2(-1,0),Vector2(1,0)]]
	var patterns := ["012345","12","01643","01236","1256","02536","023456","012","0123456","012356"]
	for ch in patterns[digit]:
		var pair:Array = segments[int(ch)]
		var a:Vector2 = pair[0]*Vector2(.027*mirror,.055)
		var b:Vector2 = pair[1]*Vector2(.027*mirror,.055)
		dial_line(m,z,center+a,center+b,.009,IRON)

static func street_clock(m) -> void:
	m.box(0,-.08,0,.82,.18,.82,STONE,35)
	m.tube(Vector3.UP*.10,Vector3.UP*.24,.34,.32,IRON,12,38)
	m.tube(Vector3.UP*.24,Vector3.UP*.81,.25,.17,IRON,12,38)
	m.tube(Vector3.UP*.81,Vector3.UP*.91,.21,.21,EDGE,12,38)
	m.tube(Vector3.UP*.91,Vector3.UP*3.45,.145,.095,IRON,12,38)
	for i in 10:
		var a := TAU*float(i)/10.
		var r := Vector3(cos(a),0,sin(a))
		m.tube(r*.147+Vector3.UP*.99,r*.102+Vector3.UP*3.32,.018,.012,EDGE,5,38)
	m.tube(Vector3.UP*3.35,Vector3.UP*3.55,.17,.22,IRON,12,38)
	# A two-sided iron case and contrasting cream dial.
	m.tube(Vector3(0,4.02,-.18),Vector3(0,4.02,.18),.65,.65,IRON,32,38)
	for sign_dir:float in [-1.,1.]:
		dial_disc(m,sign_dir*.185,.60,GOLD)
		dial_disc(m,sign_dir*.192,.555,PAPER)
		for i in 60:
			var a := TAU*float(i)/60.
			var d := Vector2(sin(a),cos(a))
			dial_line(m,sign_dir*.20,d*(.43 if i%5==0 else .49),d*.525,.028 if i%5==0 else .009,IRON)
		dial_digit(m,sign_dir*.205,Vector2(-.04,.345)*Vector2(sign_dir,1),1,sign_dir)
		dial_digit(m,sign_dir*.205,Vector2(.04,.345)*Vector2(sign_dir,1),2,sign_dir)
		dial_digit(m,sign_dir*.205,Vector2(.345*sign_dir,0),3,sign_dir)
		dial_digit(m,sign_dir*.205,Vector2(0,-.345),6,sign_dir)
		dial_digit(m,sign_dir*.205,Vector2(-.345*sign_dir,0),9,sign_dir)
		# Hands at ten past ten, with a brass centre pin.
		dial_line(m,sign_dir*.215,Vector2.ZERO,Vector2(-.23,.19),.062,IRON)
		dial_line(m,sign_dir*.22,Vector2.ZERO,Vector2(.31,.26),.036,IRON)
		dial_disc(m,sign_dir*.23,.048,GOLD)
	m.tube(Vector3.UP*4.62,Vector3.UP*4.80,.10,.035,IRON,10,38)

static func poster_rect(m, x:float, y:float, z:float, w:float, h:float, col:Color) -> void:
	m.face(Vector3(x,y,z),Vector3(x+w,y,z),Vector3(x+w,y+h,z),Vector3(x,y+h,z),col,35)

static func cinema_display(m) -> void:
	# Freestanding enamel poster case. The feet stay within its narrow footprint.
	var enamel := Color("834938")
	var ink := Color("354e57")
	var cream := Color("dfc892")
	m.box(0,-.06,0,1.22,.15,.56,STONE,35)
	for x:float in [-.43,.43]:
		m.box(x,.08,0,.20,.055,.39,IRON,38)
		m.box(x,.13,0,.075,.40,.12,IRON,38)
	m.box(0,.43,0,1.12,1.85,.27,enamel,38)
	m.box(0,.47,.145,1.03,1.74,.055,GOLD,38)
	m.box(0,.51,.178,.94,1.65,.037,IRON,38)
	# Printed artwork behind the glazed frame, a sun over a city skyline.
	poster_rect(m,-.425,.58,.199,.85,1.50,ink)
	poster_rect(m,-.39,.69,.201,.78,.027,cream)
	poster_rect(m,-.33,.63,.201,.66,.021,GOLD)
	for i in 16:
		var a := TAU*float(i)/16.
		var b := TAU*float(i+1)/16.
		var c := Vector3(.12,1.57,.203)
		m.face(c,c+Vector3(.19*cos(a),.19*sin(a),0),
			c+Vector3(.19*cos(b),.19*sin(b),0),c,Color("c68d4b"),35)
	for i in 8:
		var x := -.40+i*.103
		var h := .13+float((i*7+2)%5)*.053
		poster_rect(m,x,.78,.206,.091,h,Color("263c42"))
		if i%2==0:
			poster_rect(m,x+.025,.82,.208,.018,.07,GOLD)
	# КИНО in simple block lettering.
	var letters := [
		["101","110","100","110","101"],
		["101","101","111","101","101"],
		["101","111","111","111","101"],
		["111","101","101","101","111"]]
	for i in 4:
		for j in 5:
			for k in 3:
				if letters[i][j][k]=="1":
					poster_rect(m,-.34+(i*4+k)*.044,2.00-j*.044,.209,.041,.041,cream)
	m.box(0,2.27,0,1.22,.09,.39,enamel,38)
	m.box(0,2.36,0,1.17,.04,.36,GOLD,38)
	# Shallow ribs on the service side of the case.
	for i in 4:
		m.box(-.36+i*.24,.58,-.145,.036,1.47,.035,EDGE,38)
