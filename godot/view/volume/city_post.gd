extends RefCounted
## District post office. The sorting hall sits behind a glazed public counter.
## A raised postal emblem marks the centered entrance on local +Z.

const Damage=preload("res://view/volume/city_damage.gd")
const WALL:=[Color("d5ba91"),Color("b5bca5"),Color("b78c70"),Color("d4c19e"),Color("a4b5b7"),Color("c59877"),Color("b7b4a4"),Color("a46b53"),Color("a9bca7"),Color("93a8af")]
const TILE:=[Color("90664b"),Color("58786b"),Color("865844"),Color("987653"),Color("56717b"),Color("845e4b"),Color("746c59"),Color("794b3b"),Color("557268"),Color("526d7a")]
const BASE:=Color("686b62")
const ROOF:=Color("626d65")
const DARK:=Color("353b38")
const GLASS:=Color("3b5862")
const ENAMEL:=Color("435f6f")
const GOLD:=Color("d8c38d")

static func build(m, floors:int, finish:int, state:int, near:bool):
	var f:=clampi(finish,0,9)
	var wall:Color=WALL[f]
	var tile:Color=TILE[f]
	if state==3:
		Damage.ruins(m,wall,f,near,11)
		return
	if state:
		wall=wall.darkened(.16 if state==1 else .34)
		tile=tile.darkened(.19 if state==1 else .36)
	var h:=.69 if floors>=2 else .65
	m.box(0,0,-.012,.95,.92,.059,BASE)
	m.box(0,0,.047,.90,.86,.10,tile)
	if state==2:
		m.box(-.30,-.02,.147,.29,.84,h-.25,wall)
		m.box(.30,-.11,.147,.29,.66,h-.34,wall)
		m.box(0,-.36,.147,.34,.14,h-.29,wall)
		Damage.breach(m,Vector3(0,.15,-.04),Vector2(.24,.32),wall,near,111,1.15)
		m.box(-.30,0,h-.103,.31,.89,.03,ROOF)
		m.box(.30,-.12,h-.193,.31,.65,.03,ROOF)
	else:
		m.box(0,0,.147,.89,.85,h-.147,wall)
		m.box(0,0,h-.029,.93,.89,.025,tile)
		m.box(0,0,h-.004,.94,.90,.018,ROOF)
		if near:
			m.box(0,-.436,h+.014,.92,.022,.031,wall)
			for x:float in [-.45,.45]:
				m.box(x,0,h+.014,.022,.85,.031,wall)
			# Roof lights over the sorting hall.
			for x:float in [-.26,0.,.26]:
				m.box(x,-.20,h+.014,.15,.30,.024,BASE)
				m.box(x,-.20,h+.038,.13,.27,.013,GLASS)
	# Public counter glazing is divided by broad tiled piers.
	_front(m,tile,state,near)
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT]:
		var count:=6 if near else 3
		var span:=.77/float(count)
		for i in count:
			var u:=-.385+(i+.5)*span
			var broken:=state>0 and (i%3==1 or state==2)
			m.panel(n,.446,u-span*.38,u+span*.38,.24,h-.08,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				m.block(n,u,.451,.214,span*.85,.024,.017,tile)
				if not broken:
					m.panel(n,.449,u-span*.38,u+span*.38,.45,.460,tile)
		m.panel(n,.449,-.41,.41,h-.055,h-.038,tile)
	# Rear mail loading doors and high windows.
	var back:=Vector3.FORWARD
	m.panel(back,.431,-.16,.16,.047,.48,DARK)
	if near:
		for u:float in [-.15,0.,.15]:
			m.panel(back,.434,u-.003,u+.003,.052,.475,tile)
		for j in 4:
			m.panel(back,.434,-.145,.145,.10+j*.09,.106+j*.09,tile)
	for u:float in [-.33,.33]:
		var broken:=state>0
		m.panel(back,.431,u-.07,u+.07,.30,h-.085,DARK if broken else GLASS,35 if broken else m.WINDOW)
	# Central sign tower, with an enamel postal emblem.
	if state==2:
		m.box(-.11,.32,h+.014,.20,.22,.14,tile)
		Damage.piece(m,Vector3(.11,h+.017,.30),Vector2(.10,.065),.5,.09,wall)
	else:
		m.box(0,.30,h+.014,.34,.26,.23,wall)
		m.box(0,.30,h+.244,.36,.28,.020,tile)
		m.panel(Vector3.BACK,.432,-.142,.142,h+.041,h+.222,ENAMEL)
		_envelope(m,Vector3(0,h+.084,.435),GOLD)
		if near:
			for x:float in [-.15,.15]:
				m.box(x,.427,h+.034,.016,.02,.20,tile)

static func _front(m,tile:Color,state:int,near:bool):
	var n:=Vector3.BACK
	for s:float in [-1.,1.]:
		var count:=3 if near else 2
		var span:=.29/float(count)
		for i in count:
			var u:=s*(.12+(i+.5)*span)
			var broken:=state>0 and ((i+int(s>0))%3==0 or state==2)
			m.panel(n,.431,u-span*.42,u+span*.42,.20,.55,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				m.block(n,u,.437,.175,span*.92,.026,.022,tile)
				if not broken:
					m.panel(n,.434,u-span*.42,u+span*.42,.405,.414,tile)
	# Twin glazed doors in a deep colored surround.
	m.panel(n,.434,-.109,.109,.047,.548,tile)
	m.panel(n,.436,-.091,.091,.049,.520,DARK)
	if state<2:
		for u:float in [-.045,.045]:
			m.panel(n,.439,u-.037,u+.037,.081,.505,GLASS,m.WINDOW)
			if near:
				m.panel(n,.441,u-.026,u+.026,.22,.231,GOLD)
	m.box(0,.467,-.012,.25,.138,.06,BASE)
	# Cantilevered canopy protects the public entrance.
	if state<2:
		m.box(0,.472,.55,.52,.13,.024,tile)
		m.box(0,.474,.574,.54,.13,.012,ROOF)
		if near:
			for x:float in [-.235,.235]:
				m.box(x,.468,.515,.012,.10,.035,BASE)
	if near:
		# Outdoor letter boxes flank the entrance.
		for x:float in [-.18,.18]:
			m.box(x,.448,.105,.07,.045,.063,ENAMEL)
			m.panel(n,.472,x-.025,x+.025,.142,.148,DARK)
			m.panel(n,.473,x-.015,x+.015,.116,.128,GOLD)

static func _envelope(m,p:Vector3,col:Color):
	# Outline and diagonal flap of the postal sign.
	var w:=.086
	var h:=.054
	var a:=p+Vector3(-w,0,0)
	var b:=p+Vector3(w,0,0)
	var c:=p+Vector3(w,h,0)
	var d:=p+Vector3(-w,h,0)
	for pair:Array in [[a,b],[b,c],[c,d],[d,a],[d,p+Vector3(0,.013,0)],[p+Vector3(0,.013,0),c]]:
		var v:Vector3=pair[0]
		var u:Vector3=pair[1]
		var side:Vector3=(u-v).normalized().cross(Vector3.BACK)*.004
		m.quad(v-side,u-side,u+side,v+side,col)
