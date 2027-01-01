extends RefCounted
## Municipal school with a low sports hall at the east end.
## The entrance faces +Z. All dimensions are in the district's unit box.
const Damage=preload("res://view/volume/city_damage.gd")
const WALL := [Color("d4b681"),Color("b3bfac"),Color("ad745d"),Color("d4c3a2"),Color("91a8ac"),
	Color("c09474"),Color("bdb9a5"),Color("a45d49"),Color("b0bfa9"),Color("829ba8")]
const EDGE := [Color("e2d3af"),Color("d4d4b7"),Color("d7bb91"),Color("e2d2b4"),Color("c4d0c8"),
	Color("dec4a3"),Color("d8d0b9"),Color("d6ad86"),Color("d3d7ba"),Color("c7d1cf")]
const ROOF := [Color("676d69"),Color("62736e"),Color("78584b"),Color("777267"),Color("53656b"),
	Color("6f6256"),Color("77796f"),Color("645047"),Color("61766c"),Color("53666e")]
const BASE := Color("696b65")
const DARK := Color("383637")
const GLASS := Color("384d59")

static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = WALL[f]
	var edge:Color = EDGE[f]
	var roof:Color = ROOF[f]
	var rows := clampi(floors, 2, 4)
	var h := .76 if rows == 2 else (.87 if rows == 3 else .94)
	if state == 3:
		Damage.ruins(m,wall,f,near,1)
		return
	if state == 1:
		wall = wall.darkened(.16)
		edge = edge.darkened(.13)
		roof = roof.darkened(.20)
	if state == 2:
		# Broken upper floors expose three independent sections of the classroom block.
		wall = wall.darkened(.32)
		edge = edge.darkened(.28)
		for j in 3:
			var x0 := -.48 + float(j) * .245
			var x1 := x0 + .245
			var part_h:float = [.46, .65, .34][j]
			var part_rows := maxi(1, roundi(float(rows) * part_h / h))
			_hall(m, x0, x1, -.44, .30, part_h, part_rows, wall, edge, 2, near)
			m.box((x0+x1)*.5, -.07, part_h, .238, .72, .012, DARK)
			Damage.breach(m,Vector3(x0+.122,part_h+.012,-.04),Vector2(.095,.265),wall,near,31+j)
			for k in 3:
				m.box(x0 + .045 + float(k)*.08, -.39, part_h+.012, .064, .044, .025+.018*(k%2), wall)
		_gym(m, .38, -.04, .22, .76, .27, wall, edge, DARK, 2, near)
		return

	_hall(m, -.48, .255, -.44, .30, h, rows, wall, edge, state, near)
	# Flat roof, pale coping and a separate stair/service enclosure.
	m.box(-.1125, -.07, h, .757, .762, .016, edge)
	m.box(-.1125, -.07, h+.016, .729, .735, .009, roof)
	if near:
		for z:float in [-.439, .300]:
			m.box(-.1125, z, h+.017, .754, .012, .022, edge)
		for x:float in [-.488, .263]:
			m.box(x, -.07, h+.017, .012, .732, .022, edge)
	m.box(-.25, -.24, h+.025, .16, .19, .039, wall)
	m.box(-.25, -.24, h+.064, .173, .202, .010, roof)
	if near:
		for x:float in [-.04, .10]:
			m.box(x, -.30, h+.025, .052, .07, .024, BASE)
			m.box(x, -.30, h+.049, .06, .078, .005, roof)
	_gym(m, .378, -.07, .246, .74, .48, wall, edge, roof, state, near)
	# Offset entrance and projecting flat canopy.
	var w:float=m.metres.x
	var floor_y:float=.27/m.metres.y
	var top:float=m.entry(-.285,.303,floor_y,2.15,state,near,edge,DARK,2.28)
	var y:float=top+.26/m.metres.y
	m.box(-.285,.387,y,6.2/w,.174,.17/m.metres.y,edge)
	m.box(-.285,.387,y+.17/m.metres.y,6.3/w,.178,.06/m.metres.y,roof)
	m.box(-.285,.395,0,5.7/w,.183,floor_y,BASE)
	if near:
		for side:float in [-1.,1.]:
			m.box(-.285+side*2.48/w,.458,floor_y,.20/w,.012,y-floor_y,edge)
	if state == 1:
		m.box(.14, .19, h+.025, .12, .13, .009, DARK)


static func _hall(m, x0:float, x1:float, z0:float, z1:float, h:float, rows:int, wall:Color, edge:Color, state:int, near:bool):
	var x := (x0+x1)*.5
	var z := (z0+z1)*.5
	var w := x1-x0
	var d := z1-z0
	m.box(x, z, 0, w, d, .058, BASE)
	m.box(x, z, .058, w, d, h-.058, wall)
	var count:int=clampi(m.bays(Vector3.BACK,w,3.4),2,15)
	for n:Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		var center := Vector3(x, 0, z + n.z*d*.5)
		_windows(m, center, n, w, h, rows, count, edge, state, near, n.z > 0 and state < 2)
	# The end walls are narrow stair and service bays.
	for n:Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		var center := Vector3(x + n.x*w*.5, 0, z)
		_windows(m, center, n, d, h, rows, 3, edge, state, near, false)
	if state < 2:
		for j in range(1, rows):
			var y := .058 + (h-.058) * float(j) / float(rows)
			for side:float in [-1., 1.]:
				_face(m, Vector3(x, y, z+side*(d*.5+.002)), Vector3(side,0,0), w, .009, edge)


static func _windows(m, center:Vector3, n:Vector3, width:float, h:float, rows:int, cols:int, edge:Color, state:int, near:bool, entrance:bool):
	var t := n.cross(Vector3.UP)
	var step := (h-.058) / float(rows)
	var span := width / float(cols)
	for row in rows:
		for col in cols:
			var u := -width*.5 + (float(col)+.5)*span
			var p := center + t*u + n*.003 + Vector3.UP*(.058+(float(row)+.24)*step)
			# Reserve the entrance bay at ground level.
			if entrance and row == 0 and absf(p.x+.285)*m.metres.x<3.48:
				continue
			var damaged := state > 0 and ((col*7+row*3)%13 < state or (state == 2 and row == rows-1))
			var glass:Color = DARK if damaged else GLASS.lightened(.016 * ((col*3+row)%5))
			var w := span*.72
			var hh := step*.55
			_face(m, p, t, w, hh, glass, 35 if damaged else m.WINDOW)
			if near:
				if not damaged:
					for side:float in [-.18, .18]:
						_face(m, p+t*(w*side)+n*.001, t, w*.024, hh, edge)
				_face(m, p+n*.001-Vector3.UP*.007, t, w*1.08, .007, edge)


static func _face(m, p:Vector3, t:Vector3, w:float, h:float, c:Color, material:=35):
	var a := p-t*w*.5
	var b := p+t*w*.5
	var up := Vector3.UP*h
	m.quad(a, b, b+up, a+up, c, material)


static func _gym(m, x:float, z:float, w:float, d:float, h:float, wall:Color, edge:Color, roof:Color, state:int, near:bool):
	m.box(x, z, 0, w, d, .058, BASE)
	m.box(x, z, .058, w, d, h-.058, wall)
	for n:Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		var t := n.cross(Vector3.UP)
		var center := Vector3(x+n.x*(w*.5+.003), h*.59, z)
		for k in 5:
			var p := center+t*((float(k)-2.)*d*.17)
			_face(m, p, t, d*.13, h*.25, DARK if state else GLASS, m.WINDOW)
			if near:
				_face(m, p-Vector3.UP*.008, t, d*.14, .008, edge)
	m.box(x, z, h, w+.018, d+.018, .018, edge)
	m.box(x, z, h+.018, w+.008, d+.008, .012, roof)
