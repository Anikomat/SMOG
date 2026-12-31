extends RefCounted
## Moscow street kiosks. Metres, pavement at y = 0, customer at +Z.

const FRAME:=Color("496762")
const EDGE:=Color("769087")
const DARK:=Color("303d3d")
const METAL:=Color("87938d")
const CREAM:=Color("e0d1a4")
const RED:=Color("ae4837")
const GOLD:=Color("c39442")
const GLASS:=Color("405e63")
const INK:=Color("30434a")
const GLYPHS:={
	"П":["11111","10001","10001","10001","10001","10001","10001"],
	"Р":["11110","10001","10001","11110","10000","10000","10000"],
	"Е":["11111","10000","10000","11110","10000","10000","11111"],
	"С":["01111","10000","10000","10000","10000","10000","01111"],
	"К":["10001","10010","10100","11000","10100","10010","10001"],
	"В":["11110","10001","10001","11110","10001","10001","11110"],
	"А":["01110","10001","10001","11111","10001","10001","10001"]
}

static func _sign(m, label:String, x:float, y:float, z:float, pixel:float, color:Color):
	var left:=x-(label.length()*6-1)*pixel*.5
	for c in label.length():
		var glyph:Array=GLYPHS[label[c]]
		for row in 7:
			for col in 5:
				if glyph[row][col]!="1": continue
				var a:=left+(c*6+col)*pixel
				var b:=y+(6-row)*pixel
				m.face(Vector3(a,b,z),Vector3(a+pixel,b,z),Vector3(a+pixel,b+pixel,z),Vector3(a,b+pixel,z),color)

static func build(m, cart:bool):
	if cart:
		_kvass(m)
		return
	# Folded sheet-metal enclosure and raised sill.
	m.box(0,-.025,-.17,2.56,.16,1.66,DARK)
	m.box(0,.12,-.17,2.48,.91,1.56,FRAME)
	m.box(0,.23,.621,2.42,.055,.035,EDGE)
	for x:float in [-1.23,1.23]:
		m.box(x,1.00,-.17,.075,1.72,1.56,FRAME)
		for j in 6:
			m.box(x*1.035,.30,-.82+j*.25,.025,.60,.032,EDGE)
	m.box(0,1.00,-.91,2.44,1.73,.09,FRAME)
	m.box(0,2.47,-.16,2.56,.27,1.65,FRAME)
	m.box(0,2.74,-.16,2.68,.095,1.76,DARK)
	m.box(0,2.83,-.16,2.61,.05,1.71,METAL)
	# Front fascia and shutter housing.
	m.box(0,2.48,.67,2.47,.27,.09,RED)
	_sign(m,"ПРЕССА",0,2.515,.722,.027,CREAM)
	m.box(0,2.34,.66,2.49,.12,.19,EDGE)
	# Cash window with dark recessed glass, ticket slot and projecting shelf.
	m.box(.64,1.06,.615,1.10,1.26,.035,DARK)
	m.box(.64,1.29,.64,.94,.92,.025,GLASS,36)
	for x:float in [.10,1.17]: m.box(x,1.03,.68,.055,1.31,.08,EDGE)
	m.box(.64,2.27,.68,1.10,.055,.08,EDGE)
	m.box(.64,1.28,.68,1.10,.045,.08,EDGE)
	m.box(.64,1.10,.78,1.15,.065,.37,METAL,38)
	m.box(.64,1.17,.705,.32,.025,.026,DARK)
	m.box(.95,1.36,.668,.22,.20,.02,CREAM)
	for j in 3: m.box(.95,1.40+j*.038,.683,.15,.012,.015,INK)
	# Magazine racks with individually coloured illustrated covers.
	m.box(-.61,1.04,.626,1.14,1.28,.055,DARK)
	var covers:=[RED,GOLD,Color("638b9b"),Color("8c755c"),Color("70946c"),Color("a96559")]
	for row in 2:
		for col in 3:
			var x:=-1.00+col*.38
			var y:=1.14+row*.56
			var tone:Color=covers[row*3+col]
			m.box(x,y,.683,.32,.48,.035,tone)
			m.box(x,y+.385,.706,.27,.043,.018,CREAM)
			m.disc(x,y+.24,.707,.087,CREAM if col==1 else EDGE)
			m.box(x,y+.055,.71,.22,.022,.016,CREAM)
		m.box(-.61,1.13+row*.56,.738,1.15,.038,.09,METAL)
	# Shutter slats on the service side and rear.
	for j in 13:
		m.box(0,.40+j*.15,-.967,2.34,.029,.035,EDGE)
	for j in 9:
		m.box(-1.282,1.05+j*.14,-.17,.025,.032,1.38,EDGE)
	# Alternating fabric strips, sloped toward the pavement.
	for i in 12:
		var x0:=-1.52+i*(3.04/12.)
		var x1:=x0+3.04/12.
		var tone:=RED if i%2==0 else CREAM
		m.face(Vector3(x0,2.48,.66),Vector3(x1,2.48,.66),Vector3(x1,2.26,1.12),Vector3(x0,2.26,1.12),tone)
		m.face(Vector3(x0,2.10,1.12),Vector3(x1,2.10,1.12),Vector3(x1,2.26,1.12),Vector3(x0,2.26,1.12),tone)
	for x:float in [-1.39,1.39]:
		m.tube(Vector3(x,1.99,.59),Vector3(x,2.24,1.10),.018,.018,METAL,6)

static func _kvass(m):
	# Two wheeled insulated tank cart, with drawbar and dispensing counter.
	m.box(0,.39,-.10,1.77,.12,1.02,FRAME)
	m.tube(Vector3(-.99,.29,-.14),Vector3(.99,.29,-.14),.052,.052,METAL)
	for x:float in [-.91,.91]:
		m.tube(Vector3(x-.065,.29,-.14),Vector3(x+.065,.29,-.14),.28,.28,DARK,12)
		m.tube(Vector3(x-.073,.29,-.14),Vector3(x+.073,.29,-.14),.14,.14,METAL,10)
	for x:float in [-.63,.63]:
		m.tube(Vector3(x,.43,.27),Vector3(x,.045,.33),.035,.035,FRAME,6)
		m.tube(Vector3(x,.46,-.54),Vector3(x*.55,.46,-.98),.033,.033,METAL,6)
	m.tube(Vector3(-.35,.46,-.98),Vector3(.35,.46,-.98),.04,.04,DARK,8)
	# Horizontal barrel, rolled end seams and support cradles.
	m.tube(Vector3(-.77,1.12,-.10),Vector3(.77,1.12,-.10),.56,.56,GOLD,16)
	for x:float in [-.72,.68]:
		m.tube(Vector3(x,1.12,-.10),Vector3(x+.045,1.12,-.10),.575,.575,RED,16)
		m.box(x,.49,-.10,.13,.26,.75,FRAME)
	m.box(0,.92,.405,1.12,.42,.10,RED)
	_sign(m,"КВАС",0,.98,.46,.026,CREAM)
	m.tube(Vector3(0,1.63,-.10),Vector3(0,1.73,-.10),.17,.17,METAL,12)
	m.tube(Vector3(.58,.88,.42),Vector3(.58,.88,.65),.045,.045,GOLD,8)
	m.tube(Vector3(.58,.88,.65),Vector3(.58,.75,.65),.04,.035,GOLD,8)
	m.tube(Vector3(.58,.89,.58),Vector3(.58,1.04,.58),.026,.026,METAL,6)
	m.box(.58,1.01,.58,.19,.045,.045,RED)
	m.box(.52,.56,.60,.46,.045,.35,METAL)
	# Small fabric sunshade and its signpost.
	m.tube(Vector3(-.73,.50,-.49),Vector3(-.73,2.40,-.49),.035,.035,FRAME,6)
	m.tube(Vector3(.73,.50,-.49),Vector3(.73,2.40,-.49),.035,.035,FRAME,6)
	for i in 8:
		var x:=-1.0+(i+.5)*.25
		m.box(x,2.36,-.02,.25,.065,1.42,CREAM if i%2 else RED)
		m.box(x,2.22,.69,.25,.15,.035,CREAM if i%2 else RED)
