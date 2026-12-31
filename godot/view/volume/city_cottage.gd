extends RefCounted
## Timber garden houses. The short eaves, carved window aprons and the
## rain hood above the porch all fit inside the authored lot.
const Damage=preload("res://view/volume/city_damage.gd")
const BOARDS:=[Color("729798"),Color("a38453"),Color("868f68"),Color("9a5a43"),Color("697f99")]
const TIN:=[Color("516756"),Color("6d4241"),Color("685d55"),Color("536470"),Color("64564f")]
const IVORY:=Color("efe0b8")
const BRICK:=Color("874d3c")
const GLASS:=Color("46586a")
const BASE:=Color("777468")

static func build(m,_floors:int,finish:int,state:int,near:bool):
	var i:=posmod(finish-1,5)
	var wall:Color=BOARDS[i]
	var tin:Color=TIN[i]
	if state==3:
		Damage.ruins(m,wall,i,near,7)
		return
	var soot:=.19*state
	wall=wall.darkened(soot)
	tin=tin.darkened(soot*.8)
	var trim:=IVORY.darkened(soot)
	m.box(0,0,-.015,.946,.826,.11,BASE)
	m.box(0,0,.092,.93,.805,.503,wall)
	var ridge:=.925
	var eave:=.595
	var left:=-.508
	var right:=.508 if state<2 else .18
	for sign_z:float in [-1.,1.]:
		var edge:=sign_z*.46
		var normal:=Vector3.BACK*sign_z
		var face:=sign_z*.403
		var a:=Vector3(left,ridge,0)
		var b:=Vector3(right,ridge,0)
		var c:=Vector3(right,eave,edge)
		var d:=Vector3(left,eave,edge)
		m.quad(a,b,c,d,tin,38)
		m.box((left+right)*.5,edge,eave-.018,right-left,.017,.032,trim)
		if near:
			for j in 13:
				var t:=(j+.25)/13.
				var x:=lerpf(left,right,t)
				var y0:=Vector3(x,ridge+.004,0)
				var y1:=Vector3(x,eave+.004,edge)
				m.quad(y0,y0+Vector3.RIGHT*.006,y1+Vector3.RIGHT*.006,y1,tin.lightened(.12),38)
			for j in 10:
				var y:=.115+j*.046
				m.panel(normal,.404,-.462,.462,y,y+.004,wall.darkened(.18))
		for side:float in [-1.,1.]:
			m.box(.455*side,face,.093,.028,.023,.495,trim)
			for bay:float in [.155,.347]:
				var x:=side*bay
				m.box(x,face,.206,.135,.029,.269,trim)
				m.box(x,face+sign_z*.016,.23,.111,.01,.223,GLASS,64)
				if near:
					m.box(x,face+sign_z*.025,.333,.118,.009,.014,trim)
					m.box(x,face+sign_z*.025,.223,.01,.009,.234,trim)
					m.box(x,face,.474,.156,.039,.025,trim)
					m.triangle(Vector3(x-.068,.498,face),Vector3(x,.54,face),Vector3(x+.068,.498,face),trim)
		if state<2 or sign_z<0.:
			var x:=sign_z*.466
			m.triangle(Vector3(x,eave,-.403),Vector3(x,ridge,0),Vector3(x,eave,.403),wall)
			m.box(x,0,.646,.013,.143,.143,trim)
			m.box(x+sign_z*.01,0,.66,.014,.111,.112,GLASS,64)
		else:
			for j in 5:
				Damage.piece(m,Vector3(.23+j*.046,.596,-.19+.05*j),Vector2(.026,.096),j*.4,.06,BASE)
	if state<2:
		m.box(-.278,-.144,.733,.089,.093,.252,BRICK)
		m.box(-.278,-.144,.978,.11,.112,.032,BASE)
	m.box((left+right)*.5,0,.918,right-left,.026,.027,tin.lightened(.16),38)
	m.box(0,.412,.08,.124,.033,.355,wall.darkened(.45))
	m.box(0,.472,.012,.174,.118,.076,BASE)
	m.box(0,.456,.448,.205,.146,.029,tin,38)
	for side:float in [-1.,1.]: m.box(side*.082,.51,.08,.011,.012,.375,trim)
	if near:
		m.box(0,.433,.289,.076,.013,.097,GLASS,64)
		m.box(.036,.449,.218,.013,.016,.017,trim)
