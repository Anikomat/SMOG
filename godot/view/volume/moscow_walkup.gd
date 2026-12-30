extends RefCounted
## Brick 1-511 inspired walk-up. X follows the long street frontage.
## The normalized bounds match the apartment district builder.

const BRICK := [
	Color("c8b48f"), Color("c7bba2"), Color("b9b4a1"), Color("cbb591"), Color("bfb7a4"),
	Color("c3a982"), Color("bfae90"), Color("b5b5a4"), Color("c8b59d"), Color("b49c81")
]
const ROOFS := [
	Color("65716e"), Color("666d6d"), Color("716d64"), Color("626c69"), Color("6c716b"),
	Color("727368"), Color("646e70"), Color("687068"), Color("716960"), Color("626c70")
]
const PLINTH := Color("986e5c")
const TRIM := Color("c6bba5")
const GLASS := Color("394b54")
const DARK := Color("373638")
const METAL := Color("646862")
const BASE := Color("77786e")


static func section_count(finish:int) -> int:
	return 3 if finish % 3 == 2 else 2

static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = BRICK[f]
	var roof:Color = ROOFS[f]
	if state == 3:
		m.box(0, 0, -.015, .92, .83, .040, DARK)
		for i in (15 if near else 7):
			var x := -.36 + float(i % 5) * .18
			var z := -.25 + floorf(float(i) / 5.) * .24
			m.box(x, z, .025, .14, .15, .014 + .012 * (i % 4), wall.darkened(.34))
		return

	var rows := maxi(2, floors)
	var h := .84
	if state == 2:
		rows = maxi(2, roundi(float(rows) * .65))
		h = .57
		wall = wall.darkened(.32)
	elif state == 1:
		wall = wall.darkened(.17)
	var sections := section_count(f)
	# The cellar plinth is low, continuous and warmer than the brickwork.
	m.box(0, 0, -.015, .955, .867, .069, PLINTH if state == 0 else PLINTH.darkened(.23))
	m.box(0, 0, .054, .94, .86, h - .054, wall, 39)
	for n:Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		_facade(m, n, h, rows, sections, f, state, near, wall)

	if state == 2:
		m.box(0, 0, h, .95, .87, .014, DARK)
		for i in 4:
			m.box(-.34 + i * .225, -.40, h + .014, .16, .035, .02 + .01 * (i % 3), wall)
		return
	_roof(m, h, f, state, near, wall, roof)


static func _facade(m, n:Vector3, h:float, rows:int, sections:int, f:int, state:int, near:bool, wall:Color):
	var long_side := absf(n.z) > .5
	var axis := n.cross(Vector3.UP)
	var plane := n * (.43 if long_side else .47)
	var up := Vector3.UP
	var step := (h - .054) / float(rows)
	if not long_side:
		# The narrow end usually has two window columns.
		for row in rows:
			var y := .054 + (float(row) + .24) * step
			var p := plane + n * .003 + up * y
			var v := up * (step * .53)
			for side:float in [-1., 1.]:
				var at := p + axis * (side * .20)
				var w := axis * .045
				m.quad(at - w, at + w, at + w + v, at - w + v, DARK if state and row > rows * .56 else GLASS)
				if near:
					var sill := at + n * .001 - up * (step * .055)
					m.quad(sill - w, sill + w, sill + w + up * (step * .055), sill - w + up * (step * .055), TRIM)
		return
	var count := sections if long_side else 1
	var span := .88 / float(count)
	for section in count:
		var center := -.44 + (float(section) + .5) * span
		for row in rows:
			var y := .054 + (float(row) + .24) * step
			var origin := plane + n * .003 + up * y
			var top := up * (step * .53)
			var damaged := state > 0 and row > rows * .56
			if near and not damaged:
				# A few short mortar joints in the spandrels suggest masonry
				# without drawing a separate face for every brick.
				for j in 3:
					var u := (float(j) - 1.) * span * .29
					var at := plane + n * .002 + axis * (center + u) + up * (.054 + (float(row) + .11) * step)
					var w := axis * (span * (.023 + .009 * ((row + j + f) % 3)))
					var v := up * .0015
					m.quad(at - w, at + w, at + w + v, at - w + v, wall.darkened(.13))
			if not near:
				# Use a few separated window groups at city scale.
				for side:float in [-1., 1.]:
					var p := origin + axis * (center + side * span * .28)
					var w := axis * span * .14
					var col:Color = DARK if damaged else GLASS.lerp(wall, .20)
					m.quad(p - w, p + w, p + w + top, p - w + top, col)
				continue
			var offsets := [-.35, -.15, .15, .35]
			for k in 4:
				var p := origin + axis * (center + float(offsets[k]) * span)
				var w := axis * (span * .061)
				var broken := state > 0 and ((k * 11 + section * 7 + row * 3 + f) % 9 < state or damaged and k == 0)
				var col:Color = DARK if broken else GLASS.lightened(.014 * ((k + row * 3 + section + f) % 8))
				m.quad(p - w, p + w, p + w + top, p - w + top, col, m.WINDOW)
				if broken:
					continue
				var sill := p + n * .001 - up * (step * .055)
				m.quad(sill - w, sill + w, sill + w + up * (step * .055), sill - w + up * (step * .055), TRIM)
				if long_side and row > 0 and k == (section + f) % 4:
					# Shallow open balconies occur on selected apartment stacks.
					var a := sill - w * 1.18
					var b := sill + w * 1.18
					var out := n * .052
					var lip := up * (step * .28)
					m.quad(a, b, b + out, a + out, METAL)
					m.quad(a + out, b + out, b + out + lip, a + out + lip, wall.darkened(.16))
					m.quad(a, a + out, a + out + lip, a + lip, wall)
					m.quad(b + out, b, b + lip, b + out + lip, wall)
		if long_side and n.z > 0:
			_entrance(m, n, axis, center, span, step, state, near, wall)
		# Small landing windows above each street entrance.
		if long_side and n.z > 0 and near:
			for row in range(1, rows):
				var p := plane + n * .004 + axis * center + up * (.054 + (row + .27) * step)
				var w := axis * (span * .031)
				var v := up * (step * .48)
				m.quad(p - w, p + w, p + w + v, p - w + v, GLASS)


static func _entrance(m, n:Vector3, axis:Vector3, center:float, span:float, step:float, state:int, near:bool, wall:Color):
	var x := (axis * center).x
	var p := n * .438 + axis * center + Vector3.UP * .025
	var w := axis * (span * .055)
	var v := Vector3.UP * (.029 + step * .75)
	m.quad(p - w, p + w, p + w + v, p - w + v, DARK)
	var canopy_y := .054 + step * .80
	m.box(x, .466, canopy_y, span * .23, .064, .012, TRIM if not state else METAL)
	if near:
		m.box(x, .465, -.01, span * .23, .066, .024, BASE)
		m.box(x, .459, .014, span * .19, .054, .011, TRIM)


static func _roof(m, h:float, f:int, state:int, near:bool, wall:Color, roof:Color):
	var deck:Color = roof.darkened(.32) if state else roof
	# A thin cornice and gutter follow the eaves.
	m.box(0, 0, h, .975, .935, .018, TRIM if not state else METAL)
	var eave := h + .018
	var ridge := h + (.105 if f % 3 != 2 else .075)
	var rx := .29 if f % 3 == 0 else .487
	var a := Vector3(-.487, eave, -.47)
	var b := Vector3(.487, eave, -.47)
	var c := Vector3(.487, eave, .47)
	var d := Vector3(-.487, eave, .47)
	var aa := Vector3(-rx, ridge, -.004)
	var bb := Vector3(rx, ridge, -.004)
	var cc := Vector3(rx, ridge, .004)
	var dd := Vector3(-rx, ridge, .004)
	m.quad(a, b, bb, aa, deck)
	m.quad(c, d, dd, cc, deck)
	if f % 3 == 0:
		m.quad(b, c, cc, bb, deck)
		m.quad(d, a, aa, dd, deck)
	m.quad(aa, bb, cc, dd, deck.lightened(.07))
	if f % 3 != 0:
		# Brick gable faces below the projecting roof.
		for side:float in [-1., 1.]:
			var x := side * .471
			var lo := Vector3(x, eave + (ridge - eave) * .04 / .466 - .002, -.43)
			var hi := Vector3(x, lo.y, .43)
			var r1 := Vector3(x, ridge - .003, -.004)
			var r2 := Vector3(x, ridge - .003, .004)
			var bottom1 := Vector3(x, h + .017, -.43)
			var bottom2 := Vector3(x, h + .017, .43)
			if side > 0:
				m.quad(bottom1, bottom2, hi, lo, wall)
				m.quad(lo, hi, r2, r1, wall)
			else:
				m.quad(bottom2, bottom1, lo, hi, wall)
				m.quad(hi, lo, r1, r2, wall)
	# Brick ventilation stacks rise through the roof near the ridge.
	for i in 2:
		var x := -.24 + float(i) * .48
		m.box(x, .060, h + .052, .042, .064, .074, wall.darkened(.12))
		m.box(x, .060, h + .126, .051, .072, .008, METAL)
	if near:
		for side:float in [-1., 1.]:
			m.box(0, side * .466, h + .012, .96, .012, .009, METAL)
