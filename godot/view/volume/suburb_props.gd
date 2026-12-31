extends RefCounted
## Estate furniture in metres. Local +Z faces the street.
const CONCRETE:=Color("85877b")
const STEEL:=Color("697a73")
const DARK:=Color("394540")
const GREEN:=Color("637b54")
const BLUE:=Color("4d7181")
const WOOD:=Color("977449")
const PALE:=Color("b6b19a")
const RUST:=Color("925a43")

static func build(m,kind:int):
	match kind:
		0: garage(m)
		1: drying_rack(m)
		2: chess_table(m)
		3: recycling(m)
		4: exercise(m)
		5: cold_frame(m)

static func garage(m):
	# Prefabricated metal garage with a ridged pitched roof and folding door.
	m.box(0,-.08,0,3.9,.20,5.6,CONCRETE)
	m.box(0,.12,0,3.65,2.12,5.32,GREEN)
	for x:float in [-1.78,1.78]:
		for j in 10:
			m.box(x,.18,-2.4+j*.52,.09,1.98,.07,STEEL)
	for side:float in [-1.,1.]:
		m.face(Vector3(0,2.64,-2.78),Vector3(side*1.98,2.26,-2.78),
			Vector3(side*1.98,2.26,2.78),Vector3(0,2.64,2.78),STEEL)
		m.box(side*1.95,2.20,0,.11,.12,5.6,DARK)
		m.face(Vector3(0,2.24,side*2.66),Vector3(0,2.62,side*2.66),
			Vector3(1.82,2.24,side*2.66),Vector3(1.82,2.24,side*2.66),GREEN)
		m.face(Vector3(0,2.24,side*2.66),Vector3(0,2.62,side*2.66),
			Vector3(-1.82,2.24,side*2.66),Vector3(-1.82,2.24,side*2.66),GREEN)
	m.box(0,.16,2.68,3.40,1.99,.08,DARK)
	for x:float in [-.82,.82]:
		m.box(x,.23,2.735,1.58,1.85,.06,STEEL)
		for j in 5: m.box(x,.43+j*.32,2.78,1.45,.045,.055,GREEN)
	m.box(.15,1.04,2.83,.18,.05,.06,DARK)

static func drying_rack(m):
	for x:float in [-1.55,1.55]:
		m.box(x,-.05,0,.40,.15,.46,CONCRETE)
		m.tube(Vector3(x,.08,0),Vector3(x,1.95,0),.058,.048,STEEL,6)
		m.tube(Vector3(x,1.95,-.83),Vector3(x,1.95,.83),.045,.045,GREEN,6)
	for z:float in [-.72,0.,.72]:
		m.tube(Vector3(-1.55,1.95,z),Vector3(1.55,1.95,z),.018,.018,DARK,5)

static func chess_table(m):
	m.box(0,-.05,0,1.05,.12,1.05,CONCRETE)
	m.box(0,.07,0,.35,.70,.35,CONCRETE)
	m.box(0,.77,0,1.05,.12,1.05,PALE)
	for x in 8:
		for z in 8:
			if (x+z)%2==0: m.box(-.385+x*.11,.893,-.385+z*.11,.11,.012,.11,DARK)
	for x:float in [-1.,1.]:
		m.box(x,-.04,0,.31,.48,.38,CONCRETE)
		m.box(x,.44,0,.42,.10,.87,WOOD)

static func recycling(m):
	m.box(0,-.05,0,2.65,.14,1.22,CONCRETE)
	for i in 3:
		var x:=-.86+i*.86
		var col:Color=[GREEN,BLUE,RUST][i]
		m.box(x,.10,0,.68,.94,.83,col)
		m.box(x,1.04,0,.76,.13,.91,DARK)
		m.box(x,.76,.423,.38,.12,.024,DARK)
		m.box(x,.43,.435,.27,.22,.025,PALE)
		for z:float in [-.31,.31]:
			m.box(x,.07,z,.49,.06,.09,DARK)

static func exercise(m):
	# Three heights of horizontal bars, with diagonal braces.
	for x:float in [-1.35,0.,1.35]:
		var h:=1.65+(x+1.35)*.22
		m.box(x,-.06,0,.38,.15,.38,CONCRETE)
		m.tube(Vector3(x,.08,0),Vector3(x,h,0),.064,.055,GREEN,7)
		m.tube(Vector3(x,.1,-.48),Vector3(x,.85,0),.037,.037,STEEL,6)
	m.tube(Vector3(-1.35,1.65,0),Vector3(0,1.95,0),.045,.045,STEEL,7)
	m.tube(Vector3(0,1.95,0),Vector3(1.35,2.24,0),.045,.045,STEEL,7)

static func cold_frame(m):
	# Low communal garden frame, with glazed sloping lids and timber edging.
	m.box(0,-.05,0,2.65,.14,1.60,CONCRETE)
	m.box(0,.09,0,2.48,.13,1.41,RUST)
	for z:float in [-.72,.72]:
		m.box(0,.20,z,2.54,.31 if z<0 else .19,.09,WOOD)
	for x:float in [-1.24,1.24]:
		m.box(x,.20,0,.09,.27,1.44,WOOD)
	for i in 3:
		var x:=-1.22+i*.815
		m.face(Vector3(x,.53,-.73),Vector3(x+.80,.53,-.73),
			Vector3(x+.80,.40,.73),Vector3(x,.40,.73),BLUE)
		m.tube(Vector3(x,.54,-.73),Vector3(x,.41,.73),.032,.032,PALE,5)
	m.tube(Vector3(1.22,.54,-.73),Vector3(1.22,.41,.73),.032,.032,PALE,5)
