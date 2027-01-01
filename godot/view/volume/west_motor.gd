extends RefCounted
## NATO mechanised, reconnaissance and transport models. The chassis origin
## is on the ground. A mount is local to the turntable and turns as a unit.
const Shape=preload("res://view/volume/street_furniture.gd")
const RUBBER:=Color("252828")
const METAL:=Color("424842")
const SEAM:=Color("333832")
const PANE:=Color("28444f")
const GLINT:=Color("659598")
const WHITE:=Color("ebe1bb")
const HEAD:=Color("ffebb0")
const TURN:=Color("df8d37")
const TAIL:=Color("c3482d")
const WEB:=Color("504a36")
const CANVAS:=Color("938768")
const OD:=Color("858354")
const FOREST:=Color("758467")
const SAGE:=Color("87906c")
const SAND:=Color("bdab7c")
const SIDES:=[-1.,1.]
const RINGS:={
	1:[Vector3(-.04,1.8,0),Vector3(-.38,1.98,0),Vector3(-.38,2.03,0)],
	3:[Vector3(.19,1.54,.25),Vector3(-.49,1.91,0),Vector3(-.49,1.91,0)],
	8:[Vector3(1.17,2.07,.57),Vector3(1.41,2.18,.56),Vector3(.65,2.07,0)],
	9:[Vector3(-.21,1.69,.15),Vector3(-.04,1.8,0),Vector3(-.04,1.88,0)],
	12:[Vector3(-.64,1.38,0),Vector3(-.38,1.98,0),Vector3(-.38,2.03,0)],
	13:[Vector3(-.64,1.38,0),Vector3(-.42,1.68,0),Vector3(-.87,1.77,0)]}

static func pivot(id:int,era:int) -> Vector3:
	return RINGS[id][era] if RINGS.has(id) else Vector3.ZERO

static func hull(id:int,era:int) -> Shape:
	var m:=Vehicle.new()
	var y:=pivot(id,era).y
	match id:
		1,9,12:
			if era==0 and id==12: m.cvrt(y,FOREST)
			elif era==0 and id==9: m.amx_p(y)
			elif id==9 or era==0: m.marder(y,era)
			else: m.bradley(y,era==2,id==12)
		3:
			if era==0: m.lynx(y)
			else: m.lav(y,era==2)
		8: m.transport(y,era)
		13:
			if era==0: m.cvrt(y,OD)
			else: m.wheeled_gun(y,era==2)
		5: m.deuce(era)
		16: m.carrier(era)
		17:
			if era==0: m.goer()
			else: m.hemtt(era==2)
	return m

static func mount(id:int,era:int) -> Shape:
	var m:=Vehicle.new()
	match id:
		1,9,12:
			if era==0 and id==12: m.cvrt_turret(false)
			elif era==0 and id==9: m.amx_turret()
			elif id==9 or era==0: m.marder_turret(era)
			else: m.bradley_turret(era==2,id==12)
		3:
			if era==0: m.cupola(OD,true)
			else: m.lav_turret(era==2)
		8:
			if era==2: m.t20()
			else: m.cupola(FOREST if era==1 else SAGE,false)
		13:
			if era==0: m.cvrt_turret(true)
			else: m.gun_turret(era==2)
	return m

class Vehicle extends Shape:
	# Horizontal stations run from the floor to the roof. Keep the two end
	# slopes independent, with a common clipped corner between stations.
	# Each station holds height, aft X, forward X, and half beam.
	func shell(stations:Array,c:Color,cut:=.16,z:=0.):
		var lower:=PackedVector3Array()
		for row:Array in stations:
			var y:float=row[0]
			var a:float=row[1]
			var b:float=row[2]
			var w:float=row[3]
			var ring:=PackedVector3Array([
				Vector3(a,y,z-w+cut),Vector3(a+cut,y,z-w),Vector3(b-cut,y,z-w),Vector3(b,y,z-w+cut),
				Vector3(b,y,z+w-cut),Vector3(b-cut,y,z+w),Vector3(a+cut,y,z+w),Vector3(a,y,z+w-cut)])
			if not lower.is_empty():
				for i in 8:
					var j:=(i+1)%8
					face(lower[i],lower[j],ring[j],ring[i],c if i%2 else c.darkened(.09),1)
			else: cap(ring,c.darkened(.45))
			lower=ring
		cap(lower,c.lightened(.04))

	func cap(ring:PackedVector3Array,c:Color):
		face(ring[0],ring[1],ring[6],ring[7],c,1)
		face(ring[1],ring[2],ring[5],ring[6],c,1)
		face(ring[2],ring[3],ring[4],ring[5],c,1)

	# Inlaid surfaces are drawn just off the supporting panel. Side and
	# end panels can follow the rake of a door, window or glacis.
	func side(x:float,y:float,z:float,w:float,h:float,c:Color,k:=0,rake:=0.,dx:=0.):
		var p:=Vector3(x-w*.5,y,z)
		var a:=Vector3.RIGHT*w
		var b:=Vector3(dx,h,rake)
		face(p,p+a,p+a+b,p+b,c,k)

	func end(x:float,y:float,z:float,w:float,h:float,c:Color,k:=0,rake:=0.):
		var p:=Vector3(x,y,z-w*.5)
		var a:=Vector3.BACK*w
		var b:=Vector3(rake,h,0)
		face(p,p+a,p+a+b,p+b,c,k)

	func top(x:float,y:float,z:float,l:float,w:float,c:Color,k:=0):
		var p:=Vector3(x-l*.5,y,z-w*.5)
		var a:=Vector3.RIGHT*l
		var b:=Vector3.BACK*w
		face(p,p+a,p+a+b,p+b,c,k)

	func stripe(x:float,y:float,z:float,l:=.27,w:=.54):
		top(x,y,z,l,w,WHITE,2)
		top(x+l*.65,y,z,.034,w,WHITE)

	func chevron(x:float,y:float,z:float):
		for d:float in SIDES:
			side(x-.085,y+.135,z,.12,d*.14,WHITE,2,0,.18)

	func aerial(x:float,y:float,z:float,h:=1.13):
		var p:=Vector3(x,y,z)
		tube(p,p+Vector3.UP*.145,.078,.05,METAL,5,0)
		tube(p+Vector3.UP*.13,p+Vector3(-.16,h,0),.023,.012,RUBBER,4,0)

	func vent(x:float,y:float,z:float,l:float,w:float,n:=7,rise:=0.):
		# The slats also work on the sloped engine cover of a Marder.
		end(x+l*.5,y,z,w,rise,SEAM,0,-l)
		for i in n:
			var t:=(i+.22)/n
			end(x+l*(.5-t),y+rise*t+.013,z,w-.065,rise*.55/n,METAL.lightened(.21),0,-l*.55/n)

	func optic(x:float,y:float,z:float,c:Color,w:=.27,h:=.19):
		box(x,y,z,.24,h,w,c.darkened(.17),1)
		end(x+.127,y+h*.31,z,w*.78,h*.57,PANE,4)
		end(x+.132,y+h*.64,z,w*.59,h*.18,GLINT,4)
		box(x+.065,y+h,z,.215,.037,w+.04,c,1)

	func hatch(x:float,y:float,z:float,r:float,c:Color,scope:=false):
		var p:=Vector3(x,y,z)
		tube(p,p+Vector3.UP*.05,r,r,SEAM,8,0)
		tube(p+Vector3.UP*.05,p+Vector3.UP*.099,r*.96,r*.86,c,8,1)
		box(x-r*.76,y+.067,z,.07,.062,r*.94,c.darkened(.24),0)
		if scope: optic(x+r*.55,y+.087,z,c,.3,.115)
		else: box(x+.07,y+.098,z,.046,.044,.21,METAL,0)

	func head(x:float,y:float,z:float,c:Color):
		box(x,y,z,.24,.2,.33,c.darkened(.37),0)
		end(x+.127,y+.028,z,.27,.135,SEAM)
		end(x+.132,y+.055,z,.184,.086,HEAD)
		end(x+.134,y+.047,z+signf(z)*.126,.044,.11,TURN)
		box(x+.03,y+.197,z,.24,.043,.35,c,1)

	func rear(x:float,y:float,z:float):
		box(x,y,z,.093,.155,.31,METAL,0)
		end(x-.052,y+.028,z,.214,.09,TAIL)
		end(x-.055,y+.028,z+signf(z)*.126,.044,.09,TURN)

	func ramp(x:float,y:float,w:float,c:Color,split:=false):
		var h:=y-.63
		box(x-.02,.55,0,.085,h,w,SEAM,0)
		for s:float in SIDES:
			end(x-.07,.59,w*.241*s,w*.47,h-.08,c)
			box(x-.092,.535,w*.32*s,.125,.105,.18,METAL,0)
			if split:
				end(x-.079,y-.44,w*.25*s,w*.23,.155,PANE,4)
				end(x-.083,1.,s*.13,.15,.045,WHITE)
		if not split:
			end(x-.078,.665,-.11,w*.53,h-.21,c.darkened(.23))
			end(x-.085,.7,-.11,w*.48,h-.28,c.lightened(.055))
			end(x-.093,y-.43,-.11,.31,.112,PANE,4)
			end(x-.093,.98,-.32,.04,.156,METAL)

	# Only the outer faces of recessed rims need concentric trim. The hubs
	# and tread are solid so wheels read at oblique camera angles too.
	func rim(p:Vector3,r:float,c:Color,n:=8):
		for i in n:
			var a:=TAU*i/n
			var b:=TAU*(i+1)/n
			var u:=Vector3(cos(a),sin(a),0)*r
			var v:=Vector3(cos(b),sin(b),0)*r
			face(p,p+u,p+v,p,c,0)

	func fasteners(p:Vector3,r:float,size:float,n:int,c:Color):
		for i in n:
			var angle:=TAU*(i+.5)/n
			var u:=Vector3(cos(angle),sin(angle),0)
			var v:=Vector3(-u.y,u.x,0)
			var q:=p+u*r
			face(q-u*size,q-v*size,q+u*size,q+v*size,c,0)

	func wheels(axles:Array,w:float,r:float,c:Color,depth:=.4,duals:=false):
		for x:float in axles:
			tube(Vector3(x,r,-w+.19),Vector3(x,r,w-.19),r*.24,r*.24,METAL,6,0)
			for s:float in SIDES:
				var first:=vertices.size()
				var p:=Vector3(x,r,s*w)
				var a:=Vector3.BACK*s
				var d:=depth*1.6 if duals and x<0 else depth
				tube(p-a*d,p-a*.055,r,r,RUBBER,12,0)
				tube(p-a*.058,p,r,r*.87,Color("303330"),12,0)
				rim(p+a*.007,r*.7,SEAM,10)
				tube(p+a*.01,p+a*.054,r*.54,r*.47,c.darkened(.17),8,1)
				rim(p+a*.059,r*.31,METAL)
				rim(p+a*.063,r*.19,c.lightened(.13),6)
				fasteners(p+a*.062,r*.39,.031,8,Color("a6a28a"))
				fasteners(p+a*.011,r*.629,.052,8,RUBBER)
				for j in 12:
					var t:=TAU*j/12
					var u:=Vector3(sin(t),cos(t),0)*r
					var v:=Vector3(sin(t+.22),cos(t+.22),0)*r
					var lo:=p+u-a*.055
					var hi:=p+v-a*.055
					face(p+u*.881,p+v*.881,hi,lo,METAL,0)
					face(lo,hi,hi-a*(d-.06),lo-a*(d-.06),SEAM,0)
				axle(first,p,r)

	func tracks(span:float,w:float,n:int,c:Color,r:=.35):
		var path:=[Vector2(-span+.64,.005),Vector2(span-.64,.005),Vector2(span,.57),
			Vector2(span-.09,.94),Vector2(-span+.07,.94),Vector2(-span,.57)]
		for s:float in SIDES:
			var outer:=Vector3.BACK*s*w
			var inside:=Vector3.BACK*s*(w-.45)
			var center:=Vector3(0,.49,s*(w-.13))
			for i in 6:
				var a:Vector2=path[i]
				var b:Vector2=path[(i+1)%6]
				var p:=Vector3(a.x,a.y,0)
				var q:=Vector3(b.x,b.y,0)
				var offset:=Vector3(b.y-a.y,a.x-b.x,0).normalized()
				var un:=offset*.103
				face(p+inside,p+outer,q+outer,q+inside,RUBBER,0)
				face(center,p+center.z*Vector3.BACK,q+center.z*Vector3.BACK,center,RUBBER,0)
				face(p+outer,q+outer,q+outer-un,p+outer-un,METAL,0)
				if i==3: continue
				var count:=maxi(2,roundi(p.distance_to(q)/.233))
				for j in count:
					var u:=p.lerp(q,(j+.08)/count)+outer+Vector3.BACK*s*.008
					var v:=p.lerp(q,(j+.78)/count)+outer+Vector3.BACK*s*.008
					face(u,v,v-un*.84,u-un*.84,Color("666356") if j%3==0 else Color("50534b"),0)
					if i!=0: face(u,v,v+inside-outer+offset*.015,u+inside-outer+offset*.015,METAL,0)
			for i in n+2:
				var drive:=i>=n
				var x:=(span-.29)*(-1 if i==n else 1) if drive else lerpf(.81-span,span-.81,float(i)/(n-1))
				var size:=.267 if drive else r
				var first:=vertices.size()
				var p:=Vector3(x,.636 if drive else r+.087,s*(w-.046))
				var a:=Vector3.BACK*s
				tube(p-a*.123,p,size,size,RUBBER,8,0)
				rim(p+a*.007,size*.83,c.darkened(.12))
				rim(p+a*.013,size*.683,METAL)
				tube(p+a*.015,p+a*.049,size*.393,size*.319,c if not drive else WEB,6,1)
				rim(p+a*.054,size*.146,METAL,6)
				fasteners(p+a*.021,size*.542,.041 if drive else .026,8 if drive else 6,
					RUBBER if drive else c.lightened(.35))
				axle(first,p,size)

	func crate(x:float,y:float,z:float,l:float,w:float,h:float,c:Color):
		shell([[y,x-l*.5,x+l*.5,w*.5],[y+h,x-l*.5,x+l*.5,w*.5]],c,.044,z)
		box(x,y+h-.065,z,l+.019,.068,w+.016,c.lightened(.075),1)
		for d:float in SIDES:
			box(x+l*.31*d,y,z,.057,h+.018,w+.044,WEB,0)
			side(x,y+h*.38,z+d*(w*.5+.018),l*.22,h*.22,WHITE)

	func covers(x:float,y:float,d:float,l:float,w:float,c:Color):
		for s:float in SIDES:
			box(x,y,d*s,l,.044,w,SEAM,0)
			box(x,y+.043,d*s,l-.042,.045,w-.04,c,1)
			for t:float in SIDES:
				box(x+t*l*.3,y+.038,s*(d+w*.45),.164,.082,.086,METAL,0)
			box(x,y+.082,(d-w*.27)*s,.188,.054,.052,METAL,0)

	func rack(x:float,y:float,z:float,l:float,w:float,c:Color):
		box(x,y,z,l,.067,w,c.darkened(.24),1)
		for d:float in SIDES:
			box(x,y+.28,z+d*w*.5,l,.046,.045,c,1)
			box(x+d*l*.5,y+.28,z,.05,.046,w,c,1)
			for t:float in SIDES:
				box(x+d*l*.45,y,z+t*w*.49,.05,.31,.05,c.darkened(.17),0)
		for i in 3:
			box(x+l*(i-1)*.31,y+.067,z,l*.293,.24 if i==2 else .19,w*.88,CANVAS.darkened(.107*i),1)
			box(x+l*(i-1)*.31,y+.07,z,.05,.26 if i==2 else .21,w*.91,WEB,0)

	func rail(x:float,y:float,z:float,l:float,c:Color):
		for t:float in SIDES: box(x+l*.47*t,y,z,.044,.124,.045,c,0)
		box(x,y+.116,z,l,.044,.045,c.lightened(.1),0)

	func bow(x:float,y:float,z:float,c:Color):
		for s:float in SIDES:
			head(x-.08,y,z*s,c)
			box(x-.13,y-.065,z*s,.47,.084,.465,c,1)
			box(x-.01,y-.221,z*s*.71,.114,.151,.11,METAL,0)
			for t:float in SIDES: box(x-.05,y+.066,z*s+t*.181,.216,.043,.04,c.lightened(.12),0)

	func stripes(x:float,y:float,z:float,w:float,h:float,c:Color):
		# Broad diagonal patches across the steel panelling stay legible
		# when the card is rasterised without the terrain shader.
		side(x,y,z,w*.51,h,c.darkened(.32),1,0,w*.49)
		side(x+w*.26,y,z+signf(z)*.003,w*.11,h,WEB,1,0,w*.36)

	func skirts(span:float,z:float,c:Color,n:int,h:float):
		for s:float in SIDES:
			box(.0,.934,s*(z-.205),span*2,.109,.496,c.darkened(.29),1)
			var l:=span*2/n
			for i in n:
				var x:=(i+.5)*l-span
				var tone:=c.darkened(.24 if i%4==1 else (.07 if i%2 else .0))
				box(x,1.075-h,s*z,l-.026,h,.115,tone,1)
				for t:float in SIDES:
					side(x+t*l*.374,.996,s*(z+.061),.067,.042,METAL)
				if i==1: chevron(x,.758,s*(z+.072))

	func marder(y:float,era:int):
		var c:Color=[OD,FOREST,Color("687959")][era]
		var heavy:=era==2
		tracks(3.14,1.553,6,c)
		shell([[.39,-2.99,2.82,1.13],[.93,-3.29,3.37,1.31],
			[1.13,-3.29,3.41,1.57],[y,-3.29,1.27,1.36]],c)
		skirts(3.115,1.563 if not heavy else 1.65,c,6,.296 if not heavy else .539)
		bow(3.23,1.133,1.16,c)
		end(3.318,1.184,0,1.72,.07,c.darkened(.23),1,-.222)
		vent(1.998,1.13+(y-1.13)*.47+.018,.61,.84,.92,8,(y-1.13)*.84/2.14)
		hatch(.994,y,-.761,.346,c,true)
		vent(.919,y+.018,.759,.638,.76)
		box(1.66,1.568,-.902,.49,.118,.328,c.darkened(.22),1)
		end(1.918,1.616,-.902,.265,.079,PANE,4)
		ramp(-3.29,y,1.565,c)
		for s:float in SIDES:
			rear(-3.309,1.03,1.115*s)
			rail(-1.854,y,s*1.22,1.49,METAL)
			crate(-2.922,1.106,s*1.485,.529,.274,.452,c.darkened(.12))
			for i in 3:
				var x:=-2.313+.636*i
				if not heavy:
					side(x,1.222,s*1.563,.544,.403,c.darkened(.13),1,-s*.126)
					side(x,1.324,s*1.539,.27,.147,SEAM,0,-s*.046)
					side(x,1.36,s*1.532,.193,.083,c.lightened(.14),1,-s*.026)
			if heavy:
				for i in 5:
					var x:=-2.57+1.064*i
					var h:=.604 if i<4 else .359
					shell([[1.011,x-.514,x+.514,.173],[1.011+h,x-.461,x+.44,.138]],
						c.darkened(.25 if i==1 or i==4 else .052),.044,s*1.522)
					for t:float in SIDES: side(x+t*.326,1.19,s*1.697,.071,.061,METAL)
			else:
				box(.29,1.066,s*1.545,1.386,.299,.163,c,1)
				stripes(-.029,1.074,s*1.63,.694,.284,c)
		for x:float in [-2.153,-1.25]: covers(x,y,.525,.769,.789,c)
		stripe(-2.81,y+.017,-.775)
		if era==0:
			# Remote rear defensive MG on the original troop compartment.
			tube(Vector3(-2.842,y,0),Vector3(-2.842,y+.24,0),.315,.23,c,8,1)
			box(-2.94,y+.2,0,.584,.162,.182,METAL,0)
			tube(Vector3(-3.2,y+.282,0),Vector3(-3.997,y+.316,0),.046,.029,RUBBER,6,0)
		else: vent(-2.811,y+.019,.409,.445,1.027,6)

	func bradley(y:float,late:bool,scout:bool):
		var c:=bradley_coat(late,scout)
		tracks(3.054,1.53,6,c,.334)
		shell([[.382,-2.88,2.63,1.149],[.946,-3.22,3.254,1.381],
			[1.186,-3.22,3.254,1.596],[y-.31,-3.22,1.837,1.596],[y,-3.22,1.201,1.411]],c)
		skirts(3.066,1.586,c,6,.384 if late else .265)
		bow(3.096,1.211,1.241,c)
		ramp(-3.22,y,1.674,c)
		vent(1.819,y-.496+.011,.58,1.06,1.058,10,.504)
		end(2.741,1.373,0,1.968,.09,c.darkened(.33),1,-.228)
		hatch(.852,y,-.874,.374,c,true)
		vent(.731,y+.016,.793,.627,.784,7)
		box(1.121,y-.12,1.19,.42,.249,.399,c.darkened(.26),1)
		top(1.122,y+.135,1.187,.346,.307,SEAM)
		for s:float in SIDES:
			rear(-3.234,1.23,s*1.182)
			crate(-2.797,y-.22,s*1.34,.634,.427,.29,c.darkened(.19))
			if late:
				for i in 5:
					var x:=-2.567+1.08*i
					var h:=.686 if i<4 else .394
					var shade:=c.darkened(.232 if i==1 or i==4 else .05)
					shell([[1.06,x-.529,x+.53,.088],[1.06+h,x-.473,x+.501,.081]],shade,.034,s*1.624)
					for u:float in SIDES:
						for v:float in SIDES:
							side(x+u*.387,1.048+h*(.5+v*.287),1.718*s,.068,.054,METAL)
					if i==2: chevron(x,1.284,1.72*s)
				rail(-2.102,y,1.274*s,1.656,METAL)
			else:
				box(-.749,1.582,s*1.597,4.352,.094,.078,c.lightened(.14),1)
				for i in 3:
					var x:=-2.445+.727*i
					box(x,1.188,s*1.592,.68,.344,.073,c.darkened(.092),1)
					if scout: side(x,1.254,1.635*s,.348,.168,c.lightened(.08))
					else:
						side(x,1.239,1.635*s,.271,.212,SEAM)
						side(x,1.264,1.641*s,.193,.16,c.lightened(.07))
				stripes(.144,1.109,1.607*s,.904,.46,c)
			if scout: rack(-2.09,y,1.048*s,1.21,.47,c)
		if scout:
			hatch(-2.221,y,0,.406,c,true)
			for s:float in SIDES: optic(-2.091,y,s*.572,c,.207,.134)
			stripe(-2.909,y+.012,0)
		else:
			covers(-2.226,y,.477,1.26,.855,c)
			stripe(-2.436,y+.099,.48)

	func bradley_coat(late:bool,scout:bool) -> Color:
		if scout: return Color("a99b73") if late else Color("788162")
		return SAND if late else Color("928b63")

	func amx_p(y:float):
		var c:=SAGE
		tracks(2.677,1.358,5,c,.364)
		shell([[.395,-2.464,2.14,.999],[.982,-2.897,2.932,1.236],
			[1.138,-2.897,2.944,1.389],[y,-2.897,1.151,1.237]],c)
		bow(2.824,1.13,1.065,c)
		vent(1.836,1.138+.225,.54,.983,.913,8,.302)
		hatch(.963,y,-.77,.343,c,true)
		ramp(-2.897,y,1.576,c,true)
		covers(-1.994,y,.451,1.27,.827,c)
		stripe(-2.149,y+.094,.444)
		for s:float in SIDES:
			box(-.049,.904,1.177*s,5.434,.15,.502,c.darkened(.18),1)
			rear(-2.916,1.064,s*.999)
			rail(-1.858,y,s*1.11,1.483,c)
			crate(-2.144,1.081,s*1.398,1.122,.245,.399,c)
			box(-.71,1.145,1.365*s,1.462,.195,.147,c.darkened(.35),0)
			for j in 5: side(-1.281+j*.276,1.161,s*1.444,.056,.152,METAL)
			tube(Vector3(-2.42,.742,s*.904),Vector3(-3.022,.742,s*.904),.202,.171,METAL,8,0)
			tube(Vector3(-3.021,.742,s*.904),Vector3(-3.034,.742,s*.904),.135,.135,RUBBER,8,0)

	func cvrt(y:float,c:Color):
		tracks(2.243,1.08,5,c,.321)
		shell([[.332,-2.118,1.829,.769],[.929,-2.36,2.396,1.006],[y,-2.36,.65,.967]],c)
		bow(2.248,.939,.786,c)
		vent(1.271,y-.283,.369,.971,.777,7,.251)
		hatch(.604,y,-.522,.298,c,true)
		box(-2.363,.694,0,.071,.488,1.109,c.darkened(.212),1)
		end(-2.409,.798,0,.811,.26,c)
		stripe(-1.93,y+.012,.37,.213,.484)
		for s:float in SIDES:
			box(0,.898,.924*s,4.397,.13,.418,c.darkened(.153),1)
			box(-.654,1.012,s*1.003,2.819,.129,.214,c,1)
			crate(-1.916,1.084,s*.995,.624,.337,.315,c.darkened(.142))
			rear(-2.368,.924,s*.731)
			rail(-.694,1.135,s*1.055,1.414,METAL)
		tube(Vector3(.118,1.187,1.119),Vector3(1.461,1.134,1.119),.145,.145,WEB,8,0)
		tube(Vector3(1.436,1.134,1.119),Vector3(1.681,1.132,1.119),.09,.074,METAL,7,0)

	func lynx(y:float):
		tracks(2.166,1.224,4,OD,.36)
		shell([[.36,-2.084,1.694,.784],[.956,-2.307,2.321,1.221],[y,-2.307,1.04,1.073]],OD)
		bow(2.159,.965,.953,OD)
		vent(-1.733,y+.021,.166,.818,1.426,9)
		hatch(.877,y,-.642,.307,OD,true)
		hatch(-.486,y,-.553,.292,OD)
		optic(-.486,y+.124,-.478,OD,.196,.182)
		box(-.65,y+.286,-.478,.444,.148,.159,METAL,0)
		tube(Vector3(-.71,y+.371,-.478),Vector3(-1.647,y+.399,-.478),.051,.032,RUBBER,6,0)
		ramp(-2.307,y,1.146,OD)
		stripe(-.949,y+.013,.579)
		for s:float in SIDES:
			box(-.064,.894,s*1.015,4.272,.143,.488,OD.darkened(.202),1)
			crate(-1.447,1.042,s*1.169,1.166,.317,.332,OD)
			rear(-2.321,.933,s*.834)
			rail(-.332,1.188,s*1.223,1.002,METAL)
			side(.263,1.119,s*1.19,.277,.182,WHITE,2,-.047*s)

	# Thin metal fenders bridge individual wheel arches. The centre
	# keel stays inboard of the tyres, leaving space below the sponsons.
	func undercarriage(axles:Array,w:float,r:float,c:Color):
		var reach:float=axles.back()-axles.front()+r*1.78
		var mid:float=(axles.front()+axles.back())*.5
		shell([[.366,mid-reach*.431,mid+reach*.415,w-.594],
			[2*r+.058,mid-reach*.5,mid+reach*.5,w-.374]],c.darkened(.34),.21)
		wheels(axles,w,r,c,.394)
		for s:float in SIDES:
			for x:float in axles:
				box(x,2*r+.021,s*(w-.168),r*1.44,.083,.409,c.darkened(.167),1)
				for d:float in SIDES:
					side(x+d*r*.77,2*r+.096,s*(w+.041),.054,-r*.439,METAL,0,0,d*r*.244)
			box(axles.front()-r*.902,r*.69,s*(w-.19),.079,r*.91,.402,RUBBER,0)

	func lav(y:float,late:bool):
		var c:=SAND if late else Color("858a69")
		undercarriage([-2.091,-.925,1.029,2.166],1.213,.525,c)
		shell([[1.051,-3.079,3.107,1.156],[1.256,-3.172,3.204,1.248],
			[y,-3.172,1.105,1.06]],c)
		bow(2.961,1.317,.946,c)
		hatch(.905,y,-.66,.351,c,true)
		vent(1.593,y-.301,.552,1.022,.849,8,.318)
		vent(.612,y+.02,.625,.66,.643,6)
		ramp(-3.172,y,1.401,c,true)
		covers(-2.168,y,.421,1.257,.671,c)
		stripe(-2.212,y+.098,-.409)
		for s:float in SIDES:
			rear(-3.181,1.046,.89*s)
			box(.07,.714,1.016*s,.615,.372,.327,c.darkened(.218),1)
			crate(-2.473,1.272,1.176*s,1.041,.233,.324,c)
			tube(Vector3(-2.836,.759,.794*s),Vector3(-3.255,.759,.794*s),.187,.206,METAL,8,0)
			tube(Vector3(-3.25,.759,.794*s),Vector3(-3.274,.759,.794*s),.155,.155,RUBBER,8,0)
			for i in 3:
				side(-2.725+.437*i,1.661,s*1.143,.328,.131,SEAM,0,-.038*s)
				side(-2.725+.437*i,1.712,s*1.137,.253,.067,PANE,4,-.019*s)
			rail(-.477,1.519,1.188*s,1.383,METAL)
			side(-.958,1.224,1.268*s,.294,.197,WHITE,2,-s*.057)
		if late:
			tube(Vector3(-2.431,1.397,1.249),Vector3(-2.431,1.397,1.527),.461,.461,RUBBER,12,0)
			rim(Vector3(-2.431,1.397,1.536),.254,c)
			rim(Vector3(-2.431,1.397,1.546),.117,METAL)
			crate(-2.307,1.389,-1.254,1.084,.362,.414,CANVAS)
		else:
			box(.754,1.271,1.139,1.392,.287,.328,c.darkened(.21),1)
			for j in 7: side(.221+j*.182,1.318,1.312,.11,.186,METAL)

	func transport(y:float,era:int):
		var fox:=era==1
		var c:Color=[SAGE,FOREST,Color("9c976c")][era]
		var a:=-3.542 if fox else -2.949
		var b:=3.658 if fox else 2.984
		var w:=1.46 if fox else 1.255
		var axles:=[-2.005,0.,2.006] if fox else [-1.73,1.746]
		undercarriage(axles,w-.027,.571,c)
		shell([[1.116,a+.063,b-.28,w-.097],[1.382,a,b,w],[y,a,b-1.063,w-.134]],c)
		# The windscreen sits above the bow. A shallow visor and individual
		# armoured covers overhang the two broad panes.
		var nose:=b-1.063
		var rake:=(y-1.382)/1.063
		bow(b-.218,1.462,w-.269,c)
		for s:float in SIDES:
			var z:=s*(w*.414)
			end(nose+.626,y-.618*rake,z,w*.743,.532*rake,SEAM,0,-.532)
			end(nose+.601,y-.573*rake,z,w*.679,.442*rake,PANE,4,-.442)
			end(nose+.264,y-.224*rake,z,w*.61,.031,GLINT,4,-.044)
			box(nose+.053,y-.055,z,.368,.072,w*.77,c.darkened(.132),1)
			box(nose+.202,y+.016,z,.071,.034,w*.719,c,1)
			var slope:=.134/(y-1.382)
			var shift:=slope*.4
			var x:=nose-.304
			side(x+.129,y-.501,s*(w-.12+.501*slope),.829,.403,SEAM,0,-s*shift,-.163)
			side(x+.132,y-.46,s*(w-.108+.46*slope),.697,.323,PANE,4,-s*slope*.323,-.138)
			box(x,1.272,s*(w-.022),.869,.268,.089,c.darkened(.17),1)
			side(x-.234,1.425,s*(w+.031),.166,.037,METAL)
			tube(Vector3(x+.279,y-.443,s*w),Vector3(x+.424,y-.263,s*(w+.194)),.026,.026,METAL,5,0)
			box(x+.416,y-.37,s*(w+.184),.073,.264,.128,METAL,0)
			rear(a-.023,1.25,(w-.222)*s)
			rail(a+1.431,y,s*(w-.251),2.121,METAL)
			for i in 3:
				var q:=a+.556+i*.593
				side(q,y-.434,s*(w-.121+.434*slope),.395,.221,METAL,0,-s*slope*.221)
				side(q,y-.388,s*(w-.11+.388*slope),.31,.138,PANE,4,-s*slope*.138)
				side(q,y-.23,s*(w-.08+.23*slope),.399,.041,c.lightened(.147),0,-s*slope*.041)
			if fox:
				crate(-1.039,1.062,s*(w-.047),.742,.309,.479,c)
				crate(1.031,1.062,s*(w-.047),.699,.309,.479,c.darkened(.18))
				tube(Vector3(a+.317,.997,s*1.084),Vector3(a-.177,.917,s*1.089),.24,.232,METAL,9,0)
				tube(Vector3(a-.177,.917,s*1.089),Vector3(a-.204,.911,s*1.089),.195,.195,RUBBER,9,0)
			else:
				box(-.046,.703,s*(w-.128),1.714,.559,.345,c.darkened(.138),1)
				crate(-.349,.793,s*w,.767,.226,.431,c)
				chevron(.356,.82,s*(w+.054))
		ramp(a,y,1.407,c,true)
		hatch(nose-.507,y,-.528,.334,c,true)
		if era==2: vent(-.089,y+.022,-.731,.59,.63)
		else: vent(.183,y+.021,-.291,.998,1.312,9)
		for i in 2: covers(a+.649+i*.992,y,.461,.837,.8,c)
		stripe(a+.683,y+.104,.445)
		if fox: vent(-.773,y+.018,.278,.682,1.391,7)

	func wheeled_gun(y:float,centauro:bool):
		var c:=gun_coat(centauro)
		var a:=-3.83 if centauro else -3.067
		var b:=3.942 if centauro else 3.123
		var w:=1.481 if centauro else 1.358
		var axles:=[-2.669,-1.286,1.139,2.535] if centauro else [-1.923,.04,1.997]
		undercarriage(axles,w,.609,c)
		shell([[1.215,a+.148,b-.147,w-.083],[1.314,a,b,w],
			[y,a,b-1.886,w-.126]],c,.252)
		bow(b-.235,1.343,w-.256,c)
		end(b-.423,1.314+(y-1.314)*.235,0,1.861,.056,c.darkened(.28),1,-.196)
		hatch(b-2.24,y,-.677,.344,c,true)
		var slope:=(y-1.314)/1.886
		vent(b-1.349,y-.998*slope+.019,.537,.921,1.01,8,.921*slope)
		if centauro:
			vent(1.15,y+.017,.708,1.308,.792,10)
			ramp(a,y,1.738,c,true)
			for s:float in SIDES:
				box(-.113,.774,s*1.228,1.062,.497,.546,c.darkened(.225),1)
				crate(-.123,.862,s*1.493,.811,.217,.387,c)
				crate(a+.622,1.335,s*1.274,.904,.466,.401,c.darkened(.15))
				rail(1.314,y,1.224*s,1.33,METAL)
			stripe(-3.151,y+.021,0)
		else:
			vent(-2.196,y+.023,0,1.169,1.622,9)
			for s:float in SIDES:
				tube(Vector3(a+.426,.767,s*.773),Vector3(a-.094,.767,s*.773),.216,.191,METAL,8,0)
				tube(Vector3(a-.097,.767,s*.773),Vector3(a-.128,.767,s*.773),.146,.146,RUBBER,8,0)
				rail(-2.129,y,1.067*s,1.382,c)
				crate(-1.005,.859,s*1.291,.667,.264,.417,c)
				crate(1.007,.859,s*1.291,.604,.264,.417,c.darkened(.153))
			stripe(-2.28,y+.02,1.007,.44,.241)
		for s:float in SIDES:
			rear(a-.016,1.231,(w-.303)*s)
			box(-.089,1.227,s*(w-.04),-a+b-1.409,.108,.195,c.darkened(.19),1)
			side(.473,1.238,s*(w+.063),.475,.089,WHITE,2)

	func gun_coat(centauro:bool) -> Color:
		return Color("778459") if centauro else Color("968c63")

	# The non-recoiling mantlet overlaps the gun shank throughout the
	# 23 cm kick used by the vehicle shader. Only the moving tubes use 8.
	func bearing(r:float,c:Color):
		tube(Vector3.ZERO,Vector3.UP*.104,r,r,SEAM,12,0)
		tube(Vector3.UP*.092,Vector3.UP*.195,r*1.028,r*.947,c,12,1)

	func auto_gun(x:float,y:float,tip:float,c:Color,r:=.064):
		var p:=Vector3(x,y,0)
		var a:=Vector3.RIGHT
		var span:=tip-x
		tube(p-a*.225,p+a*.209,r*2.37,r*1.72,c.darkened(.201),8,1)
		tube(p-a*.151,p+a*(span-.064),r*1.116,r*.788,METAL,8,8)
		tube(p+a*.173,p+a*.568,r*1.383,r*1.299,c,8,8)
		tube(p+a*(span-.212),p+a*span,r*1.15,r*1.36,SEAM,8,8)
		tube(p+a*span,p+a*(span+.008),r*.788,r*.788,Color("11181a"),8,8)
		for s:float in SIDES:
			for i in 3: side(tip-.173+i*.059,y-.024,s*r*1.31,.031,.047,RUBBER,8)

	func coax(x:float,y:float,z:float,l:=.742):
		var p:=Vector3(x,y,z)
		tube(p,p+Vector3.RIGHT*l,.06,.037,RUBBER,6,0)
		tube(p+Vector3.RIGHT*(l-.114),p+Vector3.RIGHT*(l+.041),.055,.053,METAL,6,0)

	func smoke(x:float,y:float,z:float,c:Color,n:=3):
		var s:=signf(z)
		box(x,y,z,.18,.156,n*.107,c.darkened(.27),0)
		for i in n:
			var p:=Vector3(x,y+.046,z+(i-(n-1)*.5)*.117)
			var q:=p+Vector3(.145,.177,s*.129+(i-(n-1)*.5)*.041)
			tube(p,q,.063,.06,c.darkened(.129),6,1)
			tube(q,q+(q-p)*.097,.063,.063,SEAM,6,0)

	func marder_turret(era:int):
		var c:Color=[OD,FOREST,Color("687959")][era]
		bearing(.729,c)
		tube(Vector3.UP*.146,Vector3.UP*.366,.788,.647,c,10,1)
		shell([[.294,-.543,.601,.316],[.612,-.448,.409,.258]],c,.094)
		# Narrow external autocannon with elevated receiver and an
		# asymmetric ammunition feed, above the two-man turret.
		shell([[.533,-.617,.784,.183],[.821,-.426,.701,.171]],c,.047)
		auto_gun(.707,.706,2.643,c)
		box(-.231,.426,.347,.871,.319,.314,c.darkened(.129),1)
		coax(.121,.647,.326,1.084)
		optic(.114,.359,-.427,c,.328,.261)
		optic(-.268,.682,.342,c,.241,.171)
		smoke(.098,.262,.659,c)
		aerial(-.499,.308,.434,1.061)
		stripe(-.187,.832,0,.187,.274)
		if era==0:
			# MILAN rail on the left shoulder of the first variant.
			box(-.076,.342,-.688,.557,.205,.332,METAL,0)
			var p:=Vector3(-.613,.709,-.685)
			var q:=Vector3(.743,.734,-.685)
			tube(q,p,.167,.177,FOREST,10,1)
			for t:float in [0.,.237,.835,.97]:
				var pos:=p.lerp(q,t)
				tube(pos,pos+Vector3(.075,.002,0),.182,.182,METAL,10,0)
			tube(q,q+Vector3(.049,0,0),.132,.132,RUBBER,9,0)
		else:
			hatch(-.241,.322,-.446,.241,c)
			if era==2:
				box(.164,.549,-.432,.442,.309,.383,c,1)
				end(.392,.598,-.432,.293,.211,PANE,4)
				end(.399,.714,-.432,.214,.061,GLINT,4)
			else: smoke(-.127,.302,-.625,c)

	func amx_turret():
		bearing(.678,SAGE)
		shell([[.136,-.824,.748,.713],[.388,-.874,.628,.681],[.575,-.66,.384,.472]],SAGE,.203)
		shell([[.431,-.406,.856,.211],[.748,-.212,.663,.177]],SAGE.darkened(.103),.072)
		auto_gun(.737,.615,2.703,SAGE)
		hatch(-.402,.575,-.277,.268,SAGE,true)
		optic(.196,.534,.327,SAGE,.338,.194)
		coax(.444,.489,.243,.949)
		aerial(-.614,.432,.463,.991)
		for s:float in SIDES:
			smoke(.22,.278,s*.649,SAGE,2)
			side(-.334,.241,s*.705,.32,.116,WHITE,2)

	func bradley_turret(late:bool,scout:bool):
		var c:=bradley_coat(late,scout)
		bearing(.853,c)
		shell([[.158,-1.036,.923,.911],[.436,-1.14,.916,.975],
			[.814,-.959,.434,.759]],c,.267)
		shell([[.273,.465,1.058,.314],[.611,.407,1.017,.314],
			[.717,.346,.817,.252]],c.darkened(.131),.077)
		auto_gun(.983,.515,3.067,c,.073)
		coax(.824,.442,.256)
		optic(.304,.753,.491,c,.431,.202)
		optic(.289,.772,-.392,c,.327,.18)
		for s:float in SIDES:
			hatch(-.393,.814,.383*s,.298,c,s>0)
			smoke(.629,.307,.751*s,c,4)
			aerial(-.817,.73,.536*s,1.189 if s>0 else .856)
			if late:
				shell([[.239,-.677,.539,.126],[.681,-.651,.457,.081]],
					c.darkened(.164),.062,.901*s)
				for i in 3:
					side(-.509+.411*i,.422,s*1.016,.073,.065,METAL)
		rack(-1.237,.38,0,.462,1.542,c)
		stripe(-.801,.821,0,.228,.491)
		if scout:
			rack(.0,.422,-1.02,1.242,.303,c)
			box(-.478,.886,-.376,.479,.132,.436,c,1)
			optic(-.456,1.018,-.383,c,.444,.314 if late else .184)
			box(.027,.349,1.025,1.147,.384,.292,c.darkened(.158),1)
			chevron(.021,.399,1.176)
		else:
			# Twin armoured missile box. The forward face has two separate
			# recessed tubes, so the hinged end reads even on small cards.
			box(-.319,.377,-.961,.504,.418,.492,METAL,0)
			shell([[.459,-1.074,.62,.331],[.876,-1.074,.62,.331],
				[.968,-1.062,.598,.284]],c,.036,-1.133)
			for x:float in [-.873,.428]:
				box(x,.45,-1.133,.065,.53,.684,c.darkened(.27),1)
			for s:float in SIDES:
				var p:=Vector3(.612,.683,-1.133+s*.151)
				tube(p,p+Vector3.RIGHT*.052,.151,.144,METAL,9,0)
				tube(p+Vector3.RIGHT*.051,p+Vector3.RIGHT*.061,.112,.112,RUBBER,9,0)
			chevron(-.27,.557,-1.471)
			stripe(-.356,.979,-1.133,.176,.418)

	func lav_turret(late:bool):
		var c:=SAND if late else Color("858a69")
		bearing(.658,c)
		shell([[.16,-.784,.715,.712],[.335,-.857,.789,.761],[.667,-.686,.512,.603]],c,.227)
		shell([[.213,.433,.914,.221],[.587,.376,.827,.199]],c.darkened(.173),.061)
		auto_gun(.827,.434,2.918,c,.072)
		coax(.634,.438,.271)
		for s:float in SIDES:
			hatch(-.228,.667,.282*s,.254,c,s>0)
			smoke(.352,.247,s*.649,c)
			aerial(-.562,.546,s*.472,.877 if s>0 else 1.228)
		optic(.306,.634,-.31,c,.309,.264 if late else .19)
		rack(-.925,.272,0,.41,1.169,c)
		stripe(.151,.677,0,.253,.219)
		if late:
			box(.144,.684,.353,.098,.277,.092,METAL,0)
			box(.202,.932,.355,.443,.135,.117,RUBBER,0)
			coax(.397,.994,.354,.917)

	func cupola(c:Color,lynx_mg:bool):
		bearing(.394,c)
		if lynx_mg:
			tube(Vector3.UP*.131,Vector3.UP*.543,.467,.342,c,10,1)
			hatch(-.068,.543,0,.277,c)
			optic(.189,.503,-.201,c,.206,.138)
			aerial(-.271,.365,.245,.984)
		else:
			box(-.032,.163,0,.124,.208,.133,METAL,0)
			for s:float in SIDES:
				side(-.027,.148,.303*s,.589,.466,c,1,-.073*s,-.061)
				end(.252,.148,.217*s,.179,.436,c,1,-.056)
				side(.021,.192,.302*s,.207,.125,WHITE,2,-.02*s)
		var bore:=.556 if lynx_mg else .417
		box(.113,bore-.09,0,.714,.178,.156,METAL,0)
		box(-.043,bore-.151,.182,.321,.241,.19,c.darkened(.173),1)
		auto_gun(.436,bore,1.582,c,.044)
		box(.357,bore+.071,0,.044,.095,.045,RUBBER,0)

	func t20():
		bearing(.526,SAGE)
		tube(Vector3.UP*.184,Vector3.UP*.399,.542,.369,SAGE,9,1)
		shell([[.305,-.45,.537,.239],[.671,-.269,.386,.18]],SAGE,.064)
		auto_gun(.468,.537,2.354,SAGE)
		coax(.126,.482,.265,.968)
		optic(.023,.363,-.316,SAGE,.251,.188)
		crate(-.139,.336,.376,.486,.277,.289,FOREST)
		aerial(-.392,.309,-.19,.911)
		stripe(-.19,.684,0,.174,.277)

	func cvrt_turret(short_gun:bool):
		var c:=OD if short_gun else FOREST
		bearing(.653,c)
		shell([[.14,-.86,.834,.667],[.347,-.906,.861,.804],[.693,-.642,.465,.592]],c,.204)
		shell([[.231,.443,.926,.233],[.576,.304,.814,.233]],c.darkened(.127),.094)
		if short_gun:
			tube(Vector3(.727,.439,0),Vector3(1.989,.47,0),.167,.099,METAL,9,8)
			tube(Vector3(.863,.44,0),Vector3(1.326,.454,0),.184,.153,c,9,8)
			tube(Vector3(1.966,.47,0),Vector3(2.121,.474,0),.13,.123,c,9,8)
			tube(Vector3(2.115,.474,0),Vector3(2.137,.474,0),.084,.084,RUBBER,9,8)
		else: auto_gun(.827,.438,3.043,c,.076)
		coax(.613,.453,.21)
		hatch(-.181,.693,.255,.276,c,true)
		hatch(-.237,.693,-.316,.24,c)
		optic(.221,.645,-.322,c,.238,.185)
		aerial(-.626,.465,.536)
		rack(-.961,.302,0,.408,1.124,c)
		for s:float in SIDES:
			smoke(.337,.249,s*.687,c)
			side(-.285,.355,s*.809,.263,.107,WHITE,2,-.063*s)
		box(-.233,.347,-.812,.452,.337,.206,c.darkened(.084),1)
		if short_gun:
			tube(Vector3(.327,.63,.342),Vector3(.611,.63,.342),.148,.167,c,9,1)
			tube(Vector3(.61,.63,.342),Vector3(.624,.63,.342),.137,.137,HEAD,9,0)

	func gun_turret(centauro:bool):
		var c:=gun_coat(centauro)
		var a:=-1.774 if centauro else -1.198
		var w:=1.162 if centauro else 1.003
		var h:=.834 if centauro else .768
		bearing(.906,c)
		shell([[.144,a+.235,.983,w-.191],[.42,a,1.181,w],[h,a+.167,.563,w-.217]],c,.298)
		shell([[.257,.769,1.373,.37],[.649,.484,1.161,.305]],c.darkened(.171),.13)
		var tip:=5.908 if centauro else 4.957
		var p:=Vector3(0,.496,0)
		var d:=Vector3(1,.015,0)
		tube(p+d*.989,p+d*tip,.142,.097,METAL,10,8)
		tube(p+d*1.184,p+d*1.779,.22,.169,c.darkened(.187),10,8)
		tube(p+d*1.813,p+d*(tip-.884),.141,.114,c,10,8)
		tube(p+d*2.556,p+d*3.112,.188,.166,c.darkened(.17),10,8)
		for t:float in [1.87,2.56,3.043,tip-.932]:
			tube(p+d*t,p+d*(t+.061),.161,.159,METAL,10,8)
		tube(p+d*(tip-.346),p+d*(tip+.049),.149,.162,c.darkened(.234),10,8)
		tube(p+d*(tip+.046),p+d*(tip+.065),.103,.103,RUBBER,10,8)
		coax(.887,.446,.392)
		for s:float in SIDES:
			for j in 2: side(tip-.273+j*.177,.451+.015*tip,.159*s,.112,.099,SEAM,8)
			smoke(.429,.365,(w-.084)*s,c,4)
			hatch(-.217,h,s*.459,.322,c,s>0)
			aerial(a+.414,h-.048,(w-.439)*s,1.184 if s>0 else .913)
			box(a+.676,.327,s*w,.983,.318,.191,c.darkened(.098),1)
			chevron(a+.692,.352,s*(w+.102))
		optic(.319,h-.043,-.54,c,.39,.26)
		optic(.293,h-.044,.479,c,.324,.196)
		stripe(a+.537,h+.012,0,.26,.581)
		rack(a-.114,.341,0,.48,1.688,c)
		if centauro:
			tube(Vector3(-.839,h,.27),Vector3(-.839,h+.319,.27),.184,.174,METAL,8,0)
			optic(-.814,h+.253,.27,c,.369,.217)
			box(-.214,h+.091,-.505,.103,.218,.079,METAL,0)
			box(-.167,h+.291,-.506,.502,.141,.154,RUBBER,0)
			coax(.059,h+.365,-.506,.961)
		else:
			box(.244,.439,-.981,.6,.451,.28,c,1)
			end(.551,.53,-.983,.216,.26,PANE,4)

	# Cargo vehicles share the fittings, but use separate cabs, frames
	# and load arrangements. The open beds are filled from the deck up.
	func frame(a:float,b:float,y:float,w:float,c:Color):
		for s:float in SIDES:
			box((a+b)*.5,y-.322,s*w*.49,b-a,.289,.188,METAL,0)
			box((a+b)*.5,y-.08,s*w*.49,b-a,.09,.277,SEAM,0)
			rear(a,y-.175,s*w*.743)
		box(a,y-.349,0,.152,.172,w*1.996,c.darkened(.208),1)
		for i in 5: box(lerpf(a,b,(i+.5)/5),y-.282,0,.094,.173,w*1.386,SEAM,0)
		end(a-.085,y-.318,0,.468,.102,SEAM)
		for i in 5: end(a-.089,y-.301,(i-2)*.058,.031,.049,WHITE)

	func cab(a:float,b:float,y:float,h:float,w:float,c:Color,over:=false,z:=0.):
		# A tapered steel cab, with the glass following the front slope.
		var roof:=y+h
		var rake:=.135 if over else .204
		var sill:=roof-.759
		var mid:=(a+b)*.5
		shell([[y,a+.069,b-.01,w-.043],[sill,a,b,w],[roof,a,b-rake,w]],c,.096,z)
		shell([[roof-.018,a-.065,b-rake+.081,w+.042],
			[roof+.094,a+.012,b-rake+.016,w-.027]],c.lightened(.066),.101,z)
		for s:float in SIDES:
			var u:=z+s*w*.45
			end(b+.011,sill+.035,u,w*.859,.66,SEAM,0,-rake*.864)
			end(b+.012,sill+.087,u,w*.788,.555,PANE,4,-rake*.731)
			end(b-rake*.644,sill+.53,u,w*.748,.051,GLINT,4,-rake*.071)
			end(b+.017,sill+.115,u,w*.651,.035,METAL,0,-rake*.053)
			var start:=Vector3(b+.028,sill+.026,u+s*.147)
			tube(start,start+Vector3(-.039,.149,-s*.304),.021,.019,RUBBER,5,0)
			var side_z:=z+w*s
			var width:=b-a-.326
			side(mid-.045,sill+.031,side_z+s*.009,width,.667,SEAM,0,0,-.051)
			side(mid-.018,sill+.083,side_z+s*.017,width-.135,.553,PANE,4,0,-.068)
			side(mid+.135,sill+.053,side_z+s*.024,.049,.61,c,1,0,-.046)
			side(mid-.056,y+.104,side_z,width,.623,c.darkened(.36))
			side(mid-.053,y+.126,side_z+s*.009,width-.051,.577,c,1)
			box(mid-.253,sill-.165,side_z+.017*s,.196,.05,.05,METAL,0)
			side(mid+.014,y+.272,side_z+.017*s,.253,.18,WHITE,2)
			box(mid,y-.173,z+s*(w-.075),.821,.069,.351,METAL,0)
			box(mid,y-.121,z+s*(w-.146),.653,.133,.121,c.darkened(.165),1)
			# Double brackets and tall rectangular truck mirrors.
			for j in 2:
				var p:=Vector3(b-.219,sill+.442*j,side_z)
				tube(p,p+Vector3(.089,.121-j*.232,.235*s),.026,.026,METAL,5,0)
			box(b-.122,sill+.071,side_z+s*.231,.079,.322,.159,SEAM,0)
			end(b-.17,sill+.108,side_z+s*.231,.133,.245,GLINT,4)
			box(b-rake+.064,roof-.037,z+s*w*.762,.123,.084,.119,TURN,0)
			if over: head(b-.016,y+.201,z+(w-.271)*s,c)
		box(mid,roof+.094,z,1.02,.038,w*1.457,c.darkened(.116),1)
		stripe(mid,roof+.144,z,.213,w*.877)

	func radiator(x:float,y:float,w:float,h:float,c:Color,n:=9):
		box(x,y,0,.093,h,w,METAL,0)
		end(x+.057,y+.044,0,w-.11,h-.082,RUBBER)
		for i in n:
			var z:=(i-(n-1)*.5)*(w-.135)/n
			box(x+.081,y+.049,z,.042,h-.105,.052,c.darkened(.16),0)
		box(x+.097,y+h*.708,0,.041,.052,w-.081,c,1)

	func exhaust(x:float,y:float,z:float,h:float):
		var p:=Vector3(x,y,z)
		tube(p,p+Vector3.UP*h,.078,.078,METAL,8,0)
		tube(p+Vector3.UP*.19,p+Vector3.UP*h*.77,.128,.128,WEB,8,0)
		for t:float in [.26,.701]:
			tube(p+Vector3.UP*(t*h),p+Vector3.UP*(t*h+.043),.139,.139,SEAM,8,0)
		tube(p+Vector3.UP*h,p+Vector3(-.184,h+.103,0),.081,.085,RUBBER,8,0)

	func fuel(x:float,y:float,z:float,l:float,c:Color):
		box(x,y,z,l,.504,.508,c.darkened(.27),1)
		for s:float in SIDES: box(x+s*l*.314,y-.013,z,.064,.526,.526,METAL,0)
		var p:=Vector3(x,y+.484,z)
		tube(p,p+Vector3.UP*.077,.106,.104,METAL,7,0)

	func bed(a:float,b:float,y:float,w:float,h:float,c:Color,n:=5):
		var x:=(a+b)*.5
		var l:=b-a
		box(x,y-.168,0,l,.18,w*2,c.darkened(.17),1)
		box(x,y+.006,0,l-.111,.024,w*2-.117,WEB,0)
		for d:float in SIDES:
			box(x+d*(l*.5-.043),y,0,.087,h,w*2,c,1)
			for i in 5: box(x+d*l*.5,y,i*.422-.844,.058,h,.067,c.lightened(.055),1)
			for i in 3:
				box(x,y+h*i/3,d*(w-.035),l,h/3-.018,.076,c.darkened(i*.047),1)
			box(x,y+h-.051,d*w,l,.064,.119,c.lightened(.077),1)
			for i in n+1:
				var q:=a+.067+i*(l-.134)/n
				box(q,y-.099,d*(w+.021),.077,h+.137,.103,c.lightened(.038),1)
				box(q,y-.119,d*(w+.053),.146,.081,.102,METAL,0)
				side(q,y+h-.137,d*(w+.076),.043,.044,SEAM)
			side(a+.293,y+.105,(w+.015)*d,.247,.147,WHITE,2)
			box(a+.129,y-.579,d*(w-.289),.071,.472,.447,RUBBER,0)
		end(a-.039,y+.133,.67,.177,.119,TURN)
		end(a-.039,y+.133,-.67,.177,.119,TURN)

	func tarp(a:float,b:float,y:float,w:float,h:float,c:Color,n:int):
		# Cloth rises over transverse bows. Alternating stations put a
		# shallow sag and small folds between the raised canvas seams.
		var section:=[Vector2(-w,y),Vector2(-w*.989,y+h*.666),Vector2(-w*.83,y+h*.866),
			Vector2(-w*.48,y+h*.964),Vector2(0,y+h),Vector2(w*.48,y+h*.964),
			Vector2(w*.83,y+h*.866),Vector2(w*.989,y+h*.666),Vector2(w,y)]
		var prev:=PackedVector3Array()
		for i in 2*n+1:
			var x:=lerpf(a,b,i/(2.*n))
			var sag:=.049 if i%2 else .0
			var ring:=PackedVector3Array()
			for k in section.size():
				var q:Vector2=section[k]
				var p:=Vector3(x,q.y-sag*absf(1.-q.x/w*.547),q.x-signf(q.x)*sag*.41)
				ring.append(p)
				if k==0: continue
				if i>0: face(prev[k-1],prev[k],p,ring[k-1],c.darkened(.05 if i%2 else .015),1)
				if i%2==0:
					var p1:Vector3=ring[k-1]
					var out:=Vector3(0,.016,.016*signf(p1.z+p.z))
					var u:=Vector3.RIGHT*.035
					face(p1+out-u,p+out-u,p+out+u,p1+out+u,WEB,0)
			if i==0 or i==2*n:
				for j in range(2,ring.size()): face(ring[0],ring[j-1],ring[j],ring[0],c.darkened(.1),1)
			prev=ring
		end(a-.015,y+.056,0,w*1.624,h*.621,c.darkened(.318))
		end(a-.025,y+.069,0,w*1.54,h*.565,c)
		for s:float in SIDES:
			end(a-.033,y+.04,s*w*.688,.049,h*.655,WEB)
			for i in n:
				var x:=lerpf(a,b,(i+.5)/n)
				side(x,y+.068,s*(w-.002),.056,.271,WEB,0,-s*.029,.093)
			box((a+b)*.5,y+.022,w*s,b-a,.055,.051,CANVAS,0)

	func pallets(a:float,b:float,y:float,w:float,n:int,c:Color,tall:bool):
		var l:=(b-a)/n
		for i in n:
			var x:=a+l*(i+.5)
			box(x,y,0,l-.082,.104,w*1.87,WEB,0)
			for s:float in SIDES:
				var z:=s*w*.476
				var stack:=2 if tall or i%2==0 or s<0 else 1
				for j in stack:
					var paint:=c if (i+j+(1 if s>0 else 0))%3 else CANVAS
					crate(x,y+.106+j*.501,z,l-.186,w*.862,.492,paint)
					for t:float in SIDES:
						top(x+t*l*.206,y+.603+j*.501,z,.09,.243,WHITE)
				for t:float in SIDES:
					box(x+t*l*.41,y+.043,z,.055,.085,w*.877,OD,1)
			if tall or i%2==0:
				box(x,y+1.12,0,.079,.044,w*1.923,WEB,0)
				for s:float in SIDES: side(x,y+.091,s*w*.966,.084,1.049,WEB)

	func deuce(era:int):
		var small:=era==0
		var c:Color=[OD,FOREST,SAND][era]
		var a:=-3.482 if small else -3.927
		var b:=3.469 if small else 3.826
		var y:=1.255 if small else 1.376
		var w:=1.133 if small else 1.187
		var r:float=[.516,.565,.622][era]
		var front:=b-1.09
		var back:=b-2.94
		var nose:=b-1.478
		wheels([a+1.041,a+2.41,front],w,r,c,.39,era<2)
		frame(a,b,y,w,c)
		bed(a,.368,y,w,.582,c)
		if era==2: pallets(a+.086,.279,y+.032,w,3,FOREST,true)
		else: tarp(a+.05,.326,y+.581,w,1.096 if small else 1.261,CANVAS if small else Color("737756"),4)
		cab(back,nose,y-.139,1.525 if small else 1.676,w-.017,c)
		shell([[y-.237,nose-.17,b,.629],[y+.431,nose-.094,b,.629],
			[y+.593,nose-.09,b-.037,.512]],c,.082)
		radiator(b,y-.23,1.21,.778,c,11)
		box(b+.084,y-.455,0,.231,.207,w*2+.159,METAL,0)
		for s:float in SIDES:
			box(front+.153,y+.074,.854*s,1.695,.133,.647,c.darkened(.084),1)
			box(b-.16,y-.179,.869*s,.27,.348,.453,c,1)
			head(b-.053,y-.099,.861*s,c)
			box(front-.589,y-.391,s*.879,.093,.524,.486,RUBBER,0)
			box(-.448,y-.428,.801*s,1.112,.355,.541,c.darkened(.25),1)
			fuel(.319,y-.483,s*.836,.896,c)
			box(b+.219,y-.422,s*.741,.065,.13,.11,WHITE,0)
			side((nose+b)*.5,y+.221,s*.636,.483,.11,WHITE,2)
			for j in 5: side(nose+.192+.115*j,y+.425,s*.637,.059,.083,SEAM)
		exhaust(nose+.094,y+.087,.748,1.59 if small else 1.775)
		if not small:
			hatch(back+.618,y+1.669,.415,.362,c)
			var p:=Vector3(.518,y+.626,-.427)
			tube(p,p+Vector3.RIGHT*.34,.53,.53,RUBBER,12,0)
			tube(p+Vector3.RIGHT*.336,p+Vector3.RIGHT*.364,.286,.27,c,9,1)
		else: aerial(back+.173,y+1.48,-.777,.796)

	func carrier(era:int):
		var c:Color=[Color("83815e"),FOREST,Color("98976c")][era]
		var a:=-2.819
		var y:=1.123
		tracks(2.692,1.309,5,c,.388)
		shell([[.382,-2.539,2.269,.93],[.953,a,2.868,1.288],[y,a,2.869,1.288]],c)
		cab(1.052,2.781,y-.044,1.458,1.261,c,true)
		radiator(2.792,y+.094,1.315,.523,c)
		box(2.853,.842,0,.197,.172,2.39,METAL,0)
		bed(a,.385,y+.028,1.251,.512,c,4)
		shell([[y,.403,1.096,.989],[1.86,.477,1.103,.939]],c)
		vent(.782,1.878,.0,.522,1.543,6)
		for s:float in SIDES:
			box(.755,1.126,s*1.107,.577,.638,.288,c.darkened(.13),1)
			rear(a-.099,.953,s*1.112)
			box(0,.927,s*1.176,5.31,.111,.344,c.darkened(.23),1)
		exhaust(.759,1.628,1.128,1.177)
		if era==1: tarp(a+.048,.342,1.663,1.26,1.104,Color("858365"),4)
		else: pallets(a+.093,.283,1.191,1.202,2,c.darkened(.18),era==2)
		if era==2:
			hatch(1.879,2.669,.474,.36,c,true)
			aerial(1.29,2.611,-.98,.791)
		else: rail(1.914,2.641,-1.067,1.033,c)

	func goer():
		# The M520's tractor and load module meet at a visible central
		# articulation. Single large flotation tyres support each half.
		var c:=OD
		wheels([-2.269,2.487],1.319,.85,c,.674)
		frame(-4.15,.295,1.74,1.308,c)
		frame(1.21,4.111,1.735,1.26,c)
		box(.768,1.12,0,1.877,.373,.558,METAL,0)
		tube(Vector3(.782,1.045,0),Vector3(.782,1.706,0),.252,.225,OD,10,1)
		for s:float in SIDES:
			tube(Vector3(-.08,1.27,.695*s),Vector3(1.518,1.27,.695*s),.104,.079,METAL,7,0)
			box(2.639,1.72,s*.967,2.921,.111,.79,c,1)
			box(1.449,1.045,s*.947,.077,.713,.653,RUBBER,0)
			head(4.059,1.787,s*1.037,c)
			box(3.856,.894,s*.821,.582,.135,.666,METAL,0)
		bed(-4.15,.285,1.755,1.317,.453,c,4)
		pallets(-4.028,.173,1.794,1.305,3,c,false)
		cab(2.486,4.069,1.827,1.426,.708,c,false,-.583)
		shell([[1.828,1.312,4.057,.568],[2.415,1.386,3.885,.519]],c,.118,.702)
		vent(2.764,2.431,.677,1.923,.818,11)
		exhaust(1.567,2.316,.912,.855)
		box(4.132,1.185,0,.244,.222,2.585,c.darkened(.183),1)
		crate(1.81,1.762,-.659,1.105,.981,.494,FOREST)
		aerial(2.712,3.334,-1.083,.73)

	func hemtt(late:bool):
		var c:=SAND if late else FOREST
		var a:=-4.988
		var y:=1.477
		wheels([-3.628,-2.141,1.627,3.132],1.255,.626,c,.456)
		frame(a,4.898,y,1.207,c)
		cab(3.144,4.89,1.268,1.534,1.219,c,true)
		radiator(4.892,1.315,1.219,.665,c,10)
		box(4.964,1.019,0,.218,.244,2.516,METAL,0)
		for s:float in SIDES:
			fuel(-.374,.789,s*.895,1.608,c)
			box(2.426,1.255,s*1.048,3.21,.094,.531,c,1)
			box(4.314,.713,s*.998,.879,.1,.51,METAL,0)
			box(4.366,.797,s*1.077,.073,.441,.071,METAL,0)
			box(4.625,.984,s*.998,.439,.094,.476,c,1)
			rail(3.838,2.899,s*1.063,1.139,c)
		shell([[1.417,1.109,3.133,1.041],[2.323,1.151,3.106,.989]],c)
		vent(2.15,2.343,0,1.259,1.51,9)
		exhaust(2.758,1.965,-1.113,1.066)
		crate(1.896,1.532,-1.006,1.198,.463,.614,c.darkened(.176))
		var p:=Vector3(1.982,1.994,1.014)
		tube(p,p+Vector3.BACK*.362,.598,.598,RUBBER,12,0)
		rim(p+Vector3.BACK*.368,.313,c)
		rim(p+Vector3.BACK*.381,.152,METAL)
		bed(-4.269,1.039,y,1.241,.493,c,6)
		pallets(-4.196,.956,y+.045,1.192,4,c.darkened(.209),late)
		if late: hatch(3.791,2.932,.527,.357,c)
		# Stowed handling crane. Aft pedestal, two nested boom sections,
		# exposed ram, cable and hook all stay attached to the load deck.
		box(-4.663,y-.083,0,.645,.348,2.437,c,1)
		tube(Vector3(-4.641,y+.208,.884),Vector3(-4.641,2.728,.884),.229,.196,c,9,1)
		tube(Vector3(-4.641,2.068,.874),Vector3(-4.641,2.563,-.442),.075,.051,METAL,7,0)
		box(-4.634,2.564,.256,.276,.291,1.622,c.darkened(.14),1)
		box(-4.639,2.681,-.496,.223,.208,1.402,c,1)
		box(-4.639,2.353,-.549,.213,.153,1.157,METAL,0)
		tube(Vector3(-4.643,2.696,-1.119),Vector3(-4.643,2.021,-1.119),.028,.028,RUBBER,5,0)
		box(-4.643,1.93,-1.117,.146,.181,.142,TURN,0)
		for s:float in SIDES: box(-4.657,.78,1.167*s,.213,.685,.183,METAL,0)
