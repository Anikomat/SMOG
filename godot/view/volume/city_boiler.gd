extends RefCounted
## District hot-water boiler house. The long firing hall faces local +Z.
## The low pump house is at +X, with two separately flued stacks behind it.
## Local +Z entrance is at x = -0.13.

const Damage=preload("res://view/volume/city_damage.gd")
const BRICK := [Color("a46047"), Color("a3533b"), Color("a66a4d"), Color("90533f"), Color("b16d4c"),
	Color("98543e"), Color("a76a51"), Color("87513e"), Color("a35d45"), Color("995c46")]
const ROOF := [Color("626e69"), Color("596966"), Color("706b60"), Color("586861"), Color("647077"),
	Color("5d6a6e"), Color("687369"), Color("55646a"), Color("6d6b60"), Color("5d696a")]
const BASE := Color("706c61")
const CAP := Color("b89b7a")
const DARK := Color("353839")
const STEEL := Color("59615e")
const GLASS := Color("4f6267")
const WHITE := Color("d9d1bc")
const RED := Color("ad4935")
const PIPE := Color("d9b86d")
const PIPE_EDGE := Color("ae9159")


static func build(m, _floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var brick:Color = BRICK[f]
	var roof:Color = ROOF[f]
	if state == 3:
		Damage.ruins(m,brick,f,near,6)
		return
	if state > 0:
		brick = brick.darkened(.16 if state == 1 else .34)
		roof = roof.darkened(.18 if state == 1 else .34)

	var h := .505 if state < 2 else .385
	# Main hall and the lower, separate pump building.
	m.box(-.15, -.15, 0, .704, .624, .055, BASE)
	m.box(-.15, -.15, .055, .684, .604, h - .055, brick)
	m.box(.35, .145, 0, .292, .32, .048, BASE)
	var pump_h := .29 if state < 2 else .21
	m.box(.35, .145, .048, .28, .308, pump_h - .048, brick)
	_hall_faces(m, h, brick, state, near)
	_pump_faces(m, pump_h, brick, state, near)

	if state < 2:
		m.box(-.15, -.15, h, .716, .626, .018, CAP if state == 0 else BASE)
		_hall_roof(m, -.51, .21, h + .018, roof, brick, near, state)
	else:
		# A surviving end bay and exposed dark floor in the collapsed hall.
		m.box(-.15, -.15, h, .684, .604, .012, DARK)
		Damage.breach(m,Vector3(-.041,h+.012,-.127),Vector2(.184,.23),brick,near,64)
		_hall_roof(m, -.51, -.25, h + .012, roof, brick, false, state)
		for x:float in [-.16, .02, .15]:
			m.box(x, -.43, h + .012, .09, .035, .025, brick)
	m.box(.35, .145, pump_h, .30, .32, .015, CAP if not state else BASE)
	# A shallow pitched pump roof, with its ridge parallel to the hall.
	_gable(m, .20, .50, -.015, .305, pump_h + .015, .034, roof, brick)
	# Two independent flues on a common plinth, behind the pump house.
	m.box(.35, -.26, 0, .29, .34, .065, BASE)
	for i in 2:
		var x := .275 + .15 * i
		var top := 1.04 if i == 0 else .995
		if state == 2:
			top = .78 if i == 0 else .57
		_stack(m, x, -.26, top, state, near)
	if state < 2:
		# Insulated supply and return headers cross the front service yard.
		for j in 2:
			var z := .355 + .072 * j
			var y := .172 - .028 * j
			_pipe_x(m, -.39, .39, z, y, PIPE if j == 0 else WHITE)
			_pipe_z(m, .39, z - .072, z, y, PIPE if j == 0 else WHITE)
			if near:
				for x:float in [-.31, -.03, .25]:
					_pipe_x(m, x, x + .012, z, y, PIPE_EDGE)
		if near:
			for x:float in [-.32, -.03, .27]:
				m.box(x, .389, .018, .026, .116, .105, STEEL)
		# Electrical junction cabinets and conduit beside the entrance.
		m.box(-.43, .171, .07, .052, .033, .11, STEEL)
		if near:
			m.box(-.43, .191, .082, .040, .008, .081, WHITE)
			m.box(-.43, .177, .18, .012, .013, .18, STEEL)


static func _hall_faces(m, h:float, brick:Color, state:int, near:bool):
	# Main hall is offset from the origin, so use explicit facade points.
	for side in 2:
		var z := -.453 if side == 0 else .153
		var count := 6
		for i in count:
			var x := -.49 + (float(i) + .5) * .68 / count
			var damaged := state > 0 and (i + side * 2) % 5 == 1
			var glass := DARK if damaged else GLASS
			# Tall industrial glazing, split by a brick spandrel.
			for row in 2:
				var y := h * (.20 + .39 * row)
				var top := y + h * .28
				var p := Vector3(x, y, z)
				var w := Vector3(.036, 0, 0)
				var u := Vector3.UP * (top - y)
				if side == 1:
					m.quad(p+w, p-w, p-w+u, p+w+u, glass, 35 if damaged else m.WINDOW)
				else:
					m.quad(p-w, p+w, p+w+u, p-w+u, glass, 35 if damaged else m.WINDOW)
				if near and not damaged:
					var zz := z + (.001 if side == 1 else -.001)
					m.box(x, zz, y, .004, .004, top-y, STEEL)
					m.box(x, zz, y + (top-y)*.49, .072, .004, .005, STEEL)
			if near:
				m.box(x, z, h * .19, .083, .021, .012, CAP)
		for i in range(7 if near else 5):
			var x := -.49 + float(i) * .68 / (6. if near else 4.)
			if near:
				m.box(x, z, .055, .021, .025, h - .055, brick.lightened(.08))
			else:
				var p := Vector3(x, .055, z + (.002 if side == 1 else -.002))
				var w := Vector3(.008, 0, 0)
				var u := Vector3.UP * (h - .055)
				if side == 1:
					m.quad(p+w, p-w, p-w+u, p+w+u, brick.lightened(.08))
				else:
					m.quad(p-w, p+w, p+w+u, p-w+u, brick.lightened(.08))
	# End walls.
	for x:float in [-.493, .193]:
		for z:float in [-.35, -.15, .05]:
			var a := Vector3(x, h * .27, z - .046)
			var b := Vector3(x, h * .27, z + .046)
			var u := Vector3.UP * (h * .50)
			if x > 0:
				m.quad(a, b, b+u, a+u, DARK if state == 2 else GLASS, 35 if state == 2 else m.WINDOW)
			else:
				m.quad(b, a, a+u, b+u, DARK if state == 2 else GLASS, 35 if state == 2 else m.WINDOW)
	# Main service entrance, on the +Z elevation at x = -.13.
	if near:
		m.box(-.13, .158, .055, .104, .025, h * .31, CAP if not state else BASE)
		m.box(-.13, .174, .055, .079, .014, h * .285, DARK)
		m.box(-.13, .19, h * .36, .13, .09, .014, STEEL)
		m.box(-.13, .19, .02, .12, .08, .035, BASE)
	else:
		m.quad(Vector3(-.09,.055,.173), Vector3(-.17,.055,.173),
			Vector3(-.17,.055+h*.285,.173), Vector3(-.09,.055+h*.285,.173), DARK)


static func _pump_faces(m, h:float, brick:Color, state:int, near:bool):
	for x:float in [.265, .345, .425]:
		var z := .300
		var p := Vector3(x, h * .35, z)
		var w := Vector3(.024, 0, 0)
		var u := Vector3.UP * (h * .44)
		m.quad(p+w, p-w, p-w+u, p+w+u, DARK if state else GLASS, 35 if state else m.WINDOW)
		if near:
			m.box(x, z, h * .34, .054, .018, .008, CAP)
	for z:float in [.065, .20]:
		var p := Vector3(.493, h * .34, z - .036)
		var q := Vector3(.493, h * .34, z + .036)
		var u := Vector3.UP * (h * .45)
		m.quad(p, q, q+u, p+u, GLASS, m.WINDOW)


static func _hall_roof(m, x0:float, x1:float, y:float, roof:Color, brick:Color, near:bool, state:int):
	# Two roof planes flank a continuous raised ridge monitor.
	var e0 := -.463
	var e1 := .163
	var r0 := -.203
	var r1 := -.097
	var r := y + .065
	m.quad(Vector3(x0,y,e0), Vector3(x1,y,e0), Vector3(x1,r,r0), Vector3(x0,r,r0), roof)
	m.quad(Vector3(x1,y,e1), Vector3(x0,y,e1), Vector3(x0,r,r1), Vector3(x1,r,r1), roof.lightened(.045))
	for x:float in [x0, x1]:
		var a := Vector3(x, y, e0)
		var b := Vector3(x, y, e1)
		var c := Vector3(x, r, r1)
		var d := Vector3(x, r, r0)
		if x == x0:
			m.quad(d, c, b, a, brick)
		else:
			m.quad(a, b, c, d, brick)
	var top := r + .037
	for z:float in [r0, r1]:
		if z == r1:
			m.quad(Vector3(x1,r,z), Vector3(x0,r,z), Vector3(x0,top,z), Vector3(x1,top,z), GLASS, m.WINDOW)
		else:
			m.quad(Vector3(x0,r,z), Vector3(x1,r,z), Vector3(x1,top,z), Vector3(x0,top,z), GLASS, m.WINDOW)
	m.quad(Vector3(x0-.008,top,r0-.012), Vector3(x1+.008,top,r0-.012),
		Vector3(x1+.008,top,r1+.012), Vector3(x0-.008,top,r1+.012), roof.lightened(.12))
	if near:
		for i in range(1, 9):
			var x := lerpf(x0, x1, float(i) / 9.)
			for z:float in [r0, r1]:
				m.box(x, z, r, .004, .005, .037, STEEL)
		# Standing seams across the two slopes.
		for i in range(1, 7):
			var x := lerpf(x0, x1, float(i) / 7.)
			var v := Vector3(.002, .0015, 0)
			for pair in [[Vector3(x,y,e0), Vector3(x,r,r0)], [Vector3(x,y,e1), Vector3(x,r,r1)]]:
				var a:Vector3 = pair[0]
				var b:Vector3 = pair[1]
				m.quad(a-v, a+v, b+v, b-v, roof.lightened(.14))


static func _gable(m, x0:float, x1:float, z0:float, z1:float, y:float, rise:float, roof:Color, wall:Color):
	var z := (z0 + z1) * .5
	var a := Vector3(x0,y,z0)
	var b := Vector3(x1,y,z0)
	var c := Vector3(x1,y,z1)
	var d := Vector3(x0,y,z1)
	var e := Vector3(x0,y+rise,z)
	var f := Vector3(x1,y+rise,z)
	m.quad(a,b,f,e,roof)
	m.quad(c,d,e,f,roof.lightened(.04))
	m.triangle(a,e,d,wall)
	m.triangle(b,c,f,wall)


static func _stack(m, x:float, z:float, top:float, state:int, near:bool):
	# Faceted taper, with real open circular rim and a soot-dark interior.
	var bottom := .064
	var levels := [bottom, top * .67, top * .73, top * .81, top * .87, top * .94, top] if near else [bottom, top * .70, top * .78, top * .90, top]
	var colors := [brick_stack(state), WHITE, RED, WHITE, RED, WHITE] if near else [brick_stack(state), WHITE, RED, WHITE]
	var n := 8
	for j in levels.size() - 1:
		var y0:float = levels[j]
		var y1:float = levels[j+1]
		var r0 := lerpf(1., .65, (y0-bottom)/(top-bottom))
		var r1 := lerpf(1., .65, (y1-bottom)/(top-bottom))
		for i in n:
			var a := TAU * float(i) / n
			var b := TAU * float(i+1) / n
			m.quad(_ring(x,z,y0,a,r0), _ring(x,z,y0,b,r0),
				_ring(x,z,y1,b,r1), _ring(x,z,y1,a,r1), colors[j])
	for i in n:
		var a := TAU * float(i) / n
		var b := TAU * float(i+1) / n
		var oa := _ring(x,z,top,a,.65)
		var ob := _ring(x,z,top,b,.65)
		var ia := _ring(x,z,top,a,.47)
		var ib := _ring(x,z,top,b,.47)
		m.quad(oa,ob,ib,ia,STEEL)
		if near:
			m.quad(ia,ib,_ring(x,z,top-.07,b,.47),_ring(x,z,top-.07,a,.47),DARK)
		m.triangle(Vector3(x,top-.07,z),_ring(x,z,top-.07,a,.47),_ring(x,z,top-.07,b,.47),DARK)
	if near:
		# Base collar anchors the steel flue to the masonry plinth.
		m.box(x,z,.064,.055,.126,.019,BASE)


static func brick_stack(state:int) -> Color:
	return Color("925b47").darkened(.25 if state == 2 else (.12 if state == 1 else 0.))


static func _ring(x:float,z:float,y:float,a:float,r:float) -> Vector3:
	return Vector3(x + cos(a)*.021*r, y, z + sin(a)*.054*r)


static func _pipe_x(m, x0:float, x1:float, z:float, y:float, col:Color):
	for i in 6:
		var a := TAU * float(i) / 6.
		var b := TAU * float(i+1) / 6.
		var p := Vector3(0, cos(a)*.025, sin(a)*.012)
		var q := Vector3(0, cos(b)*.025, sin(b)*.012)
		m.quad(Vector3(x0,y,z)+p, Vector3(x1,y,z)+p, Vector3(x1,y,z)+q, Vector3(x0,y,z)+q, col)


static func _pipe_z(m, x:float, z0:float, z1:float, y:float, col:Color):
	for i in 6:
		var a := TAU * float(i) / 6.
		var b := TAU * float(i+1) / 6.
		var p := Vector3(cos(a)*.012, sin(a)*.025, 0)
		var q := Vector3(cos(b)*.012, sin(b)*.025, 0)
		m.quad(Vector3(x,y,z0)+q, Vector3(x,y,z0)+p, Vector3(x,y,z1)+p, Vector3(x,y,z1)+q, col)
