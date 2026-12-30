extends RefCounted
## A straight, multi-section P-44 / P-44T inspired residential slab.
## Coordinates are normalized to the district footprint. X is the long axis.

const WALL := [
	Color("c9c9b9"), Color("c7b89d"), Color("c2c4af"), Color("bfc8c6"), Color("c8b6a2"),
	Color("d1c2a8"), Color("c6b7a1"), Color("c9bba7"), Color("bfc7b5"), Color("c5c4b7")
]
const FIELD := [
	Color("829da8"), Color("a48669"), Color("83917c"), Color("8099a3"), Color("a88c72"),
	Color("a76550"), Color("a45d49"), Color("9b6957"), Color("92765e"), Color("a26752")
]
const ROOF := [
	Color("677678"), Color("68675b"), Color("627064"), Color("626f76"), Color("70665c"),
	Color("526b65"), Color("546962"), Color("626b60"), Color("596d65"), Color("536962")
]
const GLASS := Color("344753")
const DARK := Color("383839")
const BASE := Color("747770")
const JOINT := Color("96998e")
const SILL := Color("d1cbbb")


static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = WALL[f]
	var field:Color = FIELD[f]
	var roof:Color = ROOF[f]
	if state == 3:
		m.box(0, 0, -.015, .94, .86, .039, DARK)
		# A sparse, low pile retains the footprint of the destroyed slab.
		var count := 18 if near else 8
		for i in count:
			var x := (float(i % 6) - 2.5) * .145
			var z := (float(i / 6) - (1. if near else .5)) * .24
			m.box(x, z, .024, .12, .17, .018 + .012 * (i % 4), field.darkened(.34 + .06 * (i % 4)))
		return

	var h := .92
	var rows := maxi(2, floors)
	if state == 2:
		h = .62
		rows = maxi(2, roundi(float(rows) * .65))
		wall = wall.darkened(.34)
		field = field.darkened(.34)
	elif state == 1:
		wall = wall.darkened(.18)
		field = field.darkened(.20)

	# The foundation and the wall meet at .043, with a shallow plinth reveal.
	m.box(0, 0, -.015, .965, .89, .058, BASE)
	m.box(0, 0, .043, .96, .88, h - .043, wall)
	for n:Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		_facade(m, n, h, rows, f, state, near, wall, field)

	if state < 2:
		_roof(m, h, f, state, near, wall, roof)
	else:
		# Broken parapet and exposed roofing, kept under the original roof height.
		m.box(0, 0, h, .954, .874, .012, DARK)
		for i in 5:
			var x := -.37 + i * .185
			m.box(x, -.425, h + .012, .15, .025, .025 + .012 * (i % 3), wall)
			m.box(x, .19, h + .012, .13, .18, .014 + .008 * ((i + 1) % 3), BASE)


static func _facade(m, n:Vector3, h:float, rows:int, f:int, state:int, near:bool, wall:Color, field:Color):
	var long_side := absf(n.z) > .5
	var axis := n.cross(Vector3.UP)
	var extent := .46 if long_side else .42
	var plane := n * (.44 if long_side else .48)
	var cols := 12 if long_side else 4
	var step := (h - .043) / float(rows)
	var up := Vector3.UP
	var accent:Color = field
	# Broad vertical painted panels alternate with pale balcony stacks.
	# They sit just in front of the wall and behind the window planes.
	if long_side:
		for section in 3:
			var center := -.30 + section * .30
			var p := plane + n * .001 + axis * center + up * .043
			var w := axis * .094
			var v := up * (h - .043)
			m.quad(p - w, p + w, p + w + v, p - w + v, accent)
	else:
		var p := plane + n * .001 + up * .043
		var w := axis * .12
		var v := up * (h - .043)
		m.quad(p - w, p + w, p + w + v, p - w + v, accent)

	for row in rows:
		var y := .043 + (row + .24) * step
		var origin := plane + n * .004 + up * y
		var top := up * (step * .53)
		if not near:
			# At overview scale the repeated glazing reads as horizontal bands.
			var band:Color = GLASS.lerp(wall, .35)
			if state > 0 and row > rows * .56:
				band = band.darkened(.36)
			var w := axis * extent
			m.quad(origin - w, origin + w, origin + w + top, origin - w + top, band)
			continue
		for col in cols:
			var t := (float(col) + .5) / float(cols)
			var at := origin + axis * ((t * 2. - 1.) * extent)
			if long_side and row == 0 and col % 4 in [1, 2]:
				continue
			var broken := state > 0 and ((col * 11 + row * 7 + f) % 13 < state or (row > rows * .60 and col < cols * .30))
			var pane:Color = DARK if broken else GLASS.lightened(.012 * ((col * 7 + row * 3 + f) % 9))
			if not broken and (col * 13 + row * 17 + f * 3) % 31 == 0:
				pane = Color("b4a077")
			var half := axis * (extent / float(cols) * .66)
			m.quad(at - half, at + half, at + half + top, at - half + top, pane, m.WINDOW)
			if broken:
				continue
			# A thin sill below each opening.
			var sill := at + n * .001 - up * (step * .065)
			m.quad(sill - half, sill + half, sill + half + up * (step * .065), sill - half + up * (step * .065), SILL)
			if long_side and col % 4 == 1:
				# Projecting loggia parapet, with a visible slab and two returns.
				# All projections remain within the normalized footprint.
				var a := at - half * 1.25 - up * (step * .10)
				var b := at + half * 1.25 - up * (step * .10)
				var delta := n * .042
				var af := a + delta
				var bf := b + delta
				var lip := up * (step * .23)
				m.quad(a, b, bf, af, BASE)
				m.quad(af, bf, bf + lip, af + lip, wall)
				m.quad(a, af, af + lip, a + lip, wall)
				m.quad(bf, b, b + lip, bf + lip, wall)
	if long_side:
		_entrances(m, n, axis, step, state, near, wall)


static func _entrances(m, n:Vector3, axis:Vector3, step:float, state:int, near:bool, wall:Color):
	for center:float in [-.30, 0., .30]:
		# Place the door in front of the plinth and leave the first-floor
		# windows clear of the entrance bay.
		var at := n * .448 + axis * center + Vector3.UP * .020
		var w := axis * .023
		var v := Vector3.UP * (.023 + .76 * step)
		m.quad(at - w, at + w, at + w + v, at - w + v, DARK)
		var x := (axis * center).x
		var side := n.z
		var canopy_y := .043 + .81 * step
		m.box(x, side * .470, canopy_y, .070, .060, .010, wall if not state else BASE)
		if near:
			var seam := at + n * .001
			var thin := axis * .0015
			m.quad(seam - thin, seam + thin, seam + thin + v, seam - thin + v, BASE)
			m.box(x, side * .468, -.010, .072, .064, .020, BASE)
			m.box(x, side * .462, .010, .062, .052, .010, BASE)
			for dx:float in [-.027, .027]:
				m.box(x + dx, side * .490, .010, .004, .005, canopy_y - .010, BASE)


static func _roof(m, h:float, f:int, state:int, near:bool, wall:Color, roof:Color):
	# Flat roof with a narrow coping. The roof surface lies above the cap.
	m.box(0, 0, h, .98, .94, .016, wall)
	var deck := DARK if state else roof
	var y := h + .017
	m.quad(Vector3(-.47,y,-.44), Vector3(.47,y,-.44), Vector3(.47,y,.44), Vector3(-.47,y,.44), deck)
	if f >= 5:
		# The later finish has a shallow green roof edge behind the coping.
		for side:float in [-1., 1.]:
			var a := Vector3(-.46, y + .001, side * .44)
			var b := Vector3(.46, y + .001, side * .44)
			var c := Vector3(.46, y + .019, side * .385)
			var d := Vector3(-.46, y + .019, side * .385)
			if side < 0:
				m.quad(a, b, c, d, deck)
			else:
				m.quad(d, c, b, a, deck)
	# The three stair heads align with the three facade sections.
	for i in 3:
		var x := -.30 + i * .30
		m.box(x, -.08, y, .085, .23, .035, wall.darkened(.08))
		if f >= 5:
			_hip_cap(m, x, -.08, y + .035, deck)
		else:
			m.box(x, -.08, y + .035, .094, .24, .006, deck)
	if not near:
		return
	# Parapet strips stop short at the corners to avoid overlapping faces.
	for sign_value in [-1., 1.]:
		m.box(0, sign_value * .453, y, .96, .012, .018, wall)
		m.box(sign_value * .479, 0, y, .012, .89, .018, wall)
	for i in 4:
		var x := -.29 + i * .19
		m.box(x, .25, y, .042, .075, .014, BASE)
		m.box(x, .25, y + .014, .047, .078, .004, deck.lightened(.12))


static func _hip_cap(m, x:float, z:float, y:float, color:Color):
	var a := Vector3(x - .047, y, z - .12)
	var b := Vector3(x + .047, y, z - .12)
	var c := Vector3(x + .047, y, z + .12)
	var d := Vector3(x - .047, y, z + .12)
	var aa := Vector3(x - .034, y + .012, z - .093)
	var bb := Vector3(x + .034, y + .012, z - .093)
	var cc := Vector3(x + .034, y + .012, z + .093)
	var dd := Vector3(x - .034, y + .012, z + .093)
	m.quad(a, b, bb, aa, color)
	m.quad(b, c, cc, bb, color)
	m.quad(c, d, dd, cc, color)
	m.quad(d, a, aa, dd, color)
	m.quad(aa, bb, cc, dd, color)
