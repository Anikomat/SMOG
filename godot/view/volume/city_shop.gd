extends RefCounted
## Single-storey corner food shop with a raised rear service roof.
## The public entrance is centered on +Z (local x = 0).

const Damage=preload("res://view/volume/city_damage.gd")
const WALL := [
	Color("d4c19c"), Color("c6af8b"), Color("bf9073"), Color("d6c7aa"), Color("b8a58c"),
	Color("afc0b4"), Color("a9babd"), Color("b8bdb1"), Color("a6b2ba"), Color("c2c3b1")]
const TRIM := [
	Color("89543c"), Color("806348"), Color("824b39"), Color("8a7054"), Color("785b4a"),
	Color("52736e"), Color("496875"), Color("637366"), Color("526475"), Color("697960")]
const AWNING := [
	Color("a45c3e"), Color("956d45"), Color("a34836"), Color("a2764d"), Color("875143"),
	Color("47786e"), Color("47798a"), Color("65764e"), Color("50687f"), Color("60775f")]
const ROOF := Color("69706b")
const BASE := Color("73736b")
const DARK := Color("373b3a")
const GLASS := Color("40545a")
const CREAM := Color("d9cba7")
const METAL := Color("82877d")
const PRODUCE := [Color("b28442"), Color("a95e39"), Color("80904e"), Color("c2a553")]


static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = WALL[f]
	var trim:Color = TRIM[f]
	var cloth:Color = AWNING[f]
	if state == 3:
		Damage.ruins(m,wall,f,near,3)
		return
	if state > 0:
		wall = wall.darkened(.16 if state == 1 else .36)
		trim = trim.darkened(.20 if state == 1 else .36)
	var h := .77 if state < 2 else .57
	m.box(0, 0, -.015, .94, .91, .067, BASE)
	m.box(0, 0, .052, .92, .90, h - .052, wall)
	# Glazed retail bays, with a recessed, clearly separated entrance.
	_front(m, h, state, near, trim)
	_side(m, Vector3.LEFT, h, state, near, trim)
	_side(m, Vector3.RIGHT, h, state, near, trim)
	# Rear loading doors and small high-level ventilation openings.
	m.panel(Vector3.FORWARD, .452, -.24, .02, .055, .49 if state < 2 else .40, DARK)
	m.panel(Vector3.FORWARD, .452, .12, .32, .39 if state < 2 else .32, .48 if state < 2 else .42, GLASS)
	if near:
		m.panel(Vector3.FORWARD, .454, -.115, -.105, .06, .47 if state < 2 else .39, METAL)
	if state == 2:
		m.box(0, 0, h, .92, .90, .018, DARK)
		Damage.breach(m,Vector3(.184,h+.018,.128),Vector2(.217,.248),wall,near,53)
		m.box(0, -.33, h + .018, .88, .21, .12, wall)
		m.box(-.26, .03, h + .018, .37, .64, .028, ROOF)
		m.box(.22, -.27, h + .138, .45, .18, .012, ROOF)
		# The fallen sign rests on the surviving roof fragment.
		m.box(-.22, .23, h + .046, .37, .12, .035, trim)
		if near:
			for i in 5:
				m.box(-.40 + i * .18, .39, h + .018, .10, .07, .015 + .008 * (i % 3), DARK)
		return
	# Flat main deck and raised back-of-house storage roof.
	m.box(0, 0, h, .965, .945, .025, trim)
	m.box(0, 0, h + .025, .93, .91, .009, ROOF)
	m.box(0, -.31, h + .034, .89, .27, .082, wall)
	m.box(0, -.31, h + .116, .92, .29, .013, ROOF.lightened(.09))
	# A rectangular roof lightbox, with a simple diamond device on its face.
	m.box(-.055, .265, h + .034, .52, .067, .024, trim)
	m.box(-.055, .265, h + .058, .56, .075, .16, trim)
	m.panel(Vector3.BACK, .304, -.198, .308, h + .075, h + .202, CREAM)
	_emblem(m, Vector3.BACK, .306, .055, h + .139, .038, cloth)
	if near:
		# Roof seam lines and low ventilation caps.
		for x:float in [-.32, -.16, .0, .16, .32]:
			m.box(x, -.31, h + .129, .003, .26, .002, METAL)
		for x:float in [-.31, .30]:
			m.box(x, -.05, h + .034, .085, .10, .028, METAL)
			m.box(x, -.05, h + .062, .098, .11, .008, DARK)
	_awning(m, h, state, near, cloth)
	# Low produce stands at the ends leave the center door unobstructed.
	if near:
		for x:float in [-.33, .32]:
			_stand(m, x, state, trim)
		# Small projecting side sign and its bracket.
		m.box(-.481, .33, h - .17, .09, .012, .012, METAL)
		m.box(-.508, .33, h - .26, .038, .10, .085, trim)
		m.panel(Vector3.LEFT, .528, -.374, -.286, h - .25, h - .183, CREAM)


static func _front(m, h:float, state:int, near:bool, trim:Color):
	var n := Vector3.BACK
	var top := h - .095
	m.panel(n, .451, -.44, .44, top + .035, top + .055, trim)
	# +Z facade tangent points toward -X. Center remains local x = 0.
	for side:float in [-1., 1.]:
		var count := 3 if near else 2
		for i in count:
			var span := .345 / float(count)
			var u := side * (.095 + (float(i) + .5) * span)
			var w := span * .43
			var broken := state > 0 and ((i + int(side > 0) * 2) % 4 == 0 or state == 2)
			if broken:
				m.panel(n, .452, u - w, u + w, .145, top, DARK)
			else:
				m.panel(n, .452, u - w, u + w, .145, top, GLASS, m.WINDOW)
			if near:
				m.panel(n, .454, u - w, u + w, .14, .155, trim)
				if not broken:
					m.panel(n, .454, u - w, u + w, .39, .399, trim)
	# Door surround and two glazed leaves.
	m.panel(n, .454, -.085, .085, .053, top, DARK)
	for u:float in [-.043, .043]:
		if state == 2:
			m.panel(n, .456, u - .035, u + .035, .12, top - .028, DARK)
		else:
			m.panel(n, .456, u - .035, u + .035, .12, top - .028, GLASS, m.WINDOW)
		if near:
			m.panel(n, .458, u - .035, u + .035, .105, .13, trim)
	m.box(0, .472, -.012, .19, .075, .067, BASE)


static func _side(m, n:Vector3, h:float, state:int, near:bool, trim:Color):
	var count := 5 if near else 3
	var span := .82 / float(count)
	for i in count:
		var u := -.41 + (float(i) + .5) * span
		var w := span * .42
		var broken := state > 0 and (i % 3 == 1 or state == 2)
		if broken:
			m.panel(n, .461, u - w, u + w, .16, h - .12, DARK)
		else:
			m.panel(n, .461, u - w, u + w, .16, h - .12, GLASS, m.WINDOW)
		if near:
			m.panel(n, .463, u - w, u + w, .15, .167, trim)
			if not broken:
				m.panel(n, .463, u - w, u + w, h - .25, h - .239, trim)
	m.panel(n, .462, -.44, .44, h - .087, h - .068, trim)


static func _emblem(m, n:Vector3, dist:float, u:float, y:float, r:float, col:Color):
	var t := n.cross(Vector3.UP)
	var p := n * dist + t * u + Vector3.UP * y
	m.quad(p - t * r, p - Vector3.UP * r, p + t * r, p + Vector3.UP * r, col)


static func _awning(m, h:float, state:int, near:bool, cloth:Color):
	var count := 12 if near else 2
	for i in count:
		if state == 1 and near and i == 2:
			continue
		var x0 := -.45 + .90 * float(i) / float(count)
		var x1 := -.45 + .90 * float(i + 1) / float(count)
		var col := cloth if i % 2 == 0 else CREAM
		var a := Vector3(x0, h - .035, .451)
		var b := Vector3(x1, h - .035, .451)
		var c := Vector3(x1, h - .115, .525)
		var d := Vector3(x0, h - .115, .525)
		m.quad(a, b, c, d, col)
		m.quad(d, c, c - Vector3.UP * .027, d - Vector3.UP * .027, col.darkened(.08))


static func _stand(m, x:float, state:int, trim:Color):
	m.box(x, .493, .045, .18, .068, .115, trim)
	m.box(x, .493, .160, .19, .071, .023, BASE)
	for i in 3:
		var col:Color = PRODUCE[(i + int(x > 0)) % 4]
		if state == 1:
			col = col.darkened(.25)
		m.box(x - .06 + float(i) * .06, .493, .183, .051, .055, .025, col)