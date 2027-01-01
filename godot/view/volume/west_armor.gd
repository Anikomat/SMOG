extends "res://view/volume/street_furniture.gd"
## A fresh builder for each half of a vehicle. Metres, +X forward, +Z right.
## Colour stays in sRGB so cards and the runtime pigment conversion share it.
const Shape=preload("res://view/volume/street_furniture.gd")
const RUBBER:=Color("282a27")
const TREAD:=Color("47483d")
const GUN:=Color("484d43")
const BLACK:=Color("171d1e")
const OPTIC:=Color("234450")
const FLASH:=Color("84b4af")
const MARK:=Color("ddd7b8")
const HEAD:=Color("ffe4a9")
const STOP:=Color("c54b35")
const CLOTH:=Color("887958")
const FLANKS:=[-1.,1.]
const M60:=0
const ABRAMS:=1
const LEO1:=2
const CHIEF:=3
const LEO2:=4
const M109:=5
const ABBOT:=6
const M106:=7
const M110:=8
const GEPARD:=9
const CHAPARRAL:=10
const ROLAND:=11
# Shared running gear and deck dimensions. M108 and M109 use the same hull.
const FAMILY:={2:[M60,ABRAMS,ABRAMS],10:[LEO1,LEO1,M60],11:[CHIEF,LEO2,LEO2],
	4:[M109,M109,M109],14:[M109,ABBOT,M106],15:[M110,M110,M110],
	19:[GEPARD,GEPARD,GEPARD],20:[CHAPARRAL,ROLAND,ROLAND]}
# Half length, half beam, turret ring height, ring centre on the X axis.
const SIZE:=[
	Vector4(3.47,1.81,1.59,.12), Vector4(3.94,1.83,1.48,.18),
	Vector4(3.48,1.69,1.49,.05), Vector4(3.76,1.77,1.51,.13),
	Vector4(3.86,1.87,1.48,.12), Vector4(3.09,1.58,1.65,-.91),
	Vector4(2.92,1.32,1.56,-.82), Vector4(2.43,1.35,1.82,-.71),
	Vector4(3.26,1.58,1.45,-1.21), Vector4(3.62,1.69,1.55,.16),
	Vector4(3.03,1.34,1.55,-.81), Vector4(3.40,1.61,1.81,-.38)]
const WHEELS:=[6,7,7,6,7,7,6,5,5,7,5,6]
const PAINT:={
	2:["8c8a60","898962","c2ad7b"], 10:["81835e","738064","7a8054"],
	11:["727956","758260","6b805d"], 4:["8e8a61","758360","af9e77"],
	14:["85865a","747e59","89916c"], 15:["878459","7a8460","aa9c71"],
	19:["81845e","768764","74805a"], 20:["838659","837f60","72815f"]}

var role:int
var era:int
var family:int
var length_half:float
var beam:float
var deck:float
var coat:Color
var shade:Color
var light:Color
var patch:Color

static func pivot(id:int,year:int) -> Vector3:
	var size:Vector4=SIZE[FAMILY[id][year]]
	return Vector3(size.w,size.z,0)

static func hull(id:int,year:int) -> Shape:
	var body=new(id,year)
	body._running_gear()
	if body.family<=LEO2 or body.family==GEPARD:
		body._tank_deck()
	elif body.family==M110:
		body._open_carriage()
	elif body.family==CHAPARRAL:
		body._carrier()
	else:
		body._gun_deck()
	return body

static func mount(id:int,year:int) -> Shape:
	var turret=new(id,year)
	match turret.family:
		M60,LEO1,CHIEF: turret._cast()
		ABRAMS: turret._abrams()
		LEO2: turret._leopard_2()
		M109,ABBOT: turret._howitzer()
		M106: turret._mortar()
		M110: turret._eight_inch()
		GEPARD: turret._flak()
		CHAPARRAL: turret._chaparral()
		ROLAND: turret._roland()
	return turret

func _init(id:int,year:int):
	role=id
	era=year
	family=FAMILY[id][year]
	var dims:Vector4=SIZE[family]
	length_half=dims.x
	beam=dims.y
	deck=dims.z
	coat=Color(PAINT[role][era])
	shade=coat.darkened(.23)
	light=coat.lightened(.15)
	patch=Color("494d3e") if family==CHIEF else Color("675840")
	if era==0 and family!=CHIEF: patch=coat.darkened(.16)
	if era==2 and role in [2,4,15]: patch=Color("a58e66")

# Angular camouflage is built into the skin. No decal meshes on the seams.
func _panel(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tone:Color):
	if a.distance_to(b)<1.18 or (era==0 and family!=CHIEF):
		face(a,b,c,d,tone,1)
		return
	var t:=.24+.095*sin(a.x+a.z*2.3)
	var p:=a.lerp(b,t)
	var q:=d.lerp(c,t+.14)
	var r:=a.lerp(b,t+.26)
	var u:=d.lerp(c,t+.31)
	face(a,p,q,d,tone,1)
	face(p,r,u,q,patch,1)
	face(r,a.lerp(b,t+.36),d.lerp(c,t+.39),u,shade.darkened(.26),1)
	face(a.lerp(b,t+.36),b,c,d.lerp(c,t+.39),tone,1)

# Stations run from the breech end to the nose. The front and rear breaks
# are independent, giving a broad glacis or an abrupt cut at the mantlet.
func _shell(rows:Array,tone:Color,painted:=true):
	var prev:=PackedVector3Array()
	for row:Array in rows:
		var y:float=row[0]
		var rear:float=row[1]
		var nose:float=row[2]
		var w:float=row[3]
		var cut:float=row[4]
		var shoulder:float=row[5]
		var cheek:float=row[6]
		var ring:=PackedVector3Array([
			Vector3(rear,y,-w+cut),Vector3(rear+cut,y,-w),
			Vector3(nose-shoulder,y,-w),Vector3(nose,y,-cheek),
			Vector3(nose,y,cheek),Vector3(nose-shoulder,y,w),
			Vector3(rear+cut,y,w),Vector3(rear,y,w-cut)])
		if not prev.is_empty():
			for j in 8:
				var k:=(j+1)%8
				if painted: _panel(prev[j],prev[k],ring[k],ring[j],tone)
				else: face(prev[j],prev[k],ring[k],ring[j],tone,1)
		else:
			_cap(ring,tone.darkened(.28))
		prev=ring
	_cap(prev,tone)

func _cap(points:PackedVector3Array,tone:Color,kind:=1):
	for i in range(2,points.size()):
		face(points[0],points[i-1],points[i],points[0],tone,kind)

# Folded sheet or box section extruded across the vehicle.
func _press(points:Array,z:float,width:float,tone:Color,kind:=1):
	var edge:=PackedVector3Array()
	var outer:=PackedVector3Array()
	for xy:Vector2 in points:
		edge.append(Vector3(xy.x,xy.y,z-width*.5))
		outer.append(Vector3(xy.x,xy.y,z+width*.5))
	_cap(edge,tone,kind)
	_cap(outer,tone,kind)
	for i in points.size():
		face(edge[i-1],edge[i],outer[i],outer[i-1],tone,kind)

func _top(x:float,y:float,z:float,l:float,w:float,c:Color,kind:=1):
	var a:=Vector3(x-l*.5,y,z-w*.5)
	face(a,a+Vector3.RIGHT*l,a+Vector3(l,0,w),a+Vector3.BACK*w,c,kind)

func _flank(x:float,y:float,z:float,l:float,h:float,c:Color,kind:=1):
	var a:=Vector3(x-l*.5,y,z)
	face(a,a+Vector3.RIGHT*l,a+Vector3(l,h,0),a+Vector3.UP*h,c,kind)

func _end(x:float,y:float,z:float,h:float,w:float,c:Color,kind:=1):
	var a:=Vector3(x,y,z-w*.5)
	face(a,a+Vector3.BACK*w,a+Vector3(0,h,w),a+Vector3.UP*h,c,kind)

func _vent(x:float,y:float,z:float,l:float,w:float,n:int):
	_top(x,y,z,l,w,BLACK,0)
	var step:=l/n
	for i in n:
		_top(x-l*.5+step*(i+.5),y+.012,z,step*.55,w*.96,GUN,0)

func _lid(x:float,y:float,z:float,r:float,high:=.11):
	var p:=Vector3(x,y,z)
	tube(p,p+Vector3.UP*(high*.47),r,r,BLACK,10,0)
	tube(p+Vector3.UP*(high*.46),p+Vector3.UP*high,r,r*.85,coat,10,1)
	box(x-r*.7,y+high-.03,z,.085,.07,r,shade,1)
	_top(x+r*.2,y+high+.012,z,.062,r*.56,light)
	# Raised grab handle and a pair of visible hinge knuckles.
	var handle:=Vector3(x+r*.22,y+high+.049,z-r*.241)
	tube(handle,handle+Vector3.BACK*r*.482,.024,.024,GUN,4,0)
	for s:float in FLANKS:
		box(x-r*.7,y+high-.023,z+r*.396*s,.12,.076,.068,light,1)
		box(x+r*.22,y+high,z+r*.203*s,.046,.055,.049,GUN,0)

func _tools(x:float,y:float,z:float,s:float):
	# A shovel and pry bar clamped to the accessible fender.
	var a:=Vector3(x-.56,y+.044,z)
	tube(a,a+Vector3.RIGHT*1.059,.031,.028,CLOTH,6,0)
	var p:=a+Vector3.RIGHT*.92
	face(p-Vector3.BACK*.103,p+Vector3.BACK*.103,p+Vector3(.284,.026,.07),p+Vector3(.284,.026,-.07),GUN,0)
	var b:=a+Vector3.BACK*.164*s
	tube(b,b+Vector3.RIGHT*1.174,.021,.023,GUN,5,0)
	for i in 2: box(x-.309+i*.606,y,z+s*.065,.047,.089,.285,shade,1)

func _hinged_panel(x:float,y:float,z:float,l:float,w:float):
	_top(x,y+.014,z,l,w,GUN,0)
	_top(x,y+.023,z,l-.046,w-.045,coat)
	for s:float in FLANKS:
		box(x-l*.471,y+.016,z+w*.341*s,.096,.061,.109,shade,1)
	_top(x+l*.31,y+.034,z,.071,w*.422,shade)

func _sight(x:float,y:float,z:float,w:float,h:float,l:=.26):
	box(x,y,z,l,h,w,shade,1)
	box(x,y+h-.036,z,l+.06,.062,w+.04,coat,1)
	_end(x+l*.5+.012,y+h*.24,z,h*.54,w*.81,OPTIC,4)
	_end(x+l*.5+.016,y+h*.55,z,h*.12,w*.73,FLASH,4)

func _whip(x:float,y:float,z:float,h:=1.1):
	var p:=Vector3(x,y,z)
	tube(p,p+Vector3.UP*.18,.073,.052,shade,6,1)
	tube(p+Vector3.UP*.15,p+Vector3(-.13,h,0),.024,.013,BLACK,4,0)

func _mg(x:float,y:float,z:float,heavy:=false):
	var reach:=1.11 if heavy else .89
	box(x,y,z,.13,.21,.12,GUN,0)
	box(x,y+.16,z,.52,.15,.14,RUBBER,0)
	box(x-.05,y+.12,z-.156,.25,.25,.188,shade,1)
	tube(Vector3(x+.22,y+.24,z),Vector3(x+reach,y+.29,z),.051,.035,BLACK,6,0)
	if heavy:
		tube(Vector3(x+.23,y+.24,z),Vector3(x+.58,y+.26,z),.076,.058,GUN,6,0)
		box(x-.26,y+.23,z,.072,.16,.17,BLACK,0)

func _smoke(x:float,y:float,z:float,n:=4):
	var s:=signf(z)
	box(x,y-.04,z,.16*n,.16,.145,shade,1)
	for i in n:
		var a:=Vector3(x+.145*(i-(n-1)*.5),y,z)
		var b:=a+Vector3(.055+i*.033,.225,.15*s)
		tube(a,b,.078,.067,GUN,5,0)
		var u:=(b-a).normalized()*.014
		tube(b,b+u,.057,.057,BLACK,4,0)

func _badge(x:float,y:float,z:float,german:=false):
	var s:=signf(z)
	if german:
		for j in 2:
			var w:=.36-.045*j
			var h:=.134-.042*j
			var c:=MARK if j==0 else BLACK
			var zz:=z+s*.007*j
			_flank(x,y-h*.5,zz,w,h,c,0)
			_flank(x,y-w*.5,zz,h,w,c,0)
	else:
		for k:float in FLANKS:
			var a:=Vector3(x,y+.14,z)
			var b:=a+Vector3(.242*k,-.24,0)
			face(a,b,b-Vector3.UP*.096,a-Vector3.UP*.096,MARK,2)

# Armour sits on a narrow lower tub. The running gear remains visible
# between the apron and the lower run, including under the side overhang.
func _wheel(x:float,y:float,z:float,r:float,end:bool):
	var first:=vertices.size()
	var p:=Vector3(x,y,z)
	var out:=Vector3.BACK*signf(z)
	tube(p-out*.23,p,r,r*.98,RUBBER,12,0)
	tube(p,p+out*.025,r*.89,r*.78,shade if end else coat,12,1)
	tube(p+out*.026,p+out*.04,r*.63,r*.61,shade.darkened(.27),10,0)
	tube(p+out*.04,p+out*.094,r*.36,r*.27,light if end else coat,8,1)
	for i in (8 if end else 4):
		var a:=TAU*i/(8. if end else 4.)
		var q:=p+out*.047+Vector3(cos(a),sin(a),0)*r*.478
		var w:=r*(.118 if end else .064)
		face(q-Vector3.RIGHT*w,q+Vector3.UP*w,q+Vector3.RIGHT*w,q-Vector3.UP*w,BLACK if end else light,0)
	axle(first,p,r)

func _running_gear():
	var count:int=WHEELS[family]
	var thick:=.576 if family<=LEO2 or family in [GEPARD,M110] else .418
	var f:=length_half-.11
	var span:=f-.998
	var rad:=minf(.401,span/(count-1)-.024)
	var top:=maxf(.99,rad*2+.346)
	var end_r:=minf(.326,rad*.89)
	var path:=[Vector2(-span-.116,.024),Vector2(span+.116,.024),
		Vector2(f-.03,.52),Vector2(f,.82),Vector2(f-.21,top),
		Vector2(-f+.21,top),Vector2(-f,.82),Vector2(-f+.03,.52)]
	for s:float in FLANKS:
		var edge:=beam-.094
		var z:=s*(edge-thick*.5)
		_press(path,z-s*thick*.25,thick*.57,RUBBER,0)
		for j in path.size():
			var a:Vector2=path[j-1]
			var b:Vector2=path[j]
			var d:=b-a
			var n:=Vector2(-d.y,d.x).normalized()
			var u:=Vector3(n.x,n.y,0)
			var p:=Vector3(a.x,a.y,edge*s)
			var q:=Vector3(b.x,b.y,edge*s)
			var inward:=-Vector3.BACK*s*thick
			face(p,q,q+inward,p+inward,RUBBER,0)
			face(p,q,q+u*.105,p+u*.105,TREAD,0)
			var links:=maxi(1,roundi(d.length()/.207))
			for i in links:
				var v:=p.lerp(q,(i+.09)/links)-u*.012
				var w:=p.lerp(q,(i+.78)/links)-u*.012
				var tone:=Color("666455") if i%3==0 else TREAD
				face(v,w,w+inward,v+inward,tone,0)
				face(v,w,w+u*.079,v+u*.079,tone.lightened(.055),0)
		var outer:=(edge-.078)*s
		for i in count:
			var x:=lerpf(-span,span,float(i)/(count-1))
			if family==CHIEF: x+=[.0,-.036,.028,-.028,.036,.0][i]
			elif family==GEPARD and i>=3: x+=.11
			_wheel(x,.103+rad,outer,rad,false)
		for k:float in FLANKS:
			_wheel((f-.365)*k,top-.36,outer,end_r,true)
		if family in [M60,LEO1,M110]:
			for j in 3:
				_wheel((j-1)*span*.71,top-.17,outer-s*.06,.117,false)
		# Front mud flap, fender lip and headlamp guards.
		box(0,top,z,length_half*2-.1,.092,thick+.135,shade,1)
		_press([Vector2(f-.27,top+.089),Vector2(f+.049,top+.037),
			Vector2(f+.126,top-.23),Vector2(f+.011,top-.265)],z,thick+.11,shade)
		box(f-.103,top+.076,z,.268,.172,.356,GUN,0)
		_end(f+.038,top+.107,z,.108,.21,HEAD,0)
		for side:float in FLANKS: box(f-.091,top+.089,z+side*.186,.312,.217,.034,coat,1)
		box(-f-.035,top+.02,z,.184,.162,.315,shade,1)
		_end(-f-.132,top+.041,z,.094,.16,STOP,0)
		if family in [ABRAMS,LEO2,CHIEF] or (family==LEO1 and era==1):
			_skirt(s,top)
			if s<0: _tools(f-1.089,minf(deck-.041,top+.296)+.047,s*(beam-.178),s)
		else:
			var n:=5 if family==M60 else 4
			for i in n:
				var step:=length_half*1.54/n
				var x:=(i-(n-1)*.5)*step-.22
				var c:=coat if i%3!=1 else shade
				box(x,top+.084,z,step-.045,.219,thick+.084,c,1)
				box(x,top+.297,z,step-.032,.048,thick+.103,c.lightened(.09),1)
				_flank(x,top+.199,z+s*(thick*.5+.049),.179,.053,GUN,0)
			_top(-length_half*.56,top+.356,z,.266,thick*.95,MARK,2)
			if s>0 and family in [M60,LEO1,GEPARD]: _tools(f-1.342,top+.345,s*(beam-.172),s)
		var tie:=Vector3(f-.35,top-.344,(edge-thick-.071)*s)
		tube(tie-Vector3.RIGHT*.26,tie+Vector3.RIGHT*.18,.069,.085,GUN,6,0)

func _skirt(s:float,top:float):
	var span:=length_half-.32
	var n:=6 if family==CHIEF else 7
	var pitch:=span*2/n
	var z:=s*(beam-.031)
	for i in n:
		var x:=(i-(n-1)*.5)*pitch
		var tooth:=family==LEO2 and i>=4
		var low:=.63 if tooth else (.75 if i==0 and family!=CHIEF else .598)
		var high:=minf(deck-.041,top+.296)+.022
		var c:=patch if i%4==1 else (shade if i%4==2 else coat)
		var w:=pitch*.485
		var nose:=.136 if tooth or i==n-1 else .024
		_press([Vector2(x-w,low+.045),Vector2(x+w-nose,low),
			Vector2(x+w,low+.145),Vector2(x+w,high),Vector2(x-w,high)],z,.112,c)
		box(x,high-.033,z-s*.281,pitch-.032,.058,.719,c.lightened(.112),1)
		for k:float in FLANKS:
			box(x+k*.339*pitch,high-.132,z+s*.061,.121,.107,.052,shade,1)
		if i==2: _flank(x,low+.08,z+s*.066,.227,high-low-.107,MARK,2)
		if i==1: _top(x,high+.04,z-s*.28,.239,.47,MARK,2)

func _tank_deck():
	var f:=length_half
	var w:=beam
	var slant:=2.06 if family in [ABRAMS,CHIEF] else 1.43
	var y:=deck-.041
	_shell([[.369,-f+.522,f-.825,w-.57,.193,.343,w-.845],
		[.978,-f+.055,f-.04,w-.54,.137,.145,w-.66],
		[1.162,-f+.044,f-.084,w-.219,.143,.407,w-.595],
		[y,-f+.137,f-slant,w-.19,.22,.295,w-.49]],coat)
	# Driver and periscopes on the glacis. Leopard's driver is offset.
	var driver_z:=.642 if family in [LEO1,LEO2,GEPARD] else 0.
	var driver_x:=f-slant+.19
	_lid(driver_x,y-.09,driver_z,.32,.128)
	for i in 3: _sight(driver_x+.221,y-.056,driver_z+(i-1)*.161,.136,.135,.12)
	for s:float in FLANKS:
		var x:=f-.46
		var p:=Vector3(x,1.202,s*(w-.752))
		tube(p-Vector3(.34,-.068,0),p+Vector3(.15,.052,0),.047,.046,light,5,1)
		var rear:=-f+.83
		if family in [LEO2,LEO1,GEPARD]:
			# Twin axial fans under concentric rings and cross bars.
			var pos:=Vector3(rear,y,s*.688)
			tube(pos,pos+Vector3.UP*.065,.57,.55,shade,16,1)
			tube(pos+Vector3.UP*.065,pos+Vector3.UP*.084,.47,.47,RUBBER,16,0)
			tube(pos+Vector3.UP*.084,pos+Vector3.UP*.109,.16,.14,coat,10,1)
			for j in 5:
				var dz:=(j-2)*.163
				_top(rear,y+.099,pos.z+dz,sqrt(.227-dz*dz)*2,.061,GUN,0)
			_vent(rear+.913,y+.021,s*.782,.531,1.12,5)
		else:
			_vent(rear+.071,y+.028,s*.629,1.26,1.094,10)
			box(rear+.956,y-.019,s*.873,.42,.086,.705,shade,1)
			_top(rear+.956,y+.073,s*.893,.274,.483,coat)
		box(-f+.041,.817,s*.74,.198,.325,1.061,GUN,0)
		for j in 7: _end(-f-.066,.855,s*(.291+j*.15),.227,.066,shade,1)
		if family==M60:
			box(-1.51,y-.192,s*1.419,1.059,.282,.634,coat,1)
			_vent(-1.51,y+.095,s*1.419,.84,.428,8)
		if family in [LEO1,GEPARD]:
			_flank(-f+.937,1.163,s*(beam-.064),1.298,.231,RUBBER,0)
			for j in 8: _flank(-f+.392+j*.155,1.18,s*(beam-.057),.061,.194,shade,1)
	if family==ABRAMS:
		_end(-f-.069,.698,0,.516,.722,BLACK,0)
		for i in 5: _end(-f-.078,.73+i*.095,0,.043,.713,shade,1)
	var ring:=pivot(role,era)
	tube(ring-Vector3.UP*.097,ring+Vector3.UP*.038,1.171,1.146,GUN,16,0)

# Only the sliding assembly uses material 8/9. Its last cross-section is
# the muzzle plane used by the renderer to place the flash.
func _cannon(y:float,start:float,tip:float,r:float,sleeve:bool):
	var a:=Vector3(start,y,0)
	var end:=Vector3(tip,y+.052,0)
	var u:=(end-a).normalized()
	var collar:=coat.darkened(.127)
	tube(a,end-u*.104,r*1.23,r*.888,GUN,10,8)
	tube(a,a+u*.414,r*1.74,r*1.471,collar,10,9)
	var eject:=(end-a).length()*.512
	if sleeve:
		for interval:Vector2 in [Vector2(.45,eject-.46),Vector2(eject+.416,tip-start-.37)]:
			var v:=interval.y-interval.x
			for j in 2:
				var base:=a+u*(interval.x+v*.5*j)
				tube(base,base+u*(v*.5-.043),r*1.24,r*1.19,coat if j==0 else shade,10,9)
				tube(base,base+u*.054,r*1.30,r*1.30,GUN,10,8)
	var e:=a+u*eject
	if family in [M60,LEO1]: e.y+=.048
	tube(e-u*.442,e-u*.32,r*1.11,r*1.62,shade,10,9)
	tube(e-u*.32,e+u*.311,r*1.62,r*1.62,collar,10,9)
	tube(e+u*.311,e+u*.412,r*1.62,r*1.09,shade,10,9)
	if family==CHIEF:
		for j in 6:
			var p:=a+u*(.641+j*.605)
			tube(p,p+u*.06,r*1.33,r*1.33,CLOTH,10,8)
	tube(end-u*.279,end-u*.017,r*1.181,r*1.122,shade,10,9)
	tube(end-u*.017,end,r*.76,r*.76,BLACK,10,8)
	if family in [ABRAMS,LEO2]:
		box(end.x-.203,end.y+r*.889,-.038,.221,.101,.1,GUN,8)

func _basket(x:float,y:float,w:float):
	# Open rails, upright braces, and a strapped canvas bedroll.
	box(x-.239,y,0,.593,.054,w*2,shade,1)
	for j in 3:
		var h:=y+.078+.145*j
		box(x-.522,h,0,.043,.045,w*2,GUN,0)
		for s:float in FLANKS: box(x-.18,h,w*s,.725,.045,.044,GUN,0)
	for j in 5: box(x-.526,y,(j-2)*w*.49,.052,.394,.055,shade,1)
	var p:=Vector3(x-.205,y+.238,0)
	tube(p-Vector3.BACK*w*.83,p+Vector3.BACK*w*.761,.151,.154,CLOTH,7,1)
	for s:float in FLANKS:
		var q:=p+Vector3.BACK*s*w*.536
		tube(q,q+Vector3.BACK*.078,.164,.164,GUN,7,0)

func _cast():
	var patton:=family==M60
	var british:=family==CHIEF
	var h:=.936 if patton else (.831 if british else .767)
	var fore:=1.894 if british else (1.656 if patton else 1.433)
	var breech:=2.046 if patton else 1.936
	var w:=1.346 if patton else 1.395
	# Asymmetric elliptical loft. The cast nose extends further than the
	# roof, and the lower undercut leaves the small ring visible.
	var prev:=PackedVector3Array()
	for row:Vector4 in [Vector4(.012,.82,.67,.764),Vector4(.196,.963,.963,.975),
		Vector4(.411,1.,1.,1.),Vector4(.666,.835,.87,.911),Vector4(.91,.613,.684,.741),Vector4(1.,.439,.51,.609)]:
		var ring:=PackedVector3Array()
		for j in 16:
			var a:=j*TAU/16
			var t:=cos(a)
			var x:=t*(fore*row.y if t>0 else breech*row.z)
			var z:=sin(a)*w*row.w*(1.-maxf(0.,t)*(.31 if british else .149))
			ring.append(Vector3(x,h*row.x,z))
		if not prev.is_empty():
			for j in 16:
				var c:=coat
				if british or era>0:
					if j in [2,3,9,12] or (j==13 and row.x>.5): c=patch
					if j in [4,10]: c=shade.darkened(.39)
				face(prev[j-1],prev[j],ring[j],ring[j-1],c,1)
		else: _cap(ring,shade)
		prev=ring
	_cap(prev,coat)
	_shell([[.198,-breech,-.55,.716,.174,.16,.535],
		[.721,-breech-.06,-.68,.899,.166,.19,.761],
		[h-.034,-breech+.211,-.833,.683,.137,.133,.58]],coat)
	var bore:=h*.552
	var nose:=fore+.161
	_press([Vector2(fore-.531,.133),Vector2(nose,.18),
		Vector2(nose+.064,bore+.106),Vector2(fore-.142,h-.052),Vector2(fore-.644,h-.134)],0,.923,GUN)
	_press([Vector2(fore-.063,bore-.221),Vector2(nose+.143,bore-.181),
		Vector2(nose+.158,bore+.161),Vector2(fore-.248,bore+.297)],0,.763,coat)
	tube(Vector3(nose,bore,0),Vector3(nose+.244,bore,0),.296,.223,shade,10,1)
	_cannon(bore,nose+.116,6.483 if british else 5.93,.123 if british else .108,
		british or era>0)
	_basket(-breech+.034,.296,.963)
	_lid(-.21,h,-.561,.322)
	_whip(-1.388,h-.056,-.53,.998)
	for s:float in FLANKS:
		# Recognition stripe high on the bustle. Rangefinder housings
		# project either side of the early cast turrets.
		_top(-1.441,h-.024,s*.481,.22,.316,MARK,2)
		if not british and era==0:
			var p:=Vector3(.324,h*.566,s*(w-.222))
			tube(p,p+Vector3.BACK*.269*s,.252,.161,coat,9,1)
			_flank(p.x,p.y-.068,s*(w+.054),.13,.116,OPTIC,4)
		if patton and era==2: _smoke(.614,.459,1.11*s,5)
		if family==LEO1 or british:
			var upgraded:=family==LEO1 and era==1
			var z:=(1.477 if upgraded else 1.282)*s
			box(-.949,.263,z,.914,.378,.334,shade,1)
			box(-.949,.613,z,.932,.061,.363,light,1)
			_badge(-.94,.452,z+s*.187,family==LEO1)
			if upgraded:
				# Standoff armour and bolted cheek plates of the 1A5.
				var a:=Vector3(-1.467,.168,1.295*s)
				var b:=Vector3(.376,.174,1.456*s)
				var c:=Vector3(1.388,.204,.674*s)
				var up:=Vector3.UP*.496
				_panel(a,b,b+up,a+up,coat)
				face(b,c,c+up,b+up,shade,1)
				face(b+up,c+up,c+up-Vector3.RIGHT*.4,b+up-Vector3.BACK*.468*s,coat,1)
				for i in 4:
					var p:=b.lerp(c,(i+.389)/4)+Vector3.BACK*s*.009
					_flank(p.x,p.y+.34,p.z,.052,.056,light)
			_smoke(.329,.65,s*(1.38 if upgraded else 1.22))
	if patton:
		# Tall enclosed M19 cupola with a separate, short forward mask.
		var pos:=Vector3(-.406,h-.089,.492)
		tube(pos,pos+Vector3.UP*.216,.454,.456,shade,12,1)
		tube(pos+Vector3.UP*.216,pos+Vector3.UP*.361,.412,.387,OPTIC,12,4)
		tube(pos+Vector3.UP*.361,pos+Vector3.UP*.548,.426,.278,coat,12,1)
		_lid(pos.x,h+.447,pos.z,.256,.064)
		box(.031,h+.185,.492,.426,.215,.272,shade,1)
		tube(Vector3(.16,h+.299,.492),Vector3(1.13,h+.343,.492),.066,.041,BLACK,7,0)
		_sight(.368,h-.057,.356,.345,.191)
		if era==0:
			_sight(1.216,.689,-.277,.663,.559,.384)
			_end(1.428,.784,-.277,.323,.539,Color("bfc2a3"),4)
		else:
			_sight(.628,h-.088,-.408,.392,.344,.452)
	else:
		_lid(-.333,h,.521,.387,.198)
		_mg(-.154,h+.165,.568)
		_sight(.383,h-.093,.407,.449,.325 if era else .231,.456)
		if british:
			_sight(.236,.422,-1.208,.591,.531,.633)
			_sight(.491,h-.102,-.414,.317,.238,.384)
			_whip(-1.27,h-.071,.492,1.24)
		elif era==0:
			_sight(1.189,.582,0,.656,.391,.312)
		else:
			_sight(.346,h-.078,-.497,.422,.413,.426)

func _command(h:float,modern:bool,german:bool):
	_lid(-.249,h,.543,.399,.161)
	_lid(-.379,h,-.633,.358)
	# Fixed periscope blocks around the commander's ring.
	for i in 7:
		var a:=.665+i*.795
		var p:=Vector3(-.249+cos(a)*.363,h+.115,.543+sin(a)*.363)
		var tangent:=Vector3(-sin(a),0,cos(a))*.074
		face(p-tangent,p+tangent,p+tangent+Vector3.UP*.063,p-tangent+Vector3.UP*.063,OPTIC,4)
		face(p-tangent,p+tangent,p+tangent+Vector3(cos(a),0,sin(a))*.044,p-tangent+Vector3(cos(a),0,sin(a))*.044,GUN,0)
	_sight(.06,h+.052,.565,.281,.165,.167)
	_sight(.564,h,.744,.499,.364,.489)
	_mg(-.271,h+.078,-.751)
	if not german: _mg(-.211,h+.152,.528,true)
	if modern:
		# CITV sits in front of the Abrams loader. PERI moves behind
		# the gunner on the 2A5 so the new wedges clear the sight line.
		var p:=Vector3(-.916 if german else .531,h,-.085 if german else -.717)
		tube(p,p+Vector3.UP*.223,.253,.182,shade,10,1)
		tube(p+Vector3.UP*.214,p+Vector3.UP*.475,.245,.245,coat,10,1)
		tube(p+Vector3.UP*.472,p+Vector3.UP*.53,.259,.244,light,10,1)
		_sight(p.x+.191,h+.206,p.z,.336,.267,.132)
	for s:float in FLANKS: _whip(-1.496,h-.044,s*.996,1.381 if s<0 else 1.142)

func _abrams():
	# Low turret, long blow-off panels, broad sloped cheeks and a
	# narrow central gap for the mantlet.
	_shell([[.025,-1.799,1.358,1.153,.19,.469,.637],
		[.159,-2.015,1.968,1.492,.16,.659,.407],
		[.771,-1.95,1.557,1.456,.132,.675,.408]],coat)
	for s:float in FLANKS:
		var z:=s*1.486
		# Raised armoured faces on either side of the gun.
		var a:=Vector3(1.317,.162,z)
		var b:=Vector3(2.049,.162,s*.406)
		var c:=Vector3(1.588,.785,s*.406)
		var d:=Vector3(.887,.785,s*1.475)
		_panel(a,b,c,d,coat)
		face(b,c,c-Vector3.RIGHT*.452,b-Vector3.RIGHT*.457,shade,1)
		face(a,d,d-Vector3.RIGHT*.664,a-Vector3.RIGHT*.715,shade,1)
		face(d,c,c-Vector3.RIGHT*.683,d-Vector3.RIGHT*.684,light,1)
		for j in 2:
			var x:=-1.432+j*.904
			box(x,.191,z,.881,.428,.268,coat if j else shade,1)
			box(x,.594,z,.895,.086,.295,light,1)
			_flank(x+.206,.354,z+s*.14,.056,.135,GUN,0)
		_badge(-1.486,.413,z+s*.143)
		_smoke(.642,.341,z+s*.04,5)
		_top(-1.42,.785,.584*s,1.056,.939,GUN,0)
		_top(-1.42,.803,.584*s,.983,.862,coat)
		for i in 2: _top(-1.812+i*.771,.812,.584*s,.076,.806,light)
		_top(-1.387,.815,.572*s,.232,.829,MARK,2)
		if era==2:
			box(-2.127,.211,s*1.169,.37,.592,.638,shade,1)
			_vent(-2.141,.816,s*1.181,.289,.505,4)
	_basket(-1.984,.231,1.444 if era==1 else .884)
	_hinged_panel(.787,.771,-.048,.794,.444)
	_vent(-1.159,.791,0,.512,.177,5)
	if era==1:
		tube(Vector3(.531,.771,-.717),Vector3(.531,.834,-.717),.262,.24,shade,10,1)
		_top(.531,.841,-.717,.293,.194,coat)
	_press([Vector2(1.262,.116),Vector2(2.049,.158),Vector2(2.157,.481),
		Vector2(1.969,.743),Vector2(1.303,.745)],0,.771,GUN)
	tube(Vector3(1.926,.446,0),Vector3(2.292,.446,0),.324,.243,shade,10,1)
	_cannon(.446,2.117,5.954,.126,true)
	_command(.771,era==2,false)

func _leopard_2():
	var late:=era==2
	_shell([[.014,-1.935,1.423,1.279,.185,.179,.948],
		[.176,-2.073,1.68,1.563,.135,.114,1.327],
		[.847,-1.971,1.608,1.537,.111,.14,1.295]],coat)
	for s:float in FLANKS:
		var z:=s*1.553
		box(-1.486,.232,z,.981,.531,.222,shade,1)
		box(-1.486,.744,z,1.026,.067,.248,coat,1)
		_badge(-1.451,.506,z+s*.116,true)
		_top(-1.494,.864,s*.991,.983,.308,MARK,2)
		_smoke(-.412,.543,z,6)
		if late:
			# Hollow arrowhead with a sharp horizontal ridge and side returns.
			var a:=Vector3(2.397,.438,.397*s)
			var b:=Vector3(1.643,.439,1.722*s)
			var c:=Vector3(.139,.451,1.76*s)
			for row:Vector3 in [Vector3(1.476,.095,1.523),Vector3(1.402,.883,1.539)]:
				var p:=Vector3(row.x+.153,row.y,.397*s)
				var q:=Vector3(row.x-.311,row.y,row.z*s)
				var r:=Vector3(.036,row.y,row.z*s)
				_panel(a,b,q,p,coat)
				_panel(b,c,r,q,shade)
				face(a,p,p-Vector3.RIGHT*.302,a-Vector3.RIGHT*.816,GUN,0)
				face(c,r,r-Vector3.RIGHT*.126,c-Vector3.RIGHT*.129,shade,1)
			tube(a,b,.026,.026,light,4,1)
		else:
			_end(1.686,.182,.896*s,.602,.767,coat)
			_end(1.696,.231,.888*s,.086,.736,shade)
			if s>0: _sight(1.544,.501,.842,.542,.368,.439)
	box(1.712,.168,0,.521,.56,.748,GUN,0)
	tube(Vector3(1.839,.465,0),Vector3(2.138,.465,0),.332,.243,shade,10,1)
	_cannon(.465,1.957,6.052,.127,true)
	_basket(-2.047,.201,1.287)
	_vent(-1.518,.859,-.144,.685,.827,6)
	_hinged_panel(.923,.847,-.486,.736,.693)
	_top(1.043,.885,-.481,.476,.089,GUN,0)
	for j in 2: box(.311,.863,-1.118+j*.215,1.814,.059,.057,shade,1)
	_command(.847,late,true)

func _gun_deck():
	var f:=length_half
	var w:=beam
	var y:=deck-.037
	var missile:=family==ROLAND
	var slope:=1.465 if missile else (.693 if family==M106 else 1.026)
	_shell([[.323,-f+.401,f-.894,w-.444,.116,.192,w-.653],
		[1.001,-f+.097,f-.072,w-.416,.103,.142,w-.619],
		[1.193,-f+.052,f-.164,w-.119,.091,.191,w-.292],
		[y,-f+.079,f-slope,w-.112,.117,.214,w-.372]],coat)
	var x:=f-slope-.377
	_lid(x,y,-.655,.338,.144)
	_sight(x+.25,y+.049,-.651,.313,.16,.166)
	_vent(x-.124,y+.026,.592,.975,.937,8)
	box(x-.46,y,.943,.462,.155,.191,GUN,0)
	var exhaust:=Vector3(x-.449,y+.095,.951)
	tube(exhaust,exhaust+Vector3(.081,.194,0),.132,.103,shade,8,1)
	tube(exhaust+Vector3(.081,.194,0),exhaust+Vector3(.084,.217,0),.078,.081,BLACK,8,0)
	for s:float in FLANKS:
		_top(x-.014,y+.025,s*(w-.319),.286,.326,MARK,2)
		if family==M109:
			# Twin folded spades flank the rear fighting-compartment door.
			var a:=Vector3(-f,.622,s*1.026)
			tube(a,a+Vector3(-.26,.808,0),.103,.083,shade,6,1)
			_press([Vector2(-f-.391,1.144),Vector2(-f-.207,1.147),
				Vector2(-f-.15,1.809),Vector2(-f-.261,1.76)],s*1.013,.646,shade)
			box(-f-.357,1.205,s*1.013,.079,.472,.089,light,1)
		if missile:
			box(-1.915,y-.07,s*1.184,1.648,.304,.532,coat,1)
			_vent(-1.796,y+.243,s*1.178,1.254,.405,9)
			_flank(-1.982,1.299,s*(beam-.088),1.79,.242,GUN,0)
			for j in 9: _flank(-2.789+j*.2,1.308,s*(beam-.081),.101,.211,shade)
	box(-f+.018,.506,0,.151,y-.621,1.029,shade,1)
	_end(-f-.063,.614,0,y-.871,.906,coat)
	_end(-f-.076,y-.477,0,.094,.472,GUN,0)
	var p:=pivot(role,era)
	if family==M106:
		# Three roof leaves fold out to reveal the mortar well.
		_top(p.x,y+.018,0,2.347,1.804,GUN,0)
		_top(p.x,y+.022,0,2.097,1.701,BLACK,0)
		for s:float in FLANKS:
			box(p.x,y+.027,s*.902,2.287,.142,.086,shade,1)
			box(p.x,y+.087,s*1.104,2.193,.102,.404,coat,1)
			for i in 4: _top(p.x-.855+i*.582,y+.21,s*1.094,.069,.411,light)
		box(-2.052,y+.063,0,.467,.148,1.648,coat,1)
		_whip(-2.113,y+.161,-.957,1.184)
		_mg(.68,y+.077,-.795,true)
	else:
		tube(p-Vector3.UP*.103,p+Vector3.UP*.054,1.044,.976,GUN,16,0)

func _howitzer():
	var heavy:=role==4
	var paladin:=heavy and era==2
	var abb:=family==ABBOT
	var w:=1.359 if heavy else (1.037 if abb else 1.225)
	var h:=1.264 if paladin else (1.113 if heavy else .976)
	var front:=1.446 if heavy else 1.129
	var rear:=-1.942 if paladin else (-1.701 if heavy else -1.41)
	_shell([[.051,rear+.093,front-.221,w-.146,.235,.292,w-.532],
		[.239,rear,front,w,.223,.391,w-.531],
		[h-.111,rear+.072,front-.258,w-.116,.279,.451,w-.649],
		[h,rear+.114,front-.405,w-.199,.251,.341,w-.644]],coat)
	for s:float in FLANKS:
		box(rear+.742,.257,s*w,.963,.47,.226,shade,1)
		box(rear+.742,.697,s*w,.985,.058,.257,coat,1)
		_badge(rear+.696,.486,s*(w+.12))
		_top(rear+.799,h+.013,s*(w-.501),.227,.467,MARK,2)
		var p:=Vector3(front-.446,.627,s*.396)
		tube(p,p+Vector3.BACK*s*.211,.276,.228,shade,10,1)
		if paladin:
			_smoke(.149,.542,s*(w-.037))
			box(rear-.16,.182,s*.866,.562,.921,.678,shade,1)
			_vent(rear-.138,1.117,s*.868,.462,.468,4)
		elif heavy and era==1:
			for j in 3: box(rear+.382+.28*j,.763,s*(w-.044),.227,.201,.252,coat,1)
	_whip(rear+.546,h-.02,-.3,1.056)
	_lid(-.283,h,.489,.349,.138)
	_sight(.161,h,-.568,.397,.276,.348)
	_basket(rear+.022,.381,.51 if paladin else w*.758)
	_hinged_panel(-.221,h,-.046,.831,.314)
	for s:float in FLANKS:
		var a:=Vector3(.231,h-.043,s*(w-.362))
		tube(a,a+Vector3(-.214,.165,0),.028,.026,shade,5,1)
		tube(a+Vector3(-.214,.165,0),a-Vector3.RIGHT*.464,.026,.028,shade,5,1)
	if heavy:
		_vent(rear+.624,h+.014,.261,.416,.298,5)
		_mg(-.223,h+.126,.531,true)
		if paladin:
			_sight(-.591,h,-.361,.523,.352,.443)
			_whip(-.884,h,.505,1.479)
		else:
			_lid(-.644,h,-.507,.275)
	elif abb:
		_smoke(.277,.432,-.961)
		_whip(-.849,h,.419,.921)
	var y:=h*.503
	_press([Vector2(front-.718,.109),Vector2(front+.051,.156),
		Vector2(front+.16,y+.172),Vector2(front-.256,h-.089),Vector2(front-.689,h-.133)],0,.831,GUN)
	tube(Vector3(front-.429,y,0),Vector3(front+.292,y,0),.373,.274,shade,12,9)
	var end:=5.988 if paladin else (5.217 if heavy else (4.306 if abb else 3.979))
	_artillery_tube(y,front-.309,end,.142 if heavy else .107,1 if heavy else 2)

func _artillery_tube(y:float,x:float,end:float,r:float,baffles:int):
	var a:=Vector3(x,y,0)
	var tip:=Vector3(end,y+.063*(end-x),0)
	var u:=(tip-a).normalized()
	var brake:=.284*baffles+.138 if baffles>0 else .106
	var b:=tip-u*brake
	tube(a,b,r*1.3,r*.962,GUN,12,8)
	var t:=a.lerp(b,.412)
	tube(a,t,r*1.735,r*1.267,coat,10,9)
	tube(t,t+u*.113,r*1.469,r*1.337,shade,10,9)
	tube(t+u*.121,b-u*.103,r*1.131,r*1.049,shade,10,9)
	if family!=M110:
		var mid:=a.lerp(b,.657)
		tube(mid-u*.28,mid+u*.213,r*1.6,r*1.542,coat,10,9)
		tube(mid+u*.213,mid+u*.301,r*1.542,r*1.112,GUN,10,8)
	# Each muzzle brake has solid transverse baffles with daylight
	# between them and narrow straps on the top and underside.
	if baffles:
		for i in baffles+1:
			var p:=b+u*(.284*i)
			tube(p,p+u*.123,r*1.71,r*1.694,coat if i%2==0 else shade,10,9)
			if i<baffles:
				for s:float in FLANKS:
					var q:=p+Vector3.UP*s*r*1.316
					tube(q,q+u*.302,r*.411,r*.408,shade,6,9)
	else:
		tube(b,tip-u*.012,r*1.074,r*1.059,shade,10,9)
	tube(tip-u*.016,tip,r*.76,r*.76,BLACK,10,8)

func _mortar():
	# The turntable only carries the mortar. The folded M113 roof leaves
	# and driver's machine gun stay with the carrier.
	tube(Vector3.ZERO,Vector3.UP*.052,.712,.661,GUN,14,0)
	tube(Vector3.UP*.051,Vector3.UP*.099,.552,.536,shade,14,1)
	var base:=Vector3(-.25,.106,0)
	var elbow:=Vector3(.236,.962,0)
	for s:float in FLANKS:
		var a:=Vector3(.406,.028,s*.414)
		tube(a,elbow+Vector3.BACK*s*.076,.064,.054,coat,6,9)
		tube(a,base,.043,.032,GUN,5,8)
		box(-.291,.069,s*.521,.58,.194,.257,shade,1)
		_top(-.296,.269,s*.518,.234,.224,MARK,2)
	tube(base,Vector3(.531,1.479,0),.132,.092,shade,10,9)
	tube(elbow,elbow+Vector3(.044,.082,0),.156,.151,GUN,10,8)
	tube(Vector3(.49,1.403,0),Vector3(.555,1.521,0),.118,.118,coat,10,9)
	tube(Vector3(.555,1.521,0),Vector3(.561,1.533,0),.08,.08,BLACK,10,8)

func _open_carriage():
	# M110: engine forward, no roof aft of the engine compartment.
	var f:=length_half
	_shell([[.323,-f+.419,f-.933,1.081,.109,.121,.933],
		[1.014,-f+.111,f-.073,1.087,.118,.219,.893],
		[1.427,-f+.126,f-.744,1.476,.116,.255,1.225]],coat)
	_shell([[1.411,.281,2.72,1.34,.162,.349,1.143],
		[1.753,.477,2.333,1.311,.139,.261,1.084]],shade)
	_vent(1.429,1.764,.446,1.438,1.326,11)
	_hinged_panel(.981,1.754,-.703,.582,.682)
	_lid(1.793,1.746,-.776,.374,.161)
	_sight(2.073,1.838,-.736,.284,.178)
	# A broad, ribbed rear recoil spade stowed upright.
	_press([Vector2(-3.619,.422),Vector2(-3.362,.481),
		Vector2(-3.22,1.344),Vector2(-3.329,1.392)],0,3.084,shade)
	for j in 9:
		var z:=(j-4)*.347
		tube(Vector3(-3.62,.482,z),Vector3(-3.344,1.367,z),.061,.044,coat,5,1)
	for s:float in FLANKS:
		var z:=1.316*s
		tube(Vector3(-3.433,.762,z),Vector3(-2.484,1.542,z),.092,.074,GUN,7,0)
		box(-1.569,1.408,z,1.855,.117,.396,shade,1)
		for j in 6: _top(-2.318+j*.306,1.531,z,.072,.381,light)
		_top(1.099,1.765,s*1.148,.363,.247,MARK,2)
		if era==2:
			box(-.229,1.438,z,.756,.447,.486,shade,1)
			box(-.229,1.861,z,.78,.07,.517,coat,1)
			for j in 2: _top(-.491+.508*j,1.942,z,.073,.50,GUN,0)
	var p:=pivot(role,era)
	tube(p-Vector3.UP*.042,p+Vector3.UP*.063,1.065,.985,GUN,16,0)

func _eight_inch():
	var long_tube:=era>0
	var end:=7.493 if long_tube else 5.649
	tube(Vector3.UP*.021,Vector3.UP*.213,1.013,.915,shade,16,1)
	for s:float in FLANKS:
		_press([Vector2(-1.176,.139),Vector2(1.036,.145),
			Vector2(.217,1.298),Vector2(-.565,1.271)],s*.479,.197,coat)
		var p:=Vector3(-.076,.984,s*.529)
		tube(p,p+Vector3.BACK*s*.203,.286,.256,GUN,10,0)
		tube(p+Vector3.BACK*s*.203,p+Vector3.BACK*s*.24,.19,.187,shade,10,1)
		_flank(-.638,.429,s*.583,.394,.162,MARK,2)
		tube(Vector3(-.536,.785,s*.157),Vector3(2.461,.985,s*.171),.126,.076,GUN,8,8)
		tube(Vector3(.421,.469,s*.392),Vector3(1.922,.954,s*.223),.106,.074,shade,7,9)
		box(-.789,.273,s*.826,.621,.107,.436,shade,1)
		box(-.928,.379,s*.862,.36,.189,.343,GUN,0)
		if era==2:
			box(-.584,.482,s*.894,.501,.284,.354,coat,1)
			_top(-.584,.773,s*.891,.107,.346,MARK,2)
	# Exposed sliding breech, recuperator tubes, gunner's sight, rammer.
	box(-.765,.72,0,1.001,.608,.736,GUN,8)
	box(-1.224,.793,0,.274,.492,.814,shade,9)
	_end(-1.373,.877,0,.354,.532,BLACK,8)
	_sight(.101,1.092,-.617,.307,.447,.34)
	tube(Vector3(-1.724,.656,.306),Vector3(-.339,.641,.362),.097,.134,shade,8,1)
	tube(Vector3(-1.099,.381,.554),Vector3(-1.415,.649,.318),.063,.063,GUN,6,0)
	tube(Vector3(-1.721,.661,0),Vector3(-1.717,.664,.363),.14,.125,GUN,8,0)
	_artillery_tube(1.016,-.427,end,.178,2 if long_tube else 0)

func _flak():
	_shell([[.038,-1.943,1.346,.939,.256,.278,.61],
		[.323,-2.023,1.508,1.127,.257,.312,.797],
		[1.306,-1.665,1.244,1.084,.197,.286,.664],
		[1.541,-1.486,.941,.814,.163,.299,.499]],coat)
	_lid(-.157,1.532,-.466,.314,.111)
	_lid(-.126,1.532,.469,.316,.111)
	# Conical tracking radar on the turret nose, separate from the
	# surveillance antenna rotating above the rear of the turret.
	var p:=Vector3(1.203,.836,0)
	tube(p,p+Vector3.RIGHT*.574,.463,.536,GUN,14,0)
	tube(p+Vector3.RIGHT*.547,p+Vector3.RIGHT*.75,.557,.561,coat,16,1)
	tube(p+Vector3.RIGHT*.754,p+Vector3.RIGHT*.931,.533,.367,shade,16,1)
	tube(p+Vector3.RIGHT*.93,p+Vector3.RIGHT*.977,.363,.152,coat,12,1)
	for s:float in FLANKS:
		var z:=1.42*s
		var axis:=Vector3(.084,.815,z)
		tube(axis-Vector3.BACK*s*.506,axis+Vector3.BACK*s*.116,.384,.36,GUN,12,0)
		_press([Vector2(-1.241,.608),Vector2(.947,.536),
			Vector2(1.494,.714),Vector2(1.495,.937),Vector2(.878,1.087),
			Vector2(-1.083,1.146)],z,.42,coat)
		_flank(-.668,.682,z+s*.217,1.039,.337,shade)
		_badge(-.682,.845,z+s*.224,true)
		_top(-.598,1.15,z,.203,.387,MARK,2)
		# Paired 35 mm autocannons with vented shrouds and stepped muzzles.
		var a:=Vector3(1.16,.83,z)
		var b:=Vector3(4.24,1.293,z)
		var u:=(b-a).normalized()
		tube(a,b,.097,.063,GUN,9,8)
		tube(a,a+u*1.046,.144,.099,shade,9,9)
		for j in 5:
			var q:=a+u*(.403+j*.112)
			tube(q,q+u*.062,.138,.135,BLACK,8,8)
		tube(b-u*.243,b-u*.019,.089,.126,coat,9,9)
		tube(b-u*.02,b,.082,.082,BLACK,9,8)
		_sight(.504,1.49,s*.514,.321,.386 if era>0 else .231,.34)
		_smoke(-1.496,.816,s*1.044,4)
		if era>0:
			box(-1.161,1.377,s*.566,.446,.165,.433,shade,1)
			_vent(-1.169,1.557,s*.56,.364,.367,4)
		if era==2:
			_sight(.93,1.099,s*.894,.243,.42,.311)
			box(-1.951,.611,s*.647,.39,.56,.578,shade,1)
	_whip(.089,1.464,-.728,1.07)
	# Material 48 spins about local X = -1.57. Leave vertical clearance
	# over the hatches at all azimuths.
	var hub:=Vector3(-1.57,1.997,0)
	tube(hub-Vector3.UP*.819,hub,.143,.121,shade,8,1)
	tube(hub,hub+Vector3.UP*.304,.201,.166,GUN,8,48)
	var w:=1.16 if era<2 else 1.247
	for i in 8:
		var a:=(i-4)*.25
		var b:=a+.25
		var q:=hub+Vector3(.284*a*a,.052+.081*absf(a),w*a)
		var r:=hub+Vector3(.284*b*b,.052+.081*absf(b),w*b)
		var u:=q+Vector3(.133,.848-.178*absf(a),0)
		var v:=r+Vector3(.133,.848-.178*absf(b),0)
		face(q,r,v,u,Color("596155") if i%2 else Color("4b544c"),49)
		tube(u,v,.037,.037,light,4,49)
		tube(q,r,.044,.044,shade,4,49)
		tube(q,u,.021,.021,GUN,4,48)
	for s:float in FLANKS:
		var a:=hub+Vector3(.27,.157,w*s)
		tube(a,hub+Vector3(.878,.431,0),.037,.029,coat,5,49)
		tube(a,hub+Vector3(.413,.823,w*s),.031,.031,light,5,49)
	tube(hub+Vector3(.802,.413,0),hub+Vector3(.97,.413,0),.109,.085,GUN,8,48)

func _carrier():
	# M730's M548-derived carrier with a full-width cab ahead of the
	# launcher, split windscreens and canvas stowage lockers.
	_shell([[.356,-2.69,2.227,.971,.133,.219,.719],
		[1.136,-2.889,2.906,1.105,.104,.172,.89],
		[1.497,-2.931,2.65,1.221,.097,.162,1.079]],coat)
	_press([Vector2(.948,1.462),Vector2(2.897,1.262),
		Vector2(2.796,1.761),Vector2(2.429,2.323),Vector2(1.011,2.323)],0,2.519,coat)
	box(1.726,2.306,0,1.598,.092,2.613,shade,1)
	for s:float in FLANKS:
		var a:=Vector3(2.789,1.81,s*.047)
		var b:=a+Vector3.BACK*s*1.08
		var u:=Vector3(-.291,.458,0)
		face(a,b,b+u,a+u,OPTIC,4)
		tube(a.lerp(b,.5),b+u*.747,.019,.018,RUBBER,4,0)
		_flank(1.878,1.821,s*1.267,.823,.447,OPTIC,4)
		_flank(1.259,1.821,s*1.267,.283,.447,OPTIC,4)
		_flank(1.777,1.519,s*1.268,.678,.177,MARK,2)
		for j in 3:
			var x:=-2.323+j*1.054
			box(x,1.473,s*1.037,.988,.384,.469,shade,1)
			box(x,1.839,s*1.037,1.013,.052,.489,coat,1)
			for k:float in FLANKS: _top(x+k*.346,1.902,s*1.037,.073,.481,GUN,0)
		_top(1.926,2.412,s*.722,.839,.742,coat)
	var p:=pivot(role,era)
	tube(p-Vector3.UP*.092,p+Vector3.UP*.132,.837,.781,GUN,16,0)

func _chaparral():
	tube(Vector3.UP*.092,Vector3.UP*.36,.753,.712,coat,16,1)
	_press([Vector2(-.806,.314),Vector2(.738,.319),Vector2(.819,.932),
		Vector2(.509,1.458),Vector2(-.549,1.419),Vector2(-.916,1.129)],0,1.064,shade)
	face(Vector3(.831,.945,-.432),Vector3(.831,.945,.432),
		Vector3(.571,1.371,.432),Vector3(.571,1.371,-.432),OPTIC,4)
	_lid(-.071,1.43,0,.351,.076)
	for s:float in FLANKS:
		var z:=s*1.088
		tube(Vector3(0,.85,s*.389),Vector3(0,.85,z),.276,.284,GUN,10,0)
		box(0,.63,z,.614,.866,.267,shade,1)
		_flank(0,.841,z+s*.14,.253,.308,MARK,2)
		for j in 2:
			# Two rails on either side, cruciform wings aft and small
			# control surfaces immediately behind each tapered seeker.
			var a:=Vector3(-1.497,.377+j*.822,z)
			var u:=Vector3(.937,.35,0).normalized()
			var up:=Vector3(-u.y,u.x,0)
			var b:=a+u*2.982
			tube(a+u*.176-up*.164,b-u*.651-up*.164,.105,.094,GUN,5,0)
			tube(a,b-u*.302,.119,.119,Color("9e9c77"),10,1)
			tube(a+u*.026,a,.107,.101,BLACK,10,0)
			tube(b-u*.511,b-u*.264,.124,.124,MARK,10,0)
			tube(b-u*.262,b-u*.038,.122,.058,GUN,10,0)
			tube(b-u*.038,b,.058,.048,OPTIC,8,4)
			for k:float in FLANKS:
				for n:Vector3 in [up,Vector3.BACK]:
					var v:=n*k
					face(a+v*.081,a+u*.488+v*.072,a+u*.152+v*.356,a+v*.387,light,1)
					face(b-u*.537+v*.084,b-u*.289+v*.084,b-u*.476+v*.219,b-u*.537+v*.219,shade,1)

func _roland():
	_shell([[.014,-1.348,1.205,.969,.17,.304,.491],
		[.459,-1.411,1.326,1.106,.179,.252,.672],
		[1.103,-1.061,.971,.862,.147,.223,.551]],coat)
	_lid(-.557,1.082,.527,.286)
	_sight(.617,1.104,-.258,.434,.283,.392)
	tube(Vector3(1.016,.647,0),Vector3(1.645,.733,0),.421,.318,GUN,12,0)
	tube(Vector3(1.64,.733,0),Vector3(1.768,.755,0),.316,.169,coat,12,1)
	for s:float in FLANKS:
		var z:=s*1.357
		tube(Vector3(-.096,.796,.753*s),Vector3(-.096,.796,z),.319,.31,shade,10,1)
		box(-.124,.626,z,.652,.484,.498,shade,1)
		var a:=Vector3(-1.351,.899,z)
		var b:=Vector3(1.598,1.477,z)
		var dir:=(b-a).normalized()
		tube(a,b,.223,.223,coat,12,1)
		tube(a+dir*.057,a,.246,.241,GUN,12,0)
		tube(b-dir*.17,b+dir*.033,.249,.246,GUN,12,0)
		tube(b+dir*.03,b+dir*.051,.186,.184,BLACK,12,0)
		for j in 3:
			var p:=a.lerp(b,.166+j*.311)
			tube(p,p+dir*.112,.244,.244,shade if j!=1 else MARK,12,2 if j==1 else 1)
		if era==2:
			_sight(.246,.788,s*.795,.396,.513,.381)
			_smoke(-.799,.423,s*1.024)
	# The Roland search array rotates on the centreline, leaving the
	# launcher rails and tracking antenna fixed relative to turret yaw.
	var p:=Vector3(0,1.817,0)
	tube(p-Vector3.UP*.793,p,.155,.121,GUN,8,1)
	tube(p,p+Vector3.UP*.322,.196,.159,shade,8,40)
	var width:=1.843 if era==2 else 1.546
	var height:=.624 if era==2 else .526
	box(0,p.y+.159,0,.21,height,width,shade,41)
	_end(.116,p.y+.216,0,height-.106,width-.091,GUN,40)
	for i in 5: _end(.124,p.y+.239+i*(height-.166)*.25,0,.027,width-.151,coat,41)
	for s:float in FLANKS:
		tube(p-Vector3.RIGHT*.105,p+Vector3(-.174,.544,s*width*.441),.037,.028,light,5,41)
	if era==2: box(-.016,p.y+.742,0,.146,.171,.439,coat,41)
