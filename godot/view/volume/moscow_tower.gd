extends RefCounted
## A compact, brick-faced Moscow residential tower.
## Coordinates and damage stages follow apartments.gd.

const SAND:=Color("c6a478")
const PALE_BRICK:=Color("d4bd99")
const GREY_BRICK:=Color("a9a493")
const COPING:=Color("827768")
const STONE:=Color("696c68")
const SOOT:=Color("383536")
const GLASS:=Color("344553")
const RAIL:=Color("c9c1ac")
const DECK:=Color("52595b")

static func build(m, floors:int, finish:int, state:int, near:bool):
	var rows:=maxi(2,floors)
	# A small family of warm brick finishes, with restrained variation.
	var tone:=SAND.lerp(PALE_BRICK, float(posmod(finish,3))*.35)
	tone=tone.lerp(GREY_BRICK, .30 if posmod(finish,4)==3 else .08)
	var trim:=COPING.lerp(tone,.22)
	if state==3:
		m.ruin(tone,near)
		return
	var h:=.92
	if state==2:
		rows=maxi(2,roundi(rows*.65))
		h=.62
		tone=tone.darkened(.38)
	elif state==1:
		tone=tone.darkened(.20)
	var step:=h/rows
	# Recess the street entrance into the ground floor. The upper body bears
	# on the side walls and rear portion of the ground floor.
	m.box(0,0,step,.88,.88,h-step,tone,39)
	m.box(0,-.045,-.015,.88,.79,step+.015,tone,39)
	for side in [-1.,1.]:
		m.box(side*.2525,.395,-.015,.375,.09,step+.015,tone,39)
	# A low foundation course stays below the door threshold.
	m.box(0,0,-.018,.93,.93,.023,STONE)
	# Street faces local +Z. Door width .09 is about 2.7 m on a 30 m wall.
	m.panel(Vector3.BACK,.352,-.059,.059,.005,step*.88,STONE)
	m.panel(Vector3.BACK,.354,-.045,.045,.008,step*.80,SOOT if state else GLASS)
	if near:
		m.panel(Vector3.BACK,.356,-.003,.003,.008,step*.80,RAIL)
		m.panel(Vector3.BACK,.357,.025,.029,step*.37,step*.51,RAIL)
	# The canopy is embedded in the wall above the recess.
	if state<2:
		m.box(0,.422,step*.89,.166,.154,step*.065,trim)
		m.box(0,.422,step*.955,.170,.154,step*.025,DECK)
	else:
		m.box(-.012,.409,step*.89,.15,.126,step*.065,STONE)
	m.box(0,.397,.005,.128,.090,step*.035,STONE)
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD]:
		# Two recessed loggias flank a brick stair core on the principal faces.
		# On the other pair, three loggias sit between brick end walls.
		var principal:=n.z!=0
		var centers:=[-.315,.315] if principal else [-.205,0.,.205]
		var bay_width:=.205 if principal else .185
		# Ground floor windows replace the loggias at both detail levels.
		if n.z>0:
			for u in [-.30,.30]:
				m.panel(n,.442,u-.057,u+.057,step*.25,step*.74,GLASS if state==0 else SOOT)
		else:
			for u in [-.30,0.,.30]:
				m.panel(n,.442,u-.050,u+.050,step*.25,step*.74,GLASS if state==0 else SOOT)
		if not near:
			for j in range(1,rows):
				var y:=(j+.20)*step
				if principal:
					for u in centers:
						m.panel(n,.443,u-bay_width*.48,u+bay_width*.48,y,y+step*.55,GLASS.lerp(tone,.34))
				else:
					m.window_row(n*.443+Vector3.UP*y,n.cross(Vector3.UP)*.296,Vector3.UP*step*.55,5,tone)
				if principal:
					for u in [-.075,.075]:
						m.panel(n,.444,u-.037,u+.037,y+step*.12,y+step*.49,GLASS)
			continue
		for j in range(1,rows):
			var y:=j*step
			var broken:=state>0 and ((j*7+(1 if principal else 3))%11<state)
			for u in centers:
				var glass:=SOOT if broken else GLASS.lightened(.035*((j*3+int((u+1)*19))%6))
				# Back wall and glazing sit behind the projecting floor slab.
				m.panel(n,.442,u-bay_width*.43,u+bay_width*.43,y+step*.22,y+step*.85,glass,m.WINDOW)
				if not broken:
					m.panel(n,.444,u-.004,u+.004,y+step*.22,y+step*.85,RAIL)
				m.block(n,u,.459,y+step*.10,bay_width,.064,step*.10,STONE)
				if not broken:
					m.block(n,u,.488,y+step*.20,bay_width,.012,step*.26,RAIL.lerp(tone,.26))
			if principal:
				for u in [-.075,.075]:
					var glass:=SOOT if broken else GLASS
					m.panel(n,.443,u-.040,u+.040,y+step*.25,y+step*.75,RAIL)
					m.panel(n,.445,u-.033,u+.033,y+step*.29,y+step*.70,glass,m.WINDOW)
		# Continuous masonry fins tie the slabs into the building.
		if principal:
			for u in [-.424,-.199,.199,.424]:
				m.block(n,u,.452,step,.022,.052,h-step,tone)
		else:
			for u in [-.309,-.103,.103,.309]:
				m.block(n,u,.452,step,.020,.052,h-step,tone)
			for j in range(1,rows):
				for u in [-.375,.375]:
					m.panel(n,.444,u-.040,u+.040,(j+.25)*step,(j+.73)*step,GLASS if state==0 else SOOT)
	if state==2:
		m.box(0,0,h,.88,.88,.012,SOOT)
		for k in 5:
			m.box(k*.17-.34,-.40,h+.012,.15,.075,.022+.016*(k%3),tone)
		m.box(-.23,.15,h+.012,.24,.34,.032,STONE)
		return
	# Flat bituminous roof, perimeter parapet and a compact lift overrun.
	m.box(0,0,h,.94,.94,.014,trim)
	m.box(0,0,h+.014,.89,.89,.008,DECK if state==0 else SOOT)
	# Lift overrun at the rear, with a lower service room beside it.
	m.box(.045,-.13,h+.022,.25,.29,.040,tone)
	m.box(.045,-.13,h+.062,.27,.31,.009,trim)
	m.box(-.17,-.13,h+.022,.16,.25,.025,tone)
	m.box(-.17,-.13,h+.047,.17,.26,.005,DECK)
	if near:
		for side in [-1.,1.]:
			m.box(side*.456,0,h+.014,.018,.92,.021,tone)
			m.box(0,side*.456,h+.014,.894,.018,.021,tone)
		for x in [-.30,-.17,.21,.32]:
			m.box(x,.30,h+.022,.073,.092,.017,STONE)
			m.box(x,.30,h+.039,.081,.100,.004,DECK)
