extends RefCounted
## Railway freight terminal scenery in metres. The local +Z axis faces front.
## Ground envelopes (X × Z): containers 13.2 × 8.3, truck 17.2 × 2.8,
## water tower 6 × 6, gantry 16 × 8, pipe rack 16 × 5, forklift 3.7 × 1.6.
const BRICK:=Color("a05a43")
const RED:=Color("ad5944")
const RUST:=Color("80513d")
const CREAM:=Color("c4b79a")
const WHITE:=Color("d5ccb2")
const OCHRE:=Color("ad874c")
const TEAL:=Color("567575")
const STEEL:=Color("697470")
const DARK:=Color("353c39")
const RUBBER:=Color("292e2b")
const GLASS:=Color("50686c")
const BASE:=Color("838276")

static func build(m,kind:int):
	match kind:
		0: containers(m)
		1: truck(m)
		2: water_tower(m)
		3: gantry(m)
		4: pipe_rack(m)
		5: forklift(m)

static func containers(m):
	# Three ground rows and offset upper containers leave the locking corners visible.
	var colors:=[BRICK,TEAL,OCHRE,CREAM,RUST]
	for row in 3:
		var z:=-2.7+row*2.7
		container(m,0.,z,0.,colors[row])
		if row!=1:
			container(m,.25,z+.20,2.70,colors[row+2])

static func container(m,x:float,z:float,y:float,col:Color):
	var len:=12.05
	var dep:=2.42
	m.box(x,y+.12,z,len,2.40,dep,col)
	for side:float in [-1.,1.]:
		var zz:=z+side*(dep*.5+.018)
		m.box(x,y+.12,zz,len,.14,.065,col.darkened(.18))
		m.box(x,y+2.42,zz,len,.12,.065,col.lightened(.09))
		for i in 23:
			m.box(x-len*.5+.28+i*.52,y+.27,zz,.095,2.12,.065,col.lightened(.065))
	# Doors face +X, with inset panels, locking bars and hinges.
	var xx:=x+len*.5+.024
	for side:float in [-1.,1.]:
		var zz:=z+side*.60
		m.box(xx,y+.27,zz,.055,2.14,1.13,col.darkened(.13))
		m.box(xx+.035,y+.36,zz,.045,1.95,1.02,col)
		for dz:float in [-.34,.34]:
			m.tube(Vector3(xx+.082,y+.37,zz+dz),Vector3(xx+.082,y+2.30,zz+dz),.032,.032,STEEL,5)
		for h:float in [.53,1.36,2.13]:
			m.box(xx+.08,y+h,zz+side*.49,.075,.10,.20,STEEL)
	for dx:float in [-1.,1.]:
		for dz:float in [-1.,1.]:
			m.box(x+dx*(len*.5-.10),y,z+dz*(dep*.5-.10),.19,.17,.19,STEEL)
			m.box(x+dx*(len*.5-.10),y+2.48,z+dz*(dep*.5-.10),.19,.14,.19,STEEL)

static func wheel(m,x:float,z:float,y:float,r:float):
	m.tube(Vector3(x,y,z-.16),Vector3(x,y,z+.16),r,r,RUBBER,8)
	m.tube(Vector3(x,y,z-.175),Vector3(x,y,z+.175),r*.47,r*.47,STEEL,8)

static func truck(m):
	# Articulated cab and a closed freight trailer, travelling along +X.
	m.box(-2.6,.83,0,12.15,.30,2.24,DARK)
	m.box(-2.6,1.13,0,12.2,.18,2.52,STEEL)
	m.box(-2.6,1.31,0,12.05,2.67,2.48,CREAM)
	for z:float in [-1.25,1.25]:
		for i in 17:
			m.box(-8.35+i*.71,1.48,z,.07,2.30,.06,CREAM.darkened(.13))
		m.box(-2.6,1.38,z,12.05,.10,.08,STEEL)
	m.box(5.55,.70,0,5.35,.33,2.14,DARK)
	m.box(6.52,1.03,0,2.65,2.28,2.43,BRICK)
	m.box(6.52,3.31,0,2.74,.15,2.48,CREAM)
	m.box(7.86,2.20,0,.05,.85,2.10,GLASS)
	m.box(7.90,1.16,0,.12,.65,1.52,DARK)
	m.box(7.94,.82,0,.23,.25,2.53,STEEL)
	for z:float in [-1.23,1.23]:
		m.box(6.64,2.22,z,1.77,.84,.055,GLASS)
		m.box(7.34,1.63,z,.28,.065,.085,STEEL)
		m.box(7.72,2.13,z*1.08,.10,.47,.20,DARK)
	for x:float in [-7.25,-5.85,3.75,6.83]:
		for z:float in [-1.08,1.08]:
			wheel(m,x,z,.55,.55)
	m.box(3.04,1.05,0,1.16,.32,1.66,STEEL)

static func water_tower(m):
	# Four concrete footings, braced steel legs and a painted cylindrical tank.
	for x:float in [-2.0,2.0]:
		for z:float in [-2.0,2.0]:
			m.box(x,0,z,1.0,.42,1.0,BASE)
			m.tube(Vector3(x,.42,z),Vector3(x*.70,9.5,z*.70),.18,.13,STEEL,6)
	for side:float in [-1.,1.]:
		for dir:float in [-1.,1.]:
			m.tube(Vector3(-2*dir,.8,2*side),Vector3(1.5*dir,8.8,1.5*side),.071,.071,RUST,5)
			m.tube(Vector3(2*side,.8,-2*dir),Vector3(1.5*side,8.8,1.5*dir),.071,.071,RUST,5)
	m.box(0,9.32,0,4.8,.25,4.8,STEEL)
	for i in 5:
		m.tube(Vector3(0,9.58+i*.82,0),Vector3(0,10.40+i*.82,0),2.38,2.38,RED if i%2==0 else WHITE,12)
	m.tube(Vector3(0,13.68,0),Vector3(0,14.44,0),2.52,.30,RED,12)
	m.tube(Vector3(0,14.44,0),Vector3(0,14.76,0),.18,.18,STEEL,6)
	# Access ladder on one face.
	for x:float in [-.32,.32]:
		m.tube(Vector3(x,.4,2.52),Vector3(x,10.1,2.52),.044,.044,STEEL,5)
	for i in 23:
		m.tube(Vector3(-.32,.55+i*.41,2.52),Vector3(.32,.55+i*.41,2.52),.035,.035,STEEL,5)

static func gantry(m):
	# Broad span across X, with two pairs of legs on rail bogies.
	for x:float in [-6.9,6.9]:
		m.box(x,0,0,1.25,.38,7.6,BASE)
		m.box(x,.38,0,.72,.48,6.9,RUST)
		for z:float in [-2.7,2.7]:
			m.tube(Vector3(x,.82,z),Vector3(x*.91,8.65,z*.75),.27,.22,BRICK,6)
			m.box(x,.79,z,.88,.22,.95,STEEL)
		m.tube(Vector3(x,1.0,-2.7),Vector3(x*.91,7.9,2.0),.10,.10,STEEL,5)
		m.tube(Vector3(x,1.0,2.7),Vector3(x*.91,7.9,-2.0),.10,.10,STEEL,5)
	for z:float in [-2.05,2.05]:
		m.box(0,8.55,z,15.8,.70,.53,BRICK)
		m.box(0,9.25,z,15.8,.16,.70,CREAM)
	m.box(0,9.41,0,2.1,.52,4.65,RUST)
	m.box(.2,8.04,0,1.42,.52,1.52,STEEL)
	for z:float in [-.38,.38]:
		m.tube(Vector3(.2,8.04,z),Vector3(.2,5.55,z),.035,.035,DARK,5)
	m.box(.2,5.29,0,.8,.26,1.13,OCHRE)
	m.box(-5.4,7.06,2.43,1.48,1.45,1.13,CREAM)
	m.box(-5.4,7.61,3.01,1.25,.64,.05,GLASS)

static func pipe_rack(m):
	# Two parallel service lines, elevated on regularly spaced concrete bents.
	for x:float in [-7.,-3.5,0.,3.5,7.]:
		for z:float in [-1.95,1.95]:
			m.box(x,0,z,.72,.28,.72,BASE)
			m.box(x,.28,z,.23,3.02,.23,RUST)
		m.box(x,3.10,0,.32,.28,4.58,STEEL)
	for z:float in [-1.1,1.1]:
		m.tube(Vector3(-7.9,4.02,z),Vector3(7.9,4.02,z),.62,.62,CREAM,8)
		for x:float in [-7.,-3.5,0.,3.5,7.]:
			m.tube(Vector3(x-.055,4.02,z),Vector3(x+.055,4.02,z),.67,.67,STEEL,8)

static func forklift(m):
	# Compact yard truck with overhead guard and two projecting forks (+Z).
	m.box(0,.34,-.45,1.52,.68,1.95,OCHRE)
	m.box(0,1.02,-1.01,1.48,.40,.75,BRICK)
	m.box(0,.93,-.05,.74,.20,.65,DARK)
	m.box(0,1.11,-.31,.74,.54,.15,DARK)
	for x:float in [-.63,.63]:
		for z:float in [-.96,.42]:
			m.box(x,1.04,z,.085,1.27,.085,STEEL)
	m.box(0,2.30,-.27,1.48,.13,1.72,OCHRE)
	for x:float in [-.47,.47]:
		m.box(x,.23,.72,.13,2.17,.14,DARK)
		m.box(x,.16,1.31,.18,.13,1.21,STEEL)
	for x:float in [-.69,.69]:
		for z:float in [-1.01,.42]:
			m.tube(Vector3(x-.12,.36,z),Vector3(x+.12,.36,z),.36,.36,RUBBER,8)
			m.tube(Vector3(x-.13,.36,z),Vector3(x+.13,.36,z),.15,.15,STEEL,6)
