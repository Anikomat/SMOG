extends RefCounted
## Low, multi-section concrete panel walk-up inspired by the 1-515/5.
## X follows the long frontage. Entrances face +Z.

const WALL := [Color("c0c2b5"), Color("c5c3ae"), Color("bdc4bd"), Color("b5bcb9"), Color("c4bda9"),
	Color("b9c1bb"), Color("b6c1bb"), Color("b9bbae"), Color("bdc0b5"), Color("b3bec0")]
const SCREEN := [Color("80938d"), Color("919c83"), Color("788d89"), Color("7f939b"), Color("9a8b76"),
	Color("869993"), Color("718b88"), Color("8c9782"), Color("82958e"), Color("778b95")]
const JOINT := Color("858d85")
const EDGE := Color("c4c8b8")
const BASE := Color("696f69")
const GLASS := Color("394c55")
const DARK := Color("37383a")
const ROOF := Color("636e6b")
const METAL := Color("777e77")


static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = WALL[f]
	var screen:Color = SCREEN[f]
	if state == 3:
		m.box(0, 0, -.015, .94, .82, .040, DARK)
		for i in (12 if near else 6):
			var x := -.37 + float(i % 6) * .148
			var z := -.23 + floorf(float(i) / 6.) * .39
			m.box(x, z, .025, .13, .19, .018 + .012 * (i % 4), wall.darkened(.30))
		return

	var rows := maxi(2, floors)
	var h := .875
	if state == 2:
		rows = maxi(2, roundi(float(rows) * .65))
		h = .57
		wall = wall.darkened(.34)
		screen = screen.darkened(.35)
	elif state == 1:
		wall = wall.darkened(.18)
		screen = screen.darkened(.20)
	m.box(0, 0, -.015, .958, .84, .070, BASE)
	m.box(0, 0, .055, .95, .83, h - .055, wall)
	for n:Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		_facade(m, n, h, rows, state, near, wall, screen)
	if state == 2:
		m.box(0, 0, h, .952, .832, .012, DARK)
		for i in 4:
			m.box(-.35 + float(i) * .23, -.39, h + .012, .17, .035, .015 + .009 * (i % 3), wall)
		return
	_roof(m, h, state, near, wall)


static func _facade(m, n:Vector3, h:float, rows:int, state:int, near:bool, wall:Color, screen:Color):
	var long_side := absf(n.z) > .5
	var axis := n.cross(Vector3.UP)
	var plane := n * (.415 if long_side else .475)
	var up := Vector3.UP
	var step := (h - .055) / float(rows)
	if not long_side:
		for row in rows:
			var p := plane + n * .003 + up * (.055 + (float(row) + .24) * step)
			var v := up * (step * .52)
			for side:float in [-1., 1.]:
				var at := p + axis * side * .18
				var w := axis * .045
				m.quad(at - w, at + w, at + w + v, at - w + v, DARK if state and row > rows * .56 else GLASS)
				if near:
					var sill := at + n * .001 - up * .008
					m.quad(sill - w, sill + w, sill + w + up * .008, sill - w + up * .008, EDGE)
		return

	# Four repeated stair sections. Fine panel joints follow the floor slabs.
	var span := .90 / 4.
	var seam := plane + n * .001
	for section in range(1, 4):
		var p := seam + axis * (-.45 + float(section) * span) + up * .055
		var w := axis * .0025
		var v := up * (h - .055)
		m.quad(p - w, p + w, p + w + v, p - w + v, JOINT)
	for row in range(1, rows):
		var p := seam + up * (.055 + float(row) * step)
		var w := axis * .474
		var v := up * .0035
		m.quad(p - w, p + w, p + w + v, p - w + v, JOINT)

	for section in 4:
		var center := -.45 + (float(section) + .5) * span
		for row in rows:
			var y := .055 + (float(row) + .23) * step
			var p := plane + n * .003 + up * y
			var v := up * (step * .52)
			var damaged := state > 0 and row > rows * .55 and section % 3 == 1
			if near:
				for offset:float in [-.37, -.16, .16, .37]:
					var at := p + axis * (center + offset * span)
					var w := axis * (span * .073)
					var col:Color = DARK if damaged else GLASS.lightened(.02 * ((section + row) % 4))
					m.quad(at - w, at + w, at + w + v, at - w + v, col, m.WINDOW)
					if not damaged:
						var sill := at + n * .001 - up * .006
						m.quad(sill - w, sill + w, sill + w + up * .006, sill - w + up * .006, EDGE)
			else:
				for side:float in [-1., 1.]:
					var at := p + axis * (center + side * span * .265)
					var w := axis * (span * .15)
					m.quad(at - w, at + w, at + w + v, at - w + v, DARK if damaged else GLASS)

			if row > 0 and (near or section % 2 == 0):
				# Balcony stacks alternate sides of the stair sections.
				var side := 1. if section % 4 < 2 else -1.
				var at := p + axis * (center + side * span * (.37 if near else .265)) - up * .008
				var w := axis * (span * (.095 if near else .12))
				var out := n * .062
				var lip := up * (step * .29)
				var a := at - w
				var b := at + w
				m.quad(a, b, b + out, a + out, BASE)
				m.quad(a + out, b + out, b + out + lip, a + out + lip, DARK if damaged else screen)
				if near:
					m.quad(a, a + out, a + out + lip, a + lip, screen)
					m.quad(b + out, b, b + lip, b + out + lip, screen)

			if n.z > 0 and row > 0:
				var at := p + axis * center
				var w := axis * (span * .065)
				m.quad(at - w, at + w, at + w + v, at - w + v, DARK if damaged else GLASS)
		if n.z > 0:
			var at := plane + n * .005 + axis * center + up * .018
			var w := axis * (span * .095)
			var v := up * (.037 + step * .73)
			m.quad(at - w, at + w, at + w + v, at - w + v, DARK)
			var x := (axis * center).x
			var y := .055 + step * .78
			m.box(x, .458, y, span * .34, .082, .013, EDGE if not state else BASE)
			if near:
				m.box(x, .461, -.01, span * .32, .078, .028, BASE)
				m.box(x, .451, .018, span * .26, .058, .012, EDGE)


static func _roof(m, h:float, state:int, near:bool, wall:Color):
	# Shallow two-slope covering, with a low technical attic.
	var deck:Color = ROOF.darkened(.28) if state else ROOF
	m.box(0, 0, h, .978, .908, .022, EDGE if not state else BASE)
	var e := h + .022
	var r := h + .059
	var a := Vector3(-.488, e, -.454)
	var b := Vector3(.488, e, -.454)
	var c := Vector3(.488, e, .454)
	var d := Vector3(-.488, e, .454)
	var aa := Vector3(-.488, r, .025)
	var bb := Vector3(.488, r, .025)
	m.quad(a, b, bb, aa, deck)
	m.quad(c, d, aa, bb, deck.lightened(.035))
	# Closed gable ends, slightly behind the eaves.
	for side:float in [-1., 1.]:
		var x := side * .476
		var p := Vector3(x, e, -.448)
		var q := Vector3(x, e, .448)
		var top := Vector3(x, r - .002, .025)
		if side > 0:
			m.quad(p, q, top, top, wall)
		else:
			m.quad(q, p, top, top, wall)
	for x:float in [-.25, .25]:
		m.box(x, .025, h + .035, .045, .075, .052, BASE)
	if near:
		# Short ventilation caps and rainwater pipes are visible at inspection scale.
		for x:float in [-.25, .25]:
			m.box(x, .025, h + .087, .052, .080, .006, METAL)
		for x:float in [-.456, .456]:
			m.box(x, .422, .055, .007, .008, h - .055, METAL)
