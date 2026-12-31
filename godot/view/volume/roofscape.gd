extends RefCounted
## Small roof installations for the near residential models. Coordinates follow
## the normalized roof decks in the individual Moscow building families.

const METAL := Color("697772")
const EDGE := Color("9ca59a")
const DARK := Color("414946")
const CONCRETE := Color("99998a")
const ENAMEL := Color("708888")

# The front strip is clear of the stair heads and existing ventilation caps.
# Pitched roofs need a lower footing that penetrates the sloping covering.
static func detail(m, type:int, kit:int, state:int):
	if state >= 2 or kit < 1 or kit > 5:
		return
	var f := type % 10
	var family := type % 5
	var floors := (type % 1000) / 10
	var z := .40
	var y := .967
	var slope := false
	if type >= 1000:
		var design := type / 1000
		y = .90 if design == 3 else .93
		z = .30
		if design == 3:
			if f % 3 == 1:
				y = .88 + .033
			else:
				y = .88 + .013 + .056 * (.36 - z) / .395
				slope = true
	elif (floors == 4 and family in [0, 2]):
		z = .30
		var ridge := .105 if f % 3 != 2 else .075
		y = .84 + .018 + (ridge - .018) * (.47 - z) / .466
		slope = true
	elif floors == 4 and family == 1:
		z = .30
		y = .875 + .022 + (.059 - .022) * (.454 - z) / (.454 - .025)
		slope = true
	elif (floors == 8 and family == 3) or (floors == 12 and family == 4):
		y = .86 + .060
		z = .36
	elif floors >= 8 and family in [1, 2]:
		y = .92 + .017
		z = .37
	elif (floors in [12, 16] and family == 3) or (floors == 22 and family == 4):
		y = .92 + .022
		z = .37
	# Keep the assemblies on the deck even where the covering is pitched.
	var base := y - (.018 if slope else .001)
	match kit:
		1:
			_dish(m, -.06, z, base)
		2:
			_aerial(m, -.06, z, base)
		3:
			_vents(m, z, base)
		4:
			_access(m, z, base)
		5:
			_utility(m, z, base)


static func _rod(m, a:Vector3, b:Vector3, r:float, color:Color):
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < .8 else Vector3.BACK).normalized() * r
	var v := axis.cross(u)
	var offsets := [u, v, -u, -v]
	for i in 4:
		var p:Vector3 = offsets[i]
		var q:Vector3 = offsets[(i + 1) % 4]
		m.quad(a + p, a + q, b + q, b + p, color)


static func _dish(m, x:float, z:float, y:float):
	m.box(x, z, y, .078, .078, .016, CONCRETE)
	var foot := Vector3(x, y + .016, z)
	var center := Vector3(x, y + .073, z)
	_rod(m, foot, center, .009, METAL)
	# Shallow faceted reflector, tilted toward the street.
	var normal := Vector3(0, .72, .69).normalized()
	var u := Vector3.RIGHT
	var v := normal.cross(u).normalized()
	for i in 10:
		var a := TAU * i / 10.
		var b := TAU * (i + 1) / 10.
		var da := u * cos(a) + v * sin(a)
		var db := u * cos(b) + v * sin(b)
		var ia := center + da * .024 + normal * .004
		var ib := center + db * .024 + normal * .004
		var oa := center + da * .051 + normal * .017
		var ob := center + db * .051 + normal * .017
		m.triangle(center, ia, ib, EDGE)
		m.quad(ia, oa, ob, ib, EDGE)
	var feed := center + normal * .046
	_rod(m, center - v * .044 + normal * .014, feed, .0035, METAL)
	m.box(feed.x, feed.z, feed.y - .004, .014, .014, .009, DARK)


static func _aerial(m, x:float, z:float, y:float):
	m.box(x, z, y, .066, .062, .015, CONCRETE)
	var bottom := Vector3(x, y + .015, z)
	var top := Vector3(x, y + .105, z)
	_rod(m, bottom, top, .0055, METAL)
	_rod(m, Vector3(x - .057, y + .073, z), Vector3(x, y + .052, z), .003, METAL)
	_rod(m, Vector3(x - .060, y + .096, z), Vector3(x + .060, y + .096, z), .004, EDGE)
	for i in 5:
		var px := x - .050 + .025 * i
		var length := .032 - .003 * i
		_rod(m, Vector3(px, y + .096, z - length), Vector3(px, y + .096, z + length), .0028, METAL)


static func _vents(m, z:float, y:float):
	for i in 3:
		var x := (i - 1) * .095
		var h := .036 + .009 * (i % 2)
		m.box(x, z, y, .066, .072, .011, CONCRETE)
		m.box(x, z, y + .011, .038, .042, h, METAL)
		m.box(x, z, y + .011 + h, .055, .060, .008, EDGE)
		m.box(x, z, y + .019 + h, .034, .038, .002, DARK)


static func _access(m, z:float, y:float):
	m.box(0, z, y, .115, .100, .018, CONCRETE)
	m.box(0, z, y + .018, .101, .086, .009, METAL)
	# Short guard rails beside the hatch.
	for x:float in [-.074, .074]:
		for dz:float in [-.037, .037]:
			_rod(m, Vector3(x, y, z + dz), Vector3(x, y + .060, z + dz), .0035, METAL)
		_rod(m, Vector3(x, y + .060, z - .037), Vector3(x, y + .060, z + .037), .0035, EDGE)
		_rod(m, Vector3(x, y + .033, z - .037), Vector3(x, y + .033, z + .037), .003, METAL)


static func _utility(m, z:float, y:float):
	for x:float in [-.061, .061]:
		m.box(x, z, y, .093, .105, .012, CONCRETE)
		m.box(x, z, y + .012, .075, .087, .041, ENAMEL)
		m.box(x, z, y + .053, .083, .095, .007, EDGE)
		# Recessed grille strips on the street-facing side.
		for j in 3:
			var yy := y + .023 + j * .009
			var a := Vector3(x - .026, yy, z + .0438)
			var b := Vector3(x + .026, yy, z + .0438)
			m.quad(a, b, b + Vector3.UP * .003, a + Vector3.UP * .003, DARK)
