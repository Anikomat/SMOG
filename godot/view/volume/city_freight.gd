extends RefCounted
## Rail-side freight store. Local +Z faces the loading court.
const Damage=preload("res://view/volume/city_damage.gd")
const WALL:=[Color("ad7352"),Color("ae7957"),Color("a45d46"),Color("b68b67"),Color("a56e51"),Color("c0aa85"),Color("a79d87"),Color("a36950"),Color("a9a089"),Color("8d8975")]
const ROOF:=Color("566460")
const STONE:=Color("827b68")
const TRIM:=Color("bd9c70")
const STEEL:=Color("4c5954")
const DARK:=Color("333b38")
const GLASS:=Color("49636a")
const WOOD:=Color("796047")

static func build(m, _floors:int, finish:int, state:int, near:bool):
	var wall:Color=WALL[clampi(finish,0,9)]
	if state==3:
		Damage.ruins(m,wall,finish,near,8)
		return
	var roof:=ROOF
	if state==1:
		wall=wall.darkened(.15)
		roof=roof.darkened(.16)
	elif state==2:
		wall=wall.darkened(.34)
		roof=roof.darkened(.33)
	var h:=.77 if state!=2 else .55
	# Raised loading platform, enclosed store and a recessed central door.
	m.box(0,0,0,.98,.96,.075,STONE)
	m.box(-.324,-.005,.075,.326,.924,h-.075,wall)
	m.box(.324,-.005,.075,.326,.924,h-.075,wall)
	m.box(0,-.135,.075,.328,.664,h-.075,wall)
	m.box(0,.327,h*.75,.328,.28,h*.25,wall)
	# Retain the recessed dock. A long warehouse fits several truck bays.
	var loading_h:float=minf(4.1,m.metres.y*(h*.75-.077)-.28)
	var lanes:=clampi(floori(.294*m.metres.x/5.8),1,5)
	for i in lanes:
		var x:=((i+.5)/lanes-.5)*.294
		m.loading(x,.20,.077,3.72,loading_h,state,near,STEEL)
	for n:Vector3 in [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]:
		var long_side:=absf(n.z)>.5
		var dist:=.468 if long_side else .489
		var count:int=clampi(m.bays(n,.94,6.8 if near else 10.),4,15)
		var span:float=(.94 if long_side else .90)/count
		for i in count:
			var u:=(-.5*count+i+.5)*span
			var damaged:=state>0 and (i+int(n.x>0))%4==1
			if n.z>0 and absf(u)<.163+span*.35: continue
			m.panel(n,dist+.001,u-span*.35,u+span*.35,h*.43,h*.78,DARK)
			m.panel(n,dist+.002,u-span*.31,u+span*.31,h*.45,h*.75,DARK if damaged else GLASS,35 if damaged else m.WINDOW)
			if near:
				if not damaged:
					m.panel(n,dist+.003,u-span*.014,u+span*.014,h*.45,h*.75,STEEL)
					m.panel(n,dist+.003,u-span*.31,u+span*.31,h*.59,h*.605,STEEL)
				m.block(n,u,dist+.009,h*.425,span*.77,.024,.016,TRIM)
		for i in range(count+1):
			var u:=(-.5*count+i)*span
			if n.z>0 and absf(u)<.20: continue
			if near:
				m.block(n,u,dist,h*.10,span*.13,.023,h*.90,wall.lightened(.055))
			else:
				m.panel(n,dist+.006,u-span*.065,u+span*.065,h*.10,h,wall.lightened(.055))
		# A pale string course under the cornice.
		m.panel(n,dist+.008,-.46,.46,h*.86,h*.885,TRIM)
	if near:
		m.block(Vector3.BACK,0,.478,h*.75,.39,.047,.023,TRIM)
		# Door tracks and a small loading dock canopy.
		for x:float in [-.154,.154]:
			m.box(x,.204,.078,.014,.025,h*.66,STEEL)
		m.box(0,.491,h*.78,.38,.075,.013,STEEL)
		for x:float in [-.405,.405]:
			m.box(x,.489,.076,.035,.025,.040,DARK)
	if state==2:
		m.box(0,0,h,.965,.92,.012,DARK)
		Damage.breach(m,Vector3(.04,h+.012,0),Vector2(.24,.31),wall,near,87)
		_roof(m,-.49,-.16,h+.012,roof,near)
		_roof(m,.22,.49,h+.012,roof,near)
	else:
		m.box(0,0,h,1.,.97,.018,TRIM.darkened(.20))
		_roof(m,-.5,.5,h+.018,roof,near)

static func _roof(m,x0:float,x1:float,y:float,c:Color,near:bool):
	var a:=Vector3(x0,y,-.485)
	var b:=Vector3(x1,y,-.485)
	var d:=Vector3(x0,y+.19,0)
	var e:=Vector3(x1,y+.19,0)
	var f:=Vector3(x0,y,.485)
	var g:=Vector3(x1,y,.485)
	m.quad(a,b,e,d,c)
	m.quad(d,e,g,f,c.lightened(.04))
	m.triangle(a,d,f,c.darkened(.18))
	m.triangle(b,g,e,c.darkened(.18))
	if near:
		for i in range(1,9):
			var x:=lerpf(x0,x1,i/9.)
			for sign_z:float in [-1.,1.]:
				var p:=Vector3(x,y+.002,sign_z*.485)
				var q:=Vector3(x,y+.192,0)
				m.quad(p,p+Vector3.RIGHT*.003,q+Vector3.RIGHT*.003,q,STEEL)
		m.box((x0+x1)*.5,0,y+.184,x1-x0,.025,.012,STEEL)
