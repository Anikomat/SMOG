extends RefCounted
## Painted steel and timber installations for apartment courtyards.
const RED:=Color("b44330")
const OCHRE:=Color("deb248")
const BLUE:=Color("3e7591")
const STEEL:=Color("adb2aa")
const WOOD:=Color("956837")

static func slides(m):
	# A roofed play tower with an inclined chute and rung ladder.
	for x:float in [-.76,.76]:
		for z:float in [-.76,.76]:
			m.box(x,-.1,z,.12,3.48,.12,BLUE,38)
		for y:float in [1.92,2.35]:
			m.box(x,y,0,.1,.11,1.52,OCHRE,38)
		for z:float in [-.4,0.,.4]:
			m.box(x,1.5,z,.08,.9,.08,RED,38)
	m.box(0,1.39,0,1.65,.16,1.66,WOOD,40)
	for i in 4:
		var a:=Vector3(-1.14,3.2,-1.14).rotated(Vector3.UP,i*PI*.5)
		var b:=a.rotated(Vector3.UP,PI*.5)
		m.face(a,b,Vector3.UP*4.,a,RED if i%2 else OCHRE,38)
	for x:float in [-.5,.5]:
		m.tube(Vector3(x,0,-1.92),Vector3(x,1.58,-.73),.067,.067,RED)
		m.tube(Vector3(x,1.55,.78),Vector3(x,.27,3.63),.078,.078,BLUE)
	for j in 6:
		var y:=.2+j*.235
		m.box(0,y,-1.92+y*.75,1.,.085,.22,OCHRE)
	var a:=Vector3(-.49,1.54,.78)
	var b:=Vector3(-.49,.25,3.63)
	m.face(a,b,b+Vector3.RIGHT*.98,a+Vector3.RIGHT*.98,STEEL,38)
	m.box(0,.19,3.86,1.,.066,.49,STEEL,38)

static func swings(m):
	for x:float in [-2.28,2.28]:
		for z:float in [-1.35,1.35]:
			m.tube(Vector3(x,-.07,z),Vector3(x,3.,0),.078,.078,BLUE)
		m.box(x,1.15,0,.095,.09,1.69,RED,38)
	m.tube(Vector3(-2.45,3.,0),Vector3(2.45,3.,0),.09,.09,RED)
	for x:float in [-1.,1.]:
		for dx:float in [-.37,.37]:
			m.tube(Vector3(x+dx,.55,0),Vector3(x+dx,3.,0),.026,.026,STEEL,5)
		m.box(x,.5,0,.82,.09,.43,OCHRE,40)
	# A low timber sandpit, separated from the swept path of the swings.
	m.box(0,.015,4.82,4.4,.12,3.36,Color("cab27f"))
	for side:float in [-1.,1.]:
		m.box(2.2*side,0,4.82,.23,.34,3.56,WOOD,40)
		m.box(0,0,4.82+1.68*side,4.4,.34,.23,WOOD,40)
		for x:float in [-2.,2.]:
			m.box(x,.34,4.82+1.48*side,.73,.085,.68,OCHRE if x*side>0 else RED,40)
