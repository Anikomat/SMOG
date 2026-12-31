extends RefCounted
## District superstore. The entrance and its covered forecourt face local +Z.
## Dimensions are in the unit box used by the city volume renderer.

const Damage=preload("res://view/volume/city_damage.gd")
const WALL:=[Color("c4b7a1"),Color("b8c5bd"),Color("b4bec6")]
const BRAND:=[Color("a74132"),Color("247468"),Color("315b83")]
const BAND:=[Color("e1c18b"),Color("d3c378"),Color("d7a351")]
const BASE:=Color("646962")
const ROOF:=Color("606965")
const METAL:=Color("87918a")
const DARK:=Color("303a3a")
const GLASS:=Color("395866")
const WHITE:=Color("e8d9b9")

static func build(m, _floors:int, finish:int, state:int, near:bool):
	var f:=posmod(finish-1,3)
	var wall:Color=WALL[f]
	var brand:Color=BRAND[f]
	var band:Color=BAND[f]
	if state==3:
		Damage.ruins(m,wall,f,near,16)
		return
	if state:
		wall=wall.darkened(.16 if state==1 else .34)
		brand=brand.darkened(.20 if state==1 else .39)
		band=band.darkened(.18 if state==1 else .38)
	m.box(0,0,-.012,.96,.94,.058,BASE)
	# Main hall sits behind the projecting storefront. In the breached version
	# the middle of the hall is open to the damaged roof.
	if state==2:
		m.box(-.32,-.015,.046,.27,.79,.635,wall)
		m.box(.32,-.015,.046,.27,.79,.61,wall)
		m.box(0,-.355,.046,.39,.11,.60,wall)
		Damage.breach(m,Vector3(0,.05,0),Vector2(.17,.26),wall,near,83)
	else:
		m.box(0,-.015,.046,.92,.79,.635,wall)
	# Plinth and a continuous high fascia identify the large single-storey hall.
	m.box(0,.408,.046,.92,.05,.07,BASE)
	m.box(0,.408,.565,.93,.058,.128,brand)
	m.box(0,.413,.564,.93,.06,.019,band)
	_front(m,brand,band,state,near)
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT]:
		_side(m,n,wall,brand,band,state,near)
	_loading(m,brand,state,near)
	_roof(m,wall,brand,state,near)

static func _front(m,brand:Color,band:Color,state:int,near:bool):
	var n:=Vector3.BACK
	# Deep retail glazing between projecting concrete and enamel piers.
	for side:float in [-1.,1.]:
		var count:=4 if near else 2
		var step:=.319/float(count)
		for i in count:
			var u:=side*(.128+(i+.5)*step)
			var broken:=state>0 and (state==2 or (i+int(side>0))%3==1)
			m.panel(n,.401,u-step*.43,u+step*.43,.117,.557,DARK)
			if not broken:
				m.panel(n,.403,u-step*.38,u+step*.38,.145,.535,GLASS,m.WINDOW)
				if near:
					m.panel(n,.405,u-step*.38,u+step*.38,.365,.38,METAL)
					m.panel(n,.405,u-step*.38,u+step*.38,.147,.18,brand)
			elif near and state==1:
				m.panel(n,.405,u-step*.38,u+step*.38,.49,.535,GLASS,m.WINDOW)
			if near:
				m.block(n,u-step*.49,.417,.115,.009,.042,.45,brand)
	# The glass entrance pavilion projects beyond the recessed shop windows.
	m.box(0,.435,.05,.244,.097,.043,BASE)
	m.box(-.118,.438,.09,.012,.085,.468,brand)
	m.box(.118,.438,.09,.012,.085,.468,brand)
	m.panel(n,.478,-.112,.112,.093,.55,DARK)
	for u:float in [-.078,-.026,.026,.078]:
		if state<2:
			m.panel(n,.480,u-.023,u+.023,.102,.526,GLASS,m.WINDOW)
			if near:
				m.panel(n,.482,u-.022,u+.022,.265,.278,METAL)
				m.panel(n,.482,u+.012,u+.015,.29,.36,WHITE)
	m.box(0,.441,.55,.25,.09,.035,brand)
	# Canopy spans the entrance and wraps the right hand corner.
	if state<2:
		m.box(.132,.445,.485,.65,.092,.033,brand)
		m.box(.132,.447,.518,.66,.094,.009,band)
		m.box(.458,.378,.485,.039,.18,.033,brand)
		if near:
			for x:float in [-.17,.06,.27,.45]:
				m.box(x,.477,.092,.007,.009,.394,METAL)
	# Signboard over the door. Glyphs are mounted on a contrasting backing.
	if state<2:
		m.box(0,.432,.69,.40,.035,.154,brand)
		m.panel(n,.451,-.193,.193,.703,.835,brand)
		_letters(m,.453)

static func _letters(m,dist:float):
	# МАРТ, drawn as straight, solid strokes in the facade plane.
	var glyphs:=[[[0,0,0,1],[0,1,.5,.43],[.5,.43,1,1],[1,1,1,0]],[[0,0,.5,1],[.5,1,1,0],[.22,.40,.78,.40]],[[0,0,0,1],[0,1,1,1],[1,1,1,.53],[1,.53,0,.53]],[[0,1,1,1],[.5,1,.5,0]]]
	for i in glyphs.size():
		for line:Array in glyphs[i]:
			var a:=Vector3(-.143+i*.073+line[0]*.052,.714+line[1]*.11,dist)
			var b:=Vector3(-.143+i*.073+line[2]*.052,.714+line[3]*.11,dist)
			var d:Vector3=(b-a).normalized().cross(Vector3.BACK)*.005
			m.quad(a-d,b-d,b+d,a+d,WHITE)

static func _side(m,n:Vector3,wall:Color,brand:Color,band:Color,state:int,near:bool):
	m.panel(n,.461,-.39,.39,.565,.683,brand)
	m.panel(n,.463,-.39,.39,.564,.583,band)
	var count:=7 if near else 4
	var step:=.74/float(count)
	for i in count:
		var u:=-.37+(i+.5)*step
		if state==2 and i in [1,2]: continue
		# Horizontal clerestory set high above the insulated wall panels.
		m.panel(n,.461,u-step*.42,u+step*.42,.40,.52,DARK)
		if not (state and i%3==1):
			m.panel(n,.463,u-step*.38,u+step*.38,.414,.508,GLASS,m.WINDOW)
		if near:
			m.block(n,u-step*.49,.462,.12,.009,.016,.43,wall.darkened(.08))
			m.panel(n,.464,u-step*.38,u+step*.38,.24,.248,BASE)

static func _loading(m,brand:Color,state:int,near:bool):
	var n:=Vector3.FORWARD
	for u:float in [-.30,-.10,.10,.30]:
		m.panel(n,.411,u-.082,u+.082,.07,.435,DARK)
		if state<2:
			m.panel(n,.413,u-.068,u+.068,.086,.408,METAL)
			if near:
				for j in 6:
					var y:=.12+j*.046
					m.panel(n,.415,u-.068,u+.068,y,y+.006,BASE)
		m.block(n,u,.427,.06,.15,.035,.035,BASE)
	m.panel(n,.412,-.44,.44,.49,.53,brand)

static func _roof(m,wall:Color,brand:Color,state:int,near:bool):
	if state==2:
		m.box(-.32,-.015,.681,.29,.84,.035,ROOF)
		m.box(.32,-.015,.661,.29,.84,.035,ROOF)
		m.box(0,-.355,.646,.37,.12,.03,ROOF)
	else:
		m.box(0,-.012,.681,.95,.85,.035,ROOF)
	# Raised perimeter kerbs and the north-light roof. The sloping glass
	# alternates with opaque metal slopes across the long axis.
	for z:float in [-.424,.404]:
		m.box(0,z,.715,.95,.015,.035,brand)
	for x:float in [-.468,.468]:
		m.box(x,-.01,.715,.015,.83,.035,brand)
	var count:=6
	var step:=.82/float(count)
	for i in count:
		if state==2 and i in [2,3]: continue
		var x0:float=-.41+i*step
		var x1:=x0+step
		var z0:=-.26
		var z1:=.26
		var lo:=.719
		var hi:=.868 if state<2 else .82
		m.quad(Vector3(x0,lo,z0),Vector3(x1,hi,z0),Vector3(x1,hi,z1),Vector3(x0,lo,z1),ROOF.lightened(.08))
		m.panel(Vector3.RIGHT,x1+.0005,-z1,-z0,lo,hi,GLASS,m.WINDOW)
		for z:float in [z0,z1]:
			m.triangle(Vector3(x0,lo,z),Vector3(x1,lo,z),Vector3(x1,hi,z),wall)
		if near:
			for j in 4:
				var z:float=z0+(j+1)*(z1-z0)/5.
				m.panel(Vector3.RIGHT,x1+.001,-z-.001,-z+.001,lo,hi,METAL)
	# Rear plant and front ventilation banks keep the roof legible at distance.
	for x:float in [-.34,-.12,.12,.34]:
		if state==2 and absf(x)<.2: continue
		_fan(m,x,-.345,near)
	if near and state<2:
		for x:float in [-.32,.32]:
			m.box(x,.333,.717,.10,.078,.055,METAL)
			m.box(x,.333,.772,.105,.083,.012,DARK)

static func _fan(m,x:float,z:float,near:bool):
	m.box(x,z,.717,.11,.093,.054,METAL)
	m.box(x,z,.771,.106,.088,.012,DARK)
	if near:
		# Eight-sided fan housing and a central hub.
		for j in 8:
			var a:=TAU*j/8.
			var b:=TAU*(j+1)/8.
			var p:=Vector3(x+cos(a)*.035,.786,z+sin(a)*.032)
			var q:=Vector3(x+cos(b)*.035,.786,z+sin(b)*.032)
			m.triangle(Vector3(x,.786,z),q,p,METAL)
		m.box(x,z,.787,.019,.019,.01,BASE)
