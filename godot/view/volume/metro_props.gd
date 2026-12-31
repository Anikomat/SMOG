extends RefCounted
## Moscow transit entrances and cycle parking. Local coordinates are metres.

const STEEL:=Color("53686a")
const FRAME:=Color("354b4d")
const GLASS:=Color("66878a")
const STONE:=Color("aaa99a")
const DARK:=Color("29383b")
const RED:=Color("c43732")
const BLUE:=Color("256b9d")
const PALE:=Color("dedbc4")

static func build(m, kind:int):
	match kind:
		0: entrance(m)
		1: bus_pylon(m)
		2: cycles(m)
		3: advertisement(m)

static func entrance(m):
	# Stone cheeks surround the descending stair. Keep the centre open.
	for x:float in [-2.36,2.36]:
		m.box(x,-.08,0, .69,.27,8.35,STONE)
		m.box(x,.18,0, .43,.63,8.05,STONE)
		m.box(x,.79,0, .49,.09,8.1,STEEL,38)
	m.box(0,-.015,0,4.19,.045,8.18,DARK)
	# The stair rises to the street at +Z.
	for i in 12:
		var z:float=-3.72+i*.64
		var y:float=.035+i*.043
		m.box(0,.02,z,4.05,y,.64,STONE)
		m.box(0,y+.021,z+.276,4.02,.018,.07,STEEL,38)
	# Glazed sides and regular steel mullions.
	for x:float in [-2.36,2.36]:
		for i in 6:
			var z:float=-3.65+i*1.46
			m.box(x,.84,z,.095,2.48,.095,FRAME,38)
		for i in 5:
			var z:float=-2.92+i*1.46
			m.box(x,1.02,z,.035,2.08,1.35,GLASS,36)
		m.box(x,3.22,0,.14,.14,7.8,STEEL,38)
		m.box(x,1.01,0,.10,.065,7.8,STEEL,38)
	# A shallow folded metal roof with visible rafters.
	m.box(0,3.31,0,5.57,.18,8.45,FRAME,38)
	for i in 8:
		var x:float=-2.44+i*.70
		m.box(x,3.49,0,.70,.12+.10*(1.-absf(x)/2.8),8.40,STEEL,38)
	for z:float in [-3.7,-1.85,0.,1.85,3.7]:
		m.box(0,3.22,z,4.8,.085,.075,STEEL,38)
	# Red Moscow M, made from four flat strokes on a pale sign.
	m.box(0,3.54,3.86,1.52,1.20,.18,PALE)
	var sign_z:=3.964
	m.box(-.49,3.73,sign_z,.19,.83,.035,RED)
	m.box(.49,3.73,sign_z,.19,.83,.035,RED)
	m.face(Vector3(-.58,4.56,sign_z+.02),Vector3(-.37,4.56,sign_z+.02),
		Vector3(.06,4.01,sign_z+.02),Vector3(-.09,3.94,sign_z+.02),RED)
	m.face(Vector3(.58,4.56,sign_z+.025),Vector3(.37,4.56,sign_z+.025),
		Vector3(-.06,4.01,sign_z+.025),Vector3(.09,3.94,sign_z+.025),RED)
	# Handrails track the stair pitch.
	for x:float in [-1.91,1.91]:
		m.tube(Vector3(x,1.07,-3.65),Vector3(x,1.58,3.63),.038,.038,STEEL,6)
		for z:float in [-3.55,0.,3.55]:
			var y:float=.55*(z+3.65)/7.28
			m.tube(Vector3(x,y+.07,z),Vector3(x,1.07+y,z),.032,.032,STEEL,6)

static func bus_pylon(m):
	m.box(0,-.07,0,.72,.19,.58,STONE)
	m.tube(Vector3(0,.1,0),Vector3(0,2.78,0),.062,.052,STEEL,8)
	m.box(0,2.03,0,.79,.78,.17,BLUE)
	m.box(0,2.15,.096,.59,.55,.034,PALE)
	# Bus pictogram with windows and wheels.
	m.box(0,2.24,.12,.43,.37,.022,BLUE)
	m.box(0,2.43,.136,.32,.12,.014,PALE)
	for x:float in [-.14,.14]:
		m.box(x,2.27,.139,.069,.048,.015,PALE)
		m.box(x,2.18,.125,.064,.09,.03,BLUE)
	m.box(0,1.17,.02,.66,.76,.15,FRAME)
	m.box(0,1.22,.104,.55,.65,.027,PALE)
	m.box(0,1.77,.125,.49,.06,.016,BLUE)
	for i in 5:
		m.box(-.025,1.29+i*.09,.125,.42,.016,.015,STEEL)

static func advertisement(m):
	# Double-sided illuminated street advertising case.
	m.box(0,-.06,0,1.48,.20,.68,STONE)
	m.box(0,.14,0,.72,.40,.38,FRAME,38)
	m.box(0,.48,0,1.34,2.15,.25,FRAME,38)
	m.box(0,2.60,0,1.43,.10,.33,STEEL,38)
	for side:float in [-1.,1.]:
		var z:float=side*.133
		m.box(0,.60,z,1.13,1.89,.028,PALE,36)
		m.box(0,2.22,z+side*.018,1.06,.20,.018,BLUE,36)
		m.box(-.30,1.14,z+side*.018,.32,.95,.018,Color("ba6449"),36)
		m.box(.22,1.58,z+side*.018,.54,.49,.018,Color("629092"),36)
		for i in 4:
			m.box(.20,.77+i*.15,z+side*.02,.52,.045,.018,STEEL,36)
		m.box(-.30,.80,z+side*.02,.32,.14,.018,BLUE,36)

static func wheel(m,x:float,y:float,z:float):
	for i in 12:
		var a:=TAU*i/12.
		var b:=TAU*(i+1)/12.
		var p:=Vector3(cos(a),sin(a),0)
		var q:=Vector3(cos(b),sin(b),0)
		var c:=Vector3(x,y,z)
		m.face(c+p*.34,c+q*.34,c+q*.29,c+p*.29,DARK,38)
		if i%3==0:
			m.tube(c,c+p*.29,.011,.011,STEEL,4)
	m.tube(Vector3(x,y,z-.06),Vector3(x,y,z+.06),.047,.047,STEEL,6)

static func cycles(m):
	for z:float in [-.68,0.,.68]:
		# A U rack beside each bicycle.
		for x:float in [-.48,.48]:
			m.tube(Vector3(x,0,z-.22),Vector3(x,.79,z-.22),.035,.035,STEEL,6)
		m.tube(Vector3(-.48,.79,z-.22),Vector3(.48,.79,z-.22),.035,.035,STEEL,6)
		var col:Color=[RED,BLUE,Color("b29147")][int(round((z+.68)/.68))]
		wheel(m,-.67,.35,z)
		wheel(m,.67,.35,z)
		var rear:=Vector3(-.67,.35,z)
		var crank:=Vector3(-.04,.36,z)
		var seat:=Vector3(-.22,.88,z)
		var head:=Vector3(.40,.87,z)
		var front:=Vector3(.67,.35,z)
		for pair in [[rear,crank],[rear,seat],[seat,crank],[seat,head],[head,crank],[head,front]]:
			m.tube(pair[0],pair[1],.027,.027,col,5)
		m.tube(seat,Vector3(-.25,1.02,z),.022,.022,STEEL,5)
		m.box(-.27,1.00,z,.31,.065,.15,DARK)
		m.tube(head,Vector3(.37,1.08,z),.023,.023,STEEL,5)
		m.tube(Vector3(.37,1.08,z-.22),Vector3(.37,1.08,z+.22),.025,.025,STEEL,5)
