extends RefCounted
## Industrial yard furniture, in metres. Local +Z faces the service road.
const WOOD:=Color("866b49")
const EDGE:=Color("a2875c")
const STEEL:=Color("687772")
const DARK:=Color("36413e")
const RUST:=Color("875b42")
const BLUE:=Color("496b77")
const GREEN:=Color("65775c")
const CONCRETE:=Color("85877a")

static func build(m,kind:int):
	match kind:
		0: pallets(m)
		1: pipes(m)
		2: reels(m)
		3: skip(m)
		4: tank(m)
		5: cabinets(m)

static func pallets(m):
	# Timber skids with bundled stock, straps and visible fork openings.
	for x:float in [-.85,0.,.85]:
		for z:float in [-.53,.53]:
			m.box(x,0,z,.16,.14,.22,WOOD)
	for i in 5:
		m.box(0,.14,-.60+i*.30,2.15,.07,.21,EDGE)
	m.box(0,.21,0,1.98,.68,1.28,WOOD)
	m.box(0,.89,0,1.98,.045,1.28,EDGE)
	for x:float in [-.62,.62]:
		m.box(x,.21,0,.055,.735,1.30,DARK)

static func pipes(m):
	# Low stock rack with three lengths of bundled pipe.
	for x:float in [-1.72,1.72]:
		m.box(x,0,0,.17,.18,1.85,CONCRETE)
		m.box(x,.18,-.73,.12,.88,.12,STEEL)
		m.box(x,.18,.73,.12,.88,.12,STEEL)
		m.box(x,.34,0,.14,.12,1.55,STEEL)
	for z:float in [-.43,0.,.43]:
		m.tube(Vector3(-2.12,.67,z),Vector3(2.12,.67,z),.18,.18,STEEL,6)
	m.tube(Vector3(-2.12,1.00,-.22),Vector3(2.12,1.00,-.22),.17,.17,RUST,6)

static func reels(m):
	# Two cable drums standing on their flanges.
	for x:float in [-.73,.73]:
		var a:=Vector3(x-.32,.66,0)
		var b:=Vector3(x+.32,.66,0)
		m.tube(a,b,.41,.41,DARK,8)
		m.tube(a-Vector3.RIGHT*.09,a,.64,.64,WOOD,8)
		m.tube(b,b+Vector3.RIGHT*.09,.64,.64,WOOD,8)
		m.tube(a-Vector3.RIGHT*.12,a-Vector3.RIGHT*.09,.13,.13,STEEL,6)
		m.tube(b+Vector3.RIGHT*.09,b+Vector3.RIGHT*.12,.13,.13,STEEL,6)

static func skip(m):
	# Open sheet-metal waste container, with a sloping rim and stiffeners.
	m.box(0,.10,0,2.75,.16,1.44,DARK)
	for z:float in [-.72,.72]:
		m.box(0,.26,z,2.78,.92,.085,GREEN)
		m.box(0,1.16,z,2.9,.10,.13,STEEL)
		for x:float in [-1.03,0.,1.03]:
			m.box(x,.27,z*1.07,.10,.85,.07,STEEL)
	for x:float in [-1.36,1.36]:
		m.box(x,.26,0,.09,.92,1.44,GREEN)
		m.box(x,1.16,0,.14,.10,1.48,STEEL)
	for x:float in [-1.03,1.03]:
		m.box(x,0,0,.24,.11,1.40,RUST)

static func tank(m):
	# Horizontal utility tank on concrete saddles.
	for x:float in [-1.24,1.24]:
		m.box(x,0,0,.48,.48,1.90,CONCRETE)
	m.tube(Vector3(-1.95,1.33,0),Vector3(1.95,1.33,0),.94,.94,BLUE,10)
	m.tube(Vector3(-2.18,1.33,0),Vector3(-1.95,1.33,0),.72,.94,BLUE,10)
	m.tube(Vector3(1.95,1.33,0),Vector3(2.18,1.33,0),.94,.72,BLUE,10)
	for x:float in [-1.20,1.20]:
		m.tube(Vector3(x-.045,1.33,0),Vector3(x+.045,1.33,0),.97,.97,STEEL,10)
	m.tube(Vector3(0,2.20,0),Vector3(0,2.48,0),.20,.20,STEEL,6)

static func cabinets(m):
	m.box(0,0,0,2.45,.16,1.12,CONCRETE)
	for x:float in [-.58,.58]:
		m.box(x,.16,0,1.05,1.43,.83,GREEN)
		m.box(x,1.59,0,1.13,.10,.93,STEEL)
		m.box(x,.30,.424,.88,1.18,.035,STEEL)
		m.box(x+.29,.79,.46,.07,.21,.07,DARK)
		for y:float in [.41,.52,.63]:
			m.box(x-.05,y,.45,.62,.035,.03,DARK)
