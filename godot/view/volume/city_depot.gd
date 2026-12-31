extends RefCounted
## Neighborhood bus maintenance depot. X follows the frontage, +Z faces the street.
## The left service bay is open. Its entrance and parked bus are centered at X = -0.30.

const Damage=preload("res://view/volume/city_damage.gd")
const ENTRY_X := -0.30
const WALL := [Color("bdac89"),Color("a3b39d"),Color("ae6e52"),Color("d9c8a8"),Color("87a2aa"),
	Color("be886a"),Color("b6b4a8"),Color("934f40"),Color("a9bfaa"),Color("66829a")]
const ROOF := Color("566563")
const EDGE := Color("77827a")
const CONCRETE := Color("77776a")
const DARK := Color("343b3b")
const RUBBER := Color("292d2b")
const GLASS := Color("40565d")
const CREAM := Color("d6c799")
const RED := Color("a34e38")

static func build(m, _floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = WALL[f]
	var roof:Color = ROOF
	if state == 3:
		Damage.ruins(m,wall,f,near,5)
		return
	if state == 1:
		wall = wall.darkened(.18)
		roof = roof.darkened(.18)
	elif state == 2:
		wall = wall.darkened(.34)
		roof = roof.darkened(.36)

	# Floor and three perimeter walls leave a genuinely open service hall.
	m.box(0, 0, -.015, .98, .98, .05, CONCRETE)
	var eave := .83 if state != 2 else .68
	m.box(-.473, 0, .035, .047, .946, eave - .035, wall)
	m.box(.473, 0, .035, .047, .946, eave - .035, wall)
	m.box(0, -.462, .035, .91, .045, eave - .035, wall)
	# Front piers and the continuous lintel.
	for x:float in [-.45, -.15, .15, .45]:
		m.box(x, .456, .035, .048, .068, eave - .035, wall)
	m.box(0, .456, .665, .947, .068, eave - .665, wall)
	m.box(0, .493, .65, .944, .016, .024, CONCRETE)
	# Roller shutters in the other two bays, one partly raised.
	for bay in [1, 2]:
		var x:float = -.30 + .30 * bay
		var bottom := .05 if bay == 1 else .23
		var shutter:Color = EDGE if state == 0 else EDGE.darkened(.20)
		m.box(x, .456, bottom, .25, .022, .655 - bottom, shutter)
		if near:
			for slat in range(1, 8):
				var y := bottom + (.655 - bottom) * float(slat) / 8.
				_front(m, x, .469, y, .244, .006, DARK)
	# Garage bay rails and a visible beam above the bus.
	if near:
		for x:float in [-.425, -.175]:
			m.box(x, .468, .05, .012, .018, .60, DARK)
		m.box(ENTRY_X, .457, .603, .25, .029, .047, EDGE)
	_bus(m, state, near)

	# Three pitched maintenance roofs, each with a longitudinal ridge.
	for bay in 3:
		var x := -.30 + .30 * bay
		if state == 2 and bay == 2:
			m.box(x, -.30, eave, .28, .28, .015, roof)
			Damage.breach(m,Vector3(x,.035,.055),Vector2(.115,.31),wall,near,23,1.5)
			Damage.piece(m,Vector3(x,.035,-.11),Vector2(.12,.046),.37,.44,roof)
			continue
		_roof(m, x, eave, roof, wall, state, near)
	# Eaves and rainwater channels.
	for x:float in [-.456, -.15, .15, .456]:
		m.box(x, 0, eave - .012, .019, .985, .022, EDGE if state == 0 else DARK)
	if near:
		for x:float in [-.46, .46]:
			m.box(x, .489, .04, .010, .015, eave - .04, EDGE)
		# High side windows and concrete sill on both side walls.
		for side:float in [-1., 1.]:
			var n := Vector3(side, 0, 0)
			for i in 5:
				var u := -.36 + .18 * i
				var p := n * .498 + Vector3(0, .47, u)
				var dz := Vector3(0, 0, .063)
				var dy := Vector3.UP * .15
				if side > 0:
					m.quad(p - dz, p + dz, p + dz + dy, p - dz + dy, DARK if state else GLASS, 35 if state else m.WINDOW)
				else:
					m.quad(p + dz, p - dz, p - dz + dy, p + dz + dy, DARK if state else GLASS, 35 if state else m.WINDOW)
	# Small crossed spanner emblem on the lintel.
	_front(m, -.30, .504, .698, .095, .104, DARK)
	if state == 0:
		_stroke(m, -.30, .506, .748, CREAM)
	if state == 2:
		for i in 5:
			m.box(-.35 + i * .17, -.43, eave, .10, .04, .015 + .01 * (i % 3), DARK)

static func _front(m, x:float, z:float, y:float, w:float, h:float, c:Color, mat:=35):
	var a := Vector3(x - w * .5, y, z)
	var b := Vector3(x + w * .5, y, z)
	m.quad(b, a, a + Vector3.UP * h, b + Vector3.UP * h, c, mat)

static func _stroke(m, x:float, z:float, y:float, c:Color):
	var a := Vector3(x - .027, y - .026, z)
	var b := Vector3(x + .026, y + .027, z)
	var w := Vector3(.006, -.006, 0)
	m.quad(a + w, a - w, b - w, b + w, c)
	_front(m, x + .024, z, y + .018, .021, .014, c)
	_front(m, x - .022, z, y - .028, .017, .013, c)

static func _roof(m, x:float, e:float, roof:Color, wall:Color, state:int, near:bool):
	var peak := e + (.175 if state != 2 else .13)
	var a := Vector3(x - .15, e, -.49)
	var b := Vector3(x, peak, -.49)
	var c := Vector3(x + .15, e, -.49)
	var d := Vector3(0, 0, .98)
	m.quad(a, a + d, b + d, b, roof)
	m.quad(b, b + d, c + d, c, roof.lightened(.05))
	m.triangle(c + d, a + d, b + d, wall)
	m.triangle(a, c, b, wall)
	# Raised roof ventilator on each ridge.
	m.box(x, -.03, peak - .015, .035, .44, .034, EDGE)
	if near:
		m.box(x, -.03, peak + .019, .047, .46, .012, roof)

static func _bus(m, state:int, near:bool):
	# 10.5 m by 2.5 m bus, fully within the 25 by 17.5 m plot.
	var x := ENTRY_X
	var body:Color = CREAM if state == 0 else CREAM.darkened(.25)
	var stripe:Color = RED if state == 0 else RED.darkened(.25)
	m.box(x, .105, .10, .10, .60, .27, body)
	m.box(x, .105, .10, .102, .602, .105, stripe)
	m.box(x, .105, .085, .104, .607, .019, RUBBER)
	m.box(x, .105, .36, .102, .60, .035, body)
	# The windshield is split into two panes beneath a destination panel.
	for side:float in [-1., 1.]:
		_front(m, x + side * .023, .407, .216, .040, .116, DARK if state else GLASS, 35 if state else m.WINDOW)
	_front(m, x, .408, .337, .057, .019, RUBBER)
	_front(m, x, .408, .107, .097, .016, RUBBER)
	for side:float in [-1., 1.]:
		_front(m, x + side * .035, .409, .143, .017, .030, CREAM if state == 0 else CONCRETE)
	m.box(x, -.05, .394, .058, .15, .023, EDGE)
	if not near:
		return
	# Side glazing, rubber trim and wheel faces.
	for side:float in [-1., 1.]:
		var sx := x + side * .0515
		for i in 6:
			var z := -.15 + .096 * i
			var a := Vector3(sx, .217, z)
			var dz := Vector3(0, 0, .077)
			var dy := Vector3.UP * .113
			if side > 0:
				m.quad(a, a + dz, a + dz + dy, a + dy, DARK if state else GLASS, 35 if state else m.WINDOW)
			else:
				m.quad(a + dz, a, a + dy, a + dz + dy, DARK if state else GLASS, 35 if state else m.WINDOW)
		for z:float in [-.09, .30]:
			m.box(x + side * .05, z, .047, .012, .067, .061, RUBBER)
			m.box(x + side * .057, z, .064, .003, .035, .028, EDGE)
