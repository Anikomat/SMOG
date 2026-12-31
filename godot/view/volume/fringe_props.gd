extends RefCounted
## Courtyards and woodland edges. Metres, +Z faces the street.
const BLUE:=Color("83afb8")
const WHITE:=Color("d5d5bf")
const WOOD:=Color("866543")
const LIGHT:=Color("ac8a5e")
const DARK:=Color("514735")
const IRON:=Color("58645b")
const BARK:=Color("c4c4ac")
const SCAR:=Color("56554a")
const MOSS:=Color("657849")
const LEAF:=Color("758655")
const SHADE:=Color("485e3d")

static func build(m,kind:int):
	match kind:
		0: fence(m)
		1: well(m)
		2: birch(m)
		3: stones(m)
		4: signpost(m)
		5: undergrowth(m)

static func fence(m):
	# Three bays of painted pickets, with pointed cut tops.
	for x:float in [-3.8,-1.27,1.27,3.8]:
		m.box(x,-.06,0,.22,1.65,.23,WHITE)
		m.box(x,1.55,0,.30,.10,.30,BLUE)
	for y:float in [.32,1.04]:
		m.box(0,y,-.10,7.6,.13,.13,WHITE)
	for bay in 3:
		for j in 8:
			var x:float=-3.8+bay*(7.6/3)+(j+1)*(7.6/3)/9
			var y:float=1.35+(.035 if j%2==0 else 0.)
			var col:Color=BLUE if j%3!=1 else Color("95b9bc")
			m.box(x,.13,.025,.15,y-.13,.085,col)
			m.face(Vector3(x-.075,y,.07),Vector3(x+.075,y,.07),Vector3(x,y+.15,.07),Vector3(x,y+.15,.07),col,35)

static func well(m):
	# Timber crib, two uprights and a pitched canopy.
	m.box(0,.02,0,1.46,.13,1.46,DARK)
	for i in 4:
		var y:=.15+i*.20
		var col:Color=WOOD if i%2==0 else LIGHT
		for z:float in [-.65,.65]: m.box(0,y,z,1.51,.19,.18,col)
		for x:float in [-.65,.65]: m.box(x,y,0,.18,.19,1.15,col)
	for x:float in [-.83,.83]:
		m.box(x,.05,0,.16,2.47,.19,WOOD)
		m.box(x,2.37,0,.22,.13,1.68,LIGHT)
	m.tube(Vector3(-1.06,1.53,0),Vector3(1.06,1.53,0),.15,.15,WOOD,8,35)
	m.tube(Vector3(1.03,1.53,0),Vector3(1.23,1.53,0),.055,.055,IRON,6)
	m.box(1.22,1.22,0,.08,.35,.08,IRON,38)
	m.tube(Vector3(1.22,1.23,0),Vector3(1.42,1.23,0),.067,.067,WOOD,6,35)
	m.tube(Vector3(0,1.53,0),Vector3(0,.96,0),.024,.024,DARK,5,35)
	for side:float in [-1.,1.]:
		for j in 4:
			var z0:float=side*j*.24
			var z1:float=side*(j+1)*.24
			var y0:float=2.94-j*.115
			var y1:float=2.94-(j+1)*.115
			m.face(Vector3(-1.4,y0,z0),Vector3(1.4,y0,z0),Vector3(1.4,y1,z1),Vector3(-1.4,y1,z1),WOOD if j%2==0 else LIGHT,35)
	# Small bucket beside the crib, with a hoop.
	m.tube(Vector3(.99,.04,.75),Vector3(.99,.47,.75),.19,.25,WOOD,8,35)
	m.tube(Vector3(.99,.34,.75),Vector3(.99,.39,.75),.241,.249,IRON,8,38)

static func birch(m):
	var a:=Vector3(-2.5,.32,-.13)
	var b:=Vector3(2.5,.25,.14)
	m.tube(a,b,.32,.21,BARK,7,35)
	m.tube(a-Vector3(.015,0,0),a,.24,.24,LIGHT,7,35)
	for i in 6:
		var x:float=-2.05+i*.73
		var z:float=-.13+(x+2.5)*.054
		m.face(Vector3(x,.30,z+.29-i*.012),Vector3(x+.24,.32,z+.29-i*.012),Vector3(x+.19,.39,z+.28-i*.012),Vector3(x-.03,.37,z+.28-i*.012),SCAR,35)
	m.tube(Vector3(-.95,.35,-.07),Vector3(-.62,.91,-.70),.13,.045,BARK,5,35)
	m.tube(Vector3(.75,.31,.04),Vector3(1.15,.67,.68),.11,.04,BARK,5,35)

static func rock(m,center:Vector3,rx:float,ry:float,rz:float,col:Color,cap:Color,phase:float,material:=35):
	var ring:Array[Vector3]=[]
	var upper:Array[Vector3]=[]
	for j in 6:
		var t:=TAU*j/6+phase
		var r:=.88+.12*sin(j*4.13+phase)
		ring.append(center+Vector3(cos(t)*rx*r,0,sin(t)*rz*r))
		upper.append(center+Vector3(cos(t)*rx*.65,ry*(.62+.12*sin(j*2.1)),sin(t)*rz*.65))
	var peak:=center+Vector3(rx*.12,ry,rz*.08)
	for j in 6:
		var k:=(j+1)%6
		m.face(ring[j],ring[k],upper[k],upper[j],col,material)
		m.face(upper[j],upper[k],peak,peak,cap,material)

static func stones(m):
	rock(m,Vector3(-.55,.01,0),.93,.85,.72,Color("73796b"),MOSS,.2)
	rock(m,Vector3(.62,.01,.13),.68,.54,.63,Color("828475"),Color("748153"),.8)
	rock(m,Vector3(-1.35,.01,.46),.37,.28,.42,SCAR,MOSS,1.2)
	rock(m,Vector3(1.36,.01,-.34),.40,.32,.39,SCAR,MOSS,.3)
	rock(m,Vector3(.08,.01,.73),.34,.24,.32,SCAR,MOSS,.6)

static func signpost(m):
	for x:float in [-1.32,1.32]:
		m.box(x,-.06,0,.18,2.62,.18,WOOD)
		m.box(x,2.52,0,.24,.10,.24,LIGHT)
	m.box(0,1.00,0,2.76,.12,.16,WOOD)
	m.box(0,1.18,0,2.60,1.16,.10,WOOD)
	m.box(0,1.26,.062,2.40,1.00,.025,Color("c5b78c"))
	# A schematic trail map painted on the panel.
	for i in 5:
		var x:float=-.94+i*.46
		var y:float=1.48+.22*sin(i*1.7)
		m.box(x,y,.084,.23,.09,.012,MOSS,32)
	m.face(Vector3(-1.03,1.44,.094),Vector3(-.98,1.40,.094),Vector3(.88,1.99,.094),Vector3(.83,2.03,.094),WOOD,35)
	m.box(0,2.36,0,3.36,.12,.38,LIGHT)

static func undergrowth(m):
	# Low faceted shrubs with a few taller stems and flowers.
	for i in 7:
		var x:float=-1.36+i*.44
		var z:float=.29*sin(i*2.3)
		var h:float=.39+.20*(.5+.5*sin(i*2.7))
		rock(m,Vector3(x,.03,z),.38,h,.39,SHADE,LEAF,i*.6,32)
	for i in 6:
		var x:float=-1.35+i*.53
		var z:float=.63+.14*sin(i*1.8)
		var h:float=.34+.18*(.5+.5*cos(i*2.1))
		var base:=Vector3(x,0,z)
		var tip:=Vector3(x+.08,h,z)
		m.face(base,Vector3(x-.035,0,z),tip,tip,LEAF,32)
		m.face(Vector3(x-.04,h*.30,z),Vector3(x+.04,h*.30,z),Vector3(x-.12,h*.72,z),Vector3(x-.12,h*.72,z),LEAF,32)
		var c:=Color("d3b578") if i%2==0 else Color("b9a1a6")
		m.face(tip+Vector3(-.07,0,0),tip+Vector3(0,.06,0),tip+Vector3(.07,0,0),tip+Vector3(0,-.04,0),c,32)
