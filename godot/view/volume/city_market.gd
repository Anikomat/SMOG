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
	m.box(0,0,-.012,.95,.92,.057,BASE)
	# Masonry plinth and glazed clerestory walls.
	m.box(0,0,.045,.88,.82,.115,wall)
	if state==2:
		m.box(-.305,-.04,.16,.27,.74,.34,wall)
		m.box(.30,-.07,.16,.28,.69,.26,wall)
		m.box(0,-.35,.16,.38,.12,.24,wall)
		Damage.breach(m,Vector3(0,.16,.02),Vector2(.24,.30),wall,near,91)
	else:
		m.box(0,0,.16,.87,.81,.35,wall)
	_front(m,wall,rib,state,near)
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT]:
		var count:=6 if near else 3
		for i in count:
			var step:=.76/float(count)
			var u:=-.38+(i+.5)*step
			var broken:=state>0 and (i%3==1 or state==2)
			m.panel(n,.436,u-step*.41,u+step*.41,.19,.475 if state<2 else .38,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				m.block(n,u,.439,.177,step*.94,.018,.018,rib)
				if not broken:
					m.panel(n,.439,u-step*.41,u+step*.41,.36,.369,rib)
		m.panel(n,.439,-.40,.40,.485,.504,rib)
	# Rear service doors.
	m.panel(Vector3.FORWARD,.411,-.13,.13,.05,.40,DARK)
	if near:
		m.panel(Vector3.FORWARD,.413,-.008,.008,.055,.395,rib)
		m.panel(Vector3.FORWARD,.413,-.12,.12,.33,.342,rib)
	_vault(m,rib,state,near)
	if near and state<2:
		# Sheltered produce counters visible in the foyer.
		for x:float in [-.32,.32]:
			m.box(x,.445,.045,.17,.09,.09,rib)
			m.box(x,.445,.135,.18,.10,.014,BASE)
			for j in 3:
				m.box(x-.054+j*.054,.452,.149,.044,.058,.024,Color("a79552") if j%2 else Color("ac7046"))

static func _front(m, _wall:Color, rib:Color, state:int, near:bool):
	var n:=Vector3.BACK
	for s:float in [-1.,1.]:
		var count:=3 if near else 2
		for i in count:
			var step:=.29/float(count)
			var u:=s*(.12+(i+.5)*step)
			var broken:=state>0 and ((i+int(s>0))%3==1 or state==2)
			m.panel(n,.411,u-step*.40,u+step*.40,.17,.465 if state<2 else .36,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				m.panel(n,.414,u-step*.40,u+step*.40,.16,.178,rib)
				if not broken: m.panel(n,.414,u-step*.40,u+step*.40,.33,.339,rib)
	m.panel(n,.414,-.105,.105,.045,.435,DARK)
	for u:float in [-.049,.049]:
		if state<2:
			m.panel(n,.417,u-.041,u+.041,.073,.413,GLASS,m.WINDOW)
		if near:
			m.panel(n,.420,u-.033,u+.033,.19,.202,rib)
	m.box(0,.464,0,.26,.092,.045,BASE)
	# Enamel sign above the door, under the vault.
	if state<2:
		m.box(0,.418,.465,.42,.034,.087,rib)
		m.panel(n,.436,-.20,.20,.47,.545,Color("455c55"))
		if near: _letters(m,SIGN)
		else: m.panel(n,.438,-.15,.15,.495,.513,SIGN)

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

static func _letters(m,col:Color):
	# РЫНОК
	var glyphs:=[[[0,0,0,1],[0,1,1,1],[1,1,1,.53],[1,.53,0,.53]],[[0,0,0,1],[0,.48,.62,.48],[.62,.48,.62,0],[.62,0,0,0],[1,0,1,1]],[[0,0,0,1],[1,0,1,1],[0,.5,1,.5]],[[0,0,0,1],[0,1,1,1],[1,1,1,0],[1,0,0,0]],[[0,0,0,1],[0,.48,1,1],[0,.48,1,0]]]
	for i in glyphs.size():
		for line:Array in glyphs[i]:
			var a:=Vector3(-.151+i*.064+line[0]*.041,.481+line[1]*.050,.438)
			var b:=Vector3(-.151+i*.064+line[2]*.041,.481+line[3]*.050,.438)
			var d:Vector3=(b-a).normalized().cross(Vector3.BACK)*.003
			m.quad(a-d,b-d,b+d,a+d,col)
