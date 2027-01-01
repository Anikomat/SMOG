extends RefCounted
## Overview meshes. Use the same local parcel axes, observed state, pivot
## and picking surface as the two larger representation levels.
const Geometry=preload("res://view/volume/geometry.gd")
const Model=preload("res://view/volume/apartments.gd")
const Sites=preload("res://view/volume/city_sites.gd")
const LEAVES:=[Color("708d37"),Color("90a947"),Color("427044"),Color("305c42")]
const ROOFS:=[Color("86867a"),Color("768581"),Color("90786a"),Color("65808a"),Color("8e6958")]
const WALLS:=[Color("c6b59a"),Color("abb9b3"),Color("b88065"),Color("9eafb6"),Color("b69778")]

static func canopy(style:int,stage:int) -> String:
	var group:=0 if style<12 else (1 if style<17 else (2 if style<21 else 3))
	var key:="grove_%d_%d"%[group,stage]
	if Geometry.models.has(key): return key
	var m:=Model.new()
	var col:Color=LEAVES[group].darkened(.21*stage)
	# At a few pixels across, a pair of triangles is enough for a crown.
	# The diagonal lies in the orthographic image plane for either team.
	var apex:=Vector3.UP*(.97 if stage<2 else .54)
	var foot:=Vector3.UP*.06
	var side:=Vector3(.38,0.,-.38)
	var center:=Vector3.UP*(.26 if group==3 else .50)
	m.triangle(foot,center-side,apex,col.darkened(.10),152)
	m.triangle(apex,center+side,foot,col,152)
	return m.publish(key)

static func house(style:int,site:int,flat:int,stage:int) -> String:
	var use:=site/1000
	var floors:=(flat%1000)/10 if flat else (site%1000)/10
	if not floors: floors=2 if style<8 else 4
	var finish:=(flat if flat else (site if site else style))%5
	var shape:=0
	if use==Sites.Kind.MARKET: shape=4
	elif use==Sites.Kind.COTTAGE or use==Sites.Kind.HISTORIC: shape=1
	elif style>=18 or use==Sites.Kind.SUPERSTORE: shape=2
	elif flat>=1000 and flat<3000: shape=3
	if stage==3: return ruin()
	var key:="sky_%d_%d_%d_%d"%[shape,finish,floors,stage]
	if Geometry.models.has(key): return key
	var m:=Model.new()
	var h:=.60 if stage==2 else .92
	var wall:Color=WALLS[finish].darkened(.15*stage)
	var roof:Color=ROOFS[finish].darkened(.24*stage)
	# 128..150 encodes a facade's floor count. Fine window bands are
	# filtered on the wall itself, without hundreds of separate quads.
	var mat:=128+clampi(roundi(floors*h/.92),1,22)
	match shape:
		1:
			var eave:=h*.71
			block(m,0.,.95,.88,eave,wall,roof,mat)
			var ridge:=Vector3(0.,h,0.)
			for sign_z:float in [-1.,1.]:
				var a:=Vector3(-.49,eave,.46*sign_z)
				var b:=Vector3(.49,eave,.46*sign_z)
				m.quad(a,b,ridge+Vector3.RIGHT*.49,ridge-Vector3.RIGHT*.49,roof,38)
				m.triangle(Vector3(.475*sign_z,eave,-.44),Vector3(.475*sign_z,eave,.44),Vector3(.475*sign_z,h,0.),wall)
		2: block(m,0.,.98,.95,h*.9,wall,roof,35)
		3:
			block(m,0.,.48,.86,h,wall,roof,mat)
			for s:float in [-1.,1.]: block(m,s*.36,.24,.79,h*.90,wall,roof,mat)
		4:
			# Four strips keep the barrel vault legible when the detailed
			# market is exchanged for its overview mesh.
			var scale:=.73 if stage==2 else 1.
			var eave:=.51*scale
			var glass:=Color("3b5860").darkened(.19*stage)
			block(m,0.,.88,.82,eave,wall,glass,mat)
			for i in 4:
				var a:=PI*.25*i
				var b:=a+PI*.25
				var p:=Vector3(-.47*cos(a),eave+.43*scale*sin(a),-.46)
				var q:=Vector3(-.47*cos(b),eave+.43*scale*sin(b),-.46)
				var span:=Vector3.BACK*.92
				m.quad(p,q,q+span,p+span,roof,38)
				m.triangle(Vector3(0.,eave,-.46),p,q,glass)
				m.triangle(Vector3(0.,eave,.46),q+span,p+span,glass)
		_: block(m,0.,.96,.90,h,wall,roof,mat)
	return m.publish(key)

static func block(m:Model,x:float,w:float,d:float,h:float,wall:Color,roof:Color,mat:int):
	var a:=Vector3(x-w*.5,-.015,-d*.5)
	var b:=a+Vector3.RIGHT*w
	var c:=b+Vector3.BACK*d
	var e:=a+Vector3.BACK*d
	var top:=Vector3.UP*(h+.015)
	m.quad(a,b,b+top,a+top,wall,mat)
	m.quad(b,c,c+top,b+top,wall,mat)
	m.quad(c,e,e+top,c+top,wall,mat)
	m.quad(e,a,a+top,e+top,wall,mat)
	m.quad(a+top,b+top,c+top,e+top,roof,35)

static func ruin() -> String:
	const KEY:="sky_ruin"
	if Geometry.models.has(KEY): return KEY
	var m:=Model.new()
	m.box(0.,0.,-.01,.93,.88,.055,Color("4d4945"))
	m.box(-.20,.14,.045,.37,.38,.072,Color("71675c"))
	return m.publish(KEY)
