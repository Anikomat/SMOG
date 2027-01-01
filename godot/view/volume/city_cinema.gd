extends RefCounted
## District cinema. The auditorium rises above a glazed public foyer.
## Local +Z faces the street. The entrance and sign are centered on X = 0.

const Damage=preload("res://view/volume/city_damage.gd")
const WALL := [Color("d7ba8b"), Color("aab9a9"), Color("b77a5c"), Color("d6c3a0"), Color("91a7ae"),
	Color("c48d70"), Color("bbb8a9"), Color("a45e4b"), Color("a9bba7"), Color("829aab")]
const EDGE := [Color("e1d0aa"), Color("d0d2b9"), Color("d9b594"), Color("e2d3b3"), Color("c1cecb"),
	Color("dec2a3"), Color("d6cfb8"), Color("d5ab85"), Color("d1d6b9"), Color("c3cfce")]
const ROOF := [Color("68716a"), Color("566b65"), Color("805c4c"), Color("777268"), Color("526870"),
	Color("6d6057"), Color("77796e"), Color("624b40"), Color("5d7269"), Color("526671")]
const BASE := Color("696b64")
const DARK := Color("373737")
const GLASS := Color("365563")
const SIGN := Color("854c37")
const LETTER := Color("e1c78e")

static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish, 0, 9)
	var wall:Color = WALL[f]
	var edge:Color = EDGE[f]
	var roof:Color = ROOF[f]
	# A broad single auditorium gives the silhouette its sloping roof.
	var high := .98 if floors >= 2 else .93
	var low := .66 if floors >= 2 else .63
	if state == 3:
		Damage.ruins(m,wall,f,near,8)
		return
	if state == 1:
		wall = wall.darkened(.16)
		edge = edge.darkened(.12)
		roof = roof.darkened(.18)
	if state == 2:
		wall = wall.darkened(.32)
		edge = edge.darkened(.26)
		# Gaps between the remaining sections expose the broken auditorium.
		for i in 3:
			var x0 := -.46 + float(i) * .31
			var top:float = [.72, .56, .80][i]
			if i==1:
				m.box(x0+.141,-.135,.02,.282,.65,.36,DARK)
				Damage.breach(m,Vector3(0,.38,-.146),Vector2(.129,.269),wall,near,88,1.35)
				Damage.piece(m,Vector3(.058,.38,.046),Vector2(.087,.03),-.44,.15,edge)
				continue
			_wedge(m, x0, x0+.282, -.46, .19, .025, top-.20, top, wall, DARK)
			m.box(x0+.12, -.38, top-.20, .20, .12, .016, roof)
		_foyer(m, edge, state, near)
		return

	m.box(0, -.02, 0, .95, .91, .045, BASE)
	_wedge(m, -.46, .46, -.46, .19, .045, low, high-.018, wall, roof)
	# Shallow ceramic relief on the auditorium wall above the foyer.
	_face(m, Vector3(0, .58, .192), Vector3.LEFT, .80, .24, wall.darkened(.14))
	for i in 3:
		var p := Vector3((float(i)-1.)*.25, .70, .194)
		var dx := Vector3(.077, 0, 0)
		var dy := Vector3(0, .087, 0)
		m.quad(p-dx, p+dy, p+dx, p-dy, edge)
	if near:
		for i in range(13):
			_face(m, Vector3(-.375+float(i)*.0625, .842, .193), Vector3.LEFT, .012, .055, edge)
	# Thin folded metal roof, with a distinct lip above the foyer.
	_roof(m, -.478, .478, -.472, .212, low+.008, high, roof)
	if near:
		# Standing seams follow the same slope as the roof surface.
		for i in range(9):
			var x := -.424 + float(i) * .106
			var a := Vector3(x-.0018, low+.009, -.472)
			var b := Vector3(x+.0018, low+.009, -.472)
			var c := Vector3(x+.0018, high+.001, .212)
			var d := Vector3(x-.0018, high+.001, .212)
			m.quad(a, b, c, d, roof.lightened(.13))
		# Service walkway at the rear of the projection room.
		for x:float in [-.32,-.24,.24,.32]:
			m.box(x,-.308,low+.052,.061,.137,.094,BASE)
			m.box(x,-.308,low+.146,.064,.142,.01,edge)
			for j in 3:
				m.box(x,-.35+.042*j,low+.156,.052,.022,.003,DARK)
	# Service exits on the two solid side walls.
	for n:Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		var t := n.cross(Vector3.UP)
		for i in 2:
			var p:Vector3 = n*.463 + Vector3(0, .045, -.30+float(i)*.29)
			_face(m, p, t, .065, .19, DARK)
			if near:
				_face(m, p+Vector3.UP*.19+n*.001, t, .085, .012, edge)
	_foyer(m, edge, state, near)
	if state == 1:
		# A small repair patch sits on the sloping roof.
		var z0 := -.26
		var z1 := -.11
		var y0 := lerpf(low+.008, high, (z0+.472)/.684)+.002
		var y1 := lerpf(low+.008, high, (z1+.472)/.684)+.002
		m.quad(Vector3(.15,y0,z0), Vector3(.32,y0,z0), Vector3(.32,y1,z1), Vector3(.15,y1,z1), DARK)

static func _wedge(m, x0:float, x1:float, z0:float, z1:float, bottom:float, rear:float, front:float, wall:Color, top:Color):
	# A sloping prism. Both end heights remain above the bottom plane.
	var a := Vector3(x0, bottom, z0)
	var b := Vector3(x1, bottom, z0)
	var c := Vector3(x1, bottom, z1)
	var d := Vector3(x0, bottom, z1)
	var at := Vector3(x0, rear, z0)
	var bt := Vector3(x1, rear, z0)
	var ct := Vector3(x1, front, z1)
	var dt := Vector3(x0, front, z1)
	m.quad(a,b,bt,at,wall)
	m.quad(b,c,ct,bt,wall)
	m.quad(c,d,dt,ct,wall)
	m.quad(d,a,at,dt,wall)
	m.quad(at,bt,ct,dt,top)

static func _face(m, p:Vector3, t:Vector3, w:float, h:float, col:Color, material:=35):
	var a := p-t*w*.5
	var b := p+t*w*.5
	var up := Vector3.UP*h
	m.quad(a,b,b+up,a+up,col,material)

static func _roof(m, x0:float, x1:float, z0:float, z1:float, rear:float, front:float, col:Color):
	# The roof slab has parallel upper and lower slopes.
	var a := Vector3(x0, rear-.022, z0)
	var b := Vector3(x1, rear-.022, z0)
	var c := Vector3(x1, front-.022, z1)
	var d := Vector3(x0, front-.022, z1)
	var up := Vector3.UP*.022
	m.quad(a,b,b+up,a+up,col)
	m.quad(b,c,c+up,b+up,col)
	m.quad(c,d,d+up,c+up,col)
	m.quad(d,a,a+up,d+up,col)
	m.quad(a+up,b+up,c+up,d+up,col)

static func _foyer(m, edge:Color, state:int, near:bool):
	# Low glazed foyer, stepped terrace, and two layers of projecting canopy.
	m.box(0, .315, .025, .86, .235, .43, DARK)
	m.box(0, .355, 0, .91, .345, .027, BASE)
	if near:
		m.box(0, .367, .027, .87, .305, .012, edge)
	var pane_count := 22 if near else 11
	var span := .82 / float(pane_count)
	for col in pane_count:
		var x := -.41 + (float(col)+.5)*span
		for row in (2 if near else 1):
			var y := .05 + float(row)*.19
			var h := .176 if near else .37
			var broken := state > 0 and ((col*7+row*3)%9 < state or (state == 2 and col%3 == 0))
			var p := Vector3(x, y, .434)
			_face(m, p, Vector3.LEFT, span*.91, h, DARK if broken else GLASS.lightened(.015*(col%4)), 35 if broken else m.WINDOW)
		if near and absf(x) < .13:
			_face(m, Vector3(x,.052,.438), Vector3.LEFT, .004, .174, edge)
	for side in [-1,0,1]:
		m.entry(side*2.75/m.metres.x,.439,.04,2.12,state,near,edge,GLASS)
	# Glazed returns keep the foyer readable from the side.
	for n:Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		var t := n.cross(Vector3.UP)
		for i in (3 if near else 2):
			var k := 3 if near else 2
			var p := Vector3(n.x*.432, .05, .206+(float(i)+.5)*.215/float(k))
			_face(m, p, t, .19/float(k), .37, DARK if state else GLASS, 35 if state else m.WINDOW)
	if state == 2:
		# The east end of the canopy has collapsed.
		m.box(-.115, .335, .452, .70, .39, .027, edge)
		m.box(-.115, .355, .479, .73, .35, .014, SIGN.darkened(.18))
		m.box(-.115, .349, .493, .69, .35, .012, edge)
	else:
		m.box(0, .335, .452, .93, .39, .027, edge)
		m.box(0, .355, .479, .96, .35, .014, SIGN.darkened(.18) if state else SIGN)
		m.box(0, .349, .493, .91, .35, .012, edge)
	# Projecting enamel marquee with a four-letter generic cinema sign.
	m.box(0,.485,.49,.324,.06,.159,SIGN.darkened(.23) if state else Color("853a2e"))
	if near and state<2: _letters(m,LETTER if not state else LETTER.darkened(.3))
	if state<2: m.box(0,.485,.649,.33,.068,.008,edge)
	if near:
		for x:float in [-.40, -.19, .19, .40]:
			if state == 2 and x > .3: continue
			m.box(x, .47, .028, .016, .016, .424, edge)
		m.box(0, .50, .506, .35, .012, .007, LETTER.darkened(.25) if state else LETTER)

# КИНО. Keep strokes legible despite the wide lot.
static func _letters(m,col:Color):
	var glyphs:=[
		[[0,0,0,1],[0,.46,1,1],[0,.46,1,0]],
		[[0,0,0,1],[1,0,1,1],[0,0,1,1]],
		[[0,0,0,1],[1,0,1,1],[0,.5,1,.5]],
		[[0,0,0,1],[1,0,1,1],[0,0,1,0],[0,1,1,1]]]
	for i in 4:
		for line:Array in glyphs[i]:
			var origin:=Vector3(-.133+i*.073,.522,.523)
			var a:=origin+Vector3(.047*line[0],.100*line[1],0.)
			var b:=origin+Vector3(.047*line[2],.100*line[3],0.)
			var side:=Vector3(.004 if line[1]!=line[3] else 0.,.011 if line[1]==line[3] else 0.,0.)
			m.quad(a-side,a+side,b+side,b-side,col)
