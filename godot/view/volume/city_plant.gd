extends RefCounted
## Municipal heat and power workshop with exposed rooftop process equipment.
const Damage=preload("res://view/volume/city_damage.gd")
const WALL:=[Color("ae7655"),Color("b28a66"),Color("a96248"),Color("c2a578"),Color("a18d74"),Color("b78e6b"),Color("a9a18b"),Color("9e624b"),Color("a3a18d"),Color("897e6e")]
const ROOF:=Color("57655e")
const BASE:=Color("716e60")
const TRIM:=Color("b49c73")
const IRON:=Color("4c5954")
const PIPE:=Color("777f70")
const RUST:=Color("866044")
const DARK:=Color("343b36")
const GLASS:=Color("49626a")

static func build(m, _floors:int, finish:int, state:int, near:bool):
	var wall:Color=WALL[clampi(finish,0,9)]
	if state==3:
		Damage.ruins(m,wall,finish,near,9)
		return
	var roof:=ROOF
	if state==1:
		wall=wall.darkened(.16)
		roof=roof.darkened(.17)
	elif state==2:
		wall=wall.darkened(.34)
		roof=roof.darkened(.34)
	var h:=.72 if state!=2 else .53
	m.box(0,0,0,.98,.95,.065,BASE)
	m.box(0,0,.065,.958,.928,h-.065,wall)
	for n:Vector3 in [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]:
		var dist:=.465 if absf(n.z)>.5 else .48
		var count:int=clampi(m.bays(n,.9,7.75 if near else 10.),3,11)|1
		var span:float=(.91 if absf(n.z)>.5 else .87)/count
		for i in count:
			var u:=(-.5*count+i+.5)*span
			if n.z>.5 and i==count/2:
				var door_h:float=minf(4.32,m.metres.y*(h-.08)-.33)
				m.loading(0.,dist+.002,.068,4.15,door_h,state,near,IRON)
				if near: m.block(n,0,dist+.011,.068+(door_h+.18)/m.metres.y,5.6/m.metres.x,.038,.024,TRIM)
				continue
			var broken:=state>0 and (i+int(n.x>0))%3==1
			m.panel(n,dist+.002,u-span*.36,u+span*.36,h*.35,h*.81,DARK)
			m.panel(n,dist+.003,u-span*.32,u+span*.32,h*.37,h*.78,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				if not broken:
					m.panel(n,dist+.004,u-span*.012,u+span*.012,h*.37,h*.78,IRON)
					for k in [0.50,0.64]:
						m.panel(n,dist+.004,u-span*.32,u+span*.32,h*k,h*k+.006,IRON)
				m.block(n,u,dist+.008,h*.35,span*.77,.025,.014,TRIM)
		for i in range(count+1):
			var u:=(-.5*count+i)*span
			if near:
				m.block(n,u,dist,.064,span*.11,.022,h-.064,wall.lightened(.06))
			else:
				m.panel(n,dist+.005,u-span*.055,u+span*.055,.064,h,wall.lightened(.06))
		m.panel(n,dist+.008,-.45,.45,h*.88,h*.90,TRIM)
	if state==2:
		m.box(0,0,h,.957,.928,.013,DARK)
		Damage.breach(m,Vector3(.10,h+.013,.03),Vector2(.29,.29),wall,near,91)
		m.box(-.32,0,h,.30,.95,.023,roof)
		_stack(m,-.35,-.27,h+.025,.20,.045,IRON,near)
		_pipe(m,Vector3(-.39,h+.05,.28),Vector3(-.18,h+.05,.28),.025,PIPE,near)
		return
	m.box(0,0,h,.986,.958,.023,TRIM.darkened(.23))
	m.box(0,0,h+.023,.95,.92,.013,roof)
	var y:=h+.036
	# Twin expansion vessels on concrete saddles and a manifold.
	for x:float in [-.24,.07]:
		m.box(x,-.12,y,.21,.22,.026,BASE)
		_pipe(m,Vector3(x,y+.095,-.26),Vector3(x,y+.095,.035),.071,PIPE,near)
		if near:
			for z:float in [-.21,-.02]:
				_pipe(m,Vector3(x,y+.095,z-.008),Vector3(x,y+.095,z+.008),.076,IRON,true)
	_pipe(m,Vector3(-.24,y+.10,.09),Vector3(.33,y+.10,.09),.026,PIPE,near)
	for x:float in [-.24,.07]:
		_pipe(m,Vector3(x,y+.095,.025),Vector3(x,y+.10,.10),.023,IRON,near)
	_stack(m,.34,-.27,y,.255,.043,IRON,near)
	_stack(m,-.40,.30,y,.17,.032,RUST,near)
	if near:
		# Access hatch and the low line of perimeter parapets.
		m.box(.19,.30,y,.16,.16,.025,IRON)
		m.box(.19,.30,y+.025,.14,.14,.009,PIPE)
		for z:float in [-.456,.456]:
			m.box(0,z,y,.95,.013,.027,wall)
		for x:float in [-.472,.472]:
			m.box(x,0,y,.013,.90,.027,wall)

static func _stack(m,x:float,z:float,y:float,h:float,r:float,col:Color,near:bool):
	_pipe(m,Vector3(x,y,z),Vector3(x,y+h,z),r,col,near)
	_pipe(m,Vector3(x,y+h-.014,z),Vector3(x,y+h,z),r*1.25,PIPE,near)
	if near:
		_pipe(m,Vector3(x,y+.035,z),Vector3(x,y+.047,z),r*1.19,BASE,true)

static func _pipe(m,a:Vector3,b:Vector3,r:float,col:Color,near:bool):
	var axis:=(b-a).normalized()
	var tangent:=axis.cross(Vector3.RIGHT if absf(axis.x)<.8 else Vector3.UP).normalized()
	var bitangent:=axis.cross(tangent).normalized()
	var count:=8 if near else 6
	for i in count:
		var t0:=TAU*i/count
		var t1:=TAU*(i+1)/count
		var v0:=(tangent*cos(t0)+bitangent*sin(t0))*r
		var v1:=(tangent*cos(t1)+bitangent*sin(t1))*r
		m.quad(a+v0,a+v1,b+v1,b+v0,col)
		m.triangle(b,b+v0,b+v1,col.lightened(.06))
