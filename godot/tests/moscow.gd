extends SceneTree
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps
const Props=preload("res://sim/field_objects.gd")
var failures:=0
var checks:=0

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<12: printerr("FAIL ",why)

# Independent separating-axis check. Neither raw (pre-yaw) rectangles nor
# broad-phase envelopes describe the empty corners of adjacent angled lots.
func overlaps(p,a:int,b:int) -> bool:
	var d:Vector2=p.pos[a]-p.pos[b]
	var u:=Vector2.from_angle(p.yaw[a])
	var v:=Vector2.from_angle(p.yaw[b])
	var x:Vector3=p.sizes[a]*.5
	var y:Vector3=p.sizes[b]*.5
	for n:Vector2 in [u,v,u.orthogonal(),v.orthogonal()]:
		var reach:=x.x*absf(n.dot(u))+x.y*absf(n.cross(u))+y.x*absf(n.dot(v))+y.y*absf(n.cross(v))
		if absf(d.dot(n))>=reach-.0001: return false
	return true

func _init():
	var folder:=Maps.folder("moscow")
	var raw:=Maps.load_map(folder)
	check(not raw.has("error") and Maps.preview(folder,true).km==10,"registered 10 km square")
	check(not Maps.load_map(folder,false).has("error"),"complete classic terrain")
	var game:=Session.new(raw)
	var b:=game._battle
	b.pilot=[false,false]
	var m:=b.map
	var env:=b.environment
	var p:=env.props
	var unit:=m.world_scale
	check(m.extent==5000 and m.width==500 and m.pitch==10.,"metric sampling")
	var grades:=0
	var levels:={}
	var water_error:=0
	for i in m.heights.size():
		var h:int=m.heights[i]
		levels[h]=true
		if i%m.width>0: grades=maxi(grades,absi(h-m.heights[i-1]))
		if i>=m.width: grades=maxi(grades,absi(h-m.heights[i-m.width]))
		if m.ground_type[i]==5 and h!=0: water_error+=1
	print("RELIEF levels ",levels.size()," max step ",grades," raised water cells ",water_error)
	check(levels.size()>=32 and grades<=2,"regional relief and bounded slopes")
	check(water_error==0,"river at reflection plane")
	check(b.points.size()==9 and b.owner.count(-1)==5 and b.owner.count(1)==2 and b.owner.count(0)==2,"two flanks, five neutral points")
	for point:Vector2 in b.points:
		check(m.passable(point,point,false,2.),"point free "+str(point))
	for y:float in [720.,1200.,2000.,2800.,3280.]:
		var start:=Vector2(2.,y*unit)
		var finish:=Vector2(m.extent-2.,y*unit)
		check(m.passable(start,finish,false,1.3),"full-width east-west traffic lane "+str(y))
	for x:float in [1840.,2160.]:
		check(m.passable(Vector2(x,1200)*unit,Vector2(x,2800)*unit,false,1.3),"city boulevard "+str(x))
	var tower:=-1
	var tall:=0
	var houses:=0
	var collisions:=0
	var axes:={}
	for j:int in m.structures.boxes:
		if p.kind[j]!=Props.HOUSE: continue
		if p.yaw[j]: axes[roundi(rad_to_deg(p.yaw[j]))]=true
		houses+=1
		for k in p.nearby(p.pos[j],54.*unit):
			if k>=j or p.kind[k]!=Props.HOUSE: continue
			if overlaps(p,j,k): collisions+=1
		if p.sizes[j].z<20.*unit or p.style[j] not in [9,10]: continue
		tall+=1
		if tower<0 and p.sizes[j].z>=30.*unit and p.yaw[j]: tower=j
	print("CITY houses ",houses," high rises ",tall," overlapping footprints ",collisions)
	check(m.structures.axes.size()>=1200 and axes.size()>=20,"multiple district bearings")
	print("CITY rotated ",m.structures.axes.size()," directions ",axes.size())
	check(houses>=3000 and tall>=650 and tower>=0 and collisions==0,"density and solid lots")
	if tower>=0:
		var center:Vector2=p.pos[tower]
		var a:=center-Vector2.from_angle(p.yaw[tower])*(p.sizes[tower].x*.5+2.)
		var z:=center*2.-a
		var h:=m.altitude(center)
		var roof:float=m.structures.tops[tower]
		check(not m.passable(a,z,false),"hull cannot enter solid tower")
		check(m.obstruction(a,z,h+12.,h+12.)<1. and m.obstruction(a,z,roof+4.,roof+4.)>=1.,"roof height gates fire")
		env.damage(tower,p.full[tower]*.68,false)
		check(p.stage[tower]==2 and not m.passable(a,z,false),"partly collapsed tower still solid")
		env.damage(tower,p.full[tower],false)
		env.flush(b)
		check(p.stage[tower]==3 and m.passable(a,z,false) and m.obstruction(a,z,h+12.,h+12.)>=1.,"ruin opens street and fire lane")
	check(p.spans.size()==5,"five independent crossings")
	var deck:=-1
	for j:int in p.spans:
		check(p.spans[j].size()>=12,"bridge owns a full navigation deck")
		if absf(p.pos[j].y-2000.*unit)<5.: deck=j
	if deck>=0:
		var at:=p.pos[deck]
		var a:=at-Vector2(120.,0)
		var z:=at+Vector2(120.,0)
		env.damage(deck,p.full[deck]*2.,false)
		env.flush(b)
		check(not m.passable(a,z,false) and m.ground_segment(a,z,true),"cut deck closes dry crossing only")
		var path:=m.land.get_point_path(m.anchor(a,false),m.anchor(z,false))
		var excursion:=0.
		for v:Vector2 in path: excursion=maxf(excursion,absf(v.y-at.y))
		check(path.size()>10 and excursion>700.,"connected neighbouring bridge detour")
		print("DETOUR ",path.size()," hexes, lateral displacement ",excursion*2.," m")
	print("MOSCOW checks ",checks," failures ",failures)
	quit(int(failures>0))
