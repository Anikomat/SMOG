extends RefCounted
## Covered district market. A shallow, ribbed barrel vault spans the sales hall.
## The public entrance faces local +Z.

const Damage=preload("res://view/volume/city_damage.gd")
const WALL:=[Color("d2b68b"),Color("b9c1ac"),Color("ba8d73"),Color("d1bd99"),Color("a9b9b6"),Color("c39976"),Color("b6b2a1"),Color("a46b53"),Color("a9b9a4"),Color("94a9ae")]
const RIB:=[Color("80634d"),Color("58756c"),Color("805643"),Color("887252"),Color("597077"),Color("805d48"),Color("716a58"),Color("734737"),Color("587166"),Color("576b78")]
const BASE:=Color("6b6b60")
const DARK:=Color("343c39")
const GLASS:=Color("3b5860")
const ROOF:=Color("62716c")
const SIGN:=Color("d8c696")

static func build(m, _floors:int, finish:int, state:int, near:bool):
	var f:=clampi(finish,0,9)
	var wall:Color=WALL[f]
	var rib:Color=RIB[f]
	if state==3:
		Damage.ruins(m,wall,f,near,9)
		return
	if state:
		wall=wall.darkened(.16 if state==1 else .34)
		rib=rib.darkened(.17 if state==1 else .34)
	var floor_y:float=.24/m.metres.y
	m.box(0,0,-.012,.95,.92,floor_y+.012,BASE)
	m.box(0,0,floor_y,.88,.82,.16-floor_y,wall)
	if state==2:
		m.box(-.305,-.04,.16,.27,.74,.34,wall)
		m.box(.30,-.07,.16,.28,.69,.26,wall)
		m.box(0,-.35,.16,.38,.12,.24,wall)
		Damage.breach(m,Vector3(0,.16,.02),Vector2(.24,.30),wall,near,91)
	else:
		m.box(0,0,.16,.87,.81,.35,wall)
	_front(m,rib,state,near,floor_y)
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT]:
		_windows(m,n,.436,-.38,.38,rib,state,near)
		m.panel(n,.439,-.40,.40,.485,.504,rib)
	# Paired goods shutters and a separate service lintel. The rear face
	# can be eighty metres long even for a twelve-metre-high building.
	var loading_h:float=minf(4.05,m.metres.y*.47-.38)
	for side:float in [-1.,1.]:
		var x:float=side*2.45/m.metres.x
		m.loading(x,-.411,floor_y,3.85,loading_h,state,near,rib)
		var edge:float=5.6/m.metres.x
		_windows(m,Vector3.FORWARD,.411,edge if side>0 else -.408,.408 if side>0 else -edge,rib,state,near)
	_vault(m,rib,state,near)
	if near and state<2:
		# Repeated produce stands, measured from the entrance pavement.
		for side:float in [-1.,1.]:
			for stall in 3:
				var x:float=side*(.29+(stall-1)*2.4/m.metres.x)
				var w:float=2.24/m.metres.x
				var d:float=.86/m.metres.z
				m.box(x,.442,floor_y,w,d,.86/m.metres.y,rib)
				m.box(x,.442,floor_y+.86/m.metres.y,w*1.03,d*1.1,.08/m.metres.y,BASE)
				for j in 3:
					m.box(x+(j-1)*w*.31,.442,floor_y+.94/m.metres.y,w*.28,d*.85,.2/m.metres.y,Color("a79552") if j%2 else Color("ac7046"))

static func _windows(m,n:Vector3,z:float,a:float,b:float,rib:Color,state:int,near:bool):
	var cols:int=m.bays(n,b-a,2.85 if near else 5.)
	var rows:int=clampi(roundi(m.metres.y*.48/3.65),1,4)
	var span:float=(b-a)/cols
	var step:=.454/rows
	for i in cols:
		var u:=a+(i+.5)*span
		for j in rows:
			var y0:=.031+(j+.22)*step
			var y1:=.031+(j+.91)*step
			if state==2 and y1>.38: continue
			var broken:=state>0 and (i%3==1 or state==2)
			var w:=span*.424
			m.panel(n,z,u-w,u+w,y0,y1,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near and not broken:
				m.panel(n,z+.001,u-w,u+w,y0+step*.43,y0+step*.452,rib)
				m.panel(n,z+.001,u-span*.014,u+span*.014,y0,y1,rib)

static func _front(m,rib:Color,state:int,near:bool,floor_y:float):
	var n:=Vector3.BACK
	# Three double doors under a single sign. The original centre line
	# remains clear and usable regardless of the width of the hall.
	var w:float=m.metres.x
	var h:float=m.metres.y
	for s:float in [-1.,1.]:
		_windows(m,n,.411,5.1/w if s>0 else -.413,.413 if s>0 else -5.1/w,rib,state,near)
	for i in range(-1,2):
		m.entry(i*2.86/w,.414,floor_y,2.15,state,near,rib,GLASS)
	m.box(0,.46,0,9.8/w,.094,floor_y,BASE)
	var canopy:=floor_y+2.63/h
	if state<2:
		m.box(0,.446,canopy,10.2/w,.083,.18/h,rib)
		var sign_y:=canopy+.22/h
		m.box(0,.421,sign_y,9.48/w,.028,1.34/h,rib)
		m.panel(n,.436,-4.60/w,4.60/w,sign_y+.065/h,sign_y+1.275/h,Color("455c55"))
		if near: _letters(m,SIGN,sign_y)
		else: m.panel(n,.438,-3.2/w,3.2/w,sign_y+.52/h,sign_y+.73/h,SIGN)
		var sill:=sign_y+1.72/h
		if sill<.42:
			for i in 5:
				var at:float=(i-2)*1.76/w
				m.panel(n,.411,at-.79/w,at+.79/w,sill,.481,GLASS,m.WINDOW)
				if near and sill<.28: m.panel(n,.413,at-.79/w,at+.79/w,.34,.347,rib)

static func _vault(m,rib:Color,state:int,near:bool):
	# Elliptical concrete vault with a glazed gable and raised transverse ribs.
	var segments:=10 if near else 6
	var roof:=ROOF.darkened(.25) if state else ROOF
	for i in segments:
		var a0:=PI*float(i)/segments
		var a1:=PI*float(i+1)/segments
		var x0:=-.47*cos(a0)
		var x1:=-.47*cos(a1)
		var y0:=.51+.43*sin(a0)
		var y1:=.51+.43*sin(a1)
		# Front and rear triangular strips avoid collapsed vertices at the ends.
		for z:float in [-.409,.409]:
			var p:=Vector3(x0*.925,.51,z)
			var q:=Vector3(x1*.925,.51,z)
			var r:=Vector3(x1*.925,.51+(y1-.51)*.94,z)
			var s:=Vector3(x0*.925,.51+(y0-.51)*.94,z)
			var broken:=state==2 or (state==1 and i%4==1)
			var col:=DARK if broken else GLASS
			var mat:int=35 if broken else m.WINDOW
			if i==0: m.triangle(p,q,r,col,mat)
			elif i==segments-1: m.triangle(p,q,s,col,mat)
			else: m.quad(p,q,r,s,col,mat)
		# Narrow steel mullions divide both glazed gables above the entrance.
		if near and i>0 and state<2:
			for face:float in [-1.,1.]:
				var n:=Vector3.BACK*face
				m.panel(n,.410,x0*.925-.0018,x0*.925+.0018,.51,.51+(y0-.51)*.94,rib)
		# A missing section of the vault exposes the interior in stage two.
		for j in 4:
			if state==2 and j in [1,2] and i in range(2,segments-1): continue
			var z0:float=-.46+j*.23
			var z1:=z0+.23
			m.quad(Vector3(x0,y0,z0),Vector3(x1,y1,z0),Vector3(x1,y1,z1),Vector3(x0,y0,z1),roof)
		if near:
			for z:float in [-.46,-.23,0.,.23,.46]:
				if state==2 and absf(z)<.22: continue
				m.quad(Vector3(x0,y0+.003,z-.005),Vector3(x1,y1+.003,z-.005),Vector3(x1,y1+.003,z+.005),Vector3(x0,y0+.003,z+.005),rib)
	if near:
		# Divide the glass arch into manufacturable lights. Fit each bar
		# within the ellipse so it cannot protrude beyond the roof.
		for side:float in [-1.,1.]:
			var n:=Vector3.BACK*side
			var count:=roundi(m.metres.x*.82/2.43)
			for j in range(1,count):
				var x:float=(float(j)/count-.5)*.85
				var y:=.51+.38*sqrt(maxf(0.,1.-pow(x/.429,2.)))
				m.panel(n,.411,x-.001,x+.001,.51,y,rib)
			var rows:=maxi(2,roundi(m.metres.y*.39/2.26))
			for j in range(1,rows):
				var y:=float(j)/rows
				var x:=.418*sqrt(1.-y*y)
				m.panel(n,.412,-x,x,.51+y*.39,.51+y*.39+.004,rib)
	# Eaves and the front arch remain visible in the distant model.
	for i in segments:
		var a0:=PI*float(i)/segments
		var a1:=PI*float(i+1)/segments
		var p:=Vector3(-.47*cos(a0),.51+.43*sin(a0),.461)
		var q:=Vector3(-.47*cos(a1),.51+.43*sin(a1),.461)
		var r:=Vector3(-.445*cos(a1),.51+.404*sin(a1),.461)
		var s:=Vector3(-.445*cos(a0),.51+.404*sin(a0),.461)
		m.quad(p,q,r,s,rib)
	for x:float in [-.45,.45]:
		m.box(x,0,.485,.04,.92,.031,rib)

static func _letters(m,col:Color,y:float):
	# РЫНОК
	var glyphs:=[[[0,0,0,1],[0,1,1,1],[1,1,1,.53],[1,.53,0,.53]],[[0,0,0,1],[0,.48,.62,.48],[.62,.48,.62,0],[.62,0,0,0],[1,0,1,1]],[[0,0,0,1],[1,0,1,1],[0,.5,1,.5]],[[0,0,0,1],[0,1,1,1],[1,1,1,0],[1,0,0,0]],[[0,0,0,1],[0,.48,1,1],[0,.48,1,0]]]
	for i in glyphs.size():
		for line:Array in glyphs[i]:
			var a:=Vector3(-3.49+i*1.5+line[0]*.96,.23+line[1]*.88,0.)
			var b:=Vector3(-3.49+i*1.5+line[2]*.96,.23+line[3]*.88,0.)
			var d:Vector3=(b-a).normalized().cross(Vector3.BACK)*.065
			var origin:=Vector3(0.,y,.438)
			var unit:Vector3=Vector3.ONE/m.metres
			m.quad(origin+(a-d)*unit,origin+(b-d)*unit,origin+(b+d)*unit,origin+(a+d)*unit,col)
