extends SceneTree
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps
const Ranges=preload("res://sim/support_ranges.gd")
const Picture=preload("res://sim/support_target.gd")
const Front=preload("res://sim/snow_front.gd")
const Hud=preload("res://view/strategic_support.gd")
var failures:=0
var checks:=0

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func theatre(id:String):
	var game:=Session.new(Maps.load_map(Maps.folder(id)))
	var b:=game._battle
	var r:=b.ranges
	var big:=id!="freight"
	check(r.point==(100. if big else 57.) and r.artillery==(260. if big else 160.),id+" control and barrage")
	check(r.core==(110. if big else 60.) and r.edge==(200. if big else 110.),id+" nuclear rings")
	check(r.snow==(230. if big else 140.) and r.limit==(450. if big else 275.),id+" snow bounds")
	var display:Dictionary=game._snapshot(false).ranges
	check(Hud.radius(display,0)==r.artillery and Hud.radius(display,2)==r.snow and Hud.radius(display,3)==r.edge and display.point==r.point and display.core==r.core and display.limit==r.limit,id+" same view and simulation")
	check(b.sectors.preset==id and b.sectors.outlines.size()==b.points.size(),"authored regions")
	check(b.sectors.gates.size()==6,"both sides have gate regions")
	if not big: return
	var center:Vector2=b.points[0]
	var vertex:=Vector2.ZERO
	for v in b.sectors.outlines[0]:
		if v.x>vertex.x or (v.x==vertex.x and absf(v.y)<absf(vertex.y)): vertex=v
	var edge:=center+vertex
	b.pilot=[false,false]
	b.escalation.level=1
	b.time=500
	var u:=b.spawn(b.groups[0],2,center)
	u.pos=edge+Vector2.RIGHT
	b.capture()
	check(not (b.presence[0]&1),"past sector edge")
	u.pos=edge
	b.capture()
	check(b.presence[0]&1,"capture on polygon boundary")
	var shot=b.support.nukes[1]
	check(not shot.request(b,edge+Vector2.RIGHT) and shot.request(b,edge),"aim rim matches control rim")
	var picture:=Picture.new(b,1)
	picture.contacts=PackedVector2Array()
	for i in 10: picture.contacts.append(edge+Vector2(3.*i,0.))
	check(is_finite(picture.rate(edge,r.edge,9,r.core)) and not is_finite(picture.rate(edge+Vector2.RIGHT,r.edge,9,r.core)),"AI shares legal boundary")
	var gun=b.support.batteries[0]
	check(gun.request(b,center) and gun.locations.size()==38,"old count")
	var outside:=0
	for p in gun.locations:
		check(center.distance_to(p)+gun.HE.blast<=260.001,"shell splash bounded")
		if center.distance_to(p)>160.: outside+=1
	check(outside>=6,"rounds cover new annulus")
	var wave:=Front.flood(b.map,center,Vector2.RIGHT*8.,r.limit)
	check(is_finite(Front.path(wave,Vector2(325.,0.),r.limit)) and is_inf(Front.path(wave,Vector2(452.,0.),r.limit)),"expanded path field")
	var safe:=b.spawn(b.groups[0],2,edge)
	safe.pos=edge+Vector2.RIGHT*(r.edge+10.)
	u.pos=edge+Vector2.RIGHT*(r.core-1.)
	b.time=shot.due
	shot.step(b)
	check(u.hp<=0. and safe.hp==safe.model.hp and edge.distance_to(center)>r.core and b.point_masks[0]==0,"impact in sector destroys it even when core misses centre")

func _init():
	check(Ranges.new(2000).point==57. and Ranges.new(3500).artillery==210. and Ranges.new(7000).edge==200.,"interpolates then caps")
	for id in ["freight","moscow","four_lakes"]: theatre(id)
	print("SUPPORT RANGES checks ",checks," failures ",failures)
	quit(int(failures>0))
