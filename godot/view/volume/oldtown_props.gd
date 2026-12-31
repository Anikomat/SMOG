extends RefCounted
## Historic street furniture in metres. +Z faces the street.

const IRON:=Color("344844")
const EDGE:=Color("66786b")
const STONE:=Color("9c9483")
const GLASS:=Color("d9bd81")
const WOOD:=Color("876445")
const LEAF:=Color("536a42")

static func build(m,kind:int):
	match kind:
		0: lantern(m)
		1: bollard(m)
		2: cellar(m)
		3: seat(m)
		4: bins(m)
		5: planter(m)

static func vertical(m,x:float,z:float,y:float,top:float,r:float,s:float,col:Color,sides:=8):
	m.tube(Vector3(x,y,z),Vector3(x,top,z),r,s,col,sides,38)

static func lantern(m):
	m.box(0,-.10,0,.68,.24,.68,STONE)
	m.box(0,.14,0,.49,.12,.49,IRON,38)
	vertical(m,0,0,.25,1.10,.22,.15,IRON)
	vertical(m,0,0,1.10,3.42,.105,.066,IRON)
	for y:float in [.39,.98,1.18,3.15,3.40]:
		vertical(m,0,0,y,y+.07,.15,.15,EDGE)
	m.box(0,3.47,0,.47,.12,.47,IRON,38)
	# Four tapered glass panes and their iron corner uprights.
	for i in 4:
		var a:=TAU*(i+.5)/4.
		var b:=TAU*(i+1.5)/4.
		var p:=Vector3(cos(a)*.29,3.59,sin(a)*.29)
		var q:=Vector3(cos(b)*.29,3.59,sin(b)*.29)
		var r:=Vector3(cos(b)*.40,4.27,sin(b)*.40)
		var t:=Vector3(cos(a)*.40,4.27,sin(a)*.40)
		m.face(p,q,r,t,GLASS,36)
		m.tube(p,t,.032,.032,IRON,5,38)
		var cap:=Vector3(0,4.58,0)
		m.face(t,r,cap,t,IRON,38)
	vertical(m,0,0,4.53,4.72,.065,.026,EDGE,6)

static func bollard(m):
	m.box(0,-.08,0,.40,.16,.40,STONE)
	vertical(m,0,0,.08,.23,.18,.16,IRON)
	vertical(m,0,0,.23,.78,.12,.085,IRON)
	vertical(m,0,0,.67,.72,.13,.13,EDGE)
	vertical(m,0,0,.78,.90,.12,.085,IRON)
	vertical(m,0,0,.90,.96,.085,.025,IRON)

static func cellar(m):
	# A flush cast-iron pavement light.
	m.box(0,-.06,0,1.32,.09,.78,STONE)
	m.box(0,.031,0,1.18,.018,.65,IRON,38)
	for i in 8:
		m.box(-.49+i*.14,.050,0,.085,.008,.47,Color("718382"),36)
	m.box(0,.055,0,1.11,.012,.033,EDGE,38)

static func seat(m):
	for x:float in [-.73,.73]:
		m.box(x,-.06,0,.18,.12,.76,STONE)
		m.tube(Vector3(x,.04,.26),Vector3(x,.47,.12),.055,.05,IRON,6,38)
		m.tube(Vector3(x,.04,-.26),Vector3(x,.47,-.20),.055,.05,IRON,6,38)
		m.tube(Vector3(x,.44,-.20),Vector3(x,1.02,-.33),.045,.04,IRON,6,38)
		m.tube(Vector3(x,.70,-.26),Vector3(x,.70,.25),.035,.035,IRON,6,38)
		m.tube(Vector3(x,.48,.22),Vector3(x,.70,.25),.03,.03,IRON,6,38)
	for i in 4:
		m.box(0,.46,-.23+i*.15,1.94,.065,.125,WOOD,40)
	for i in 3:
		m.box(0,.68+i*.14,-.29,1.94,.105,.065,WOOD,40)

static func bins(m):
	# Paired enamel refuse containers against the rear wall.
	for x:float in [-.43,.43]:
		m.box(x,-.06,0,.72,.12,.73,STONE)
		m.box(x,.06,0,.61,.81,.58,IRON,38)
		m.box(x,.84,0,.68,.09,.65,EDGE,38)
		m.box(x,.94,0,.24,.07,.09,IRON,38)
		for j in 3:
			m.box(x-.19+j*.19,.18,.30,.025,.51,.025,EDGE,38)

static func planter(m):
	m.box(0,-.06,0,.92,.14,.92,STONE)
	m.box(0,.08,0,.81,.43,.81,IRON,38)
	m.box(0,.47,0,.88,.07,.88,EDGE,38)
	m.box(0,.54,0,.70,.025,.70,Color("514735"))
	# Faceted evergreen foliage.
	for i in 5:
		var a:=TAU*i/5.
		var x:=.17*cos(a)
		var z:=.17*sin(a)
		vertical(m,x,z,.55,.82,.09,.06,WOOD,5)
		vertical(m,x,z,.76,1.10,.23,.08,LEAF,6)
		vertical(m,x,z,1.10,1.25,.08,.01,LEAF.lightened(.12),6)
