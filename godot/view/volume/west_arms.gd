extends "res://view/volume/west_kit.gd"
## 0 M16 family, 1 M60/M249, 2 LAW/AT4, 3 TOW team, 4 compact carbine.
## The stock and the launcher yoke are the character attachment points.
const BLACK:=Color("1d2426")
const PARK:=Color("454f50")
const GRIP:=Color("353c37")
const CLIP:=Color("747972")
const EDGE:=Color("91978c")
const DRAB:=Color("686b43")
const BELT:=Color("c39a54")
const SCOPE:=Color("223f49")
const RING:=Color("a09d6e")

static func weapon(kit:int,era:int,deployed:bool) -> Shape:
	var m=new()
	match kit:
		0,4: m.rifle(kit==4,era)
		1: m.support(era,deployed)
		2: m.shoulder_tube(era)
		3: m.tripod_tube(era)
	return m

func rod(x:float,end:float,y:float,r:float,tone:Color,z:=0.,n:=8,tag:=3):
	tube(Vector3(x,y,z),Vector3(end,y,z),r,r,tone,n,tag)

func sight(x:float,base:float,large:bool):
	var h:=.095 if large else .069
	profile([[x-.053,base],[x+.023,base],[x+.018,base+h],[x+.002,base+h]],0,.023,PARK,3)
	box(x+.014,base+h,0,.015,.025,.048,BLACK,3)

func control(x:float):
	profile([[x-.012,-.055],[x+.045,-.055],[x+.002,-.188],[x-.054,-.186]],0,.052,GRIP,3)
	box(x+.063,-.119,0,.095,.012,.026,BLACK,3)
	box(x+.108,-.115,0,.011,.063,.027,BLACK,3)
	box(x+.053,-.091,0,.012,.04,.018,PARK,3)

func optic(x:float,y:float):
	box(x,y-.059,0,.11,.044,.066,PARK,3)
	rod(x-.09,x+.086,y,.036,BLACK)
	rod(x-.11,x-.075,y,.045,PARK)
	rod(x+.046,x+.106,y,.054,GRIP)
	rod(x+.106,x+.109,y,.041,SCOPE,0,8,4)
	box(x-.015,y+.026,0,.032,.035,.038,PARK,3)

func rifle(short:bool,era:int):
	var end:=(.798 if era==0 else .843) if short else 1.005
	var post:=.628 if short else .783
	if short:
		rod(.04,.33,0,.033,PARK)
		profile([[.006,.017],[.187,.02],[.178,-.059],[.053,-.10],[.028,-.141],[.004,-.141]],0,.075,GRIP,3)
		box(.014,-.15,0,.029,.18,.076,BLACK,3)
	else:
		profile([[.012,.032],[.245,.026],[.329,-.012],[.278,-.057],[.012,-.133]],0,.065,GRIP,3)
		box(.012,-.139,0,.026,.181,.073,BLACK,3)
		box(.16,.022,0,.244,.011,.063,PARK,3)
	# Upper/lower receivers, magazine well, port and angled forward assist.
	box(.402,-.047,0,.298,.075,.066,PARK,3)
	box(.433,-.077,0,.182,.045,.064,GRIP,3)
	box(.409,.009,.036,.113,.023,.007,BLACK,3)
	box(.404,-.012,.038,.116,.016,.009,CLIP,3)
	tube(Vector3(.369,-.008,.03),Vector3(.318,-.031,.064),.016,.021,PARK,6,3)
	control(.34)
	profile([[.446,-.044],[.523,-.044],[.539,-.152],[.451,-.155]],0,.04,CLIP,3)
	if era!=0 or short:
		profile([[.451,-.151],[.539,-.146],[.573,-.229],[.495,-.257]],0,.04,CLIP,3)
		for x:float in [.465,.49,.515]:
			tube(Vector3(x,-.09,.021),Vector3(x+.011,-.15,.021),.004,.004,PARK,4,3)
	# Triangle handguard on the A1, ribs on the A2, rail on the A4.
	rod(.515,end-.026,0,.019,BLACK)
	tube(Vector3(.511,0,0),Vector3(post-.022,0,0),.059,.039 if era==0 else .05,GRIP,7 if era==0 else 10,3)
	for i in (5 if short else 9):
		var x:=.532+i*.026
		if era==0:
			box(x,.029,.031-(x-.54)*.058,.014,.013,.029,BLACK,3)
		else:
			rod(x,x+.011,0,.059-(x-.531)*.038,PARK)
	if era==2:
		box(.403,.031,0,.237,.023,.068,BLACK,3)
		box((post+.51)*.5,.05,0,post-.523,.018,.054,PARK,3)
		optic(.374,.108)
	else:
		for x:float in [.299,.469]: box(x,.013,0,.029,.09,.036,PARK,3)
		box(.378,.092,0,.22,.021,.042,BLACK,3)
		box(.294,.095,0,.056,.043,.061,GRIP,3)
		rod(.477,.498,.098,.017,CLIP)
	sight(post,.015,true)
	rod(end-.053,end,.0,.029,PARK)
	rod(end,end+.002,.0,.016,BLACK)
	for i in 3: box(end-.041+i*.014,-.008,.028,.008,.016,.004,BLACK,3)

func support(era:int,down:bool):
	var early:=era==0
	var end:=1.107 if early else 1.04
	if early:
		profile([[0,.022],[.251,.029],[.338,-.029],[.285,-.101],[.021,-.154]],0,.081,GRIP,3)
		box(.019,-.16,0,.032,.19,.086,BLACK,3)
	elif era==1:
		for y:float in [.018,-.10]:
			tube(Vector3(.02,y,0),Vector3(.292,-.038,0),.023,.024,PARK,6,3)
		box(.018,-.16,0,.044,.205,.064,BLACK,3)
	else:
		profile([[.017,.031],[.258,.02],[.303,-.052],[.079,-.131],[.018,-.132]],0,.079,GRIP,3)
	box(.41,-.089,0,.345,.123,.093,PARK,3)
	box(.456,.034,0,.277,.046,.121,GRIP,3)
	box(.426,.074,0,.179,.016,.079,CLIP,3)
	box(.295,.044,0,.052,.083,.069,BLACK,3)
	box(.354,-.05,.052,.113,.043,.012,BLACK,3)
	control(.352)
	rod(.541,end,0,.029,BLACK)
	rod(.533,end*.88,-.056,.024,PARK)
	box(.654,-.092,0,.232,.09,.109,GRIP,3)
	for j in 6: box(.563+j*.037,-.082,.053,.014,.06,.012,PARK,3)
	if early:
		# Linked belt and canvas box hang to the left of the long receiver.
		box(.472,-.223,-.103,.157,.167,.114,DRAB,5)
		for j in 6:
			var t:=j/5.*PI*.5
			rod(.423,.505,.015+.04*sin(t),.011,BELT,-.059-.094*cos(t),5)
	else:
		box(.476,-.239,0,.185,.169,.151,DRAB,5)
		box(.475,-.125,0,.197,.035,.161,RING,5)
		box(.485,-.215,.079,.096,.046,.005,GRIP,3)
		for j in 6: rod(.451,.523,.013+.026*sin(j*.54),.009,BELT,-.049-j*.012,5)
		if era==2: optic(.397,.154)
	# Barrel change handle and folded or planted bipod.
	for x:float in [.579,.707]:
		tube(Vector3(x,0,-.036),Vector3(x,.107,-.077),.012,.012,PARK,5,3)
	rod(.569,.719,.106,.023,GRIP,-.077)
	rod(end-.09,end,0,.043,PARK)
	sight(end-.167,.02,false)
	for s:float in FLANK:
		var tip:=Vector3(end-.056,-.422,.205*s) if down else Vector3(.559,-.124,.064*s)
		tube(Vector3(end-.179,-.03,.047*s),tip,.015,.013,PARK,5,3)
		box(tip.x,tip.y-.01,tip.z,.065,.016,.046,BLACK,3)

func shoulder_tube(era:int):
	var is_at4:=era==2
	var r:=.085 if is_at4 else .066
	var start:=-.405 if is_at4 else -.34
	var end:=.615 if is_at4 else .56
	rod(start,end,0.,r,DRAB,0,10,1)
	rod(start-.058,start+.063,0.,r+.021,BLACK)
	for x:float in [start+.106,.114,end-.106]: rod(x,x+.033,0.,r+.007,RING)
	rod(end-.042,end,0.,r+.023,GRIP)
	rod(end,end+.002,0.,r*.79,BLACK)
	box(.113,r-.008,0,.335,.043,.083,PARK,3)
	for x:float in [.0,.27]: box(x,r+.018,0,.025,.078,.061,BLACK,3)
	box(.183,-.154,0,.066,.11,.08,GRIP,3)
	if is_at4:
		box(-.118,-.142,0,.131,.091,.098,BLACK,3)
		box(.23,.05,.078,.21,.036,.019,BELT,3)

func tripod_tube(era:int):
	var c:Color=[Color("717047"),Color("626c47"),Color("827957")][era]
	rod(-.553,.732,0,.129,c,0,12,1)
	for x:float in [-.552,-.404,.234,.636]:
		rod(x,x+.068,0,.15,GRIP,0,12)
		rod(x+.013,x+.055,0,.154,RING,0,12)
	rod(.708,.746,0,.17,GRIP,0,12)
	rod(.746,.748,0,.127,BLACK,0,12)
	rod(-.44,-.415,0,.156,BELT)
	box(.04,-.252,0,.423,.157,.319,c,1)
	box(.084,-.274,.216,.381,.27,.203,GRIP,1)
	rod(.259,.375,-.119,.101,PARK,.223)
	rod(.375,.38,-.119,.082,SCOPE,.223,10,4)
	if era>0:
		box(.062,-.026,.211,.312,.173,.157,c,1)
		rod(.202,.25,.055,.072,BLACK,.21)
		rod(.25,.255,.055,.053,SCOPE,.21,8,4)
	if era==2:
		box(.104,.144,.01,.221,.084,.162,DRAB,1)
		for x:float in [.041,.098,.155]: box(x,.17,.096,.017,.048,.014,BLACK,0)
	box(.108,-.316,0,.236,.105,.254,GRIP,3)
	for s:float in FLANK: box(.003,-.344,.195*s,.044,.169,.044,PARK,3)
