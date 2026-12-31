extends SceneTree
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
var errors:=0

func expect(ok:bool,msg:String):
	if not ok:
		printerr("FAIL ",msg)
		errors+=1

# The flag now follows a visible member of the squad. Teleport the whole
# formation in this fixture, as a real movement step does before sampling.
func relocate(u,at:Vector2):
	for i in u.people.pos.size(): u.people.pos[i]+=at-u.pos
	u.pos=at

func group_capture():
	var grid:=PackedByteArray()
	grid.resize(2500)
	var s:=Session.new({"extent":400,"grid":grid,"elevation":[],"points":[[200,200,-1]],"entries":[[[1,80],[1,200],[1,320]],[[399,80],[399,200],[399,320]]]})
	var b:Battle=s._battle
	b.pilot=[false,false]
	var flag:=b.points[0]
	var edge:float=b.ranges.point
	for side in 2:
		var g:=b.groups[side]
		g.roster=[2,2,2,2,2,2]
		g.size=6
		var axis:=Vector2.RIGHT if side==0 else Vector2.LEFT
		for offset in [5,4,3,2,1,-40]:
			var pos:Vector2=flag-axis*(edge+offset)
			b.spawn(g,2,pos)
		b.issue(g,b.MOVE,PackedVector2Array([flag+axis*50.]))
		b.Reinforcements.track_body(g,0)
		expect(g.center.distance_to(flag)<edge,"centroid already inside")
		expect(g.units[-1].pos.distance_to(flag)<edge,"individual inside")
		expect(g.capture_position().distance_to(flag)>edge,"badge still outside")
	var frame:=s._snapshot(false)
	expect(frame.pos[frame.groups[0].anchor_row]==b.groups[0].capture_position(),"visible marker equals simulation pin")
	for second in 12: b.capture()
	expect(b.presence[0]==0 and b.occupation[0]==0 and b.owner[0]==-1,"lone scouts cannot capture or contest")
	var blue:=b.groups[0]
	var red:=b.groups[1]
	blue.units[4].pos.x=flag.x-edge
	b.capture()
	expect(b.presence[0]==1 and b.occupation[0]==1,"badge on rim counts even with enemy scout inside")
	red.units[4].pos.x=flag.x+edge
	b.capture()
	expect(b.presence[0]==3 and b.occupation[0]==1,"two badges contest")
	red.units[4].pos.x+=1.
	blue.units[4].pos.x-=1.
	b.capture()
	expect(b.presence[0]==0 and b.occupation[0]==0,"decay even while stragglers remain in ring")
	for i in 5: blue.units[i].hp=0.
	b.recover()
	b.capture()
	expect(blue.units.size()==1 and b.presence[0]==1,"last survivor's own badge can capture")
	blue.units[0].staging=true
	b.capture()
	expect(b.presence[0]==0,"staging cannot capture through a fallback marker")
	var truck:=b.create(0,"support",1)
	truck.roster=[5]
	truck.size=1
	b.spawn(truck,5,flag)
	b.capture()
	expect(b.presence[0]==0,"logistics badge alone cannot take land")

func _init():
	group_capture()
	var grid:=PackedByteArray()
	grid.resize(900)
	var h:=PackedInt32Array()
	h.resize(900)
	var b:=Battle.new(32,{"extent":240,"grid":grid,"elevation":h,"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],"points":[[120,120,-1]]})
	var g:=b.groups[0]
	var u:=b.spawn(g,0,Vector2(120,120))
	var v:=b.spawn(b.groups[1],0,Vector2(210,120))
	var pk:Dictionary=b.data.units[1].weapons[2]
	expect(Battle.Pace.metres(u.model.directRange)==500 and Battle.Pace.metres(pk.range)==1000 and Battle.Pace.metres(b.data.units[1].range)==4000,"catalog")
	expect(b.Ballistics.power(pk,pk.range*.95)<b.Ballistics.power(pk,pk.range*.20),"damage falloff")
	var hits:=[0,0]
	var spread:=[0.,0.]
	for i in 2:
		var d:float=pk.range*(.20 if i==0 else .95)
		for n in 3000:
			var delta:=b.Ballistics.deviation(b.rng,pk,d,b.Ballistics.accuracy(pk,d),false)
			hits[i]+=int(b.Ballistics.inside(delta))
			spread[i]+=delta.length()/3000.
	expect(hits[0]>hits[1] and spread[0]<spread[1],"dispersion")
	for tick in 9:
		b.time+=5
		b.capture()
	expect(b.owner[0]==-1 and b.occupation[0]==9,"timed capture")
	relocate(v,u.pos)
	b.capture()
	expect(b.occupation[0]==9 and b.presence[0]==3,"contest freezes")
	relocate(u,Vector2(10,120))
	relocate(v,Vector2(210,120))
	b.capture()
	expect(b.occupation[0]==8,"decay")
	relocate(u,Vector2(120,120))
	b.capture()
	b.capture()
	expect(b.owner[0]==0 and b.occupation[0]==0,"complete capture")
	u.state=1
	relocate(v,u.pos)
	for tick in 10: b.capture()
	expect(b.owner[0]==1,"outbound does not contest")
	u.state=0
	var m:=b.spawn(g,0,Vector2(100,120))
	var end:=b.spawn(g,0,Vector2(80,120))
	g.mode=b.ADVANCE
	u.contact=Vector2(125,120)
	u.contact_until=90
	b.time=50
	g.size=3
	b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(180,50),Vector2(180,170)]))
	for t in g.units:
		t.people.deploy(b,t,g)
	expect(m.contact_until<b.time and end.contact_until<b.time,"no chain of borrowed contacts")
	expect(not end.people.watch and not m.people.watch,"independent squads do not freeze together")
	var front=b.front
	var center=front.cell(Vector2(120,120))
	var n=front.neighbors[center][0]
	front.zones.fill(0)
	for i in [center,n]:
		for j in front.neighbors[i]: front.zones[j]=1
	front.zones[center]=0
	front.zones[n]=0
	var border=front.neighbors[center][2]
	front.zones[border]=2
	front.fill_pockets()
	expect(not front.zones[center] and not front.zones[n],"mixed pocket stays neutral")
	front.zones[border]=1
	front.fill_pockets({n:true})
	expect(not front.zones[center],"contested neutral stays neutral")
	front.fill_pockets()
	expect(front.zones[center]==1 and front.zones[n]==1 and front.zones[0]==0,"enclosed pair, open map edge")
	front.zones.fill(2)
	front.zones[center]=0
	front.zones[0]=0
	front.fill_pockets()
	expect(front.zones[center]==2 and front.zones[0]==0,"symmetric capture")
	print("FRONTLINE hit counts ",hits," /3000 spread ",spread," failures ",errors)
	quit(int(errors>0))
