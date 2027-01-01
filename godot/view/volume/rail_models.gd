extends RefCounted
## Painted freight stock and overhead equipment in the two Moscow goods yards.
const Paint=preload("res://view/volume/apartments.gd")
const Geometry=preload("res://view/volume/geometry.gd")
enum Kind { GONDOLA, VAN, TANK, FLAT, PORTAL, SIGNAL, BUFFER, WIRE, PLATFORM, DEPOT, LOADING, CARGO, SHUNTER }
const STEEL:=Color("4b5653")
const DARK:=Color("303735")
const RUST:=Color("815541")
const OCHRE:=Color("a08859")
const CONCRETE:=Color("84877a")
const LIGHT:=Color("b9ae91")
const RED:=Color("a3543b")
const GREEN:=Color("527464")
const BLUE:=Color("566e72")
const LENGTH:=13.6
const HALF_TRACK:=(1.52+.07)*.5

static func ensure(kind:int,near:bool) -> String:
	var key:="goods_%d_%d"%[kind,int(near)]
	if Geometry.models.has(key): return key
	var m:=Paint.new()
	match kind:
		Kind.GONDOLA: wagon(m,0,near)
		Kind.VAN: wagon(m,1,near)
		Kind.TANK: wagon(m,2,near)
		Kind.FLAT: wagon(m,3,near)
		Kind.PORTAL: portal(m,near)
		Kind.SIGNAL: signal_post(m,near)
		Kind.BUFFER: buffer(m,near)
		Kind.WIRE: rod(m,Vector3(-.5,5.30,0.),Vector3(.5,5.30,0.),.025,STEEL)
		Kind.PLATFORM: platform(m,near)
		Kind.DEPOT: depot(m,near)
		Kind.LOADING: loading(m,near)
		Kind.SHUNTER: shunter(m,near)
		Kind.CARGO: cargo(m,near)
	return m.publish(key)

static func rod(m,a:Vector3,b:Vector3,r:float,col:Color):
	var d:Vector3=(b-a).normalized()
	var u:=d.cross(Vector3.UP)
	if u.length_squared()<.01: u=d.cross(Vector3.RIGHT)
	u=u.normalized()*r
	var v:=d.cross(u).normalized()*r
	var corners:=[u+v,-u+v,-u-v,u-v]
	for i in 4:
		var j:=(i+1)%4
		m.quad(a+corners[i],a+corners[j],b+corners[j],b+corners[i],col)
	m.quad(b+corners[0],b+corners[1],b+corners[2],b+corners[3],col)

# An eight-sided drum with its axis along local Z.
static func drum_z(m,p:Vector3,r:float,depth:float,col:Color):
	for i in 8:
		var a:=TAU*i/8.
		var b:=TAU*(i+1)/8.
		var u:=Vector3(cos(a)*r,sin(a)*r,0.)
		var v:=Vector3(cos(b)*r,sin(b)*r,0.)
		var z:=Vector3.BACK*depth*.5
		m.quad(p+u-z,p+v-z,p+v+z,p+u+z,col)
		m.triangle(p-z,p+v-z,p+u-z,col)
		m.triangle(p+z,p+u+z,p+v+z,col)

static func tank_shell(m,near:bool):
	var col:=Color("8a9083")
	var center:=Vector3(0.,2.75,0.)
	var n:=12 if near else 8
	# Rounded shoulders, welded barrel, and end caps.
	var xs:=[-5.4,-5.1,-4.55,4.55,5.1,5.4]
	var rs:=[.24,.91,1.25,1.25,.91,.24]
	for j in 5:
		for i in n:
			var a:=TAU*i/n
			var b:=TAU*(i+1)/n
			var u:=Vector3(0.,cos(a),sin(a))
			var v:=Vector3(0.,cos(b),sin(b))
			var x:=Vector3.RIGHT*float(xs[j])
			var y:=Vector3.RIGHT*float(xs[j+1])
			m.quad(center+x+u*float(rs[j]),center+x+v*float(rs[j]),center+y+v*float(rs[j+1]),center+y+u*float(rs[j+1]),col)
	if near:
		for x:float in [-3.6,0.,3.6]:
			for i in n:
				var a:=TAU*i/n
				var b:=TAU*(i+1)/n
				var u:=Vector3(0.,cos(a)*1.26,sin(a)*1.26)
				var v:=Vector3(0.,cos(b)*1.26,sin(b)*1.26)
				m.quad(center+Vector3.RIGHT*(x-.045)+u,center+Vector3.RIGHT*(x-.045)+v,center+Vector3.RIGHT*(x+.045)+v,center+Vector3.RIGHT*(x+.045)+u,STEEL)
		m.box(0.,0.,3.97,.92,.88,.28,STEEL)
		m.box(0.,0.,4.25,1.10,1.02,.12,LIGHT)
		for x:float in [-.43,.43]:
			rod(m,Vector3(x,1.28,1.29),Vector3(x,4.10,1.29),.043,STEEL)
		for i in 9:
			rod(m,Vector3(-.43,1.44+i*.30,1.30),Vector3(.43,1.44+i*.30,1.30),.032,LIGHT)

static func wagon(m,kind:int,near:bool):
	# Railheads lie at y=0. Wheel tread bottoms meet the rails.
	m.box(0.,0.,.87,LENGTH,2.65,.30,STEEL)
	for x:float in [-4.55,4.55]:
		m.box(x,0.,.46,2.18,1.42,.39,DARK)
		if near:
			for dx:float in [-.76,.76]:
				for z:float in [-HALF_TRACK,HALF_TRACK]:
					drum_z(m,Vector3(x+dx,.47,z),.47,.23,DARK)
					drum_z(m,Vector3(x+dx,.47,z+signf(z)*.14),.20,.11,STEEL)
		else:
			m.box(x,0.,.0,1.9,2.*HALF_TRACK+.23,.68,DARK)
	for x:float in [-7.1,7.1]:
		m.box(x,0.,.88,.85,.37,.21,DARK)
		if near:
			for z:float in [-.98,.98]:
				m.box(x*.96,z,.89,.56,.26,.20,STEEL)
	match kind:
		0:
			var c:=RUST
			m.box(0.,0.,1.17,12.78,2.80,.15,DARK)
			for z:float in [-1.36,1.36]:
				m.box(0.,z,1.31,12.76,.15,2.08,c)
				m.box(0.,z,3.37,12.90,.22,.12,STEEL)
				if near:
					for i in 10:
						m.box(-6.02+i*1.34,z*1.065,1.38,.14,.19,1.99,c.lightened(.10))
			for x:float in [-6.34,6.34]:
				m.box(x,0.,1.32,.16,2.69,2.07,c)
			# Uneven heap below the rim, with a low ridge and broken facets.
			for i in 6:
				var x:=-6.15+i*2.05
				var ridge:=2.86+float((i*7+3)%5)*.075
				var a:=Vector3(x,2.53,-1.23)
				var b:=Vector3(x+2.05,2.53,-1.23)
				var q:=Vector3(x,ridge,0.)
				var s:=Vector3(x+2.05,2.88+float((i*3)%5)*.075,0.)
				m.quad(a,b,s,q,DARK)
				m.quad(q,s,Vector3(x+2.05,2.53,1.23),Vector3(x,2.53,1.23),Color("414742"))
		1:
			m.box(0.,0.,1.17,12.78,2.82,2.57,Color("90604a"))
			m.box(0.,0.,3.74,12.96,2.94,.15,STEEL)
			# Two pitched roof planes.
			for s:float in [-1.,1.]:
				m.quad(Vector3(-6.48,3.88,s*1.47),Vector3(6.48,3.88,s*1.47),Vector3(6.48,4.25,0.),Vector3(-6.48,4.25,0.),Color("60645b"))
			for z:float in [-1.43,1.43]:
				m.box(0.,z,1.40,3.18,.13,2.18,STEEL)
				m.box(0.,z*1.04,1.52,2.94,.12,1.98,RUST)
				if near:
					for i in 11:
						var x:=-6.03+i*1.20
						if absf(x)>1.65: m.box(x,z,1.35,.11,.15,2.28,RUST.lightened(.12))
					m.box(0.,z*1.09,2.22,.10,.12,.58,LIGHT)
		2:
			for x:float in [-3.45,3.45]:
				m.box(x,0.,1.17,.63,2.38,.51,STEEL)
			tank_shell(m,near)
		3:
			m.box(0.,0.,1.17,12.86,2.88,.20,RUST)
			if near:
				for i in 16:
					m.box(-6.05+i*.81,0.,1.37,.73,2.77,.045,Color("75664e"))
			# Two shorter containers with corner posts and corrugated sides.
			for x:float in [-3.17,3.17]:
				var c:=BLUE if x<0. else OCHRE
				m.box(x,0.,1.48,6.02,2.58,2.55,c)
				m.box(x,0.,4.03,6.07,2.65,.09,c.lightened(.09))
				if near:
					for z:float in [-1.31,1.31]:
						for i in 11:
							m.box(x-2.73+i*.546,z,1.61,.11,.10,2.27,c.lightened(.11))

# A wide lattice portal over three parallel tracks. Local Z crosses the yard.
static func portal(m,near:bool):
	for z:float in [-23.,23.]:
		m.box(0.,z,-.25,1.15,1.15,.58,CONCRETE)
		m.box(0.,z,.33,.30,.30,6.72,STEEL)
		m.box(0.,z,6.92,.49,.49,.17,LIGHT)
	for y:float in [6.05,7.0]:
		rod(m,Vector3(0.,y,-23.),Vector3(0.,y,23.),.13,STEEL)
	for i in 24:
		var z:=-23.+i*(46./24.)
		rod(m,Vector3(0.,6.05,z),Vector3(0.,7.,z+46./24.),.055,STEEL)
		if near: rod(m,Vector3(0.,7.,z),Vector3(0.,6.05,z+46./24.),.045,STEEL)
	# Porcelain insulators and short suspension rods above each track.
	for z:float in [-20.,0.,20.]:
		rod(m,Vector3(0.,6.05,z),Vector3(0.,5.34,z),.046,STEEL)
		m.box(0.,z,5.48,.32,.32,.29,RUST)
		if near:
			for y:float in [5.48,5.60,5.72]:
				m.box(0.,z,y,.43,.43,.055,LIGHT)

static func signal_post(m,near:bool):
	m.box(0.,0.,-.14,.83,.83,.39,CONCRETE)
	m.box(0.,0.,.25,.16,.16,3.49,STEEL)
	m.box(0.,0.,3.10,.38,.76,1.51,DARK)
	# Face local +X, toward approaching trains.
	for i in 3:
		var c:=RED if i==0 else (OCHRE if i==1 else GREEN)
		m.box(.21,0.,3.24+i*.43,.10,.39,.30,c)
		if near: m.box(.34,0.,3.53+i*.43,.41,.57,.055,STEEL)
	if near:
		for y in range(8):
			rod(m,Vector3(-.27,.43+y*.36,-.23),Vector3(-.27,.43+y*.36,.23),.033,STEEL)

static func buffer(m,near:bool):
	for z:float in [-1.07,1.07]:
		rod(m,Vector3(-1.52,.03,z),Vector3(0.,1.28,z),.15,STEEL)
		rod(m,Vector3(1.22,.03,z),Vector3(0.,1.28,z),.15,STEEL)
		m.box(-.15,z,.0,.50,.44,.13,RUST)
	m.box(0.,0.,1.16,.42,3.28,.42,RED)
	if near:
		for z:float in [-1.10,1.10]:
			m.box(-.32,z,1.20,.32,.55,.32,DARK)

# Dimensions are in metres. Local X follows the track or road.
static func platform(m,near:bool):
	m.box(0.,0.,-.32,36.,3.2,1.23,CONCRETE)
	m.box(0.,0.,.91,36.2,3.3,.13,LIGHT)
	for z:float in [-1.43,1.43]:
		m.box(0.,z,1.045,35.9,.17,.025,OCHRE)
	# A narrow shelter leaves the platform edges clear.
	for x:float in [-8.,0.,8.]:
		m.box(x,0.,1.05,.14,.14,2.70,GREEN)
		if near: rod(m,Vector3(x,2.9,0.),Vector3(x+.7,3.75,0.),.065,STEEL)
	m.box(0.,0.,3.73,19.,2.72,.19,GREEN)
	m.box(0.,0.,3.92,19.2,2.78,.09,STEEL)
	if near:
		for x:float in [-5.,4.]:
			m.box(x,0.,1.54,2.2,.55,.13,RUST)
			for dx:float in [-.8,.8]: m.box(x+dx,0.,1.05,.12,.42,.49,STEEL)
		m.box(12.,0.,1.05,.12,.12,2.1,STEEL)
		m.box(12.,0.,2.79,1.45,.15,.47,BLUE)

static func depot(m,near:bool):
	m.box(0.,0.,-.45,12.5,6.8,.76,CONCRETE)
	m.box(0.,0.,.31,12.,6.3,3.45,Color("a67e5b"))
	for side:float in [-1.,1.]:
		m.quad(Vector3(-6.45,3.76,side*3.55),Vector3(6.45,3.76,side*3.55),Vector3(6.45,5.02,0.),Vector3(-6.45,5.02,0.),GREEN)
	for x:float in [-6.,6.]:
		m.triangle(Vector3(x,3.76,-3.15),Vector3(x,3.76,3.15),Vector3(x,4.95,0.),OCHRE)
	for z:float in [-3.18,3.18]:
		for x:float in [-4.3,-2.1,2.1,4.3]:
			m.box(x,z,1.55,1.18,.10,1.30,BLUE)
			if near: m.box(x,z*1.018,1.47,1.35,.19,.10,LIGHT)
		m.box(0.,z, .32,1.14,.13,2.55,GREEN)
	if near:
		m.box(0.,3.8,.05,2.1,1.30,.22,CONCRETE)
		m.box(-4.,0.,4.0,.60,.60,1.48,RUST)

static func loading(m,near:bool):
	m.box(0.,0.,-.35,15.,5.4,1.52,CONCRETE)
	m.box(0.,0.,1.17,15.2,5.6,.14,LIGHT)
	m.box(0.,-2.65,1.31,14.8,.19,.025,OCHRE)
	for x:float in [-5.,0.,5.]:
		m.box(x,.8,1.31,2.4,2.0,.18,RUST)
		if near:
			for k in 4: m.box(x-.85+k*.56,.8,1.49,.43,1.87,.12,OCHRE)

# A diesel shunter with an offset cab, radiator grilles and side walkways.
static func shunter(m,near:bool):
	var body:=Color("527466")
	var stripe:=Color("d0b36a")
	m.box(0.,0.,.88,13.6,2.86,.38,STEEL)
	for x:float in [-4.3,4.3]:
		m.box(x,0.,.30,2.7,1.42,.54,DARK)
		if near:
			for dx:float in [-.86,.86]:
				for z:float in [-HALF_TRACK,HALF_TRACK]:
					drum_z(m,Vector3(x+dx,.47,z),.47,.23,DARK)
					drum_z(m,Vector3(x+dx,.47,z+signf(z)*.14),.20,.10,STEEL)
		else:
			m.box(x,0.,.0,2.55,2.*HALF_TRACK+.23,.68,DARK)
	for x:float in [-7.1,7.1]:
		m.box(x,0.,.88,.85,.37,.21,DARK)
	m.box(1.85,0.,1.26,7.1,1.91,1.84,body)
	m.box(1.85,0.,3.10,7.2,2.02,.22,STEEL)
	m.box(-4.85,0.,1.26,2.8,2.00,1.45,body)
	m.box(-2.45,0.,1.26,2.65,2.77,2.73,body)
	m.box(-2.45,0.,3.99,2.93,2.98,.19,STEEL)
	for z:float in [-1.40,1.40]:
		m.box(-2.45,z,2.86,2.17,.10,.84,Color("344b50"))
		m.box(0.,z,1.48,12.7,.10,.19,stripe)
		if near:
			for i in 12:
				m.box(-1.30+i*.52,z*.72,2.16,.12,.10,.77,DARK)
			for x:float in [-6.2,-4.,-.7,2.2,5.9]:
				rod(m,Vector3(x,1.26,z),Vector3(x,2.22,z),.043,LIGHT)
			rod(m,Vector3(-6.2,2.22,z),Vector3(5.9,2.22,z),.045,LIGHT)
	for x:float in [-6.28,6.28]:
		m.box(x,0.,1.27,.19,2.78,.35,stripe)
		m.box(x,0.,2.25,.23,.55,.40,LIGHT)
	m.box(1.3,0.,3.32,.57,.60,.58,DARK)
	if near:
		for x:float in [-3.80,-1.10]:
			m.box(x,0.,2.91,.10,2.30,.75,Color("344b50"))

static func cargo(m,near:bool):
	# Palletized freight beside the loading road.
	for x:float in [-1.4,1.4]:
		m.box(x,0.,-.12,2.45,2.25,.26,RUST)
		m.box(x,0.,.14,2.28,2.07,1.38,OCHRE if x<0. else BLUE)
		if near:
			for dx:float in [-.72,.72]:
				m.box(x+dx,0.,.14,.075,2.10,1.40,STEEL)
