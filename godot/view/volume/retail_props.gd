extends RefCounted
## Retail parking and forecourt fixtures. Dimensions in metres, +Z toward street.

const RUBBER := Color("242a29")
const GLASS := Color("374f58")
const TRIM := Color("333e40")
const METAL := Color("8a9693")
const CONCRETE := Color("85877d")
const WHITE := Color("d4d5bf")
const RED := Color("a23e2b")
const YELLOW := Color("d7a832")
const BLUE := Color("266c89")

static func build(m, kind:int, variant:int):
	match kind:
		0: car(m, posmod(variant,5))
		1: cart_shelter(m)
		2: pylon(m, variant)
		3: bins(m)
		4: planter(m)
		5: bollard(m)

static func car(m, v:int):
	var paints := [Color("879898"), Color("a7553e"), Color("536b78"), Color("bcbdb0"), Color("667b64")]
	var paint:Color = paints[v]
	var length:float = [4.65,4.05,4.72,4.93,4.78][v]
	var width:float = [1.83,1.75,1.98,1.96,1.82][v]
	var roof:float = [1.46,1.52,1.78,2.02,1.53][v]
	var half := length*.5
	var w := width*.5
	var belt:float = .91 if v != 2 and v != 3 else 1.08
	# Cross sections define the bumper, bonnet, shoulders and rear deck.
	var zs := [-half,-half+.22,-half*.56,half*.47,half-.23,half]
	var widths := [w*.82,w*.97,w,w,w*.94,w*.80]
	var heights := [belt*.80,belt*.95,belt,belt,belt*.90,belt*.73]
	for i in 5:
		var z0:float=zs[i]
		var z1:float=zs[i+1]
		var a:float=widths[i]
		var b:float=widths[i+1]
		var h0:float=heights[i]
		var h1:float=heights[i+1]
		m.face(Vector3(-a,h0,z0),Vector3(a,h0,z0),Vector3(b,h1,z1),Vector3(-b,h1,z1),paint,38)
		for side:float in [-1.,1.]:
			m.face(Vector3(side*a,.38,z0),Vector3(side*b,.38,z1),Vector3(side*b,h1,z1),Vector3(side*a,h0,z0),paint,38)
	for i:int in [0,5]:
		var z:float=zs[i]
		var a:float=widths[i]
		m.face(Vector3(-a,.38,z),Vector3(a,.38,z),Vector3(a,heights[i],z),Vector3(-a,heights[i],z),paint,38)
	# Passenger cell and inset glazing.
	var back:float = [-half*.72,-half*.86,-half*.88,-half*.93,-half*.88][v]
	var front:float = half*.46
	var topback:float = back + ( .35 if v in [1,2] else .23 if v in [3,4] else .48 )
	var topfront:float = front-.45
	var tw:=w*.77
	var bw:=w*.92
	m.face(Vector3(-tw,roof,topback),Vector3(tw,roof,topback),Vector3(tw,roof,topfront),Vector3(-tw,roof,topfront),paint,38)
	m.face(Vector3(-bw,belt,front),Vector3(bw,belt,front),Vector3(tw,roof,topfront),Vector3(-tw,roof,topfront),GLASS,36)
	m.face(Vector3(bw,belt,back),Vector3(-bw,belt,back),Vector3(-tw,roof,topback),Vector3(tw,roof,topback),GLASS,36)
	for side:float in [-1.,1.]:
		m.face(Vector3(side*bw,belt,back),Vector3(side*bw,belt,front),Vector3(side*tw,roof,topfront),Vector3(side*tw,roof,topback),paint,38)
		var sx:=side*(bw+.012)
		var tx:=side*(tw+.012)
		var mid:=(topback+topfront)*.5
		m.face(Vector3(sx,belt+.055,back+.10),Vector3(sx,belt+.055,mid-.055),Vector3(tx,roof-.055,mid-.055),Vector3(tx,roof-.055,topback+.055),GLASS,36)
		m.face(Vector3(sx,belt+.055,mid+.055),Vector3(sx,belt+.055,front-.10),Vector3(tx,roof-.055,topfront-.045),Vector3(tx,roof-.055,mid+.055),GLASS,36)
		m.box(side*(w+.018),belt-.16,mid-.20,.045,.043,.22,METAL,38)
		m.box(side*(w+.08),belt+.015,front-.12,.23,.13,.26,paint,38)
		for z:float in [-half*.62,half*.62]:
			var wheel_y:float=.34 if v != 2 and v != 3 else .39
			var radius:=wheel_y
			m.tube(Vector3(side*(w-.16),wheel_y,z),Vector3(side*(w+.025),wheel_y,z),radius,radius,RUBBER,12,38)
			m.tube(Vector3(side*(w+.027),wheel_y,z),Vector3(side*(w+.04),wheel_y,z),radius*.57,radius*.57,METAL,10,38)
			m.tube(Vector3(side*(w+.041),wheel_y,z),Vector3(side*(w+.045),wheel_y,z),radius*.21,radius*.21,TRIM,8,38)
	for side:float in [-1.,1.]:
		m.box(side*w*.53,belt*.65,half+.012,w*.48,.16,.04,Color("d7d6ae"),36)
		m.box(side*w*.53,belt*.68,-half-.012,w*.46,.17,.04,RED,36)
	m.box(0,.44,half+.015,w*.58,.13,.035,TRIM,38)
	m.box(0,.43,-half-.02,.37,.13,.03,WHITE,38)

static func cart_shelter(m):
	# Covered return bay with open ends along Z.
	for x:float in [-1.83,1.83]:
		for z:float in [-2.22,0.,2.22]:
			m.box(x,-.04,z,.36,.14,.36,CONCRETE)
			m.tube(Vector3(x,.08,z),Vector3(x,2.48,z),.065,.065,METAL,8)
		m.box(x,.47,0,.07,.07,4.5,METAL,38)
		m.box(x,1.05,0,.07,.07,4.5,METAL,38)
		m.box(x,.58,0,.03,.91,4.40,Color("688481"),36)
	for i in 8:
		var z:float=-2.35+i*.67
		m.box(0,2.48+.18*sin(PI*(i+.5)/8.),z,4.12,.085,.68,BLUE,38)
	m.box(0,2.38,2.60,4.14,.22,.09,BLUE,38)
	# Nesting carts with tapered baskets, tubular chassis and four casters.
	for i in 5:
		var z:float=-1.82+i*.68
		var c:=METAL
		for x:float in [-.43,.43]:
			m.tube(Vector3(x,.21,z-.31),Vector3(x,.21,z+.32),.026,.026,c,6)
			m.tube(Vector3(x,.22,z-.28),Vector3(x,1.06,z-.42),.025,.025,c,6)
			for zz:float in [z-.26,z+.25]:
				m.tube(Vector3(x-.04,.12,zz),Vector3(x+.04,.12,zz),.105,.105,RUBBER,8)
		m.tube(Vector3(-.46,1.06,z-.42),Vector3(.46,1.06,z-.42),.04,.04,BLUE,8)
		for x:float in [-.40,.40]:
			m.tube(Vector3(x,.68,z-.29),Vector3(x*.80,.68,z+.31),.021,.021,c,6)
			m.tube(Vector3(x,1.01,z-.37),Vector3(x*.85,1.01,z+.34),.021,.021,c,6)
			for j in 4:
				var zz:float=z-.30+j*.19
				m.tube(Vector3(x*.88,.69,zz),Vector3(x,1.01,zz),.012,.012,c,5)
		m.tube(Vector3(-.34,1.01,z+.34),Vector3(.34,1.01,z+.34),.021,.021,c,6)
		m.tube(Vector3(-.32,.68,z+.31),Vector3(.32,.68,z+.31),.021,.021,c,6)

static func pylon(m, v:int):
	m.box(0,-.08,0,2.25,.31,1.22,CONCRETE)
	m.box(0,.23,0,1.72,.18,.85,METAL,38)
	m.box(0,.39,0,.82,2.25,.53,TRIM,38)
	m.box(0,2.0,0,2.02,4.12,.56,TRIM,38)
	m.box(0,6.12,0,2.12,.12,.64,METAL,38)
	var panels := [BLUE,Color("af4935"),Color("598069"),Color("be8b38")]
	for side:float in [-1.,1.]:
		var z:float=side*.30
		m.box(0,5.03,z,1.80,.93,.035,BLUE,36)
		# Block P symbol on the parking panel.
		m.box(-.31*side,5.17,z+side*.03,.15,.65,.025,WHITE)
		m.box(-.05*side,5.69,z+side*.03,.43,.13,.025,WHITE)
		m.box(.14*side,5.43,z+side*.03,.13,.30,.025,WHITE)
		m.box(-.05*side,5.40,z+side*.03,.43,.12,.025,WHITE)
		for j in 4:
			var col:Color=panels[posmod(j+v,4)]
			var y:=2.17+j*.67
			m.box(0,y,z,1.80,.56,.036,col,36)
			m.box(-.60,y+.15,z+side*.025,.30,.21,.02,WHITE)
			m.box(.13,y+.23,z+side*.025,.83,.055,.02,WHITE)
			m.box(.02,y+.12,z+side*.025,.61,.045,.02,WHITE)

static func bins(m):
	m.box(0,-.055,0,3.42,.13,1.87,CONCRETE)
	var cols := [Color("50796a"),Color("497388"),Color("707468")]
	for i in 3:
		var x:float=-1.1+i*1.1
		var col:Color=cols[i]
		m.box(x,.19,0,.85,.92,1.07,col,38)
		m.box(x,1.10,0,.94,.12,1.13,TRIM,38)
		m.box(x,1.22,-.09,.78,.045,.78,col,38)
		m.box(x,1.224,.37,.53,.012,.22,RUBBER)
		m.box(x,.76,.543,.30,.22,.023,WHITE)
		for sx:float in [-.34,.34]:
			m.tube(Vector3(x+sx-.05,.15,-.40),Vector3(x+sx+.05,.15,-.40),.14,.14,RUBBER,8)
		m.box(x,1.01,-.57,.50,.06,.13,METAL,38)

static func planter(m):
	m.box(0,-.06,0,4.03,.15,1.62,CONCRETE)
	m.box(0,.09,0,3.92,.51,1.51,CONCRETE)
	m.box(0,.58,0,3.69,.025,1.28,Color("524838"))
	for z:float in [-.74,.74]:
		m.box(0,.56,z,4.04,.10,.14,Color("a3a294"))
	for x:float in [-1.95,1.95]:
		m.box(x,.56,0,.14,.10,1.47,Color("a3a294"))
	# Faceted shrub crowns with varied heights and shades.
	for i in 8:
		var x:float=-1.58+i*.45
		var z:float=.15*sin(i*2.1)
		var h:float=1.14+.17*sin(i*1.7)
		m.tube(Vector3(x,.60,z),Vector3(x,h,z),.028,.018,Color("695641"),5)
		var col:Color=[Color("496a3f"),Color("5b7847"),Color("627d49")][i%3]
		m.tube(Vector3(x,.76,z),Vector3(x,h,z),.15,.36,col,7,35)
		m.tube(Vector3(x,h,z),Vector3(x,h+.27,z),.36,.055,col,7,35)

static func bollard(m):
	m.box(0,-.06,0,.32,.12,.32,CONCRETE)
	m.tube(Vector3(0,.05,0),Vector3(0,.17,0),.15,.15,TRIM,10,38)
	m.tube(Vector3(0,.16,0),Vector3(0,.96,0),.105,.105,YELLOW,10,38)
	m.tube(Vector3(0,.72,0),Vector3(0,.81,0),.108,.108,TRIM,10,38)
	m.tube(Vector3(0,.96,0),Vector3(0,1.02,0),.105,.075,YELLOW,10,38)
