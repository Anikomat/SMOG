extends RefCounted
## Residential construction types. Coordinates are relative to the parcel.
## The same massing is retained at both levels of detail.

const WALL := [Color("c9b798"),Color("b9c2b5"),Color("ad795e"),Color("d4c4a3"),Color("a2b3b4"),
	Color("be9477"),Color("c2c0ae"),Color("aa684e"),Color("b4c0aa"),Color("8eabb1")]
const ACCENT := [Color("9c7857"),Color("667e78"),Color("824b38"),Color("ae8d6b"),Color("5c7880"),
	Color("885e49"),Color("818679"),Color("814936"),Color("668578"),Color("576e79")]
const ROOF := [Color("646c65"),Color("536863"),Color("695b4d"),Color("74776a"),Color("51666a"),
	Color("69665a"),Color("606c62"),Color("5d5548"),Color("576b64"),Color("526975")]
const BASE := Color("77776c")
const COPING := Color("c9c4af")
const DARK := Color("393a37")
const GLASS := Color("354957")
const DIRTY := Color("514b43")
const SIDES := [Vector3.BACK,Vector3.FORWARD,Vector3.LEFT,Vector3.RIGHT]

static func build(m, design:int, floors:int, finish:int, state:int, near:bool):
	var wall:Color=WALL[finish]
	var accent:Color=ACCENT[finish]
	var roof:Color=ROOF[finish]
	if state==3:
		m.box(0,0,-.015,.95,.90,.038,DARK)
		for i in (24 if near else 10):
			var x:=fposmod(i*.283,.78)-.39
			var z:=fposmod(i*.419,.73)-.365
			m.box(x,z,.021,.15,.14,.018+.009*(i%6),wall.darkened(.31+.06*(i%5)))
		return
	if state>0:
		wall=wall.darkened(.18 if state==1 else .35)
		accent=accent.darkened(.22 if state==1 else .35)
		roof=DARK
	var h:=.88 if design==3 else .91
	if state==2:
		h=.60
		floors=maxi(2,roundi(floors*.65))
	m.box(0,0,-.015,.966,.938,.052,BASE)
	match design:
		1: _stepped(m,h,floors,finish,state,near,wall,accent,roof)
		2: _paired(m,h,floors,finish,state,near,wall,accent,roof)
		3: _brick(m,h,floors,finish,state,near,wall,accent,roof)

# A rectangular volume with independent elevations and a common floor datum.
static func _volume(m,x:float,z:float,w:float,d:float,y0:float,y1:float,rows:int,finish:int,state:int,near:bool,wall:Color,accent:Color,kind:int):
	m.box(x,z,y0,w,d,y1-y0,wall,39 if kind==3 else 35)
	for n:Vector3 in SIDES:
		var axis:=n.cross(Vector3.UP)
		var center:=Vector3(x,0,z)
		var plane:=center.dot(n)+(d if n.z else w)*.5+.0015
		var mid:=center.dot(axis)
		var span:float=(w if n.z else d)*.5
		var cols:int=clampi(m.bays(n,span*2.,3.95 if kind==2 else 3.42),2,18)
		var step:float=(y1-y0)/rows
		# Floor edges and masonry spandrels carry the same rhythm at both LODs.
		for row in rows:
			var floor_y:=y0+row*step
			var p:=n*plane+axis*mid+Vector3.UP*(floor_y+step*.22)
			var band:=Vector3.UP*step*(.51 if kind!=3 else .47)
			if not near:
				var a:=axis*span*.91
				var c:=wall
				if state and row>rows*.53: c=c.darkened(.36)
				m.window_row(p,a,band,cols,c)
			else:
				for col in cols:
					var at:=p+axis*(span*((col+.5)/cols*1.82-.91))
					var half:=axis*(span*.91/cols)*(.77 if kind==2 else .61)
					var broken:=state>0 and ((col*11+row*7+finish)%13<state or (row>rows*.56 and col<cols*.31))
					var pane:=DARK if broken else GLASS.lightened(.013*((col*7+row*3+finish)%9))
					if not broken and (col*13+row*17+finish)%31==0: pane=Color("c6aa76")
					m.quad(at-half,at+half,at+half+band,at-half+band,pane,64)
					if not broken:
						var sill:=at+n*.002-Vector3.UP*step*.064
						m.quad(sill-half,sill+half,sill+half+Vector3.UP*step*.064,sill-half+Vector3.UP*step*.064,COPING)
						if kind==2 and col%3==1:
							# Projecting loggia slabs and three-sided parapets.
							var a:=at-half*1.15-Vector3.UP*step*.09
							var b:=at+half*1.15-Vector3.UP*step*.09
							var out:=n*.018
							var up:=Vector3.UP*step*.21
							m.quad(a,b,b+out,a+out,BASE)
							m.quad(a+out,b+out,b+out+up,a+out+up,accent)
							m.quad(a,a+out,a+out+up,a+up,wall)
							m.quad(b+out,b,b+up,b+out+up,wall)
			if kind==3 and (row%(2+finish%2)==0 or row==rows-1):
				var p2:=n*(plane+.003)+axis*mid+Vector3.UP*(floor_y+step*.91)
				var a:=axis*span*.98
				m.quad(p2-a,p2+a,p2+a+Vector3.UP*step*.07,p2-a+Vector3.UP*step*.07,accent)
		if kind==3 and near:
			# Brick piers between window groups.
			for i in range(1,cols,3):
				var p:=n*(plane+.004)+axis*(mid+span*((float(i)/cols)*1.82-.91))+Vector3.UP*y0
				var a:=axis*span*.025
				var up:=Vector3.UP*(y1-y0)
				m.quad(p-a,p+a,p+a+up,p-a+up,accent)

static func _cap(m,x:float,z:float,w:float,d:float,h:float,wall:Color,accent:Color,roof:Color,state:int,near:bool):
	m.box(x,z,h,w+.009,d+.009,.012,accent)
	m.box(x,z,h+.012,w-.015,d-.015,.008,roof,41)
	if state==2:
		for j in 4:
			m.box(x+(j-1.5)*w*.22,z-d*.43,h+.02,w*.17,.018,.011+.009*(j%3),wall)
		return
	for sign_dir:float in [-1.,1.]:
		m.box(x+sign_dir*(w*.5-.012),z,h+.02,.013,d,.012,wall)
		m.box(x,z+sign_dir*(d*.5-.012),h+.02,w,.013,.012,wall)
	if near:
		for j in 2:
			m.box(x+(j-.5)*w*.38,z+d*.22,h+.02,w*.11,d*.14,.018,BASE)
			m.box(x+(j-.5)*w*.38,z+d*.22,h+.038,w*.09,d*.11,.003,DARK)

static func _stepped(m,h:float,rows:int,f:int,state:int,near:bool,wall:Color,accent:Color,roof:Color):
	# Central stair section rises above the two lower wings.
	var fraction:= [ .68,.78,.84 ][f%3] as float
	var core:= [ .40,.48,.56 ][f%3] as float
	var wing:=(.96-core)*.5
	var low:=h*fraction
	var low_rows:=maxi(2,roundi(rows*fraction))
	_volume(m,0,0,core,.86,.037,h,rows,f,state,near,wall,accent,1)
	for side:float in [-1.,1.]:
		var x:=side*(core+wing)*.5
		_volume(m,x,0,wing,.78,.037,low,low_rows,f,state,near,wall,accent,1)
		_cap(m,x,0,wing,.78,low,wall,accent,roof,state,near)
	_cap(m,0,0,core,.86,h,wall,accent,roof,state,near)
	if state<2:
		m.box(0,-.11,h+.02,core*.48,.32,.039,wall)
		m.box(0,-.11,h+.059,core*.52,.34,.006,roof,41)
	_entry(m,0,.43,rows,h,wall,accent,near)

static func _paired(m,h:float,rows:int,f:int,state:int,near:bool,wall:Color,accent:Color,roof:Color):
	# Two projecting loggia stacks flank a recessed stair core.
	var core:= [ .40,.48,.54 ][f%3] as float
	var wing:=(.94-core)*.5
	var depth:= [ .86,.91,.83 ][f%3] as float
	var low:=h*([ .92,.95,.98 ][f%3] as float)
	_volume(m,0,0,core,.72,.037,h,rows,f,state,near,wall,accent,2)
	for side:float in [-1.,1.]:
		var x:=side*(core+wing)*.5
		_volume(m,x,0,wing,depth,.037,low,rows,f,state,near,wall,accent,2)
		_cap(m,x,0,wing,depth,low,wall,accent,roof,state,near)
	_cap(m,0,0,core,.72,h,wall,accent,roof,state,near)
	if state<2:
		m.box(0,-.11,h+.02,.26,.29,.045,wall)
		m.box(0,-.11,h+.065,.28,.31,.005,accent)
	_entry(m,0,.36,rows,h,wall,accent,near)

static func _brick(m,h:float,rows:int,f:int,state:int,near:bool,wall:Color,accent:Color,roof:Color):
	# A long brick frontage under a shallow, sheet-metal pitched roof.
	_volume(m,0,-.035,.94,.76,.037,h,rows,f,state,near,wall,accent,3)
	m.box(0,-.035,h,.963,.79,.013,accent)
	if state<2 and f%3==1:
		# Flat service roof on the later brick series.
		_cap(m,0,-.035,.95,.78,h+.013,wall,accent,roof,state,near)
		m.box(-.20,-.10,h+.033,.23,.28,.035,wall)
		m.box(-.20,-.10,h+.068,.25,.30,.006,roof,41)
		for x:float in [.10,.24,.36]:
			m.box(x,-.13,h+.033,.047,.08,.036,accent)
	elif state<2:
		var y:=h+.013
		var a:=Vector3(-.481,y,-.43)
		var b:=Vector3(.481,y,-.43)
		var c:=Vector3(.481,y,.36)
		var d:=Vector3(-.481,y,.36)
		var inset:=.42 if f%3==0 else .481
		var r0:=Vector3(-inset,y+.056,-.035)
		var r1:=Vector3(inset,y+.056,-.035)
		m.quad(a,b,r1,r0,roof,41)
		m.quad(d,r0,r1,c,roof.lightened(.05),41)
		m.triangle(a,r0,d,wall if f%3==0 else roof,39 if f%3==0 else 41)
		m.triangle(b,c,r1,wall if f%3==0 else roof,39 if f%3==0 else 41)
		for x:float in [-.30,.12,.33]:
			m.box(x,-.11,y+.04,.045,.072,.039,accent)
			if near: m.box(x,-.11,y+.079,.056,.083,.006,DARK)
	else:
		m.box(0,-.035,h+.013,.94,.76,.012,DARK)
		for i in 5:
			m.box(-.37+i*.185,-.39,h+.025,.14,.02,.016+.011*(i%3),wall)
	_entry(m,0,.345,rows,h,wall,accent,near)

static func _entry(m,x:float,z:float,rows:int,h:float,wall:Color,accent:Color,near:bool):
	var width:float=1.92/m.metres.x
	var door_h:float=.025+minf(2.23/m.metres.y,.012+(h-.037)/rows*.86)
	m.box(x,z+.006,.025,width,.019,door_h-.025,DARK)
	m.box(x,z+.021,door_h,width*1.5,.07,.009,accent)
	if near:
		m.box(x,z+.035,-.01,width*1.65,.085,.024,BASE)
		m.box(x,z+.025,.014,width*1.40,.065,.011,COPING)
