extends "res://view/volume/west_kit.gd"
## Hand-built far silhouettes. Keep length, running gear, ring position,
## muzzle and radar drive, drop cab furniture, individual track links and kit.
const ARMOR:=Color("797e56")
const PANEL:=Color("e4d7b1")
const RUBBER:=Color("31342e")
const OPTIC:=Color("304859")
const GUN:=Color("484c44")

static func coat(m:Shape) -> Color:
	# Use projected paint coverage, not vertex count. A dense grille must
	# never turn an olive vehicle black when zooming out.
	var areas:={}
	var dominant:=ARMOR
	var largest:=0.
	for i in range(0,m.indices.size(),3):
		var k:=m.indices[i]
		var c:=m.colors[k]
		if roundi(c.a*255.)!=1: continue
		var p:=m.vertices[k]
		var a:=m.vertices[m.indices[i+1]]-p
		var b:=m.vertices[m.indices[i+2]]-p
		var area:float=areas.get(c,0.)+a.cross(b).length()
		areas[c]=area
		if area>largest:
			largest=area
			dominant=c
	return dominant

static func bounds(m:Shape) -> AABB:
	var a:=AABB(m.vertices[0],Vector3.ZERO)
	for p in m.vertices: a=a.expand(p)
	return a

func car(nato:bool):
	var c:=Color("bda979") if nato else Color("717553")
	var l:=4.41 if nato else 3.82
	box(0,.39,0,l,.634,1.86,c,1)
	box(-.48,1.,0,2.46,.669,1.68,OPTIC,4)
	box(-.48,1.665,0,2.64,.161,1.837,c,1)
	box(-.48,1.827,0,.438,.028,1.49,PANEL,2)
	for s:float in FLANK:
		for x:float in [-1.36,1.36]: box(x,.04,.879*s,.882,.79,.37,RUBBER,0)

func hull(id:int,era:int,p:Vector3,model:Shape):
	var a:=bounds(model)
	var c:=coat(model)
	var w:=a.size.z*.953
	var l:=a.size.x*.956
	var mid:=a.get_center().x
	var x0:=mid-l*.5
	var x1:=mid+l*.5
	var truck:=id in [5,16,17]
	var wheels:=0
	match id:
		3: wheels=4 if era>0 else 0
		5: wheels=3
		8: wheels=3 if era==1 else 2
		13: wheels=[0,3,4][era]
		17: wheels=2 if era==0 else 4
	var h:=p.y if not truck else 1.22
	var z0:=.42 if wheels==0 else .67
	profile([[x0,z0],[x1-.23,z0],[x1,z0+.34],[x1-.21*l,h],[x0+.057*l,h]],0,w*.873,c,1)
	for s:float in FLANK:
		if wheels==0:
			profile([[x0,.57],[x0+l*.094,.04],[x1-l*.112,.04],[x1,.626],[x1-.234,.943],[x0+.23,.943]],s*w*.393,w*.208,RUBBER,0)
			box(mid,.789,s*w*.401,l*.957,.412,w*.22,c.darkened(.108),1)
		else:
			for i in wheels:
				var f:=float(i)/(wheels-1)
				var x:=lerpf(x0+.147*l,x1-.181*l,f)
				if id==5 and i==1: x-=l*.209
				var r:=.615 if truck else .536
				var axle:=Vector3(x,r,s*w*.429)
				tube(axle-Vector3.BACK*.19*s,axle+Vector3.BACK*.19*s,r,r,RUBBER,5,0)
	if truck:
		box(x1-.161*l,h,0,l*.29,1.26,w*.916,c,1)
		box(x1-.161*l,h+.606,0,l*.301,.514,w*.923,OPTIC,4)
		box(x0+.316*l,h,0,.62*l,1.547,w*.966,c.darkened(.1),1)
		for j in 3: box(x0+l*(.095+j*.217),h,0,.124,1.599,w*.994,GUN,0)
		h+=1.561
	elif id==15:
		box(x0+.27,h,0,.342,.872,w*.927,c,1)
	if id!=15: box(x0+.205*l,h+.008,0,.365,.045,w*.628,PANEL,2)

func turret(id:int,era:int,tip:Vector3,model:Shape):
	var c:=coat(model)
	var big:=id in [2,10,11]
	var h:=.881 if big else .696
	var radius:=1.47 if big else .838
	if id in [4,19,20] or (id==14 and era<2):
		h=1.18
		radius=1.24
	if id==13 and era>0: radius=1.169
	if id==15 or id==14 and era==2: h=.372
	var half:=radius*1.287
	oval(Vector3.ZERO,[[0.,-.143,half,radius],[h*.68,-.21,half*.949,radius*.923],[h,-.243,half*.76,radius*.762]],c,1,7)
	box(-.341,h,.042,.448,.128,radius*.92,PANEL,2)
	if id==19 or id==20:
		if id==19 or era>0:
			var x:=-1.57 if id==19 else 0.
			var flag:=48 if id==19 else 40
			box(x,1.129,0,.163,1.19,.163,GUN,0)
			box(x,2.082,0,.28,.807,1.73,c,flag+1)
		if id==20:
			for s:float in FLANK: box(.03,.718,s*1.255,2.834,.662,.581,c,1)
			return
	if id==15:
		for s:float in FLANK: box(-.19,.302,s*.535,1.045,.716,.316,GUN,0)
	var r:=.131 if big or id in [4,14,15] else .079
	for s:float in (FLANK if id==19 else [0.]):
		var end:=tip
		var start:=Vector3(.119,end.y,end.z)
		if id in [4,14,15]: start=Vector3(-.11,.973 if id==15 else .59,0.)
		if id==14 and era==2: start=Vector3(-.24,.102,0)
		if id==19:
			start=Vector3(.27,.81,s*1.42)
			end.z=s*1.42
		tube(start,end,r*1.34,r,GUN,5,8)
		tube(start.lerp(end,.54),start.lerp(end,.673),r*1.59,r*1.56,c,5,9)
