extends RefCounted
## Visual-only industrial boundaries and roadside structures. The landscape
## catalogue and the road alignments remain authoritative for placement.
const Works=preload("res://view/volume/fieldworks.gd")
const Geom=preload("res://view/volume/geometry.gd")
const SQ:=1.41421356237
const UP:=1.15470053838
const CELL:=24.
const WALL:=Works.LENGTH/SQ
const BUCKET:=40.
var stage:Node3D
var view
var geometry:Geom
var triangles:=0
var groups:=0
var records:Array=[]
var bins:Dictionary={}
var buildings:Dictionary={}
var roads:Dictionary={}
var occupied:Dictionary={}
var owner:=-1
var bounds:=Rect2i()
var last:=Rect2i()
var level:=-1

func _init(root:Node3D,field,material:ShaderMaterial):
	stage=root
	view=field
	geometry=Geom.new(root,material)

func inside(p:Vector2) -> bool:
	return p.x>0. and p.y>0. and p.x<view.map.extent and p.y<view.map.extent

func add_to_grid(grid:Dictionary,lo:Vector2,hi:Vector2,index:int):
	var a:=Vector2i((lo/CELL).floor())
	var b:=Vector2i((hi/CELL).floor())
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var key:=Vector2i(x,y)
			if not grid.has(key): grid[key]=[]
			grid[key].append(index)

func nearby(grid:Dictionary,p:Vector2) -> Array:
	return grid.get(Vector2i((p/CELL).floor()),[])

var footprints:Array=[]
var alignments:Array=[]

func prepare_roads(ground:Dictionary):
	var scale:float=view.map.world_scale
	for row in ground.get("paths",[]):
		if not row is Array or row.size()<5 or int(row[4])!=3: continue
		var a:=Vector2(row[0],row[1])*scale
		var b:=Vector2(row[2],row[3])*scale
		add_road(a,b,1.60*scale)
	for row in ground.get("streets",[]):
		if not row is Array or row.size()!=2 or not row[0] is Array: continue
		var line:Array=row[0]
		for i in range(1,line.size()):
			if not line[i-1] is Array or not line[i] is Array: continue
			var a:=Vector2(line[i-1][0],line[i-1][1])*scale
			var b:=Vector2(line[i][0],line[i][1])*scale
			add_road(a,b,float(row[1])*scale*.5)

func add_road(a:Vector2,b:Vector2,width:float):
	if a.distance_squared_to(b)<.01: return
	var index:=alignments.size()
	alignments.append([a,b,width])
	var pad:=Vector2.ONE*(width+45.)
	add_to_grid(roads,a.min(b)-pad,a.max(b)+pad,index)

func clearance(p:Vector2,r:float,joined_wall:=false) -> bool:
	if not inside(p): return false
	var tile:int=view.map.tiles[view.map.index(p)]
	if tile not in [0,1,3]: return false
	for j:int in nearby(buildings,p):
		var f:Array=footprints[j]
		var local:Vector2=(p-f[0]).rotated(-float(f[2])).abs()
		var half:Vector2=f[1]
		if (local-half).maxf(0.).length()<r: return false
	for j:int in nearby(roads,p):
		var road:Array=alignments[j]
		var close:=Geometry2D.get_closest_point_to_segment(p,road[0],road[1])
		if p.distance_to(close)<float(road[2])+r: return false
	# Reserve space around previously placed scenery.
	var key:=Vector2i((p/4.).floor())
	var reach:=ceili((r+5.)/4.)
	for y in range(key.y-reach,key.y+reach+1):
		for x in range(key.x-reach,key.x+reach+1):
			for j:int in occupied.get(Vector2i(x,y),[]):
				if joined_wall and records[j].owner==owner and records[j].wall: continue
				var item:Array=records[j].reserve
				if p.distance_to(item[0])<r+float(item[1]): return false
	return true

func reserve(p:Vector2,r:float,index:int):
	var key:=Vector2i((p/4.).floor())
	if not occupied.has(key): occupied[key]=[]
	occupied[key].append(index)

func place(kind:int,p:Vector2,dir:Vector2,wall:=false) -> bool:
	var r:=.72
	match kind:
		Works.Kind.TOWER: r=2.15
		Works.Kind.CHECKPOINT: r=1.55
		Works.Kind.BAGS: r=2.5
		Works.Kind.OBSTACLE: r=.9
	var samples:=5 if wall else 1
	var half:=WALL*.5 if wall else 0.
	for i in samples:
		var u:=0. if samples==1 else lerpf(-half,half,float(i)/(samples-1))
		if not clearance(p+dir*u,r,wall): return false
	var h:float=view.map.lift(p)*UP-.075
	var tilt:=0.
	if wall:
		var a:float=view.map.lift(p-dir*half)*UP
		var b:float=view.map.lift(p+dir*half)*UP
		tilt=atan2(b-a,Works.LENGTH)
		if absf(tilt)>.15: return false
		h=(a+b)*.5-.075
	var basis:=Basis(Vector3.UP,-dir.angle())*Basis(Vector3.BACK,tilt)
	# Joined wall lengths are determined by the street survey. Keep those
	# spans continuous while matching guard doors and fittings to infantry.
	if wall: basis*=Basis.from_scale(Vector3(1.,view.METRE,view.METRE))
	else: basis*=float(view.METRE)
	var at:=Transform3D(basis,Vector3(p.x*SQ,h,p.y*SQ))
	var projected:Vector2=view.flat(p)-Vector2(0.,h/UP)
	var index:=records.size()
	records.append({"kind":kind,"transform":at,"reserve":[p,r],"projected":projected,"owner":owner,"wall":wall})
	# Reserve the length of a wall as well as its center. Other objects can
	# still meet at its ends without overlapping the panels.
	if wall:
		for i in 7: reserve(p+dir*lerpf(-half,half,i/6.),r,index)
	else:
		reserve(p,r,index)
	var bin:=Vector2i((projected/BUCKET).floor())
	if not bins.has(bin): bins[bin]=[]
	bins[bin].append(index)
	var cell:=Rect2i(bin,Vector2i.ONE)
	bounds=cell if not bounds.has_area() else bounds.merge(cell)
	return true

func road_distance(p:Vector2) -> float:
	var d:=INF
	for j:int in nearby(roads,p):
		var road:Array=alignments[j]
		var close:=Geometry2D.get_closest_point_to_segment(p,road[0],road[1])
		d=minf(d,p.distance_to(close)-float(road[2]))
	return d

func build(data:Dictionary,ground:Dictionary):
	if not data.get("city_blocks",false): return
	prepare_roads(ground)
	var positions:PackedVector2Array=data.positions
	var sizes:PackedVector3Array=data.dimensions
	for j in positions.size():
		var kind:int=data.kind[j]
		if kind not in [1,2,3]: continue
		var s:=sizes[j]
		var yaw:=float(data.yaw[j]) if data.has("yaw") else 0.
		var half:=Vector2(s.x,s.y)*.5
		var radius:=half.length()+8.
		var ix:=footprints.size()
		footprints.append([positions[j],half,yaw])
		add_to_grid(buildings,positions[j]-Vector2.ONE*radius,positions[j]+Vector2.ONE*radius,ix)
	for j in positions.size():
		if int(data.kind[j])==2:
			bridge_works(positions[j],sizes[j])
			continue
		if int(data.kind[j])!=1 or int(data.style[j]) not in [20,21,22,23,24,25]: continue
		# The two stadiums use long service sheds behind the running track.
		# Leave the spectators' entrances and touchlines clear.
		if int(data.style[j])==23 and sizes[j].y>sizes[j].x*3.: continue
		compound(j,positions[j],sizes[j],float(data.yaw[j]) if data.has("yaw") else 0.,int(data.style[j]))
	occupied.clear()
	buildings.clear()
	footprints.clear()
	roads.clear()
	alignments.clear()

func compound(id:int,p:Vector2,size:Vector3,yaw:float,style:int):
	owner=id
	var along:=Vector2.RIGHT.rotated(yaw)
	var length:=size.x
	var width:=size.y
	if width>length:
		along=along.orthogonal()
		length=size.y
		width=size.x
	var across:=along.orthogonal()
	var seed:=hash(Vector2i(id,style))
	var wall_kind:=Works.Kind.PANEL
	match style:
		20: wall_kind=Works.Kind.BRICK
		21: wall_kind=Works.Kind.PANEL
		22: wall_kind=Works.Kind.WIRE
		23: wall_kind=Works.Kind.PICKET
		24: wall_kind=Works.Kind.BRICK
		25: wall_kind=Works.Kind.PANEL
	# Long sides follow the parcel's building line. Leave breaks wherever
	# another building or a road occupies the verge.
	var count:=mini(7,maxi(1,floori(length/WALL)))
	var spacing:=WALL
	for side:float in [-1.,1.]:
		if side<0. and (seed&3)==0: continue
		for i in count:
			var u:=(i-(count-1)*.5)*spacing
			var q:=p+along*u+across*side*(width*.5+3.5)
			place(wall_kind,q,along,true)
	# Choose the end closer to an existing street as the entrance.
	var end:=1.
	var ahead:=p+along*(length*.5+5.)
	var behind:=p-along*(length*.5+5.)
	if road_distance(behind)<road_distance(ahead): end=-1.
	var front:=p+along*end*(length*.5+4.5)
	var side:=1. if (seed&1)==0 else -1.
	if (seed&3)!=0:
		place(Works.Kind.CHECKPOINT,front+across*side*(width*.5+3.7),along)
		place(Works.Kind.BOOM,front+across*side*(width*.5+6.8),across*side)
	if (seed&3)==0:
		place(Works.Kind.TOWER,front+across*(-side)*(width*.5+4.2),along)
	elif (seed&3)==1:
		place(Works.Kind.BAGS,front+across*(-side)*(width*.5+3.5),across)
	if (seed&7)==2:
		place(Works.Kind.OBSTACLE,front+across*(-side)*(width*.5+4.2),along)

func bridge_works(p:Vector2,size:Vector3):
	# Place small verge features outside the deck and the road corridor.
	for end:float in [-1.,1.]:
		var q:=p+Vector2(end*(size.x*.5+4.),size.y*.5+5.)
		place(Works.Kind.BAGS,q,Vector2.RIGHT)
		q=p+Vector2(end*(size.x*.5+5.),-size.y*.5-5.)
		place(Works.Kind.OBSTACLE,q,Vector2.RIGHT)

# Overview retains continuous wall and roof silhouettes.
static func overview(kind:int) -> String:
	var key:="fieldwork_overview_%d"%kind
	if Geom.models.has(key): return key
	var m:=Works.Paint.new()
	if kind==Works.Kind.TOWER:
		m.box(0.,0.,-.1,3.5,3.5,.35,Works.CONCRETE)
		m.box(0.,0.,.25,1.45,1.45,4.7,Works.STEEL,38)
		m.box(0.,0.,4.9,3.15,3.15,2.3,Works.OLIVE)
		var corners:=[Vector3(-1.92,7.38,-1.92),Vector3(1.92,7.38,-1.92),Vector3(1.92,7.38,1.92),Vector3(-1.92,7.38,1.92)]
		for i in 4: m.triangle(corners[i],corners[(i+1)%4],Vector3(0.,7.98,0.),Works.OLIVE)
	else:
		var col:=Works.BRICK if kind==Works.Kind.BRICK else Works.CONCRETE
		m.box(0.,0.,-.08,10.,.38,2.75 if kind==Works.Kind.PANEL else 2.5,col)
	return m.publish(key)

func update(rect:Rect2,zoom:float):
	if records.is_empty(): return
	var lo:=Vector2i(((rect.position-Vector2(24.,20.))/BUCKET).floor())
	var hi:=Vector2i(((rect.end+Vector2(24.,24.))/BUCKET).ceil())
	var area:=bounds if zoom<.5 else Rect2i(lo,hi-lo).intersection(bounds)
	var z:float=zoom*view.map.world_scale
	var target:=2 if z>4.3 else (1 if z>1.28 else 0)
	if area==last and target==level: return
	last=area
	level=target
	geometry.begin()
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			for j:int in bins.get(Vector2i(x,y),[]):
				var rec:Dictionary=records[j]
				var kind:int=rec.kind
				if target==0 and kind not in [Works.Kind.PANEL,Works.Kind.BRICK,Works.Kind.TOWER]: continue
				var key:=overview(kind) if target==0 else Works.ensure(kind,target==2)
				geometry.add(key,rec.transform,Color(fposmod(j*.75487766,.999),0.,1.,0.))
	geometry.finish()
	triangles=geometry.triangles
	groups=geometry.groups
