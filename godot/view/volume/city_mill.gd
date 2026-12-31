extends RefCounted
## Assembly shop with repeated north-light bays. The ridges run along X.
## The rail loading elevation faces local +Z.

const Damage=preload("res://view/volume/city_damage.gd")
const BRICK := [Color("a46047"), Color("98563e"), Color("ad7052"), Color("905340"), Color("b47958"),
	Color("a59a80"), Color("b0a38a"), Color("969480"), Color("b4a489"), Color("9b927f")]
const ROOF := [Color("63716e"), Color("626b70"), Color("70695d"), Color("586964"), Color("687478"),
	Color("627278"), Color("72736a"), Color("606e72"), Color("727065"), Color("63706b")]
const BASE := Color("68655a")
const CAP := Color("a59a82")
const STEEL := Color("505956")
const DARK := Color("343936")
const WINDOW := Color("50636a")
const LIGHT := Color("a0b3b3")
const DOOR := Color("596963")

static func build(m, _floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var brick:Color = BRICK[f]
	var roof:Color = ROOF[f]
	if state == 3:
		Damage.ruins(m,brick,f,near,4)
		return

	var wall_h := .775
	if state == 1:
		brick = brick.darkened(.16)
		roof = roof.darkened(.15)
	elif state == 2:
		wall_h = .55
		brick = brick.darkened(.34)
		roof = roof.darkened(.32)
	m.box(0, 0, 0, .984, .946, .06, BASE)
	m.box(0, 0, .06, .968, .930, wall_h - .06, brick)
	for n:Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		_facade(m, n, wall_h, brick, state, near)

	if state == 2:
		# Exposed floor and surviving end sections of the north-light roof.
		m.box(0, 0, wall_h, .966, .928, .012, DARK)
		Damage.breach(m,Vector3(.05,wall_h+.012,.01),Vector2(.293,.328),brick,near,42)
		_saw(m, -.49, -.13, wall_h + .015, roof, 0, 2, near, state)
		_saw(m, .20, .49, wall_h + .015, roof, 2, 4, near, state)
		for i in 5:
			var x := -.40 + float(i) * .20
			m.box(x, -.454, wall_h, .12, .032, .025 + .018 * (i % 3), brick)
		return
	m.box(0, 0, wall_h, .990, .954, .017, CAP.darkened(.20))
	_saw(m, -.50, .50, wall_h + .017, roof, 0, 4, near, state)
	if near:
		# Low ventilation housings sit on the opaque roof slopes.
		for x:float in [-.32, .02, .32]:
			var z := -.39
			m.box(x, z, wall_h + .077, .047, .054, .035, STEEL)
			m.box(x, z, wall_h + .112, .060, .067, .009, roof.lightened(.12))

static func _saw(m, x0:float, x1:float, base:float, roof:Color, first:int, end:int, near:bool, state:int):
	var pitch := .24
	for j in range(first, end):
		var z0 := -.48 + float(j) * pitch
		var z1 := z0 + pitch
		var ridge := z1 - .039
		var peak := base + .205
		var a := Vector3(x0, base, z0)
		var b := Vector3(x1, base, z0)
		var c := Vector3(x1, peak, ridge)
		var d := Vector3(x0, peak, ridge)
		var e := Vector3(x0, base, z1)
		var f := Vector3(x1, base, z1)
		m.quad(a, b, c, d, roof)
		# Pale glazed northlight, with a steep pitch visible from above.
		m.quad(d, c, f, e, LIGHT if j % 2 == 0 else LIGHT.darkened(.08))
		m.triangle(a, d, e, roof.darkened(.18))
		m.triangle(b, f, c, roof.darkened(.18))
		if state == 1 and j == 2:
			var left := lerpf(x0, x1, .56)
			var right := lerpf(x0, x1, .76)
			var lift := Vector3(0, .002, .002)
			m.quad(Vector3(left, peak, ridge) + lift, Vector3(right, peak, ridge) + lift,
				Vector3(right, base, z1) + lift, Vector3(left, base, z1) + lift, DARK)
		if not near: continue
		# Glazing bars follow the inclined face; a ridge cap catches the light.
		var lift := Vector3(0, .0015, .0015)
		for k in range(1, 9):
			var x := lerpf(x0, x1, float(k) / 9.)
			var l := Vector3(x - .002, peak, ridge) + lift
			var r := Vector3(x + .002, peak, ridge) + lift
			var lo := Vector3(x - .002, base, z1) + lift
			var ro := Vector3(x + .002, base, z1) + lift
			m.quad(l, r, ro, lo, STEEL)
		m.quad(d + lift, c + lift, c + lift + Vector3(0, -.007, .0013), d + lift + Vector3(0, -.007, .0013), STEEL)
		# Gutter along the valley.
		m.quad(Vector3(x0, base + .002, z1 - .008), Vector3(x1, base + .002, z1 - .008),
			Vector3(x1, base + .002, z1), Vector3(x0, base + .002, z1), STEEL)

static func _facade(m, n:Vector3, h:float, brick:Color, state:int, near:bool):
	var long_side := absf(n.z) > .5
	var dist := .466 if long_side else .485
	var axis := n.cross(Vector3.UP)
	var count := 7 if long_side else 4
	var span := (.93 if long_side else .88) / float(count)
	var origin := n * dist
	for i in count:
		var u := (-.5 * float(count) + float(i) + .5) * span
		var damaged := state > 0 and ((i + int(n.x > 0)) % 4 == 1)
		# Two large rail-side loading doors occupy the lower part of the wall.
		var door := n.z > .5 and i in [1, 5]
		if door:
			m.panel(n, dist + .001, u - span * .39, u + span * .39, .065, h * .72, DARK)
			m.panel(n, dist + .002, u - span * .34, u + span * .34, .069, h * .69, DOOR if not damaged else DARK)
			if near:
				for k in range(1, 5):
					var y := .07 + float(k) * (h * .60 / 5.)
					m.panel(n, dist + .003, u - span * .33, u + span * .33, y, y + .006, STEEL)
				m.block(n, u, dist + .012, h * .72, span * .87, .033, .021, CAP)
		else:
			if near:
				m.panel(n, dist + .001, u - span * .36, u + span * .36, h * .28, h * .67, DARK)
			m.panel(n, dist + .002, u - span * .32, u + span * .32, h * .30, h * .64, DARK if damaged else WINDOW, m.WINDOW)
			if near and not damaged:
				m.panel(n, dist + .003, u - span * .32, u + span * .32, h * .46, h * .47, STEEL)
				m.panel(n, dist + .003, u - span * .015, u + span * .015, h * .30, h * .64, STEEL)
			if near:
				m.block(n, u, dist + .006, h * .28, span * .78, .020, .012, CAP)
		# Clerestory row above the loading openings.
		m.panel(n, dist + .001, u - span * .35, u + span * .35, h * .76, h * .92, DARK if damaged else WINDOW, m.WINDOW)
		if near and not damaged:
			m.panel(n, dist + .003, u - span * .012, u + span * .012, h * .76, h * .92, STEEL)
	# Brick piers articulate the otherwise continuous workshop wall.
	for i in range(count + 1):
		var u := (-.5 * float(count) + float(i)) * span
		if near:
			m.block(n, u, dist, .062, span * .13, .022, h - .062, brick.lightened(.07))
		else:
			m.panel(n, dist + .004, u - span * .065, u + span * .065, .062, h, brick.lightened(.07))
	if n.z > .5:
		# Personnel entrance between the loading doors.
		m.panel(n, dist + .004, -.033, .033, .061, h * .265, DARK)
		m.panel(n, dist + .005, -.025, .025, .065, h * .252, DOOR)
		if near:
			m.block(n, 0, dist + .023, h * .265, .092, .063, .012, STEEL)
