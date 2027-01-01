extends RefCounted
## Stone street houses with pitched metal roofs. Local +Z faces the street.
## Coordinates are normalized to the same lot bounds as city_frontage.
const Damage=preload("res://view/volume/city_damage.gd")
const WALLS:=[Color("c5ad86"),Color("d3bfa1"),Color("a97c62"),Color("a9b0a0")]
const STONES:=[Color("e3d1ab"),Color("e5d9c1"),Color("d0ad8a"),Color("d3d1b5")]
const BASES:=[Color("82705e"),Color("8d8170"),Color("765c4e"),Color("737b70")]
const ROOFS:=[Color("536962"),Color("626d71"),Color("705c4e"),Color("58686b")]
const GLASS:=Color("43565a")
const DARK:=Color("363b36")
const METAL:=Color("727c71")
const DOOR:=Color("485c53")

static func front(m,x0:float,x1:float,y0:float,y1:float,z:float,c:Color,mat:=35):
	m.quad(Vector3(x0,y0,z),Vector3(x1,y0,z),Vector3(x1,y1,z),Vector3(x0,y1,z),c,mat)

static func build(m,floors:int,finish:int,state:int,near:bool):
	var f:=posmod(finish,4)
	var wall:Color=WALLS[f]
	var stone:Color=STONES[f]
	var base:Color=BASES[f]
	var roof:Color=ROOFS[f]
	if state==3:
		Damage.ruins(m,wall,f,near,16)
		return
	if state:
		var soot:=.13 if state==1 else .29
		wall=wall.darkened(soot)
		stone=stone.darkened(soot)
		base=base.darkened(soot)
		roof=roof.darkened(soot)
	var levels:=clampi(floors,3,4)
	var ground:=.225
	var cornice:=.785
	var rise:=(cornice-ground)/float(levels-1)
	m.box(0,0,0,1.,.82,.064,base)
	m.box(0,0,.064,.998,.818,cornice-.064,wall)
	m.box(0,0,.064,.999,.821,ground-.064,base)
	m.box(0,0,ground-.012,1.,.838,.018,stone)
	# Retain the centre arch and repeat smaller shopfronts on long blocks.
	var bays:=clampi(roundi(m.metres.x/7.2),5,13)|1
	var height:float=m.metres.y
	var half:float=minf(1.96/m.metres.x,.37/bays)
	for i in bays:
		var x:float=(i+.5)/bays-.5
		var door:=i==bays/2
		var floor_y:=.22/height if door else .063
		var spring:=floor_y+2.15/height if door else .156
		var w:float=1.06/m.metres.x if door else half
		arch(m,x,w,floor_y,spring,minf(.048,.4/height) if door else .048,.421,stone,DOOR if door else GLASS,near,state>0 and (i+f)%3<state)
		if near and door and state<2: front(m,x-.001,x+.001,floor_y,spring,.425,METAL)
	if near:
		# Horizontal courses and staggered joints on the plinth.
		for j in 3:
			var y:=.073+j*.043
			front(m,-.496,.496,y,y+.002,.420,base.darkened(.22))
		for i in 10:
			var x:float=-.48+i*.10
			front(m,x,x+.002,.067,.087,.420,base.darkened(.18))
	for j in range(levels-1):
		var y:=ground+j*rise
		if j>0 or f in [0,2]:
			m.box(0,0,y,1.,.832,.006,stone)
		var cols:=clampi(roundi(m.metres.x/4.35),7,19)
		for i in cols:
			var x:float=(i+.5)/cols-.5
			var w:float=minf(.24/cols,.91/m.metres.x)
			var bottom:=y+rise*.19
			var top:=y+rise*.81
			var broken:=state>0 and (i*7+j*3+f)%9<state*2
			if near:
				front(m,x-w-.010,x+w+.010,bottom-.006,top+.006,.411,stone)
			front(m,x-w,x+w,bottom,top,.414,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				front(m,x-w-.013,x+w+.013,bottom-.009,bottom-.004,.421,stone)
				if not broken:
					front(m,x-.002,x+.002,bottom,top,.416,stone)
					front(m,x-w,x+w,top-rise*.17,top-rise*.17+.003,.416,stone)
				if f in [0,1] and j==0:
					# Projecting lintel and triangular pediment.
					front(m,x-w-.014,x+w+.014,top+.008,top+.014,.421,stone)
					m.triangle(Vector3(x-w-.012,top+.014,.421),Vector3(x+w+.012,top+.014,.421),Vector3(x,top+.027,.421),stone)
			# Rear windows face the service court.
			m.panel(Vector3.FORWARD,.4105,-x-w,-x+w,bottom,top,DARK if broken else GLASS,35 if broken else m.WINDOW)
		if near:
			for x:float in [-.49,-.30,.30,.49]:
				front(m,x-.005,x+.005,y+.007,y+rise-.008,.413,stone.darkened(.08))
			if f in [1,2]:
				front(m,-.49,.49,y+rise*.09,y+rise*.105,.411,wall.darkened(.18))
	# Layered cornice and a steep, four-sided standing-seam roof.
	m.box(0,0,cornice-.014,1.01,.841,.018,stone)
	m.box(0,0,cornice+.004,1.045,.859,.012,stone)
	var e:=cornice+.016
	var peak:=.992
	var a:=Vector3(-.515,e,.427)
	var b:=Vector3(.515,e,.427)
	var c:=Vector3(.515,e,-.427)
	var d:=Vector3(-.515,e,-.427)
	var p:=Vector3(-.43,peak,.24)
	var q:=Vector3(.43,peak,.24)
	var r:=Vector3(.43,peak,-.24)
	var t:=Vector3(-.43,peak,-.24)
	m.quad(a,b,q,p,roof)
	m.quad(b,c,r,q,roof.darkened(.08))
	m.quad(c,d,t,r,roof)
	m.quad(d,a,p,t,roof.darkened(.08))
	m.quad(p,q,r,t,roof.lightened(.04))
	# Dormers follow the slope; their pediments remain in the far mesh.
	for i in 3:
		var x:float=-.31+i*.31
		if state==2 and i==2: continue
		m.box(x,.351,e+.034,.092,.062,.059,stone)
		front(m,x-.030,x+.030,e+.042,e+.087,.383,GLASS,m.WINDOW)
		m.triangle(Vector3(x-.055,e+.093,.389),Vector3(x+.055,e+.093,.389),Vector3(x,e+.116,.389),roof)
		if near:
			front(m,x-.002,x+.002,e+.042,e+.087,.385,stone)
			m.quad(Vector3(x-.055,e+.093,.389),Vector3(x,e+.116,.389),Vector3(x,e+.116,.312),Vector3(x-.055,e+.093,.312),roof)
			m.quad(Vector3(x,e+.116,.389),Vector3(x+.055,e+.093,.389),Vector3(x+.055,e+.093,.312),Vector3(x,e+.116,.312),roof)
	if near:
		for i in 12:
			var x:float=-.49+i*.089
			var tx:=x*.83
			m.quad(Vector3(x,e+.001,.427),Vector3(x+.003,e+.001,.427),Vector3(tx+.003,peak+.001,.24),Vector3(tx,peak+.001,.24),roof.lightened(.19))
	# Brick chimney stacks and caps, with a slight setback from the ridge.
	for x:float in [-.34,.31]:
		if state==2 and x>0: continue
		m.box(x,-.13,peak-.008,.047,.078,.048,base)
		m.box(x,-.13,peak+.040,.062,.087,.010,stone)

static func arch(m,x:float,w:float,bottom:float,spring:float,r:float,z:float,stone:Color,glass:Color,near:bool,broken:bool):
	front(m,x-w,x+w,bottom,spring,z, DARK if broken else glass,35 if broken else m.WINDOW)
	var n:=6 if near else 4
	for i in n:
		var a:=PI*i/n
		var b:=PI*(i+1)/n
		var p:=Vector3(x+cos(a)*w,spring+sin(a)*r,z)
		var q:=Vector3(x+cos(b)*w,spring+sin(b)*r,z)
		m.triangle(Vector3(x,spring,z),p,q,DARK if broken else glass,35 if broken else m.WINDOW)
		if near:
			var u:=Vector3(x+cos(a)*(w+.009),spring+sin(a)*(r+.009),z+.002)
			var v:=Vector3(x+cos(b)*(w+.009),spring+sin(b)*(r+.009),z+.002)
			m.quad(p+Vector3.BACK*.002,q+Vector3.BACK*.002,v,u,stone)
	if near:
		front(m,x-w-.009,x-w,bottom,spring,z+.002,stone)
		front(m,x+w,x+w+.009,bottom,spring,z+.002,stone)
		if not broken:
			front(m,x-.002,x+.002,bottom,spring,z+.003,stone)
