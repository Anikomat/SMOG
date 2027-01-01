extends "res://view/volume/west_kit.gd"
## The exact same 17 joint tracks drive the existing footfall, recoil and
## knock-down poses. Kit is fitted in joint space, never swapped by screen row.
const Rig=preload("res://view/ragdoll.gd")
const Arms=preload("res://view/volume/west_arms.gd")
const DYE:=[Color("7a805a"),Color("5e714c"),Color("9b9167")]
const WEB:=[Color("505940"),Color("474d36"),Color("736a4d")]
const CLOTH:=[Color("77794f"),Color("727649"),Color("b9a676")]
const SKIN:=Color("ce956b")
const CHEEK:=Color("af7952")
const SHOE:=Color("242826")
const STRAP:=Color("313831")
const PATCH:=Color("d6dac1")
const VISOR:=Color("223844")
static var arms:={}

static func weapon(kit:int,era:int,braced:bool) -> Shape:
	var key:=kit*6+era*2+int(braced)
	if not arms.has(key): arms[key]=Arms.weapon(kit,era,braced)
	return arms[key]

func head(p:Vector3,era:int):
	var color:Color=DYE[era]
	var web:Color=WEB[era]
	oval(p,[[-.134,.039,.072,.071],[-.055,.025,.112,.101],[.086,.0,.123,.114]],SKIN,0,8)
	box(p.x+.13,p.y-.066,p.z,.043,.046,.038,CHEEK,0)
	box(p.x+.12,p.y-.04,p.z,.042,.034,.166,STRAP,0)
	for side:float in FLANK:
		box(p.x+.142,p.y-.038,p.z+side*.042,.008,.026,.064,VISOR,4)
		box(p.x+.105,p.y-.095,p.z+side*.011,.017,.012,.046,CHEEK,0)
	for side:float in FLANK:
		var ear:=p+Vector3(0.,-.003,.101*side)
		tube(ear,p+Vector3(.091,-.108,.055*side),.016,.014,web,4,5)
	# Steel pot with flared brim, then a deeper PASGT with low ear guards.
	if era==0:
		oval(p,[[-.005,-.009,.184,.17],[.04,-.011,.156,.15],[.128,-.023,.11,.113],[.15,-.018,.063,.064]],color)
		oval(p,[[.018,-.011,.169,.161],[.044,-.011,.159,.156]],STRAP,0)
	else:
		oval(p,[[-.004,-.016,.175,.157],[.059,-.012,.17,.162],[.139,-.016,.116,.123],[.171,-.016,.055,.051]],color,5,10)
		oval(p,[[.049,-.011,.174,.166],[.078,-.012,.164,.158]],web)
		for s:float in FLANK:
			box(p.x-.053,p.y-.044,p.z+s*.128,.168,.082,.049,color,5)
		oval(p,[[.001,.091,.103,.128],[.023,.084,.097,.136]],color,5,8)
		if era==2:
			box(p.x+.136,p.y+.055,p.z,.06,.077,.223,STRAP,0)
			for s:float in FLANK: box(p.x+.158,p.y+.066,p.z+s*.052,.03,.05,.089,VISOR,4)
	for s:float in FLANK: box(p.x-.184,p.y+.038,p.z+s*.051,.015,.029,.043,PATCH,2)

func vest(hip:Vector3,neck:Vector3,era:int,kit:int):
	var start:=vertices.size()
	var color:Color=DYE[era]
	var web:Color=WEB[era]
	var khaki:Color=CLOTH[era]
	var h:=hip.distance_to(neck)
	oval(hip,[[-.10,0,.148,.203],[.052,0,.169,.208],[h-.079,0,.184,.237],[h+.037,0,.15,.225],[h+.098,0,.11,.136]],color)
	if era>0:
		oval(hip,[[.062,0,.179,.219],[h-.086,0,.199,.236],[h+.012,0,.164,.221]],color.lightened(.06),5,8)
		box(hip.x+.174,hip.y+.172,hip.z,.047,.251,.232,web,5)
	oval(hip,[[.003,0,.175,.217],[.071,0,.189,.22]],STRAP,0,8)
	var rear:=hip+Vector3(-.224,.07,0)
	box(rear.x,rear.y,rear.z,.204,.353,.41,web,5)
	box(rear.x-.096,rear.y+.149,rear.z,.099,.182,.397,khaki,5)
	for s:float in FLANK:
		box(rear.x-.102,rear.y-.004,rear.z+s*.094,.133,.146,.163,color,5)
		box(rear.x-.161,rear.y+.099,rear.z+s*.094,.032,.053,.166,web,5)
		box(rear.x-.146,rear.y+.153,rear.z+s*.114,.028,.192,.034,STRAP,0)
		tube(hip+Vector3(.062,h+.039,.149*s),hip+Vector3(.192,.126,.087*s),.037,.032,web,5,5)
		var pouch:=hip+Vector3(.165,.123,.099*s)
		box(pouch.x,pouch.y,pouch.z,.118,.166,.144,khaki,5)
		box(pouch.x+.02,pouch.y+.105,pouch.z,.119,.048,.154,web,5)
		box(pouch.x+.078,pouch.y+.077,pouch.z,.027,.047,.03,STRAP,0)
		box(hip.x-.065,hip.y-.013,hip.z+.204*s,.155,.156,.119,web,5)
	if kit==1 or kit==3:
		tube(rear+Vector3(.001,.35,-.247),rear+Vector3(.001,.35,.247),.085,.085,khaki,7,5)
	elif kit==4:
		box(rear.x-.024,rear.y+.267,rear.z-.124,.181,.158,.17,STRAP,0)
		tube(rear+Vector3(0,.412,-.119),rear+Vector3(-.127,.946,-.119),.012,.007,STRAP,4,0)
	trim(start,hip,Basis(Quaternion(Vector3.UP,(neck-hip).normalized())))

func soldier(kit:int,phase:int,era:int):
	var p:=Rig.pose(kit,phase)
	var color:Color=DYE[era]
	var web:Color=WEB[era]
	var flat:=phase>=36
	var down:=flat or phase in [3,28,31] or (kit==3 and (phase<4 or (phase>=28 and phase<32)))
	vest(p[0],p[1],era,kit)
	tube(p[1],p[2],.096,.082,CHEEK,7,0)
	head(p[2],era)
	for i in 2:
		var s:float=FLANK[i]
		var hip:=p[3+i]
		var knee:=p[7+i]
		var ankle:=p[9+i]
		var cuff:=knee.lerp(ankle,.60)
		var boot:=SHOE if era!=2 else Color("826748")
		tube(hip,knee,.128,.103,color,8,5)
		tube(knee,ankle,.103,.061,color.darkened(.12),7,5)
		tube(cuff,ankle,.087,.073,boot,7,0)
		oval(knee,[[-.105,0.,.073,.082],[.003,.012,.111,.105],[.087,0.,.08,.083]],web if era==2 else color,5,7)
		if era==2: box(knee.x+.083,knee.y-.056,knee.z,.057,.116,.116,STRAP,0)
		var legp:=hip.lerp(knee,.55)
		box(legp.x,legp.y-.089,legp.z+s*.098,.168,.164,.073,color.lightened(.08),5)
		var foot:=vertices.size()
		box(ankle.x+.064,ankle.y-.09,ankle.z,.278,.052,.152,SHOE,0)
		box(ankle.x+.037,ankle.y-.05,ankle.z,.22,.112,.145,boot,0)
		box(ankle.x+.131,ankle.y-.049,ankle.z,.119,.082,.143,boot.lightened(.047),0)
		var pitch:=-.63 if down and i==1 else -minf(.82,1.93*maxf(0.,ankle.y-.103))
		if flat: pitch=-.34
		var turn:=-s*.92 if flat else 0.
		trim(foot,ankle,Basis(Vector3.UP,turn)*Basis(Vector3.BACK,pitch))
		var a:=p[5+i]
		var b:=p[11+i]
		var c:=p[13+i]
		oval(a,[[-.092,0,.092,.093],[.039,0,.111,.107],[.094,0,.077,.072]],color,5,7)
		tube(a,b,.107,.085,color,7,5)
		tube(a.lerp(b,.3),a.lerp(b,.52),.111,.103,PATCH,7,2)
		tube(b,c,.088,.059,color.darkened(.04),7,5)
		oval(b,[[-.074,0.,.054,.067],[.0,.0,.089,.086],[.078,0.,.056,.057]],web,5,6)
		tube(b.lerp(c,.838),c,.071,.068,web,7,5)
		oval(c,[[-.072,0,.059,.054],[.009,0,.071,.065],[.063,0,.055,.047]],SKIN if era<2 else STRAP,0,6)
	var axis:=(p[16]-p[15]).normalized()
	var right:=axis.cross(Vector3.UP).normalized()
	var at:=p[15]+(axis*.48 if kit in [2,3] else Vector3.ZERO)
	join(weapon(kit,era,down),at,Basis(axis,right.cross(axis),right))
	if kit==3 and down: tripod(at+Vector3(.095,-.28,0))

func tripod(mount:Vector3):
	for leg in [Vector3(.439,.025,0),Vector3(-.29,.025,.421),Vector3(-.29,.025,-.412)]:
		var tip:=Vector3(mount.x+leg.x,leg.y,mount.z+leg.z)
		tube(mount,tip,.034,.027,Arms.PARK,6,3)
		box(tip.x,.006,tip.z,.12,.028,.069,SHOE,0)

func small(kit:int,stance:int):
	if stance==3:
		for s:float in FLANK:
			tube(Vector3(-1.03,.145,.295*s),Vector3(-.072,.241,.135*s),.095,.132,WEB[1],5,5)
		box(.04,.311,0,.754,.398,.539,DYE[1],5)
		box(-.079,.52,0,.44,.165,.391,PATCH,2)
		box(.506,.417,0,.24,.224,.235,SKIN,0)
		tube(Vector3(.49,.52,0),Vector3(.49,.681,0),.205,.142,DYE[1],6,5)
		tube(Vector3(.114,.391,.181),Vector3(1.383 if kit==1 else 1.22,.367,.14),.096 if kit in [2,3] else .053,.056,Arms.PARK,5,3)
		return
	var h:=.852 if stance==2 else 1.24
	for s:float in FLANK:
		tube(Vector3((.32 if stance==1 else (-.32 if stance==4 else .06))*s,.06,.133*s),Vector3(0,h-.235,.11*s),.114,.122,WEB[1],4,5)
	box(0,h-.52,0,.413,.711,.52,DYE[1],5)
	box(-.224,h-.337,0,.19,.438,.418,PATCH,2)
	box(.113,h+.135,0,.195,.215,.235,SKIN,0)
	tube(Vector3(.084,h+.261,0),Vector3(.08,h+.54,0),.245,.19,DYE[1],6,5)
	var r:=.102 if kit in [2,3] else .054
	tube(Vector3(-.26,.038+h,.2),Vector3(1.23 if kit==1 else 1.01,h-(.219 if stance in [1,4] else .0),.173),r,r,Arms.PARK,5,3)
