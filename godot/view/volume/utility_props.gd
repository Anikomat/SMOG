extends RefCounted
## Utility structures in metres. Local +Z faces the street.
const CONCRETE:=Color("85877c")
const LIGHT:=Color("aaa99a")
const STEEL:=Color("66766f")
const DARK:=Color("384540")
const CERAMIC:=Color("76533a")
const GREEN:=Color("62765d")
const RUST:=Color("865944")
const BLUE:=Color("4d6778")

static func build(m,kind:int):
	match kind:
		0: power_pole(m)
		1: garage_row(m)
		2: substation(m)
		3: wall(m)

static func power_pole(m):
	m.box(0,-.12,0,.72,.35,.72,CONCRETE)
	m.tube(Vector3(0,.20,0),Vector3(0,9.5,0),.24,.13,CONCRETE,8)
	m.box(0,8.84,0,3.45,.17,.19,STEEL)
	m.box(0,7.80,0,2.80,.13,.18,STEEL)
	for x:float in [-1.52,0.,1.52]:
		m.tube(Vector3(x,8.99,0),Vector3(x,9.57,0),.047,.047,STEEL,6)
		for i in 4:
			m.tube(Vector3(x,9.10+i*.105,0),Vector3(x,9.16+i*.105,0),.16,.105,CERAMIC,8)
	for x:float in [-1.,1.]:
		m.tube(Vector3(0,7.08,0),Vector3(x*1.36,8.84,0),.045,.045,STEEL,6)
	m.box(0,4.05,.45,1.55,.14,1.06,STEEL)
	m.box(0,4.19,.56,1.17,1.14,.87,GREEN)
	for x:float in [-.48,-.24,0.,.24,.48]:
		m.box(x,4.30,1.01,.075,.83,.18,STEEL)
	for x:float in [-.39,.39]:
		m.tube(Vector3(x,5.33,.56),Vector3(x,5.81,.56),.075,.075,CERAMIC,7)
		for j in 3:
			m.tube(Vector3(x,5.40+j*.12,.56),Vector3(x,5.46+j*.12,.56),.13,.10,CERAMIC,7)
	m.box(0,1.9,.20,.25,.34,.025,LIGHT)

static func garage_row(m):
	# Four independently painted doors under a continuous felt roof.
	m.box(0,-.10,0,11.25,.25,5.75,CONCRETE)
	m.box(0,.15,0,11.08,2.28,5.40,GREEN)
	m.box(0,2.43,0,11.32,.15,5.65,DARK)
	for j in 5:
		m.box(-4.52+j*2.26,2.58,0,2.24,.045,5.62,RUST)
	for i in 4:
		var x:=-4.12+i*2.75
		var col:Color=[GREEN,BLUE,RUST,STEEL][i]
		m.box(x,.18,2.71,2.57,2.14,.10,DARK)
		m.box(x,.24,2.78,2.43,2.00,.065,col)
		m.box(x,.24,2.83,.045,2.00,.035,DARK)
		for dx:float in [-.99,-.25,.25,.99]:
			m.box(x+dx,.32,2.835,.055,1.82,.048,col)
		m.box(x+.16,1.13,2.86,.13,.06,.07,LIGHT)
	for x:float in [-5.54,5.54]:
		for i in 10: m.box(x,.18,-2.42+i*.54,.075,2.15,.07,STEEL)

static func substation(m):
	m.box(0,-.12,0,5.8,.23,4.7,CONCRETE)
	# Open front gate and metal rail fence around two electrical units.
	for x:float in [-2.77,2.77]:
		for z:float in [-2.19,0.,2.19]:
			m.box(x,.1,z,.12,1.85,.12,STEEL)
		for y:float in [.42,1.78]:
			m.box(x,y,0,.07,.065,4.40,STEEL)
		for j in 12: m.box(x,.45,-2.0+j*.36,.035,1.28,.035,STEEL)
	for x:float in [-1.38,0.,1.38]:
		m.box(x,.1,-2.19,.09,1.85,.09,STEEL)
	for y:float in [.42,1.78]: m.box(0,y,-2.19,5.55,.065,.07,STEEL)
	for j in 16: m.box(-2.64+j*.35,.45,-2.19,.035,1.28,.035,STEEL)
	m.box(-1.25,.11,-.15,1.62,1.47,1.80,GREEN)
	m.box(-1.25,1.58,-.15,1.75,.12,1.92,STEEL)
	for x:float in [-1.8,-1.45,-1.1,-.75]:
		m.box(x,.27,.79,.11,1.12,.10,STEEL)
	m.box(1.1,.12,-.25,1.35,2.14,1.54,BLUE)
	m.box(1.1,2.26,-.25,1.50,.12,1.68,STEEL)
	m.box(1.1,.26,.54,1.18,1.90,.05,GREEN)
	m.box(1.52,1.05,.59,.06,.24,.07,DARK)
	for x:float in [.65,1.1,1.55]:
		m.tube(Vector3(x,2.38,-.28),Vector3(x,2.74,-.28),.085,.065,CERAMIC,7)

static func wall(m):
	# Precast relief panels with cast diamond patterns and projecting piers.
	m.box(0,-.10,0,7.8,.30,.48,CONCRETE)
	m.box(0,.20,0,7.70,2.05,.23,CONCRETE)
	for x:float in [-3.77,-1.89,0.,1.89,3.77]:
		m.box(x,.17,0,.25,2.28,.43,LIGHT)
		m.box(x,2.45,0,.32,.12,.49,CONCRETE)
	m.box(0,2.22,0,7.8,.12,.32,LIGHT)
	for i in 4:
		var x:=-2.83+i*1.89
		for z:float in [-.128,.128]:
			var a:=Vector3(x-.69,1.22,z)
			var b:=Vector3(x,1.91,z)
			var c:=Vector3(x+.69,1.22,z)
			var d:=Vector3(x,.53,z)
			m.face(a,b,c,d,LIGHT)
			var zz:=z*1.16
			m.face(Vector3(x-.52,1.22,zz),Vector3(x,1.74,zz),
				Vector3(x+.52,1.22,zz),Vector3(x,.70,zz),CONCRETE)
