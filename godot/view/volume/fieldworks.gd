extends RefCounted
## Reusable, painted meshes for the visual survey of industrial compounds.
## All dimensions in this file are in the renderer's 3D world units.
const Paint=preload("res://view/volume/apartments.gd")
const Geometry=preload("res://view/volume/geometry.gd")
enum Kind { PANEL, PICKET, BRICK, WIRE, TOWER, CHECKPOINT, BAGS, OBSTACLE, BOOM }
const LENGTH:=10.
const CONCRETE:=Color("89928d")
const EDGE:=Color("a6a89a")
const SHADOW:=Color("555e59")
const STEEL:=Color("495653")
const RUST:=Color("885b43")
const BRICK:=Color("9b6048")
const MORTAR:=Color("b1a696")
const WOOD:=Color("75654c")
const OLIVE:=Color("626e52")
const SAND:=Color("a3936b")
const DARK:=Color("343e3d")
const WHITE:=Color("d1c6a4")
const RED:=Color("a54e37")

static func ensure(kind:int,near:bool) -> String:
	var key:="fieldwork_%d_%d"%[kind,int(near)]
	if Geometry.models.has(key): return key
	var m:=Paint.new()
	match kind:
		Kind.PANEL: panel(m,near)
		Kind.PICKET: picket(m,near)
		Kind.BRICK: brick(m,near)
		Kind.WIRE: wire(m,near)
		Kind.TOWER: tower(m,near)
		Kind.CHECKPOINT: checkpoint(m,near)
		Kind.BAGS: bags(m,near)
		Kind.OBSTACLE: obstacle(m,near)
		Kind.BOOM: boom(m,near)
	return m.publish(key)

# A square-section member between arbitrary points.
static func rod(m,a:Vector3,b:Vector3,r:float,c:Color,material:=38):
	var d:Vector3=(b-a).normalized()
	var side:=d.cross(Vector3.UP)
	if side.length_squared()<.01: side=d.cross(Vector3.RIGHT)
	side=side.normalized()*r
	var cross:=d.cross(side).normalized()*r
	var u:=[side+cross,-side+cross,-side-cross,side-cross]
	for i in 4:
		var j:=(i+1)%4
		m.quad(a+u[i],a+u[j],b+u[j],b+u[i],c,material)
	m.quad(b+u[0],b+u[1],b+u[2],b+u[3],c,material)

static func panel(m,near:bool):
	# Precast panels sit between grooved uprights on low footings.
	for i in 4:
		var x:=-5.+i*LENGTH/3.
		m.box(x,0.,-.10,.40,.55,.37,SHADOW)
		m.box(x,0.,.20,.24,.34,2.55,CONCRETE)
		m.box(x,0.,2.73,.31,.40,.12,EDGE)
		if near:
			m.box(x,0.,.32,.29,.18,2.27,EDGE)
	for i in 3:
		var x:=-5.+(i+.5)*LENGTH/3.
		m.box(x,0.,.12,3.10,.19,2.43,CONCRETE)
		m.box(x,0.,2.52,3.17,.24,.12,EDGE)
		if near:
			# Recessed panel borders and four cast ribs.
			for z:float in [-.115,.115]:
				m.box(x,z,.28,2.88,.036,.12,SHADOW)
				m.box(x,z,2.26,2.88,.036,.10,EDGE)
				for j in 4:
					m.box(x-1.11+j*.74,z,.39,.075,.046,1.87,EDGE)

static func picket(m,near:bool):
	for i in 4:
		var x:=-5.+i*LENGTH/3.
		m.box(x,0.,-.08,.38,.38,.25,CONCRETE)
		m.box(x,0.,.13,.12,.12,2.16,STEEL,38)
		m.box(x,0.,2.28,.18,.18,.08,RUST,38)
	for y:float in [.57,1.81]:
		m.box(0.,0.,y,10.,.075,.085,STEEL,38)
	var n:=30 if near else 15
	for i in n:
		var x:=-5.+(i+.5)*10./n
		m.box(x,0.,.30,.075 if near else .13,.055,1.92,OLIVE,38)
		if near:
			m.triangle(Vector3(x-.038,2.22,0.),Vector3(x+.038,2.22,0.),Vector3(x,2.39,0.),STEEL,38)

static func brick(m,near:bool):
	m.box(0.,0.,-.10,10.,.52,.33,SHADOW)
	m.box(0.,0.,.23,10.,.38,2.05,MORTAR,39)
	for i in 4:
		var x:=-5.+i*LENGTH/3.
		m.box(x,0.,.20,.48,.52,2.37,BRICK,39)
		m.box(x,0.,2.55,.56,.59,.13,EDGE)
	m.box(0.,0.,2.26,10.,.45,.13,BRICK,39)
	if near:
		# A handful of individual projecting courses catch the light.
		for i in 3:
			var x:=-5.+(i+.5)*LENGTH/3.
			for row in 8:
				for j in 4:
					var u:=x-1.15+(j+.5)*.56+(.08 if row%2 else 0.)
					var col:=BRICK.lightened(.07*float((row*7+j*3+i)%4))
					for z:float in [-.199,.199]:
						m.box(u,z,.30+row*.24,.53,.042,.205,col,39)

static func wire(m,near:bool):
	for i in 4:
		var x:=-5.+i*LENGTH/3.
		rod(m,Vector3(x,-.12,0.),Vector3(x,2.23,0.),.065,STEEL)
		rod(m,Vector3(x,2.23,0.),Vector3(x,2.70,-.34),.055,STEEL)
	for y:float in [.56,1.12,1.70,2.23,2.68]:
		for i in 3:
			var x:=-5.+i*LENGTH/3.
			var z:=-.34 if y>2.4 else 0.
			var a:=Vector3(x,y,z)
			var b:=Vector3(x+LENGTH/6.,y-.075,z)
			var c:=Vector3(x+LENGTH/3.,y,z)
			rod(m,a,b,.018,STEEL)
			rod(m,b,c,.018,STEEL)
			if near:
				for k in 4:
					var p:=a.lerp(c,(k+.5)/4.)
					rod(m,p-Vector3(.065,.08,.045),p+Vector3(.065,.08,.045),.012,RUST)
					rod(m,p-Vector3(.045,-.06,.07),p+Vector3(.045,-.06,.07),.012,STEEL)

static func tower(m,near:bool):
	m.box(0.,0.,-.17,3.5,3.5,.40,CONCRETE)
	for x:float in [-1.15,1.15]:
		for z:float in [-1.15,1.15]:
			rod(m,Vector3(x*1.30,.20,z*1.30),Vector3(x,5.05,z),.095,STEEL)
	for z:float in [-1.35,1.35]:
		rod(m,Vector3(-1.48,.30,z),Vector3(1.15,4.73,z),.055,RUST)
		rod(m,Vector3(1.48,.30,z),Vector3(-1.15,4.73,z),.055,STEEL)
	for x:float in [-1.35,1.35]:
		rod(m,Vector3(x,.30,-1.48),Vector3(x,4.73,1.15),.055,STEEL)
	m.box(0.,0.,4.83,3.18,3.18,.23,WOOD,40)
	for x:float in [-1.41,1.41]:
		for z:float in [-1.41,1.41]:
			m.box(x,z,5.03,.13,.13,2.26,STEEL,38)
	for x:float in [-1.43,1.43]:
		m.box(x,0.,5.06,.10,2.85,.79,OLIVE,40)
	m.box(0.,-1.43,5.06,2.85,.10,.79,OLIVE,40)
	# Front opening above the parapet.
	m.box(0.,1.43,5.06,2.85,.10,.79,OLIVE,40)
	m.box(0.,0.,7.20,3.65,3.65,.19,STEEL,38)
	var top:=Vector3(0.,7.98,0.)
	var corners:=[Vector3(-1.92,7.38,-1.92),Vector3(1.92,7.38,-1.92),Vector3(1.92,7.38,1.92),Vector3(-1.92,7.38,1.92)]
	for i in 4: m.triangle(corners[i],corners[(i+1)%4],top,OLIVE,38)
	if near:
		for x:float in [-.42,.42]:
			rod(m,Vector3(x,.20,2.20),Vector3(x,5.30,1.63),.045,STEEL)
		for i in 15:
			var t:=float(i)/14.
			rod(m,Vector3(-.42,.35+t*4.75,2.20-t*.57),Vector3(.42,.35+t*4.75,2.20-t*.57),.032,WOOD)
		m.box(0.,1.43,5.80,2.9,.12,.075,EDGE)

static func checkpoint(m,near:bool):
	m.box(0.,0.,-.12,2.65,2.65,.32,CONCRETE)
	m.box(0.,0.,.20,2.17,2.17,2.27,OLIVE,40)
	# Window frames on three sides, door on the fourth.
	for z:float in [-1.105,1.105]:
		m.box(0.,z,1.16,1.71,.075,.92,STEEL,38)
		m.box(0.,z*1.025,1.27,1.49,.06,.68,Color("40565c"),36)
		if near: m.box(0.,z*1.045,1.27,.055,.06,.68,EDGE,38)
	m.box(-1.105,0.,1.16,.075,1.71,.92,STEEL,38)
	m.box(-1.13,0.,1.27,.075,1.49,.68,Color("40565c"),36)
	m.box(1.105,0.,.24,.08,.85,1.94,STEEL,38)
	m.box(1.15,0.,1.36,.06,.58,.53,Color("40565c"),36)
	m.box(0.,0.,2.46,2.65,2.65,.14,STEEL,38)
	m.box(0.,0.,2.59,2.48,2.48,.10,OLIVE,38)
	if near:
		m.box(1.22,.28,1.02,.12,.15,.06,EDGE,38)
		m.box(.35,1.18,.45,.85,.07,.34,WHITE)
		m.box(.35,1.225,.57,.64,.04,.055,RED)
		m.box(0.,0.,2.69,.43,.43,.18,SHADOW)

static func bag(m,at:Vector3,c:Color,near:bool):
	# Flattened octagonal sacks with a narrowed stitched edge.
	var rim:Array[Vector3]=[]
	for i in 8:
		var a:=TAU*i/8.
		rim.append(at+Vector3(cos(a)*.51,0.,sin(a)*.255))
	var top:=at+Vector3(0.,.18,0.)
	var low:=at-Vector3.UP*.13
	for i in 8:
		var j:=(i+1)%8
		m.triangle(rim[i],rim[j],top,c,41)
		m.triangle(rim[j],rim[i],low,c.darkened(.12),41)
	if near:
		rod(m,at+Vector3(-.43,.035,0.),at+Vector3(-.34,.065,0.),.018,WOOD,41)

static func bags(m,near:bool):
	# Three short staggered courses, with returns at the ends.
	for row in 3:
		var n:=6-row
		for i in n:
			var p:=Vector3((i-(n-1)*.5)*.90,.15+row*.245,0.)
			bag(m,p,SAND.lightened(.035*((i+row*2)%4)),near)
		if row<2:
			for x:float in [-2.35,2.35]:
				bag(m,Vector3(x,.15+row*.245,.46),SAND,near)

static func obstacle(m,near:bool):
	# Three intersecting lengths of steel, painted as a single scenery prop.
	var ends:=[Vector3(.96,0.,0.),Vector3(0.,.91,.84),Vector3(0.,.91,-.84)]
	var starts:=[Vector3(-.96,1.02,0.),Vector3(0.,0.,-.84),Vector3(0.,0.,.84)]
	for i in 3:
		rod(m,starts[i],ends[i],.105,STEEL,38)
		if near:
			var d:Vector3=(ends[i]-starts[i]).normalized()
			rod(m,starts[i]+d*.05,starts[i]+d*.19,.112,RUST,38)
	m.box(0.,0.,.43,.30,.30,.23,RUST,38)

static func boom(m,near:bool):
	# Stored in the raised position beside an entrance.
	m.box(0.,0.,-.08,.78,.78,.27,CONCRETE)
	m.box(0.,0.,.17,.33,.33,1.12,OLIVE,38)
	var start:=Vector3(0.,1.17,0.)
	var tip:=Vector3(1.37,5.16,0.)
	for i in 10:
		rod(m,start.lerp(tip,i/10.),start.lerp(tip,(i+1)/10.),.062,WHITE if i%2 else RED,38)
	m.box(-.25,0.,1.01,.43,.25,.27,STEEL,38)
