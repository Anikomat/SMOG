extends RefCounted
## A district public library with a recessed entrance and a stone reading hall.
## Local +Z is the street. Four square piers support the entrance pediment.

const Damage=preload("res://view/volume/city_damage.gd")
const WALL:=[Color("d1b98e"),Color("b7bca5"),Color("b98d70"),Color("d7c5a0"),Color("a2b3b3"),Color("c19472"),Color("b8b5a3"),Color("a36a52"),Color("aabca5"),Color("92a8ae")]
const STONE:=[Color("dfccaa"),Color("d1d0b4"),Color("d7b894"),Color("e0d2b2"),Color("c2cac1"),Color("dbbb98"),Color("d5cbb3"),Color("ce9e79"),Color("cdd2b2"),Color("c0ceca")]
const ROOF:=Color("65716a")
const BASE:=Color("737269")
const DARK:=Color("363b38")
const GLASS:=Color("3d5860")
const BRONZE:=Color("84704b")

static func build(m, floors:int, finish:int, state:int, near:bool):
	var f:=clampi(finish,0,9)
	var wall:Color=WALL[f]
	var stone:Color=STONE[f]
	if state==3:
		Damage.ruins(m,wall,f,near,10)
		return
	if state:
		wall=wall.darkened(.15 if state==1 else .34)
		stone=stone.darkened(.12 if state==1 else .29)
	var roof_y:=.74 if floors>=3 else .71
	m.box(0,-.035,-.012,.94,.88,.065,BASE)
	if state==2:
		m.box(-.305,-.073,.053,.27,.73,roof_y-.16,wall)
		m.box(.317,-.115,.053,.25,.63,roof_y-.28,wall)
		m.box(0,-.358,.053,.37,.16,roof_y-.19,wall)
		Damage.breach(m,Vector3(0,.055,-.035),Vector2(.24,.28),wall,near,104,1.35)
		m.box(-.31,-.08,roof_y-.107,.29,.74,.023,ROOF)
		m.box(.32,-.14,roof_y-.225,.26,.63,.023,ROOF)
	else:
		m.box(0,-.075,.053,.88,.73,roof_y-.053,wall)
		m.box(0,-.075,roof_y-.043,.91,.76,.025,stone)
		m.box(0,-.075,roof_y-.018,.93,.78,.021,ROOF)
		if near:
			# Low parapet at the back and ends of the reading hall.
			m.box(0,-.448,roof_y,.91,.025,.039,stone)
			for x:float in [-.442,.442]:
				m.box(x,-.083,roof_y,.025,.72,.035,stone)
			for x:float in [-.27,.27]:
				m.box(x,-.315,roof_y+.003,.11,.13,.035,BASE)
				m.box(x,-.315,roof_y+.038,.12,.14,.009,ROOF)
	# Tall windows between stone pilasters on the long elevations.
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT]:
		var count:=5 if near else 3
		var span:=.67/float(count)
		for i in count:
			var u:=-.40+(i+.5)*span
			# The body is shifted to the rear of the entrance porch.
			if n==Vector3.LEFT: u=-u
			var broken:=state>0 and ((i+1)%3==0 or state==2)
			m.panel(n,.441,u-span*.37,u+span*.37,.245,roof_y-.09,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				m.block(n,u,.447,.227,span*.85,.025,.018,stone)
				m.panel(n,.444,u-span*.38,u+span*.38,roof_y-.09,roof_y-.073,stone)
				if not broken:
					m.panel(n,.444,u-.0025,u+.0025,.25,roof_y-.09,stone)
					m.panel(n,.444,u-span*.37,u+span*.37,.48,.49,stone)
		m.panel(n,.443,-.30,.30,.16,.174,stone)
	# Rear reading-room windows and staff door.
	for i in 5:
		var u:=-.34+i*.17
		var broken:=state>0 and (i%3==0 or state==2)
		m.panel(Vector3.FORWARD,.441,u-.060,u+.060,.29,roof_y-.10,DARK if broken else GLASS,35 if broken else m.WINDOW)
	if near:
		m.panel(Vector3.FORWARD,.443,-.047,.047,.054,.24,DARK)
	# Three shallow entrance steps.
	m.box(0,.36,-.012,.79,.35,.034,BASE)
	m.box(0,.35,.022,.72,.30,.025,stone)
	m.box(0,.33,.047,.67,.27,.021,stone)
	var n:=Vector3.BACK
	m.panel(n,.291,-.105,.105,.067,.37,DARK)
	if state<2:
		for u:float in [-.05,.05]:
			m.panel(n,.293,u-.042,u+.042,.10,.345,GLASS,m.WINDOW)
			if near: m.panel(n,.295,u-.028,u+.028,.19,.20,BRONZE)
	for side:float in [-1.,1.]:
		m.panel(n,.291,side*.267-.06,side*.267+.06,.21,.60,DARK if state==2 else GLASS,35 if state==2 else m.WINDOW)
	# Square columns and capitals define the portico from all angles.
	for x:float in [-.303,-.143,.143,.303]:
		if state==2 and x==.143: continue
		var top:=.632 if state<2 or x<0 else .39
		m.box(x,.425,.068,.068,.065,.035,stone)
		m.box(x,.425,.103,.047,.048,top-.103,stone)
		if top>.5:
			m.box(x,.425,top-.024,.070,.067,.025,stone)
		if near and top>.5:
			for dx:float in [-.011,.011]:
				m.panel(n,.450,x+dx-.002,x+dx+.002,.14,top-.045,stone.darkened(.17))
	if state==2:
		m.box(-.17,.37,.633,.40,.23,.036,stone)
		_pediment(m,-.37,.03,.488,.669,.80,stone,ROOF)
		Damage.piece(m,Vector3(.20,.073,.38),Vector2(.12,.07),.6,.063,stone)
		return
	m.box(0,.37,.632,.75,.25,.037,stone)
	m.box(0,.37,.669,.78,.26,.019,stone)
	_pediment(m,-.39,.39,.495,.688,.932,stone,ROOF)
	# Open-book relief on the tympanum.
	_book(m,Vector3(0,.745,.497),BRONZE)
	if near:
		# Frieze blocks, cornice teeth, and an entrance plaque.
		for i in 17:
			m.box(-.344+i*.043,.491,.642,.020,.015,.015,stone.darkened(.09))
		m.panel(n,.293,-.22,-.16,.23,.29,BRONZE)
		for i in 3:
			m.panel(n,.295,-.213,-.168,.245+i*.012,.248+i*.012,stone)
		for x:float in [-.31,-.15,.15,.31]:
			m.quad(Vector3(x-.002,.691,.248),Vector3(x+.002,.691,.248),Vector3(x+.002,.905,.38),Vector3(x-.002,.905,.38),ROOF.lightened(.08))

static func _pediment(m,x0:float,x1:float,z:float,y:float,peak:float,stone:Color,roof:Color):
	var mid:=(x0+x1)*.5
	var a:=Vector3(x0,y,z)
	var b:=Vector3(x1,y,z)
	var c:=Vector3(mid,peak,z)
	m.triangle(a,b,c,stone)
	var back:=Vector3.BACK*-.25
	m.triangle(c+back,b+back,a+back,stone)
	m.quad(a,c,c+back,a+back,roof)
	m.quad(c,b,b+back,c+back,roof)

static func _book(m,p:Vector3,col:Color):
	for s:float in [-1.,1.]:
		var a:=p+Vector3(s*.005,0,0)
		var b:=p+Vector3(s*.061,.015,0)
		var c:=p+Vector3(s*.061,.054,0)
		var d:=p+Vector3(s*.005,.039,0)
		m.quad(a,b,c,d,col)
