extends RefCounted
## Municipal fire station. The lookout rises above the rear corner of the appliance hall.
const Damage=preload("res://view/volume/city_damage.gd")
const WALL:=[Color("b17856"),Color("b56a49"),Color("a95b42"),Color("c1946a"),Color("a97859"),Color("c5aa83"),Color("ada18b"),Color("a36249"),Color("a8a28e"),Color("908577")]
const RED:=Color("944936")
const TRIM:=Color("c6ae80")
const ROOF:=Color("56635b")
const BASE:=Color("747265")
const DARK:=Color("333a35")
const GLASS:=Color("496169")
const IRON:=Color("545d53")

static func build(m, _floors:int, finish:int, state:int, near:bool):
	var wall:Color=WALL[clampi(finish,0,9)]
	if state==3:
		Damage.ruins(m,wall,finish,near,10)
		return
	var roof:=ROOF
	if state==1:
		wall=wall.darkened(.16)
		roof=roof.darkened(.17)
	elif state==2:
		wall=wall.darkened(.34)
		roof=roof.darkened(.34)
	var h:=.69 if state!=2 else .49
	# Open central appliance bay, thick masonry wings and a rear wall.
	m.box(0,0,0,.98,.96,.055,BASE)
	m.box(-.315,0,.055,.344,.93,h-.055,wall)
	m.box(.315,0,.055,.344,.93,h-.055,wall)
	m.box(0,-.42,.055,.29,.09,h-.055,wall)
	# One open appliance bay and two closed shutters. Do not stretch the
	# truck or the garage doors when the station occupies an industrial lot.
	var w:float=m.metres.x
	var y:float=.055+minf(4.25,m.metres.y*(h*.79-.055))/m.metres.y
	m.box(0,.425,y,.29,.085,h-y,wall)
	m.box(0,.465,y,.30,.035,.022,TRIM)
	var half:=2.33/w
	for side:float in [-1.,1.]:
		m.box(side*(.143+half)*.5,.425,.055,.143-half,.075,y-.055,wall)
		m.box(side*half,.463,.055,.24/w,.028,y-.055,TRIM)
		if w>55.:
			m.loading(side*5.55/w,.464,.055,4.15,(y-.055)*m.metres.y-.19,state,near,RED)
	for n:Vector3 in [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]:
		var frontback:=absf(n.z)>.5
		var dist:=.466 if frontback else .488
		var count:int=clampi(m.bays(n,.9,6.4 if near else 10.),4,14)
		var span:float=(.90 if frontback else .87)/count
		for i in count:
			var u:=(-.5*count+i+.5)*span
			if n.z>.5 and absf(u)<.143+span*.35: continue
			var broken:=state>0 and (i+int(n.x>0))%4==1
			m.panel(n,dist+.001,u-span*.35,u+span*.35,h*.38,h*.79,DARK)
			m.panel(n,dist+.002,u-span*.30,u+span*.30,h*.40,h*.76,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				if not broken:
					m.panel(n,dist+.003,u-span*.012,u+span*.012,h*.40,h*.76,IRON)
					m.panel(n,dist+.003,u-span*.30,u+span*.30,h*.57,h*.58,IRON)
				m.block(n,u,dist+.009,h*.38,span*.77,.025,.015,TRIM)
		# Continuous plinth and alternating brick courses.
		if n.z>.5:
			for u:float in [-.32,.32]:
				m.panel(n,dist+.005,u-.15,u+.15,h*.13,h*.19,RED if state==0 else RED.darkened(.28))
		else:
			m.panel(n,dist+.005,-.45,.45,h*.13,h*.19,RED if state==0 else RED.darkened(.28))
		m.panel(n,dist+.006,-.45,.45,h*.88,h*.91,TRIM)
	if state==2:
		m.box(0,0,h,.96,.93,.014,DARK)
		Damage.breach(m,Vector3(-.08,h+.014,.03),Vector2(.27,.32),wall,near,104)
		m.box(.32,-.18,h,.30,.56,.022,roof)
		_tower(m,.32,-.27,h+.022,wall,roof,true,near)
	else:
		m.box(0,0,h,.99,.965,.023,TRIM.darkened(.24))
		m.box(0,0,h+.023,.957,.93,.018,roof)
		if near:
			for z:float in [-.462,.462]:
				m.box(0,z,h+.04,.96,.014,.023,wall)
			for x:float in [-.475,.475]:
				m.box(x,0,h+.04,.014,.91,.023,wall)
		_tower(m,.32,-.27,h+.04,wall,roof,false,near)
	var first:int=m.vertices.size()
	_engine(m,state,near)
	m.fit_prop(first,Vector3(0.,.068,.32),Vector3(.12,.345,.52),Vector3(2.48,3.04,7.92))
	if near:
		# Recessed enamel sign above the main entrance.
		m.box(0,.471,h*.87,.22,.014,h*.085,RED if state==0 else DARK)
		m.panel(Vector3.BACK,.480,-.069,.069,h*.895,h*.91,TRIM)
		# Front wall lamps on either side of the bay.
		for x:float in [-.19,.19]:
			m.box(x,.475,h*.71,.027,.026,.032,IRON)
			m.box(x,.49,h*.715,.018,.012,.019,TRIM)

static func _tower(m,x:float,z:float,y:float,wall:Color,roof:Color,broken:bool,near:bool):
	var top:=.995 if not broken else .84
	var shaft:=top-.12
	m.box(x,z,y,.225,.245,shaft-y,wall)
	m.box(x,z,shaft,.252,.268,.018,TRIM)
	m.box(x,z,shaft+.018,.23,.245,.072,wall.darkened(.07))
	for n:Vector3 in [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]:
		var t:=n.cross(Vector3.UP)
		var dist:=.123 if absf(n.z)>.5 else .115
		var p:=Vector3(x,shaft+.025,z)+n*(dist+.001)
		var a:=p-t*.082
		var b:=p+t*.082
		var up:=Vector3.UP*.052
		m.quad(a,b,b+up,a+up,DARK if broken else GLASS,35 if broken else m.WINDOW)
		if near:
			m.quad(p-t*.004+n*.001,p+t*.004+n*.001,p+t*.004+up+n*.001,p-t*.004+up+n*.001,IRON)
	m.box(x,z,shaft+.09,.254,.27,.012,TRIM)
	# Hipped cap with a short ridge.
	var y0:=shaft+.102
	var a:=Vector3(x-.13,y0,z-.137)
	var b:=Vector3(x+.13,y0,z-.137)
	var c:=Vector3(x+.13,y0,z+.137)
	var d:=Vector3(x-.13,y0,z+.137)
	var r:=Vector3(x,y0+.018,z-.042)
	var s:=Vector3(x,y0+.018,z+.042)
	m.triangle(a,b,r,roof)
	m.quad(b,c,s,r,roof)
	m.triangle(c,d,s,roof.lightened(.05))
	m.quad(d,a,r,s,roof.darkened(.12))

static func _engine(m,state:int,near:bool):
	# Short municipal pumper parked in the open central bay.
	var body:=RED if state==0 else RED.darkened(.30)
	m.box(0,.06,.105,.113,.52,.19,body)
	m.box(0,.225,.29,.112,.19,.105,body)
	m.box(0,.225,.395,.12,.20,.018,TRIM if state==0 else BASE)
	m.panel(Vector3.BACK,.322,-.045,.045,.305,.375,DARK if state else GLASS,35 if state else m.WINDOW)
	m.box(0,.323,.127,.12,.016,.025,IRON)
	if near:
		m.panel(Vector3.BACK,.333,-.032,.032,.17,.22,DARK)
		for x:float in [-.045,.045]:
			m.box(x,.331,.19,.018,.012,.024,TRIM)
		for x:float in [-.056,.056]:
			for z:float in [-.12,.24]:
				m.box(x,z,.068,.014,.058,.066,DARK)
		m.box(0,-.08,.30,.076,.32,.022,IRON)
