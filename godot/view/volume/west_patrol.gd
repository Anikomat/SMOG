extends "res://view/volume/west_kit.gd"
## Light, unarmed patrol vehicle. The front row has a sun screen while the
## two rear benches are open so the actual pickup load reads from above.
const Foot=preload("res://view/volume/west_foot.gd")
const COAT:=Color("bda979")
const TRIM:=Color("877a55")
const COVER:=Color("968659")
const FRAME:=Color("3a4139")
const TYRE:=Color("25292a")
const TREAD:=Color("343937")
const SHADE:=Color("2b3530")
const SCREEN:=Color("36565f")
const MARK:=Color("e8ddbe")
const RED_LENS:=Color("ce5538")
const LIGHT:=Color("ffe3ac")
const BOOT:=Color("736049")

func wheel(p:Vector3,s:float,spare:=false):
	var n:=vertices.size()
	var z:=Vector3.BACK*s
	tube(p-z*.151,p+z*.129,.441,.441,TYRE,14,0)
	tube(p+z*.127,p+z*.162,.404,.353,TREAD,14,0)
	tube(p+z*.162,p+z*.173,.257,.238,FRAME,12,0)
	tube(p+z*.174,p+z*.196,.204,.195,TRIM,10,0)
	tube(p+z*.196,p+z*.224,.105,.094,COAT,8,1)
	for i in 14:
		var a:=TAU*i/14.
		var start:=vertices.size()
		box(p.x,p.y+.417,p.z,.116,.038,.316,TREAD,0)
		if i%2==0: box(p.x,p.y+.125,p.z+s*.199,.054,.037,.014,TYRE,0)
		trim(start,p,Basis(Vector3.BACK,a))
	if spare: trim(n,p,Basis(Vector3.UP,-PI*.5))
	else: axle(n,p,.446)

func build():
	box(0,.358,0,4.18,.222,1.49,FRAME,0)
	box(-.21,.549,0,3.96,.187,1.814,TRIM,1)
	box(-.64,.734,0,2.938,.066,1.792,FRAME,0)
	box(-.41,.78,0,3.19,.212,.478,TRIM,1)
	for x:float in [-1.479,1.452]:
		tube(Vector3(x,.447,-.92),Vector3(x,.447,.92),.12,.12,TYRE,8,0)
		for s:float in FLANK:
			wheel(Vector3(x,.446,.91*s),s)
			profile([[x-.68,.713],[x-.47,.934],[x+.43,.943],[x+.638,.758],[x+.473,1.025],[x-.47,1.025]],.886*s,.403,COAT,1)
			box(x-.555,.226,s*.885,.061,.51,.357,FRAME,0)
	# Recessed grille, hood louvers, low brush bar and paired recovery eyes.
	profile([[.81,.72],[2.19,.726],[2.19,1.009],[1.97,1.094],[.81,1.208]],0,1.648,COAT,1)
	box(2.143,.543,0,.174,.43,1.734,TRIM,1)
	box(2.238,.644,0,.039,.378,1.203,TYRE,0)
	for i in 9: box(2.269,.661,(i-4)*.136,.042,.341,.049,COAT,1)
	box(2.246,.407,0,.216,.165,2.116,FRAME,0)
	box(2.307,.507,0,.232,.173,.506,TRIM,1)
	box(2.425,.536,0,.031,.085,.342,TYRE,0)
	for i in 8:
		var x:=1.081+.085*i
		box(x,1.184-i*.008,0,.051,.026,.787,FRAME,0)
	for s:float in FLANK:
		var lens:=Vector3(2.224,.861,s*.756)
		tube(lens,lens+Vector3.RIGHT*.072,.127,.127,FRAME,10,0)
		tube(lens+Vector3.RIGHT*.072,lens+Vector3.RIGHT*.082,.087,.087,LIGHT,10,6)
		box(2.277,.706,s*.771,.046,.049,.128,AMBER,6)
		box(2.335,.424,s*.729,.167,.098,.069,COAT,1)
		tube(Vector3(2.34,.566,s*.48),Vector3(2.34,1.091,s*.553),.032,.028,FRAME,6,0)
		tube(Vector3(1.87,1.13,s*.595),Vector3(1.175,1.198,s*.595),.022,.022,TRIM,5,1)
	tube(Vector3(2.34,1.085,-.57),Vector3(2.34,1.085,.57),.032,.032,FRAME,6,0)
	# Dashboard and split windshield. All six positions have a proper seat.
	box(.766,.816,0,.281,.383,1.686,FRAME,0)
	for s:float in FLANK:
		face(Vector3(.89,1.19,.012*s),Vector3(.89,1.19,.872*s),Vector3(.61,1.809,.872*s),Vector3(.61,1.809,.012*s),SCREEN,4)
		tube(Vector3(.887,1.249,s*.128),Vector3(.827,1.361,s*.653),.019,.017,TYRE,5,0)
		tube(Vector3(.784,1.276,s*.818),Vector3(.75,1.462,s*1.099),.023,.023,FRAME,5,0)
		box(.76,1.383,1.107*s,.067,.225,.127,TRIM,1)
		box(.714,1.411,1.107*s,.023,.17,.102,SCREEN,4)
		box(-.058,.585,s*.947,1.65,.146,.127,COAT,1)
		box(-.018,.443,s*1.018,1.585,.061,.143,FRAME,0)
		box(-1.057,.813,s*.925,2.244,.391,.107,COAT,1)
		box(-1.067,1.187,s*.943,2.256,.051,.156,TRIM,1)
		box(-.424,.859,s*.992,.669,.061,.031,TRIM,1)
		box(-1.655,1.044,s*.992,.49,.106,.036,MARK,2)
		box(.343,.72,s*.906,.783,.247,.149,COAT,1)
		for x:float in [.262,-.604,-1.339]:
			box(x,.809,s*.545,.511,.117,.535,BOOT,5)
			box(x-.245,.9,s*.545,.111,.493,.523,COVER,5)
	for s:float in [-.886,0.,.886]:
		tube(Vector3(.91,1.156,s),Vector3(.627,1.85,s),.045,.042,FRAME,6,0)
	for x:float in [-.241,-1.926]:
		for s:float in FLANK:
			tube(Vector3(x,1.121,.901*s),Vector3(x,1.796,.819*s),.044,.044,FRAME,6,0)
		tube(Vector3(x,1.796,-.827),Vector3(x,1.796,.827),.041,.041,FRAME,6,0)
	for s:float in FLANK:
		tube(Vector3(-1.926,1.796,.819*s),Vector3(.636,1.81,.852*s),.043,.043,FRAME,6,0)
	box(.177,1.803,0,1.119,.059,1.916,COVER,5)
	for s:float in FLANK:
		face(Vector3(.555,1.869,0.),Vector3(.113,1.869,.647*s),Vector3(-.156,1.869,.647*s),Vector3(.274,1.869,0.),MARK,2)
	tube(Vector3(.656,1.064,-.544),Vector3(.504,1.213,-.544),.034,.038,FRAME,6,0)
	tube(Vector3(.52,1.202,-.544),Vector3(.487,1.24,-.544),.169,.171,TYRE,10,0)
	# Tailgate, externally strapped fuel cans, radio whip and rear spare.
	box(-2.089,.695,0,.158,.524,1.86,COAT,1)
	box(-2.161,.43,0,.181,.126,1.997,FRAME,0)
	for s:float in FLANK: box(-2.176,.709,.824*s,.067,.189,.142,RED_LENS,6)
	wheel(Vector3(-2.222,1.122,.279),1.,true)
	for z:float in [-.592,-.338]:
		box(-2.219,.793,z,.198,.536,.223,Foot.WEB[1],5)
		box(-2.229,1.319,z,.086,.079,.137,FRAME,0)
	box(-2.33,1.048,-.48,.023,.062,.544,BOOT,0)
	tube(Vector3(-1.846,1.21,-.917),Vector3(-2.252,2.713,-.953),.017,.008,FRAME,5,0)

func passenger():
	# Relative to the cushion. The helmet remains below the safety cage.
	var f:=Foot.new()
	f.head(Vector3(.055,.681,0),2)
	join(f,Vector3.ZERO)
	oval(Vector3.ZERO,[[0.,0.,.144,.185],[.374,-.028,.175,.206],[.514,0.,.127,.188]],Foot.DYE[2])
	for s:float in FLANK:
		var knee:=Vector3(.356,.053,.118*s)
		tube(Vector3(0,.054,.118*s),knee,.104,.088,Foot.DYE[2],6,5)
		tube(knee,Vector3(.352,-.17,.118*s),.082,.069,BOOT,5,5)
		tube(Vector3(0,.454,.175*s),Vector3(.063,.181,.226*s),.081,.063,Foot.DYE[2],6,5)
		tube(Vector3(.067,.214,.218*s),Vector3(.282,.147,.111*s),.066,.061,Foot.WEB[2],6,5)
		box(.154,.234,s*.077,.087,.144,.138,Foot.WEB[2],5)

# Preserve the original eastern escort when baking the shared fleet.
static func east_wheel(m:Shape,x:float,z:float,r:float,tone:Color):
	var s:=signf(z)
	var p:=Vector3(x,r,z)
	m.tube(p-Vector3.BACK*s*.17,p+Vector3.BACK*s*.16,r,r,Color("272c28"),8,0)
	m.tube(p+Vector3.BACK*s*.16,p+Vector3.BACK*s*.19,r*.49,r*.47,tone,6,1)

static func east() -> Shape:
	var m:=Shape.new()
	var coat:=Color("717553")
	m.box(0,.38,0,3.82,.51,1.67,coat,1)
	m.box(1.36,.89,0,1.12,.21,1.61,coat,1)
	m.box(1.93,.61,0,.1,.33,1.49,Color("393f34"),0)
	m.box(1.96,.47,0,.16,.14,1.9,Color("272c28"),0)
	m.box(.76,1.09,0,.09,.61,1.56,Color("253f47"),4)
	m.box(-.41,1.71,0,2.49,.11,1.77,coat,1)
	m.box(-.45,1.82,0,.46,.023,1.57,Color("ffe9b4"),2)
	for i in 7: m.box(1.99,.63,(i-3)*.11,.025,.23,.037,Color("272c28"),0)
	for z:float in [-.56,.56]: m.box(-.52,1.82,z,2.06,.047,.058,Color("393f34"),0)
	for s:float in [-1.,1.]:
		for x:float in [-1.35,1.29]: east_wheel(m,x,s*.83,.43,Color("393f34"))
		for x:float in [-1.56,-.46,.76]: m.box(x,.91,s*.78,.074,.82,.084,Color("393f34"),0)
		m.box(-.43,.82,s*.80,2.48,.32,.09,coat,1)
		m.box(1.985,.78,s*.57,.036,.16,.25,Color("ffe9b4"),0)
		m.box(-1.92,.73,s*.62,.05,.12,.23,Color("be4932"),0)
		for x:float in [-1.2,-.04]: m.box(x,.86,s*.43,.26,.5,.58,Color("393f34"),0)
	m.tube(Vector3(-1.95,1.,0),Vector3(-2.21,1.,0),.4,.4,Color("272c28"),8,0)
	return m
