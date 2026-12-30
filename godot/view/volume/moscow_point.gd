extends RefCounted
## Block-built II-18 inspired point housing. Coordinates match apartments.gd.

const CONCRETE:=Color("c6c2b2")
const COOL:=Color("adb6b1")
const OCHRE:=Color("b18e53")
const SAGE:=Color("667e78")
const GLASS:=Color("344553")
const DARK:=Color("383536")
const BASE:=Color("696c68")
const ROOF:=Color("545b58")
const FRAME:=Color("d6cdb6")

static func build(m, floors:int, finish:int, state:int, near:bool):
	var rows:=maxi(2,floors)
	var wall:=COOL if finish==8 else CONCRETE
	var accent:=SAGE if finish==8 else OCHRE
	if state==3:
		m.ruin(wall,near)
		return
	var h:=.86
	if state==2:
		rows=maxi(2,roundi(rows*.65))
		h=.56
		wall=wall.darkened(.38)
	elif state==1:
		wall=wall.darkened(.20)
	var step:=h/rows
	# Ground floor recess, with the entrance facing local +Z.
	m.box(0,0,step,.88,.88,h-step,wall)
	m.box(0,-.045,-.015,.88,.79,step+.015,wall)
	for side in [-1.,1.]:
		m.box(side*.2525,.395,-.015,.375,.09,step+.015,wall)
	m.box(0,0,-.018,.93,.93,.023,BASE)
	m.panel(Vector3.BACK,.352,-.058,.058,.005,step*.86,BASE)
	m.panel(Vector3.BACK,.354,-.044,.044,.008,step*.77,DARK if state else GLASS)
	if near:
		m.panel(Vector3.BACK,.356,-.003,.003,.008,step*.77,FRAME)
	m.box(0,.397,.005,.128,.090,step*.035,BASE)
	if state==2:
		m.box(-.018,.405,step*.87,.13,.12,step*.09,BASE)
	else:
		m.box(0,.422,step*.87,.17,.154,step*.09,BASE if state else FRAME)
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD]:
		var main_face:=n.z!=0
		for u in ([-.31,.31] if n.z>0 else [-.31,0.,.31]):
			m.panel(n,.442,u-.046,u+.046,step*.24,step*.76,DARK if state else GLASS)
		if main_face:
			# A vertical glazed stairwell divides the two balcony stacks.
			m.panel(n,.442,-.048,.048,step,h,BASE if state else SAGE)
			m.panel(n,.444,-.034,.034,step,h,DARK if state else GLASS)
		for j in range(1,rows):
			var y:=j*step
			var broken:=state>0 and (j*7+(2 if main_face else 0))%11<state
			var glass:=DARK if broken else GLASS.lightened(.018*(j%5))
			if main_face:
				for u in [-.36,.36]:
					m.panel(n,.442,u-.045,u+.045,y+step*.24,y+step*.76,glass,m.WINDOW)
				for u in [-.18,.18]:
					if near:
						m.panel(n,.442,u-.067,u+.067,y+step*.19,y+step*.82,glass,m.WINDOW)
						m.block(n,u,.459,y+step*.08,.16,.064,step*.10,BASE)
						if not broken:
							m.block(n,u,.485,y+step*.18,.16,.014,step*.27,accent.lerp(wall,.28))
					else:
						m.panel(n,.443,u-.073,u+.073,y+step*.22,y+step*.76,accent.lerp(glass,.48))
				if near:
					m.panel(n,.446,-.038,.038,y+step*.91,y+step*.97,wall)
			else:
				for u in [-.29,0.,.29]:
					m.panel(n,.442,u-.060,u+.060,y+step*.23,y+step*.76,glass,m.WINDOW)
					if near:
						m.panel(n,.444,u-.003,u+.003,y+step*.23,y+step*.76,FRAME)
			if near:
				# Narrow panel joints at floor boundaries.
				m.panel(n,.441,-.435,.435,y,y+step*.025,wall.darkened(.18))
			elif main_face and j%3==0:
				m.panel(n,.446,-.038,.038,y+step*.91,y+step*.97,wall)
	if state==2:
		m.box(0,0,h,.89,.89,.013,DARK)
		for k in 4:
			m.box(k*.20-.30,-.40,h+.013,.17,.075,.018+.014*(k%3),wall)
		m.box(-.19,.15,h+.013,.23,.32,.026,BASE)
		return
	# Flat roof with a ribbed technical storey and a low lift housing.
	m.box(0,0,h,.92,.92,.042,wall)
	m.box(0,0,h+.042,.94,.94,.009,FRAME if not state else BASE)
	m.box(0,0,h+.051,.89,.89,.009,ROOF if not state else DARK)
	m.box(0,-.08,h+.060,.30,.28,.034,wall)
	m.box(0,-.08,h+.094,.32,.30,.007,ROOF)
	for x in [-.29,.29]:
		m.box(x,.20,h+.060,.11,.16,.023,BASE)
	if near:
		for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD]:
			for i in 15:
				var u:=-.414+i*.059
				m.panel(n,.461,u-.009,u+.009,h+.005,h+.037,wall.darkened(.24))
		for x in [-.29,.29]:
			m.box(x,.20,h+.083,.12,.17,.004,ROOF)
