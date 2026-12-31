extends RefCounted
## District outpatient clinic. Local +Z is the entrance, at x = -0.08.
## The glazed stair flights sit outside the east wall.

const Damage=preload("res://view/volume/city_damage.gd")
const WALL := [
	Color("dce0da"), Color("d5dbd5"), Color("dfe0d7"), Color("d3dbd8"), Color("e1dfd4"),
	Color("d7ddd9"), Color("dbe0d6"), Color("d4dadb"), Color("dfe1d9"), Color("d6dad4")]
const TILE := [
	Color("83b9aa"), Color("72aaa3"), Color("91b9a2"), Color("78aeb2"), Color("8db4a9"),
	Color("68a9a4"), Color("7caf9e"), Color("669fa9"), Color("79aea8"), Color("82b3a1")]
const INK := [
	Color("307d82"), Color("397f79"), Color("377e73"), Color("357783"), Color("387f80"),
	Color("267880"), Color("327a6d"), Color("306f80"), Color("347c7a"), Color("397c75")]
const BASE := Color("747e7c")
const EDGE := Color("e1e3d9")
const ROOF := Color("657773")
const DARK := Color("37474a")
const GLASS := Color("405a64")
const METAL := Color("738884")
const PALE := Color("b1d5c9")


static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = WALL[f]
	var tile:Color = TILE[f]
	var ink:Color = INK[f]
	if state == 3:
		Damage.ruins(m,wall,f,near,2)
		return
	# Three storeys are typical; the caller supplies the storey count.
	var rows := clampi(floors, 2, 4)
	var h := .88
	if state == 1:
		wall = wall.darkened(.13)
		tile = tile.darkened(.17)
	elif state == 2:
		rows = maxi(1, rows - 1)
		h = .58
		wall = wall.darkened(.31)
		tile = tile.darkened(.34)
		ink = ink.darkened(.24)
	m.box(-.025, 0, .0, .88, .91, .065, BASE)
	m.box(-.025, 0, .065, .87, .90, h - .065, wall)
	for n:Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
		_facade(m, n, rows, h, state, near, tile, ink)
	if state < 2:
		_entry(m, tile, ink, state, near)
		_stairs(m, h, rows, tile, state, near)
		_roof(m, h, tile, ink, state, near)
	else:
		# Broken slab and a surviving fragment of the service enclosure.
		m.box(-.025, 0, h, .87, .90, .012, DARK)
		m.box(-.35, -.20, h + .012, .18, .39, .084, wall)
		m.box(-.12, -.41, h + .012, .33, .065, .044, tile)
		m.box(.21, .39, h + .012, .24, .08, .028, wall)
		Damage.breach(m,Vector3(.04,h+.012,-.03),Vector2(.31,.29),wall,near,83)
		Damage.piece(m,Vector3(-.27,h+.012,.21),Vector2(.155,.052),-.32,.098,tile)


static func _facade(m, n:Vector3, rows:int, h:float, state:int, near:bool, tile:Color, ink:Color):
	var axis := n.cross(Vector3.UP)
	var center := Vector3(-.025, 0, 0)
	var plane := center + n * (.451 if absf(n.z) > .5 else .436)
	var span := .87 if absf(n.z) > .5 else .90
	var step := (h - .065) / float(rows)
	# Continuous ceramic spandrels and a contrasting upper frieze.
	for row in rows:
		var y := .065 + float(row) * step
		var p := plane + n * .001 + Vector3.UP * y
		var w := axis * (span * .49)
		var v := Vector3.UP * (.18 * step)
		m.quad(p - w, p + w, p + w + v, p - w + v, tile)
		var cols := 6 if near else 4
		for i in cols:
			var u := (float(i) + .5) / float(cols) - .5
			var at := p + axis * (span * u * .94) + Vector3.UP * (step * .27) + n * .001
			# Keep the entrance free of ground-floor windows.
			if n.z > .5 and row == 0 and absf(at.x + .08) < .19:
				continue
			var half := axis * (span * (.050 if near else .085))
			var tall := Vector3.UP * (step * .53)
			var damaged := state > 0 and ((i * 7 + row * 3 + int(n.x * 3)) % 5 == 0)
			var glass := DARK if damaged else GLASS
			if not damaged and (i + row * 3) % 5 == 1:
				glass = Color("678087")
			m.quad(at - half, at + half, at + half + tall, at - half + tall, glass, 35 if damaged else m.WINDOW)
			if near:
				var sill := at + n * .001 - Vector3.UP * .006
				var lip := Vector3.UP * .008
				m.quad(sill - half, sill + half, sill + half + lip, sill - half + lip, EDGE)
				if not damaged:
					var bar := at + n * .0015 + tall * .49
					var thin := Vector3.UP * .004
					m.quad(bar - half, bar + half, bar + half + thin, bar - half + thin, METAL)
	var top := plane + n * .002 + Vector3.UP * (h - .018)
	var w := axis * (span * .49)
	var v := Vector3.UP * .018
	m.quad(top - w, top + w, top + w + v, top - w + v, ink)


static func _entry(m, tile:Color, ink:Color, state:int, near:bool):
	# Recessed double doors, glazed canopy and a low approach slab.
	m.box(-.08, .488, .0, .35, .084, .021, BASE)
	m.box(-.08, .481, .021, .29, .070, .014, EDGE)
	var z := .454
	var p := Vector3(-.08, .036, z)
	var w := Vector3.RIGHT * .083
	var v := Vector3.UP * .186
	m.quad(p - w, p + w, p + w + v, p - w + v, DARK)
	var q := p + Vector3.BACK * .001
	var a := Vector3.RIGHT * .071
	var b := Vector3.UP * .166
	m.quad(q - a, q + a, q + a + b, q - a + b, GLASS, m.WINDOW)
	if near:
		m.box(-.08, .456, .037, .006, .005, .17, METAL)
	# Canopy slopes gently out toward the street.
	var y := .246
	var a0 := Vector3(-.253, y, .452)
	var b0 := Vector3(.093, y, .452)
	var c0 := Vector3(.093, y - .015, .529)
	var d0 := Vector3(-.253, y - .015, .529)
	m.quad(a0, b0, c0, d0, PALE, m.WINDOW)
	m.box(-.08, .526, y - .025, .35, .007, .012, ink)
	# Paired lozenges identify the clinic above the entrance and on the roof.
	var sign := Vector3(-.08, .292, .455)
	var sw := Vector3.RIGHT * .071
	var sh := Vector3.UP * .026
	m.quad(sign - sw - sh, sign + sw - sh, sign + sw + sh, sign - sw + sh, PALE)
	for dx:float in [-.022, .022]:
		var c := sign + Vector3(dx, 0, .001)
		var x := Vector3.RIGHT * .018
		var tip := Vector3.UP * .020
		m.quad(c - x, c - tip, c + x, c + tip, ink)
	if near:
		for x:float in [-.245, .085]:
			m.box(x, .514, .025, .008, .008, .195, METAL)
		if state == 0:
			m.box(-.08, .486, y - .010, .007, .078, .006, tile)


static func _stairs(m, h:float, rows:int, tile:Color, state:int, near:bool):
	# An external pair of flights and landings against the east wall.
	var rise := (h - .065) / float(rows)
	for j in rows - 1:
		var bottom := .065 + float(j) * rise
		var reverse := j % 2 == 1
		var z0 := .27 if reverse else -.27
		var z1 := -.27 if reverse else .27
		var x := .448 if reverse else .496
		m.box(.466, z0, bottom - .012, .109, .075, .014, tile)
		if near:
			for k in 7:
				var t := (float(k) + .5) / 7.
				var z := lerpf(z0, z1, t)
				m.box(x, z, bottom, .044, .077, rise * float(k + 1) / 7., BASE)
		else:
			var l := x - .022
			var r := x + .022
			var a := Vector3(l, bottom, z0)
			var b := Vector3(r, bottom, z0)
			var c := Vector3(r, bottom + rise, z1)
			var d := Vector3(l, bottom + rise, z1)
			m.quad(a, b, c, d, BASE)
			m.triangle(a, d, Vector3(l, bottom, z1), BASE)
			m.triangle(b, Vector3(r, bottom, z1), c, BASE)
		if near and state == 0:
			var r0 := Vector3(.523, bottom + .055, z0)
			var r1 := Vector3(.523, bottom + rise + .055, z1)
			var v := Vector3.UP * .006
			m.quad(r0, r1, r1 + v, r0 + v, METAL)
	m.box(.466, .27 if rows % 2 == 0 else -.27, h - rise - .012, .109, .075, .014, tile)


static func _roof(m, h:float, tile:Color, ink:Color, state:int, near:bool):
	m.box(-.025, 0, h, .90, .925, .018, EDGE)
	m.box(-.025, 0, h + .018, .86, .89, .009, ROOF if state == 0 else DARK)
	# Low parapets and a stepped rear plant room.
	for side:float in [-1., 1.]:
		m.box(-.025 + side * .437, 0, h + .026, .012, .91, .022, tile)
		m.box(-.025, side * .447, h + .026, .86, .012, .022, tile)
	m.box(-.08, -.255, h + .027, .52, .29, .058, tile)
	m.box(-.08, -.255, h + .085, .54, .31, .012, EDGE)
	m.box(-.16, -.27, h + .097, .25, .19, .034, METAL)
	m.box(.18, -.27, h + .027, .10, .22, .047, BASE)
	if near:
		for i in 4:
			m.box(-.25 + float(i) * .058, -.27, h + .131, .034, .15, .004, DARK)
	# Original paired diamond mark on a pale roof plaque, legible from above.
	m.box(-.08, .16, h + .027, .39, .37, .008, PALE)
	var y := h + .036
	_diamond(m, Vector3(-.14, y, .16), .105, .132, ink)
	_diamond(m, Vector3(-.025, y + .001, .16), .105, .132, ink)


static func _diamond(m, center:Vector3, rx:float, rz:float, col:Color):
	var points := [Vector3(-rx, 0, 0), Vector3(0, 0, rz), Vector3(rx, 0, 0), Vector3(0, 0, -rz)]
	for i in 4:
		var a:Vector3 = points[i]
		var b:Vector3 = points[(i + 1) % 4]
		m.quad(center + a, center + b, center + b * .56, center + a * .56, col)
