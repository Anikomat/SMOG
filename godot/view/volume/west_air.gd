extends RefCounted
## Local metres, +X forward, +Y up. Vertex alpha carries the pose/material
## bits used by pose.gdshaderinc. Leave all paint in sRGB for the card bake.
const Shape=preload("res://view/volume/street_furniture.gd")
const INK:=Color("20282d")
const STEEL:=Color("59636a")
const ALLOY:=Color("929a97")
const PALE:=Color("d5d7ce")
const AMBER:=Color("db9f40")
const RED:=Color("bc4735")
const SEA:=Color("657051")
const PINE:=Color("464f3c")
const KHAKI:=Color("a28a61")
const DRAB:=Color("596044")
const BLUE:=Color("345775")
const SIDES:=[-1.,1.]
const OVAL:=[[1.,0.],[.81,.59],[.31,.95],[-.31,.95],[-.81,.59],[-1.,0.],
	[-.81,-.59],[-.31,-.95],[.31,-.95],[.81,-.59]]
const ROUND:=[[1.,0.],[.71,.71],[0.,1.],[-.71,.71],[-1.,0.],[-.71,-.71],[0.,-1.],[.71,-.71]]
const DUCT:=[[1.,.78],[.75,1.],[-.76,1.],[-1.,.74],[-1.,-.74],[-.76,-1.],[.75,-1.],[1.,-.78]]
const HEX:=[[1.,0.],[.5,.87],[-.5,.87],[-1.,0.],[-.5,-.87],[.5,-.87]]
var m:=Shape.new()

static func aircraft(id:int,era:int) -> Shape:
	var build:=new()
	match id:
		18: build._helicopter(era)
		21:
			if era==0: build._phantom()
			else: build._falcon(era==2)
		22:
			if era==1: build._eagle(false)
			else: build._tomcat(era==2)
		23:
			match era:
				0: build._corsair()
				1: build._warthog()
				2: build._eagle(true)
		24:
			match era:
				0: build._buff()
				1: build._lancer()
				2: build._spirit()
	return build.m

func _cap(points:PackedVector3Array,tone:Color,kind:=0):
	for j in range(1,points.size()-1):
		m.face(points[0],points[j],points[j+1],points[0],tone,kind)

# Each station gives X, centre height, half beam, half height, then optional
# paint to next station, lateral offset and rake of the intake lip.
func _loft(rows:Array,coat:Color,z:=0.,section:=OVAL,belly:=Color.TRANSPARENT):
	var prev:=PackedVector3Array()
	var paint:=coat
	for row:Array in rows:
		var ring:=PackedVector3Array()
		var offset:float=row[5] if row.size()>5 else z
		var rake:float=row[6] if row.size()>6 else 0.
		for uv:Array in section:
			ring.append(Vector3(row[0]+rake*uv[0],row[1]+row[3]*uv[0],offset+row[2]*uv[1]))
		if prev.is_empty():
			_cap(ring,row[4] if row.size()>4 else coat)
		else:
			for i in ring.size():
				var j:=(i+1)%ring.size()
				var h:float=section[i][0]+section[j][0]
				var col:=paint
				if h<-.55 and belly.a>0.: col=belly
				_panel(prev[i],prev[j],ring[j],ring[i],col,.13 if h<-.55 and belly.a==0. else 0.)
		paint=row[4] if row.size()>4 else coat
		prev=ring
	_cap(prev,paint)

# A framed hood has a separate sill, narrower shoulders and a sky reflection.
# A fifth value on a station specifies an opaque bow to the next station.
func _hood(rows:Array,square:=false):
	var prev:=PackedVector3Array()
	var bow:=Color.TRANSPARENT
	var arch:=[[0.,1.],[.85,.84],[1.,.64],[1.,-.64],[.85,-.84],[0.,-1.]] if square else [
		[0.,1.],[.64,.85],[.96,.39],[.96,-.39],[.64,-.85],[0.,-1.]]
	for row:Array in rows:
		var ring:=PackedVector3Array()
		for uv:Array in arch:
			ring.append(Vector3(row[0],row[1]+row[3]*uv[0],row[2]*uv[1]))
		if prev.is_empty():
			_cap(ring,INK)
		else:
			for i in 5:
				var tint:=Color("264454") if i in [0,4] else (Color("638998") if i==2 else Color("416574"))
				m.face(prev[i],prev[i+1],ring[i+1],ring[i],bow if bow.a>0. else tint,0 if bow.a>0. else 4)
			m.face(prev[0],prev[5],ring[5],ring[0],INK,0)
		bow=row[4] if row.size()>4 else Color.TRANSPARENT
		prev=ring
	_cap(prev,INK)

func _stripe(p:Vector3,a:Vector3,b:Vector3,tint:Color,kind:=0):
	m.face(p-a-b,p+a-b,p+a+b,p-a+b,tint,kind)

# Stars and bars, aligned to the local plane of the aileron spar.
func _badge(p:Vector3,u:Vector3,v:Vector3,quiet:bool):
	var dark:=Color("4f606c") if quiet else Color("293e59")
	var white:=Color("afbdc1") if quiet else PALE
	_stripe(p,u*.39,v*1.96,dark)
	var lift:=v.cross(u).normalized()*.008
	_stripe(p+lift,u*.26,v*1.82,white)
	_stripe(p+lift*2.,u*.09,v*1.82,dark if quiet else RED)
	for i in 10:
		var d:=u*cos(TAU*i/10.)+v*sin(TAU*i/10.)
		var e:=u*cos(TAU*(i+1)/10.)+v*sin(TAU*(i+1)/10.)
		var c:=p+lift*3.
		m.face(c,c+d,c+e,c,dark,0)
		c+=lift
		m.face(c,c+d*(.35 if i%2 else .89),c+e*(.89 if i%2 else .35),c,white,0)

# Constant local chord fractions give a closed airfoil with separate leading
# edge, hinge line and control surface. Stations are |Z|, front, rear, Y,
# half thickness and optional colour. Each wing can have several sweep breaks.
const CHORD:=[[0.,0.],[.14,1.],[.70,1.],[.725,.78],[1.,0.],[.68,-.61],[.14,-.64]]
func _wing(rows:Array,coat:Color,badge:=-1,quiet:=true):
	for s:float in SIDES:
		var prev:=PackedVector3Array()
		var paint:=coat
		for k in rows.size():
			var row:Array=rows[k]
			var ring:=PackedVector3Array()
			for uv:Array in CHORD:
				ring.append(Vector3(lerpf(row[1],row[2],uv[0]),row[3]+uv[1]*row[4],s*row[0]))
			if prev.is_empty():
				_cap(ring,coat)
			else:
				var shade:=[.0,.0,.34,.09,.19,.12,.08]
				for i in ring.size():
					var j:=(i+1)%ring.size()
					_panel(prev[i],prev[j],ring[j],ring[i],paint.lightened(.1) if i==0 else paint,shade[i])
				if k==badge and s<0.:
					var a:=prev[1].lerp(prev[2],.5)
					var b:=ring[1].lerp(ring[2],.5)
					var r:=minf((a.z-b.z)*.18,(prev[1].x-prev[2].x+ring[1].x-ring[2].x)*.148)
					var sweep:=absf((a.x-b.x)/(a.z-b.z))
					r=minf(r,(prev[1].x-prev[2].x+ring[1].x-ring[2].x)*.213/(.58+sweep*2.))
					var across:=Vector3(0.,a.y-b.y,a.z-b.z).normalized()
					_badge(a.lerp(b,.48)+Vector3.UP*.014,Vector3.RIGHT*r,across*r,quiet)
			paint=row[5] if row.size()>5 else coat
			prev=ring
		_cap(prev,paint)

# Fin stations are Y, leading X, trailing X and optional stripe colour.
# z is at the root. Cant moves the spar outboard as it rises.
func _fin(rows:Array,coat:Color,z:=0.,cant:=0.,width:=.105,code:="",ink:=INK):
	var prev:=PackedVector3Array()
	var paint:=coat
	for row:Array in rows:
		var ring:=PackedVector3Array()
		var side:float=z+cant*(row[0]-rows[0][0])
		for uv:Array in [[0.,0.],[.21,1.],[.73,.68],[1.,0.],[.73,-.68],[.21,-1.]]:
			ring.append(Vector3(lerpf(row[1],row[2],uv[0]),row[0],side+width*uv[1]))
		if prev.is_empty():
			_cap(ring,coat)
		else:
			for i in 6:
				var j:=(i+1)%6
				var tint:=paint.darkened(.18) if i in [2,3] else paint
				m.face(prev[i],prev[j],ring[j],ring[i],tint,2 if paint==PALE else 1)
		paint=row[3] if row.size()>3 else coat
		prev=ring
	_cap(prev,paint)
	if code!="": _tail_code(code,rows,z,cant,width,ink)

func _lamps(x:float,y:float,span:float,r:=.09):
	for s:float in SIDES:
		m.box(x,y-r*.5,span*s,2.4*r,r,r,RED if s<0. else Color("49b67d"),0)

# Recessed exhaust with a ring of overlapping metal petals.
func _nozzle(x:float,y:float,z:float,r:float,length:float):
	_loft([[x+length,y,r,r,STEEL],[x+length*.63,y,r*1.04,r*1.04,ALLOY],
		[x+length*.57,y,r*1.04,r*1.04,STEEL],[x,y,r*.87,r*.87,ALLOY],
		[x-.01,y,r*.75,r*.75,INK],[x+length*.29,y,r*.69,r*.69,INK]],STEEL,z,ROUND)

enum { HEATER, SPARROW, HARM, PHOENIX, BOMB, TANK, MAVERICK, POD }
const STORES:=[[2.89,.092],[3.65,.123],[4.15,.15],[3.98,.202],[2.42,.147],[4.5,.385],[2.47,.164],[2.26,.19]]
func _store(x:float,y:float,z:float,type:int,drop:=.2):
	var length:float=STORES[type][0]
	var r:float=STORES[type][1]
	var mid:=y-r-drop
	var front:=x+length*.5
	var rear:=x-length*.5
	var paint:=Color("657050") if type==BOMB else (ALLOY if type==TANK else PALE)
	if type==POD: paint=STEEL
	if drop>0.:
		m.box(x,y-drop-.06,z,length*.39,drop+.13,r*1.14,STEEL,0)
	if type==TANK:
		_loft([[front,mid,.03,.03],[front-.46,mid,.28,.28],[x+.76,mid,r,r],
			[x-.8,mid,r,r],[rear+.24,mid,.17,.17],[rear,mid,.05,.05]],paint,z,ROUND)
		return
	var seeker:=type in [MAVERICK,HEATER,POD]
	var tip:=r*(.64 if seeker else .23)
	var nose:=front-length*(.085 if seeker else .18)
	_loft([[front,mid,tip,tip,INK if seeker else PALE],[nose,mid,r,r,AMBER],
		[nose-.085,mid,r,r],[rear,mid,r*.83,r*.83,INK]],paint,z,HEX)
	if type==POD: return
	var a:=Vector3(rear,mid,z)
	for j in 4:
		var angle:=PI*.25+j*PI*.5
		var d:=Vector3(0.,cos(angle),sin(angle))*r
		var u:=Vector3.RIGHT*length
		var fin:=STEEL if type==HEATER else paint
		m.face(a,a+u*.16,a+u*.07+d*2.79,a+d*2.79,fin,0)
		if type==BOMB: continue
		if type==HEATER:
			m.face(a+u*.77,a+u*.88,a+u*.79+d*2.27,a+u*.77,INK,0)
		else:
			m.face(a+u*.34,a+u*.69,a+u*.48+d*2.45,a+u*.37+d*2.45,paint,0)

func _pair(x:float,y:float,span:float,type:int,drop:=.2):
	for s:float in SIDES: _store(x,y,span*s,type,drop)

# Project two-letter stencil codes directly onto the tapered fin skin.
# The columns lean with the leading edge, so the text also fits small fins.
const GLYPHS:={"A":[2,5,7,5,5],"B":[6,5,6,5,6],"D":[6,5,5,5,6],"F":[7,4,6,4,4],
	"H":[5,5,7,5,5],"J":[7,1,1,5,2],"L":[4,4,4,4,7],"M":[5,7,7,5,5],
	"N":[5,7,7,7,5],"P":[6,5,6,4,4],"S":[7,4,7,1,7],"T":[7,2,2,2,2],
	"V":[5,5,5,5,2],"W":[5,5,7,7,5],"Y":[5,5,2,2,2]}
func _tail_code(code:String,rows:Array,z:float,cant:float,width:float,ink:Color):
	var top:Array=rows[-3]
	var low:Array=rows[-4]
	var height:float=top[0]-low[0]
	var h:=minf((top[1]-top[2])*.337,height*.59)
	for side:float in SIDES:
		for i in 5:
			var y:float=top[0]-h*(.31+i*.194)
			var ratio:float=1.-(top[0]-y)/height
			var front:=lerpf(low[1],top[1],ratio)
			var chord:=front-lerpf(low[2],top[2],ratio)
			var span:float=z+cant*(y-rows[0][0])
			if i==4:
				var mark:=Vector3(front-chord*.453,y-h*.292,span+side*(width*.89+.014))
				_stripe(mark,Vector3.RIGHT*chord*.123,Vector3.UP*h*.046,ink)
			for j in 7:
				if j==3: continue
				if (GLYPHS[code[j/4]][i] & (4>>(j%4)))==0: continue
				var u:=.46-(j-3)*side*.068
				var depth:=width*(1.-.32*(u-.21)/.52)
				var p:=Vector3(front-chord*u,y,span+side*(depth+.014))
				_stripe(p,Vector3.RIGHT*chord*.036,Vector3(0.,1.,cant)*h*.101,ink)

# Two scalar cuts of a spatial pattern, clipped to the actual triangles.
# The camouflage follows the same surface across nacelles and wing roots.
var palette:=[]
var frequency:=1.
func _field(p:Vector3) -> Vector4:
	var q:=p*frequency
	var value:=sin(q.x*1.14+q.z*.97+q.y*1.56)+.68*sin(q.z*1.71-q.x*.51)+.57*sin(q.x*1.86-q.y*.92)
	return Vector4(p.x,p.y,p.z,value)

func _clip(poly:Array,t:float,positive:bool) -> Array:
	var result:=[]
	var p:Vector4=poly[-1]
	for q:Vector4 in poly:
		if (q.w>t)!=(p.w>t):
			result.append(p.lerp(q,(t-p.w)/(q.w-p.w)))
		if (q.w>t)==positive: result.append(q)
		p=q
	return result

func _paint_patch(a:Vector4,b:Vector4,c:Vector4,shade:float):
	var patch:=[a,b,c]
	var low:=minf(a.w,minf(b.w,c.w))
	var high:=maxf(a.w,maxf(b.w,c.w))
	for i in 3:
		var part:=patch
		if i==0:
			if low>=-.586: continue
			if high>-.586: part=_clip(part,-.586,false)
		if i==1:
			if high<=-.586 or low>=.487: continue
			if low<-.586: part=_clip(part,-.586,true)
			if high>.487: part=_clip(part,.487,false)
		if i==2:
			if high<=.487: continue
			if low<.487: part=_clip(part,.487,true)
		var points:=PackedVector3Array()
		for p:Vector4 in part: points.append(Vector3(p.x,p.y,p.z))
		var tone:Color=palette[i].darkened(shade)
		for j in range(1,points.size()-1):
			var u:=points[j]-points[0]
			var v:=points[j+1]-points[0]
			if u.cross(v).length_squared()>.0000000001:
				m.face(points[0],points[j],points[j+1],points[0],tone,1)

func _panel(a:Vector3,b:Vector3,c:Vector3,d:Vector3,paint:Color,shade:=0.):
	if paint not in palette:
		m.face(a,b,c,d,paint.darkened(shade),0 if paint==INK else 1)
		return
	var p:=_field(a)
	var q:=_field(c)
	_paint_patch(p,_field(b),q,shade)
	_paint_patch(p,q,_field(d),shade)

func _phantom():
	palette=[PINE,SEA,KHAKI]
	# F-4E. High outer panels, drooped stabilators, splitter plates and
	# the long gun fairing underneath the radome.
	_loft([[9.24,1.31,.04,.04,INK],[8.34,1.34,.39,.38,INK],[6.75,1.43,.59,.64,SEA],
		[5.,1.49,.72,.82],[3.5,1.51,.75,.91,KHAKI],[1.1,1.5,1.07,1.,PINE],
		[-1.8,1.38,1.38,1.03],[-4.86,1.28,1.24,.86,STEEL],
		[-6.22,1.44,.61,.63],[-8.74,1.69,.23,.28],[-9.12,1.74,.09,.15]],SEA,0.,OVAL,ALLOY)
	_hood([[6.17,1.94,.48,.08,INK],[6.,1.97,.52,.17],[5.27,2.1,.57,.76,SEA],
		[5.12,2.1,.58,.81],[4.18,2.17,.6,.78,SEA],[3.98,2.17,.6,.76],
		[3.5,2.17,.59,.83,PINE],[3.38,2.17,.59,.82],[2.37,2.22,.6,.66,SEA],[1.21,2.22,.41,.21]])
	_loft([[8.78,.99,.136,.12,INK],[8.34,.93,.19,.16],[7.37,.91,.29,.26],
		[5.42,.94,.31,.25],[4.3,.95,.17,.14]],STEEL,0.,ROUND)
	m.tube(Vector3(9.,1.31,0.),Vector3(10.08,1.31,0.),.051,.021,ALLOY,6,0)
	_wing([[.75,2.,-4.84,1.03,.23,PINE],[2.47,.51,-4.59,1.03,.18,KHAKI],
		[4.08,-1.2,-4.18,1.03,.122], [5.78,-2.98,-4.,1.4,.06]],SEA,2,false)
	_wing([[.26,-4.91,-8.59,1.68,.135],[2.93,-7.82,-9.12,.61,.065]],SEA)
	_fin([[1.76,-2.66,-8.67],[2.49,-4.58,-8.52,PINE],[4.23,-6.83,-8.34,PALE],
		[4.42,-6.98,-8.32,RED],[4.62,-7.11,-8.29]],SEA,0.,0.,.115,"SP")
	for s:float in SIDES:
		var z:=s*1.04
		_loft([[2.36,1.46,.37,.59,INK,z,.14],[2.4,1.46,.45,.68,PINE,z,.15],
			[1.74,1.44,.57,.74,KHAKI],[.46,1.34,.62,.86,SEA],
			[-2.1,1.25,.69,.86,PINE,.8*s],[-4.87,1.23,.58,.61,STEEL,.68*s]],SEA,z,OVAL,ALLOY)
		m.face(Vector3(3.49,1.8,.76*s),Vector3(3.02,.93,.77*s),
			Vector3(1.53,.71,.91*s),Vector3(1.51,2.16,.91*s),KHAKI,1)
		_nozzle(-5.87,1.23,.68*s,.58,1.08)
	_lamps(-3.23,1.41,5.78)
	_pair(-.21,.95,2.7,HEATER)
	_pair(-1.28,.91,3.79,TANK,.24)
	_store(.14,.44,0.,TANK,.12)

func _falcon(cj:bool):
	# F-16C and CJ. Wingtip rails, narrow forebody, chin duct, ventral
	# strakes. The CJ adds the HTS sensor, HARM and IFF aerials.
	var paint:=Color("626f7e") if cj else Color("798996")
	var grey:=Color("a0adb3")
	_loft([[7.22,1.06,.043,.043,STEEL],[6.44,1.12,.31,.35,STEEL],[5.39,1.17,.53,.51,grey],
		[4.,1.29,.65,.64,grey],[2.14,1.29,.74,.67],[.05,1.19,1.02,.81],
		[-2.27,1.16,1.13,.9],[-4.35,1.17,.98,.82],[-5.84,1.16,.71,.71,STEEL]],paint,0.,OVAL,grey)
	m.tube(Vector3(7.12,1.06,0.),Vector3(7.73,1.06,0.),.04,.018,ALLOY,6,0)
	_hood([[5.23,1.53,.39,.09,INK],[5.08,1.58,.43,.24],[4.43,1.7,.57,.77],
		[3.68,1.72,.6,.94],[3.02,1.76,.59,.86,paint],[2.89,1.76,.59,.83],
		[2.1,1.81,.55,.54,paint],[1.17,1.86,.34,.13]])
	_loft([[3.43,.68,.55,.35,INK],[3.52,.67,.68,.44,grey],[2.86,.66,.74,.51,grey],
		[1.25,.68,.83,.53,grey],[-1.23,.84,.93,.57],[-3.9,.89,.8,.59]],grey,0.,OVAL)
	_nozzle(-6.95,1.16,0.,.706,1.21)
	_wing([[.45,4.49,-4.6,1.34,.21,grey],[1.32,2.03,-3.52,1.33,.139],
		[3.98,-.427,-3.044,1.317,.081,paint if cj else grey],
		[4.86,-1.21,-2.89,1.31,.06]],paint,2)
	_wing([[.68,-3.42,-6.33,1.14,.112],[2.81,-5.61,-7.42,.88,.05]],paint)
	_loft([[1.31,1.9,.32,.085,STEEL],[.86,1.958,.442,.104,grey],
		[-.61,1.997,.331,.092],[-1.02,1.998,.224,.069]],paint,0.,DUCT)
	_fin([[1.64,-.62,-6.6],[2.24,-1.87,-6.53,grey],[2.41,-2.55,-6.35,Color("434e59") if cj else paint],
		[4.26,-4.39,-6.09,PALE],[4.42,-4.52,-6.08,RED if cj else AMBER],[4.64,-4.71,-6.04]],paint,0.,0.,.105,"SW" if cj else "HL",PALE if cj else INK)
	for s:float in SIDES:
		_fin([[.83,-1.68,-3.8],[.12,-3.25,-4.05]],STEEL,s*.81,-s*.27,.052)
		m.box(-1.91,1.22,4.86*s,2.84,.19,.17,grey,0)
		_loft([[-1.38,1.19,.125,.18],[-4.43,1.13,.165,.22],[-5.71,1.13,.08,.14]],paint,1.04*s,DUCT)
		if cj:
			for z:float in [.12,.28]:
				_fin([[1.67,5.82,5.51],[1.792,5.68,5.46]],STEEL,s*z,0.,.021)
	_lamps(-1.29,1.39,4.79)
	_pair(-1.95,1.409,4.99,HEATER,0.)
	_pair(-1.15,1.23,3.68,SPARROW)
	if cj:
		_store(2.12,.43,.81,POD,.06)
		_pair(-.56,1.19,2.84,HARM)
	_pair(-.49,1.14,1.98,TANK,.31)

func _tomcat(delta:bool):
	# F-14A and D, shown at different sweep settings. Keep empty space
	# between the two nacelles below the belly pallet.
	var coat:=Color("818e9a") if delta else Color("adb2af")
	var belly:=Color("9da9b1") if delta else PALE
	var trim:=STEEL if delta else INK
	_loft([[9.3,1.36,.045,.045,STEEL if delta else KHAKI],[8.66,1.39,.32,.32,STEEL if delta else KHAKI],
		[7.29,1.52,.59,.63],[5.56,1.58,.71,.82],[3.26,1.61,.78,.88],
		[1.26,1.56,1.21,.85],[-.46,1.55,2.22,.68],[-3.14,1.53,2.1,.54],
		[-5.27,1.51,1.84,.37],[-7.17,1.45,1.19,.22],[-8.,1.41,.55,.125]],coat,0.,OVAL,belly)
	m.tube(Vector3(9.16,1.36,0.),Vector3(9.88,1.36,0.),.042,.023,STEEL,6,0)
	_hood([[6.6,2.11,.37,.12,trim],[6.37,2.13,.48,.31],[5.76,2.23,.54,.75,INK],
		[5.64,2.23,.55,.79],[4.64,2.22,.62,.91],[4.15,2.23,.62,.88,trim],[4.,2.23,.62,.88],
		[3.2,2.26,.62,.87],[2.59,2.25,.59,.73,coat],[1.71,2.24,.51,.44],[.53,2.15,.3,.14]])
	_wing([[.61,4.19,-2.97,1.56,.27],[2.4,2.37,-2.92,1.59,.24],
		[3.11,1.27,-2.79,1.58,.17],[3.68,.48,-1.75,1.58,.09]],coat)
	if delta:
		_wing([[2.48,1.03,-2.75,1.59,.147],[5.59,-3.16,-6.05,1.55,.103],
			[6.85,-5.82,-7.52,1.52,.054]],coat,1)
	else:
		_wing([[2.48,1.02,-2.78,1.59,.144],[6.81,-.87,-3.61,1.5,.099],
			[9.55,-2.12,-3.87,1.45,.058]],coat,1,false)
	_wing([[1.63,-4.47,-8.69,1.36,.126],[4.83,-7.57,-9.24,1.33,.057]],coat)
	for s:float in SIDES:
		var z:=1.69*s
		_loft([[2.31,1.07,.63,.55,INK,z,.28],[2.37,1.07,.75,.69,RED if not delta else STEEL,z,.29],
			[2.21,1.07,.79,.73,coat,z,.29],[.83,1.02,.87,.84],
			[-1.21,1.02,.92,.83],[-3.97,1.1,.84,.81,coat,s*1.63],[-6.56,1.16,.69,.69,STEEL,s*1.52]],coat,z,DUCT,belly)
		_loft([[-3.86,1.13,.86,.83],[-6.27,1.16,.77,.77],[-7.23,1.17,.718,.718,STEEL]],coat,1.52*s,ROUND)
		_nozzle(-8.58 if delta else -8.31,1.17,1.52*s,.727,1.41 if delta else 1.15)
		_fin([[1.57,-3.44,-7.97],[2.42,-4.69,-7.86],[4.18,-6.24,-7.73,PALE],
			[4.32,-6.38,-7.72,RED if delta else AMBER],[4.58,-6.61,-7.7]],trim,z,s*.115,.108,"VF" if delta else "AJ",PALE)
		_fin([[.68,-3.8,-6.36],[-.04,-5.57,-6.41]],coat,1.81*s,-s*.24,.058)
		# Speed brake petals over the boat tail and the pivot cover.
		_loft([[-4.11,1.904,.27,.055],[-5.91,1.758,.423,.089],
			[-6.98,1.618,.256,.042]],coat.darkened(.125),.481*s,DUCT)
		_loft([[1.1,1.719,.187,.094],[.33,1.774,.521,.094],
			[-.97,1.782,.54,.064],[-2.41,1.664,.216,.059]],coat.darkened(.068),2.366*s,DUCT)
		for i in 4:
			m.box(.981-.156*i,1.895,1.808*s,.079,.105,.692,STEEL,0)
		_store(.14,1.45,s*3.12,HEATER,.36)
		_store(-.44,.23,s*1.67,TANK,.09)
	if delta:
		for s:float in SIDES: _store(6.47,1.09,s*.175,POD,.01)
		_pair(-2.84,.97,.41,SPARROW,.24)
	else: _store(6.49,1.02,0.,POD,.04)
	_pair(1.53,.69,.452,PHOENIX,.2)
	_lamps(-6.29 if delta else -2.39,1.51 if delta else 1.45,6.85 if delta else 9.55)

func _eagle(strike:bool):
	# F-15C and E. Square ramps merge into round exhausts. The two-seat
	# strike aircraft wraps conformal tanks around the engines.
	var coat:=Color("525f6e") if strike else Color("91a4b3")
	var edge:=Color("727b83") if strike else Color("b0bec4")
	var nose:=Color("434c54") if strike else Color("77848d")
	_loft([[9.56,1.33,.046,.056,nose],[8.51,1.39,.409,.423,nose],[7.,1.49,.649,.696],
		[5.31,1.51,.747,.824],[3.09,1.46,.84,.942],[1.42,1.43,1.76,.852],
		[-1.07,1.42,2.02,.746],[-4.7,1.34,1.76,.676,STEEL],[-7.69,1.29,1.04,.478,STEEL]],coat,0.,OVAL,edge)
	_hood([[6.91,2.02,.41,.11,INK],[6.7,2.08,.48,.29],[6.07,2.16,.57,.76,coat],
		[5.93,2.16,.58,.79],[5.19,2.15,.64,.93],[4.39,2.15,.63,.89,INK if strike else coat],
		[4.21,2.15,.63,.88,Color.TRANSPARENT if strike else coat],
		[3.12,2.15,.61,.75 if strike else .42,coat],[2.36,2.17,.53,.39 if strike else .26,coat],
		[.64,2.13,.29,.093]])
	# Wide dorsal speed brake bridging the two engine spines.
	_loft([[1.674,2.238,.391,.102],[.656,2.143,.748,.167],
		[-1.633,2.099,.726,.139],[-1.994,2.076,.579,.099,STEEL]],coat.darkened(.108),0.,DUCT)
	_wing([[.86,3.,-5.02,1.56,.253],[2.55,1.53,-4.82,1.56,.178],
		[5.28,-1.21,-4.54,1.55,.092,edge],[6.52,-2.57,-4.03,1.53,.054]],coat,2)
	_wing([[1.47,-4.06,-8.97,1.17,.14],[3.3,-5.93,-9.08,1.12,.098],
		[4.28,-7.24,-9.39,1.11,.064]],coat)
	for s:float in SIDES:
		var z:=1.32*s
		_loft([[3.37,1.31,.49,.59,INK,z,.49],[3.43,1.31,.565,.689,edge,z,.5],
			[3.21,1.31,.57,.695,coat,z,.5],[1.39,1.24,.68,.82,coat,z,.22],
			[-.13,1.24,.79,.89,coat,1.25*s],[-2.79,1.22,.88,.81,coat,1.06*s],
			[-5.26,1.21,.845,.78,STEEL,.937*s]],coat,z,DUCT)
		_loft([[.61,1.32,.77,.67],[-2.8,1.27,.92,.916],[-5.16,1.22,.9,.905,ALLOY],
			[-7.48,1.19,.784,.784,STEEL]],coat,.899*s,ROUND)
		_nozzle(-8.9,1.19,.899*s,.78,1.5)
		_loft([[-1.59,1.5,.21,.23],[-4.98,1.49,.318,.365],[-7.49,1.46,.22,.28],
			[-9.17,1.36,.069,.067,INK]],coat,1.88*s,ROUND)
		_fin([[1.49,-3.28,-8.76],[2.2,-4.64,-8.56],[4.63,-6.59,-8.35,PALE],
			[4.78,-6.7,-8.34,RED if strike else BLUE],[5.01,-6.88,-8.31]],coat,1.84*s,0.,.11,"SJ" if strike else "LN",PALE if strike else INK)
		for i in 4:
			m.box(2.548-.146*i,1.958,1.412*s,.071,.086,.71,STEEL,0)
			m.box(-3.94-.191*i,2.026,.876*s,.123,.082,.603,STEEL,0)
		var r:=.139 if s<0. else .075
		m.tube(Vector3(-6.65,5.01,1.84*s),Vector3(-8.58,5.01,1.84*s),r,r,STEEL,7,0)
		if strike:
			_loft([[2.76,1.11,.155,.28],[1.63,1.08,.46,.68],[-1.34,1.06,.55,.738],
				[-3.14,1.07,.448,.64],[-4.81,1.18,.16,.25]],coat,1.82*s,OVAL)
			for x:float in [1.34,-1.53]: _store(x,.49,1.92*s,BOMB,.18)
			_store(2.41,.45,.91*s,POD,.14)
		_store(-.69,1.42,3.42*s,TANK,.35)
		_store(-.51,1.41,3.98*s,HEATER,.31)
	if not strike: _pair(.85,.52,1.65,SPARROW,.08)
	_lamps(-2.89,1.54,6.51)

func _corsair():
	palette=[PINE,SEA,KHAKI]
	# A-7D. The stubby nose sits on the upper lip of an oval intake.
	_loft([[6.82,1.56,.14,.133,INK],[6.44,1.65,.584,.47,INK],[5.65,1.72,.75,.67],
		[4.4,1.71,.812,.729],[2.83,1.59,.917,.95,KHAKI],[1.28,1.46,1.016,1.183],
		[-2.5,1.41,1.013,1.073,PINE],[-4.55,1.36,.825,.87],[-6.47,1.32,.621,.656,STEEL]],SEA,0.,OVAL,ALLOY)
	_loft([[5.72,.89,.643,.478,INK],[5.8,.89,.761,.588,ALLOY],[5.54,.91,.813,.65],
		[4.4,.99,.849,.776],[2.57,1.14,.935,.92],[.68,1.25,.827,.946]],SEA,0.,OVAL,ALLOY)
	_nozzle(-6.95,1.32,0.,.63,.72)
	_hood([[5.1,2.21,.43,.113,INK],[4.88,2.23,.5,.312],[4.32,2.25,.603,.84,SEA],
		[4.17,2.27,.62,.89],[3.5,2.27,.646,1.027],[2.47,2.28,.62,.833,PINE],
		[2.11,2.32,.607,.73,SEA],[.28,2.46,.48,.354,PINE],[-1.71,2.35,.174,.109]])
	_wing([[.46,2.18,-3.,2.08,.218],[2.17,1.1,-3.16,2.02,.168,KHAKI],
		[3.63,.21,-3.25,1.91,.126,STEEL],[3.719,.156,-3.25,1.9,.121,PINE],
		[5.89,-1.23,-3.42,1.7,.071]],SEA,4,false)
	_wing([[.43,-3.77,-6.44,1.61,.126],[2.87,-5.69,-7.16,1.51,.055]],PINE)
	_fin([[1.79,-1.32,-6.63],[2.61,-3.22,-6.54,KHAKI],[4.66,-4.92,-6.32,PALE],
		[4.83,-5.07,-6.29,PINE],[5.11,-5.26,-6.24]],SEA,0.,0.,.132,"MB")
	_lamps(-1.58,1.73,5.9)
	_pair(-.31,1.94,1.91,TANK,.31)
	_pair(-.54,1.84,2.78,BOMB,.29)
	_pair(-.98,1.79,3.44,MAVERICK,.27)
	_pair(2.39,1.31,.991,HEATER,.08)
	m.tube(Vector3(4.4,.91,-.621),Vector3(5.41,.89,-.725),.118,.096,INK,7,0)
	for s:float in SIDES:
		for i in 4:
			m.box(-3.16+.17*i,1.44,s*.936,.078,.37,.064,STEEL,0)

func _fan(x:float,y:float,z:float,r:float,paint:Color):
	# Intake rim, stators, and a truncated spinner set inside the duct.
	var hub:=Vector3(x+.012,y,z)
	for i in 14:
		var a:=Vector3(0.,cos(TAU*i/14.),sin(TAU*i/14.))*r
		var b:=Vector3(0.,cos(TAU*(i+.51)/14.),sin(TAU*(i+.51)/14.))*r
		m.face(hub+a*.19,hub+b,hub+a,hub+a*.19,STEEL,0)
	m.tube(hub,hub+Vector3.RIGHT*r*.29,r*.224,r*.084,paint,8,0)

func _warthog():
	# A-10A. Straight centre section, outer dihedral, exposed main tyres,
	# twin high bypass nacelles, and a cannon below the cockpit.
	var coat:=Color("687357")
	var grey:=Color("60676b")
	palette=[PINE,coat,grey]
	_loft([[8.14,1.24,.22,.24,INK],[7.78,1.36,.54,.527],[6.67,1.52,.729,.84],
		[5.26,1.68,.868,1.07,grey],[3.05,1.62,.94,1.166],[1.,1.51,.93,1.1,PINE],
		[-1.93,1.56,.915,1.043],[-4.25,1.71,.758,.79,grey],[-6.69,1.96,.467,.493],
		[-7.87,2.02,.165,.249]],coat)
	_hood([[6.57,2.21,.47,.125,INK],[6.38,2.28,.517,.327],[5.92,2.45,.623,.848,INK],
		[5.79,2.48,.638,.9],[5.02,2.52,.669,1.01],[4.22,2.55,.644,.923,grey],
		[3.89,2.58,.623,.812,coat],[2.74,2.63,.372,.212],[2.43,2.65,.25,.095]])
	_wing([[.48,2.48,-2.24,.985,.31],[2.74,2.24,-2.24,.985,.277,grey],
		[4.55,1.94,-2.24,1.14,.226,PINE],[8.24,1.21,-2.21,1.43,.143],
		[8.76,1.125,-2.21,1.47,.137],[8.766,1.1,-2.19,1.05,.06]],coat,3)
	_wing([[.23,-5.73,-7.94,2.08,.17],[3.45,-6.02,-7.94,2.08,.108]],grey)
	_lamps(1.05,1.52,8.69)
	for s:float in SIDES:
		var z:=s*2.133
		_fin([[1.13,-6.81,-7.75],[1.45,-6.19,-8.11],[2.1,-5.94,-8.14,grey],
			[3.86,-6.06,-8.04,PALE],[4.02,-6.14,-8.03,coat],[4.29,-6.78,-7.914]],coat,s*3.276,0.,.116,"FT")
		m.box(-3.07,1.77,1.17*s,2.91,.375,1.43,PINE,1)
		_loft([[-1.23,2.39,.796,.796,INK],[-1.04,2.39,.842,.842,ALLOY],[-1.08,2.39,.95,.95,grey],
			[-1.31,2.39,1.005,1.005],[-2.65,2.39,1.01,1.01,PINE],
			[-3.55,2.39,.99,.99],[-4.12,2.39,.895,.895,STEEL]],coat,z,OVAL)
		_fan(-1.23,2.39,z,.747,ALLOY)
		_nozzle(-4.52,2.39,z,.85,.57)
		_loft([[-4.37,2.39,.557,.557],[-4.89,2.39,.475,.475,INK],[-5.19,2.39,.368,.368,INK]],STEEL,z,ROUND)
		_loft([[3.26,.79,.14,.17],[2.88,.74,.522,.561],[1.79,.73,.596,.622,grey],
			[.44,.84,.571,.5],[-.92,.891,.361,.188]],coat,s*2.58,OVAL)
		var p:=Vector3(1.07,.503,s*2.58)
		m.tube(p,p+Vector3.DOWN*.33,.483,.474,INK,10,0)
		m.tube(p+Vector3.DOWN*.33,p+Vector3.DOWN*.361,.241,.219,ALLOY,8,0)
		m.tube(Vector3(-.53,1.35,s*8.47),Vector3(-1.07,1.35,s*8.47),.16,.17,grey,7,1)
		# White serrations on the dark snout, set tangent to the cheek.
		for j in 6:
			var a:=Vector3(7.69-.143*j,1.34,.546*s+.024*s*j)
			var b:=a+Vector3(-.149,-.028,.024*s)
			m.face(a,b,(a+b)*.5+Vector3.UP*.146,a,PALE,0)
	_loft([[8.38,1.06,.122,.132,INK],[8.05,1.06,.152,.16,STEEL],[7.65,1.11,.205,.224]],STEEL,-.087,ROUND)
	_pair(.88,.836,1.426,BOMB,.27)
	_pair(.59,.89,3.763,MAVERICK,.24)
	_pair(.52,1.012,4.68,BOMB,.229)
	_pair(.4,1.135,5.81,MAVERICK,.25)
	_store(.085,1.29,-7.36,HEATER,.23)
	_store(.085,1.29,7.36,POD,.23)

func _buff():
	# B-52G. Low fin, long drooped tips, outboard tanks, four pylons each
	# carrying two independently ducted turbojets, plus chin sensor blisters.
	var coat:=Color("737b6e")
	var grey:=Color("5f6868")
	var black:=Color("363d42")
	palette=[PINE,coat,grey]
	frequency=.46
	_loft([[23.44,2.12,.23,.23,black],[22.78,2.18,.84,.79,black],[21.13,2.24,1.33,1.2],
		[18.87,2.51,1.589,1.65],[16.6,2.6,1.634,1.85,grey],[8.62,2.6,1.66,1.867],
		[-2.7,2.6,1.66,1.87,PINE],[-9.81,2.7,1.57,1.71],[-16.7,2.98,1.106,1.33,grey],
		[-21.64,3.1,.65,.882,black],[-23.15,3.14,.43,.493]],coat,0.,OVAL,black)
	_hood([[21.27,3.04,1.,.176,black],[20.88,3.19,1.096,.396],[20.23,3.38,1.201,.817,coat],
		[20.,3.44,1.24,.811],[19.05,3.61,1.262,.737,coat],[17.35,3.79,1.125,.717,grey],
		[16.18,4.27,.82,.17]],true)
	m.tube(Vector3(20.2,3.42,0.),Vector3(20.28,4.2,0.),.077,.063,coat,5,1)
	for s:float in SIDES:
		m.tube(Vector3(21.,3.35,.48*s),Vector3(20.14,4.16,.612*s),.075,.067,grey,5,1)
		_loft([[22.11,1.28,.21,.2,INK],[21.72,1.18,.392,.35],[20.46,1.16,.41,.402],
			[19.1,1.25,.27,.21]],black,.487*s,ROUND)
		_loft([[18.92,2.12,.314,.368],[17.8,2.06,.44,.444],
			[16.41,2.04,.292,.284]],grey,1.466*s,ROUND)
		for j in 2:
			var z:=s*(8.12+j*7.64)
			var h:=1.48-j*.76
			var x:=8.32-j*5.92
			_fin([[h,x-.41,x-6.37],[h+1.37,x-1.29,x-6.13],
				[h+2.68,x-3.1,x-5.6]],grey,z,0.,.254)
			for k:float in SIDES:
				var out:=z+.833*k
				_loft([[x-.2,h,.616,.616,INK],[x,h,.681,.681,ALLOY],[x-.08,h,.794,.794],
					[x-1.41,h,.847,.847],[x-3.84,h,.779,.779,black],[x-4.61,h,.567,.567,INK]],grey,out,ROUND)
				_fan(x-.2,h,out,.585,ALLOY)
				_nozzle(x-4.84,h,out,.575,.39)
		_loft([[-5.16,1.64,.067,.067],[-6.24,1.63,.487,.496],[-7.81,1.62,.591,.591],
			[-9.55,1.61,.507,.517],[-11.36,1.61,.087,.095]],grey,22.34*s,ROUND)
		for j in 2: m.box(-23.26,2.98+.29*j,.153*s,.964,.11,.11,INK,0)
	_wing([[.71,11.38,-.84,3.71,.66],[4.25,8.541,-2.3,3.65,.541,PINE],
		[10.47,3.62,-5.03,3.385,.427],[16.61,-1.25,-8.41,2.87,.341,grey],
		[24.6,-7.47,-12.31,2.13,.204], [28.185,-10.34,-13.65,1.75,.113]],coat,4,false)
	_wing([[.53,-12.58,-20.69,3.72,.39],[5.89,-16.83,-21.88,3.98,.227,grey],
		[8.65,-19.06,-22.38,4.16,.124]],coat)
	_fin([[3.51,-9.86,-21.63],[5.11,-13.03,-21.54,grey],[9.32,-17.59,-21.26,PALE],
		[9.58,-17.83,-21.24,black],[10.13,-18.36,-21.21]],coat,0.,0.,.31,"BD")
	_lamps(-10.92,1.81,28.17,.161)
	for lamp:float in [3.28,4.12]:
		_pair(4.32,3.339,lamp,TANK,.89)
	for s:float in SIDES:
		m.box(.117,.645,s*.524,13.84,.32,1.017,black,0)
		_stripe(Vector3(.117,.64,.524*s),Vector3.RIGHT*6.91,Vector3.BACK*.506,black)
		for j in 3:
			m.box(12.44-j*.73,3.741,s*1.151,.291,.206,.336,black,4)
	_loft([[13.89,4.398,.327,.084],[13.41,4.467,.646,.109],
		[11.8,4.469,.646,.109],[11.59,4.421,.263,.081]],grey,0.,DUCT)

func _lancer():
	# B-1B. Wing glove and goose neck, small forward vanes, paired intakes
	# under the rear fuselage and an all-moving cruciform tailplane.
	var coat:=Color("606b74")
	var edge:=Color("849098")
	var dark:=Color("414a52")
	_loft([[22.33,1.91,.077,.081,dark],[20.89,2.09,.841,.713,dark],
		[18.46,2.45,1.43,1.399],[16.28,2.58,1.615,1.847],[13.33,2.52,1.612,1.917],
		[10.85,2.34,1.474,1.695],[7.01,2.28,1.596,1.741],
		[3.85,2.43,2.16,1.958],[-2.32,2.49,2.628,2.034],
		[-7.61,2.59,2.06,1.859],[-14.66,2.67,1.589,1.346,edge],
		[-19.11,2.82,1.009,.87,dark],[-21.42,2.98,.381,.29]],coat,0.,OVAL,dark)
	_hood([[19.26,3.19,.839,.12,dark],[19.13,3.25,.899,.23],[17.65,3.47,1.417,1.024,dark],
		[17.41,3.51,1.412,1.083],[16.47,3.51,1.391,1.121,coat],[15.22,4.12,.912,.391]])
	m.tube(Vector3(19.08,3.47,0.),Vector3(17.58,4.52,0.),.072,.074,coat,5,0)
	_wing([[1.13,16.89,15.26,2.41,.118],[2.9,15.4,14.91,1.63,.047]],edge)
	_wing([[1.,11.04,-13.5,2.71,.931],[4.31,5.84,-11.18,2.847,.679],
		[6.52,1.64,-5.94,2.984,.327],[7.49,-.13,-4.03,2.992,.152]],coat)
	_wing([[4.91,1.487,-6.9,3.09,.439],[11.46,-4.37,-10.04,2.93,.298],
		[16.47,-8.98,-12.54,2.57,.134]],edge,1)
	_fin([[3.21,-5.79,-21.02],[4.72,-11.63,-20.92],[7.31,-14.34,-20.79],
		[8.98,-16.67,-20.74,PALE],[9.16,-16.87,-20.727,dark],
		[9.56,-17.45,-20.685]],coat,0.,0.,.344,"DY",PALE)
	_wing([[0.,-13.399,-20.791,7.149,.289],[7.43,-19.78,-22.18,6.89,.126]],edge)
	_lamps(-9.37,2.671,16.463,.13)
	for s:float in SIDES:
		# Pale caps on the wing pivots and the two over-wing fairings.
		m.tube(Vector3(-1.31,3.253,5.48*s),Vector3(-1.31,3.554,5.48*s),.927,.894,coat,10,1)
		_loft([[-1.91,3.464,.27,.153],[-4.33,3.329,.432,.197],
			[-7.09,3.175,.314,.161],[-8.992,3.104,.117,.069]],edge.darkened(.118),4.21*s,OVAL)
		var z:=3.85*s
		_loft([[-1.44,1.31,1.494,.858,INK,z,.82],[-1.287,1.32,1.711,1.03,edge,z,.81],
			[-1.48,1.352,1.78,1.054,coat,z,.796],[-4.92,1.477,1.924,1.121],
			[-9.31,1.561,1.916,1.164,dark],[-12.81,1.564,1.861,1.042]],coat,z,DUCT)
		_fin([[.386,-1.98,-3.23],[2.43,-.368,-3.38]],edge,z,0.,.159)
		for k:float in SIDES:
			var out:=z+.94*k
			_loft([[-10.19,1.48,.957,.957],[-13.388,1.51,.932,.932,STEEL]],coat,out,ROUND)
			_nozzle(-15.28,1.51,out,.918,1.94)
		for j in 3:
			m.box(5.24-4.65*j,.498,.712*s,4.56,.36,1.372,dark,0)
			_stripe(Vector3(5.24-4.65*j,.491,.712*s),Vector3.RIGHT*2.28,Vector3.BACK*.681,dark)

func _spirit():
	# B-2A. A continuous flying wing. The rear X station reverses at each
	# corner of the sawtooth. No separate tube, fin or external stores.
	var coat:=Color("414c57")
	var dark:=Color("303942")
	var edge:=Color("56606a")
	_wing([[0.,9.44,-7.83,1.38,1.12],[3.37,7.26,-4.72,1.32,.965],
		[6.87,5.,-7.43,1.23,.719],[9.93,3.03,-4.74,1.12,.49],
		[13.57,.68,-7.28,1.057,.362],[16.17,-1.,-5.31,1.018,.298],
		[21.4,-4.38,-6.37,.942,.198,dark],[25.1,-6.77,-7.18,.89,.094,edge],
		[26.2,-7.48,-7.56,.88,.037]],coat)
	_loft([[9.38,1.401,.194,.102,dark],[8.17,1.534,1.192,.698],
		[6.57,1.699,2.047,1.134],[4.41,1.763,2.667,1.501],[1.32,1.652,2.743,1.338],
		[-2.97,1.495,2.186,.918],[-5.38,1.39,1.067,.472]],coat,0.,OVAL,dark)
	_hood([[7.542,2.08,.803,.148,dark],[7.42,2.151,.919,.23],
		[6.156,2.46,1.736,.869,dark],[5.92,2.51,1.736,.901],
		[5.173,2.56,1.63,.834,coat],[4.371,2.79,1.148,.431]],true)
	for s:float in SIDES:
		m.tube(Vector3(7.39,2.391,.39*s),Vector3(6.106,3.346,.64*s),.071,.057,coat,5,0)
		var z:=4.78*s
		_loft([[4.09,2.139,1.298,.399,INK,z,.389],[4.171,2.151,1.469,.536,STEEL,z,.388],
			[3.62,2.16,1.617,.636,edge,z,.377],[2.18,2.251,1.789,.827],
			[.27,2.161,1.77,.691],[-2.741,1.867,1.658,.438,dark],
			[-3.72,1.65,1.471,.35,INK]],coat,z,DUCT)
		_fin([[1.948,3.71,3.177],[2.714,4.583,3.031]],edge,z,0.,.084)
		for j in 2:
			var offset:=s*(3.99+j*1.598)
			_loft([[-3.22,1.922,.762,.147,INK],[-4.147,1.684,.694,.119,STEEL],
				[-5.16-j*.589,1.477,.604,.041]],dark,offset,DUCT)
		for j in 2:
			var span:=s*(1.167+j*1.984)
			_loft([[4.31,.563,.774,.126],[3.6,.495,.955,.191],
				[-2.83,.603,.91,.169],[-3.69,.818,.696,.134]],dark,span,DUCT)
	# Two narrow serrated escape hatches and the refuelling door.
	for s:float in SIDES:
		_stripe(Vector3(3.48,3.29,.581*s),Vector3(.592,.023,0.),Vector3.BACK*.401,dark)
	_loft([[2.311,3.123,.294,.069],[1.977,3.124,.446,.074],
		[.862,2.963,.415,.109],[.553,2.867,.246,.088]],edge,0.,DUCT)
	_lamps(-6.97,.941,25.12,.074)

func _blades(p:Vector3,d:Vector3,n:Vector3,axis:Vector3,length:float,chord:float,kind:int):
	# Constant thickness centre with tapered, slightly swept tips. The
	# coloured tip and the pitch links share the moving blade's pose bits.
	var prev:=PackedVector3Array()
	var coat:=ALLOY
	for row:Array in [[.024,.32,.0,STEEL],[.142,.46,.0,INK],[.174,.99,.0,INK],
			[.892,.99,.0,STEEL],[.972,.96,.13,AMBER],[1.,.81,.22,INK]]:
		var ring:=PackedVector3Array()
		for uv:Array in [[.5,.0],[.13,.094],[-.5,0.],[.13,-.049]]:
			ring.append(p+d*length*row[0]+n*chord*(row[1]*uv[0]-row[2])+axis*chord*uv[1])
		if not prev.is_empty():
			for i in 4:
				var j:=(i+1)%4
				m.face(prev[i],prev[j],ring[j],ring[i],coat,kind)
		coat=row[3]
		prev=ring
	_cap(prev,coat,kind)

func _rotors(cobra:bool,longbow:bool):
	var mast:=Vector3.UP*(3.549 if cobra else 3.838)
	m.tube(Vector3.UP*2.49,mast,.165,.127,STEEL,10,0)
	m.tube(mast-Vector3.UP*.41,mast-Vector3.UP*.28,.359,.277,ALLOY,10,0)
	m.tube(mast-Vector3.UP*.12,mast+Vector3.UP*.126,.312,.277,STEEL,10,16)
	var count:=2 if cobra else 4
	for i in count:
		var a:=TAU*i/count+(1.806 if cobra else .153)
		var d:=Vector3(cos(a),0.,sin(a))
		var across:=d.cross(Vector3.UP)
		_blades(mast,d,across,Vector3.UP,6.705 if cobra else 7.315,.431 if cobra else .56,16)
		m.tube(mast-Vector3.UP*.335+d*.277,mast+d*.871+across*.086,.034,.033,ALLOY,5,16)
	if longbow:
		m.tube(mast,mast+Vector3.UP*.58,.162,.142,INK,8,0)
		m.tube(mast+Vector3.UP*.312,mast+Vector3.UP*.421,.37,.668,STEEL,12,0)
		m.tube(mast+Vector3.UP*.419,mast+Vector3.UP*.501,.668,.716,INK,12,0)
		m.tube(mast+Vector3.UP*.499,mast+Vector3.UP*.738,.716,.664,Color("777d6a"),12,1)
		m.tube(mast+Vector3.UP*.737,mast+Vector3.UP*.889,.664,.432,Color("8a8f78"),12,1)
	# Tail-rotor pivot is shared with the Hind in pose.gdshaderinc.
	var p:=Vector3(-10.19,3.12,.414 if cobra else -.459)
	m.tube(Vector3(p.x,p.y,0.),p,.141,.122,STEEL,8,0)
	for angle:float in ([.68,PI+.68] if cobra else [.4,1.36,PI+.4,PI+1.36]):
		var d:=Vector3(cos(angle),sin(angle),0.)
		_blades(p,d,d.cross(Vector3.BACK),Vector3.BACK,1.299 if cobra else 1.386,.166 if cobra else .248,24)

func _rocket_pod(x:float,y:float,z:float,coat:Color):
	m.box(x-.11,y-.049,z,.71,.337,.185,STEEL,0)
	_loft([[x+.897,y,.213,.213,INK],[x+.908,y,.264,.264,ALLOY],[x+.842,y,.273,.273],
		[x-.719,y,.273,.273,STEEL],[x-.825,y,.247,.247,INK]],coat,z,ROUND)
	for i in 7:
		var d:=Vector3(0.,cos(i*TAU/6.),sin(i*TAU/6.))*(0. if i==6 else .138)
		var p:=Vector3(x+.917,y,z)+d
		m.tube(p-Vector3.RIGHT*.029,p,.061,.051,STEEL,5,0)

func _rack(x:float,y:float,z:float,cobra:bool):
	m.box(x-.12,y-.11,z,.944,.415,.138,STEEL,0)
	for s:float in SIDES:
		var h:=y+.127*s
		m.box(x-.119,h-.057,z,.933,.114,.472,STEEL,0)
		for k:float in SIDES:
			var side:=z+.142*k
			if cobra:
				_loft([[x+.671,h,.127,.127,INK],[x+.679,h,.138,.138,STEEL],
					[x+.623,h,.13,.13], [x-.573,h,.13,.13,STEEL],[x-.633,h,.138,.138,INK]],DRAB,side,HEX)
			else:
				_loft([[x+.813,h,.055,.055,INK],[x+.691,h,.096,.096,AMBER],[x+.626,h,.096,.096],
					[x-.779,h,.09,.09,INK]],Color("484f42"),side,HEX)
				for j:float in SIDES:
					var p:=Vector3(x-.69,h,side)
					m.face(p,p+Vector3.RIGHT*.24,p+Vector3(.027,.189*j,.187*k),
						p+Vector3(-.06,.189*j,.187*k),STEEL,0)

func _helicopter(era:int):
	var cobra:=era==0
	var longbow:=era==2
	var coat:Color=[Color("787c50"),Color("656a4d"),Color("4b574e")][era]
	var edge:=coat.lightened(.13)
	var dark:=coat.darkened(.28)
	var base:=1.35 if cobra else 1.57
	var tail:=1.756 if cobra else 1.87
	_loft([[-1.48,base,.57,.711],[-3.11,base+.07,.487,.521],
		[-4.43,base+.15,.38,.416],[-7.84,tail,.223,.292,dark],
		[-8.15,tail,.218,.289],[-9.55,tail,.189,.244]],coat,0.,ROUND)
	_fin([[tail-.46,-9.06,-9.683],[tail,-8.02,-9.712],[2.947,-9.47,-10.373,PALE],
		[3.096,-9.674,-10.395,dark],[3.312,-9.853,-10.376]],coat,0.,0.,.147)
	_wing([[0.,-6.67,-7.429,1.65,.083],[1.579,-6.87,-7.29,1.638,.048]] if cobra else
		[[0.,-8.274,-9.591,1.44,.119],[1.737,-8.777,-9.652,1.426,.071]],coat)
	m.tube(Vector3(-3.,base+.486,0.),Vector3(-8.79,tail+.237,0.),.094,.049,edge,6,0)
	m.tube(Vector3(-4.682,base-.129,0.),Vector3(-5.37,base-.697,0.),.051,.029,INK,5,0)
	m.box(-10.103,3.298,0.,.171,.119,.172,RED,0)
	# Keep the serial panel and tail-rotor caution arrow on the boom.
	for s:float in SIDES:
		var at:=Vector3(-5.669,(base+.15)*.663+tail*.337,.322*s)
		var along:=Vector3(1.,(base+.15-tail)/3.41,.044*s)
		_stripe(at,along*.677,Vector3.UP*.122,dark)
		for i in 6:
			_stripe(at+Vector3.BACK*s*.012+along*(i-2.5)*.174,along*(.023 if i%2 else .057),Vector3.UP*.069,edge)
		var warning:=Vector3(-8.81,tail,.212*s)
		_stripe(warning,Vector3.RIGHT*.272,Vector3.UP*.055,AMBER)
		var tip:=warning-Vector3.RIGHT*.227
		m.face(tip-Vector3.RIGHT*.184,tip+Vector3.UP*.127,tip-Vector3.UP*.127,tip-Vector3.RIGHT*.184,AMBER,0)
	_rotors(cobra,longbow)
	if cobra:
		_loft([[4.526,1.352,.197,.217,dark],[4.279,1.364,.376,.412],
			[3.398,1.377,.476,.539],[1.66,1.417,.549,.693],[.06,1.53,.641,.811],
			[-1.43,1.56,.598,.964],[-2.219,1.592,.506,.742],[-3.175,1.54,.429,.406]],coat)
		_loft([[.893,2.111,.301,.37],[.298,2.188,.486,.614],
			[-1.727,2.144,.544,.603],[-2.769,2.104,.456,.49,dark],[-3.236,2.192,.32,.348,INK]],coat,0.,ROUND)
		_nozzle(-3.568,2.235,0.,.318,.451)
		_hood([[4.213,1.687,.354,.091,dark],[4.107,1.701,.381,.194],
			[3.374,1.781,.517,.783,dark],[3.276,1.8,.525,.792],
			[2.617,1.867,.528,.758,edge],[2.467,1.877,.53,.766],[1.627,1.954,.545,1.037,dark],
			[1.49,1.964,.545,1.032],[.817,1.985,.547,.981,coat],[.434,2.001,.476,.686]],true)
		_wing([[.21,1.24,-.013,1.641,.128],[1.91,.754,-.095,1.462,.072]],coat)
		for s:float in SIDES:
			var z:=.987*s
			m.tube(Vector3(-1.85,.12,z),Vector3(2.417,.12,z),.092,.088,INK,7,0)
			m.tube(Vector3(2.391,.12,z),Vector3(2.934,.385,z),.089,.077,STEEL,7,0)
			for x:float in [-.916,1.859]:
				m.tube(Vector3(x,.974,s*.361),Vector3(x-.21,.119,z),.075,.081,dark,7,0)
			_loft([[-.053,2.142,.171,.242,INK],[-.086,2.142,.229,.293],
				[-.676,2.197,.214,.326],[-1.349,2.226,.117,.248]],coat,.456*s,OVAL)
			_rocket_pod(.651,1.092,.991*s,dark)
			_rack(.583,1.068,1.687*s,true)
		_lamps(.552,1.475,1.912)
		_loft([[4.699,1.475,.124,.145,INK],[4.562,1.486,.286,.251],
			[4.213,1.51,.276,.221]],dark,0.,ROUND)
		m.tube(Vector3(3.877,1.12,0.),Vector3(3.877,.696,0.),.376,.28,dark,9,0)
		m.tube(Vector3(3.996,.848,0.),Vector3(4.721,.848,0.),.116,.085,INK,7,0)
		return
	_loft([[5.124,1.294,.201,.232,dark],[4.739,1.384,.478,.421],
		[3.932,1.472,.618,.583],[2.817,1.55,.674,.783],[.733,1.608,.716,.9],
		[-.302,1.741,.728,1.08],[-1.661,1.809,.633,.981],[-2.975,1.691,.485,.567]],coat,0.,DUCT)
	_loft([[.993,2.436,.418,.454],[.149,2.543,.569,.598],[-1.163,2.494,.583,.556],
		[-2.212,2.419,.327,.387]],coat,0.,DUCT)
	_hood([[4.712,1.753,.423,.074,dark],[4.503,1.81,.455,.223],[3.856,1.927,.578,.851,dark],
		[3.728,1.941,.588,.862],[2.833,1.992,.611,.842,edge],[2.662,1.996,.62,.857],
		[1.902,2.173,.634,1.067,dark],[1.759,2.171,.636,1.069],[.907,2.147,.637,1.003,coat],
		[.526,2.172,.601,.823]],true)
	# Opaque cabin roof, armoured divider, doors and canopy sills.
	m.box(1.335,3.105,0.,.932,.142,.78,dark,0)
	m.box(3.293,2.735,0.,.926,.093,.749,coat,0)
	for s:float in SIDES:
		m.tube(Vector3(.961,2.188,.615*s),Vector3(2.623,2.051,.603*s),.039,.047,dark,5,0)
		m.tube(Vector3(2.685,2.046,.611*s),Vector3(3.908,1.948,.563*s),.047,.029,dark,5,0)
		m.tube(Vector3(2.718,1.746,.624*s),Vector3(2.735,2.816,.482*s),.051,.038,edge,6,0)
	_wing([[.47,1.22,-.48,1.747,.137],[2.884,.833,-.281,1.639,.091]],coat)
	_lamps(.556,1.661,2.89)
	for s:float in SIDES:
		var z:=1.014*s
		_loft([[.657,2.23,.332,.353,INK],[.721,2.23,.443,.447,edge],
			[.461,2.23,.492,.503],[-.872,2.21,.51,.524],[-1.932,2.192,.476,.469,dark],
			[-2.343,2.267,.434,.358,STEEL],[-2.733,2.36,.397,.274,INK]],coat,z,ROUND)
		_fan(.657,2.23,z,.294,ALLOY)
		for j in 4: m.box(-1.71+j*.154,2.232,s*1.477,.077,.23,.034,dark,0)
		var w:=.379 if longbow else .218
		_loft([[4.453,1.386,.089,.136],[3.977,1.39,w*.739,.334],[3.041,1.404,w,.436],
			[1.53,1.447,w,.415,dark],[.649,1.437,w*.74,.28]],edge if longbow else coat,s*.66,DUCT)
		for x:float in [2.,2.74]:
			m.tube(Vector3(x,1.35,.637*s),Vector3(2.284,.411,1.057*s),.075,.089,STEEL,7,0)
		_wheel(2.284,.4,1.058*s,.382)
		_rocket_pod(.422,1.259,1.76*s,edge)
		_rack(.497,1.197,2.491*s,false)
		if longbow: m.box(.243,1.589,2.84*s,.896,.292,.218,dark,1)
	m.tube(Vector3(-8.497,1.737,0.),Vector3(-8.998,.376,0.),.081,.061,STEEL,7,0)
	_wheel(-8.998,.348,0.,.277)
	# TADS under the smaller offset pilot's night sight and chin cannon.
	m.tube(Vector3(4.884,1.741,0.),Vector3(4.884,.857,0.),.352,.371,dark,9,0)
	m.tube(Vector3(4.905,1.644,0.),Vector3(4.905,1.974,0.),.21,.198,edge,8,0)
	for p:Vector3 in [Vector3(5.,1.809,-.028),Vector3(5.122,1.277,.14),Vector3(5.123,1.232,-.168)]:
		m.tube(p,p+Vector3.RIGHT*.195,.143,.125,INK,8,0)
		m.tube(p+Vector3.RIGHT*.196,p+Vector3.RIGHT*.21,.091,.087,BLUE,7,4)
	m.tube(Vector3(3.414,1.098,0.),Vector3(3.414,.481,0.),.276,.178,dark,8,0)
	m.box(3.495,.414,0.,.816,.217,.276,STEEL,0)
	m.tube(Vector3(3.745,.521,0.),Vector3(4.873,.521,0.),.089,.058,INK,7,0)
	m.tube(Vector3(4.771,.521,0.),Vector3(5.011,.521,0.),.082,.079,STEEL,7,0)

func _wheel(x:float,y:float,z:float,r:float):
	var p:=Vector3(x,y,z)
	for s:float in SIDES:
		var d:=Vector3.BACK*r*s
		m.tube(p,p+d*.282,r,r,INK,9,0)
		m.tube(p+d*.276,p+d*.323,r*.553,r*.432,STEEL,8,0)
