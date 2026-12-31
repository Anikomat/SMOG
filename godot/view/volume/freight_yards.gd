extends RefCounted
## Static rolling stock and overhead equipment, aligned to the authored yard paths.
const Models=preload("res://view/volume/rail_models.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const SQ:=1.41421356237
const UP:=1.15470053838
const CELL:=32.
const SCREEN:=48.
var view
var geometry:Geometry
var triangles:=0
var groups:=0
var records:Array=[]
var bins:Dictionary={}
var barriers:Array=[]
var grid:Dictionary={}
var bounds:=Rect2i()
var last:=Rect2i()
var level:=-1
var placed:Dictionary={}
var yard_specs:Array=[]

func _init(stage:Node3D,field,structures:ShaderMaterial,ground:Dictionary):
	view=field
	geometry=Geometry.new(stage,structures)
	if not view.map or view.map.source_extent!=4000: return
	var scale:float=view.map.world_scale
	var yards:Array=ground.get("yards",[])
	if yards.is_empty(): return
	for yard in yards:
		if yard is Array and yard.size()>=5: yard_specs.append(yard)
	for row in ground.get("streets",[]):
		if not row is Array or row.size()!=2 or not row[0] is Array: continue
		var line:Array=row[0]
		for i in range(1,line.size()):
			if not line[i-1] is Array or not line[i] is Array: continue
			guard_road(Vector2(line[i-1][0],line[i-1][1])*scale,Vector2(line[i][0],line[i][1])*scale,float(row[1])*scale*.5)
	var buildings:Dictionary=view.landscape.data
	if not buildings.is_empty():
		for i in buildings.positions.size():
			if int(buildings.kind[i]) not in [1,2,3]: continue
			var p:Vector2=buildings.positions[i]
			var s:Vector3=buildings.dimensions[i]
			var half:=Vector2(s.x,s.y)*.5
			var r:=half.length()+5.*scale
			if not yard_x(p.x,r): continue
			var yaw:=float(buildings.yaw[i]) if buildings.has("yaw") else 0.
			var id:=barriers.size()
			barriers.append([p,p,0.,half,yaw])
			index(p-Vector2.ONE*r,p+Vector2.ONE*r,id)
	for yard in yard_specs:
		var center:=float(yard[0])
		var start:=float(yard[1])
		var end:=float(yard[2])
		var side:=float(yard[4])
		populate_civilian(center,float(yard[3]),side,start,end,scale)
		for dx:float in [-8.,0.,8.]:
			populate(Vector2(center+dx,start)*scale,Vector2(center+dx,end)*scale,scale,side)
		var previous:=Vector2.ZERO
		var have_previous:=false
		for y in range(ceili(start+12.),floori(end-12.),32):
			var p:=Vector2(center,float(y))*scale
			var across:Vector2=Vector2.RIGHT*23.*view.METRE/SQ
			if clear_span(p-across,p+across,.8*view.METRE/SQ):
				add(Models.Kind.PORTAL,p,Vector2.DOWN,0.)
				if have_previous and p.distance_to(previous)<33.*scale:
					for dx:float in [-8.,0.,8.]:
						add_wire(previous+Vector2.RIGHT*dx*scale,p+Vector2.RIGHT*dx*scale)
				previous=p
				have_previous=true
			else: have_previous=false
	barriers.clear()
	grid.clear()

func populate_civilian(center:float,station_y:float,side:float,start:float,end:float,scale:float):
	place_civil(Models.Kind.PLATFORM,Vector2(center+side*4.,station_y)*scale,Vector2.DOWN,18.,1.6)
	place_civil(Models.Kind.DEPOT,Vector2(center+side*19.,station_y)*scale,Vector2.DOWN,6.3,3.5)
	for y in range(ceili(start+25.),floori(end-25.),54):
		if absf(float(y)-station_y)<32.: continue
		var p:=Vector2(center+side*17.,float(y))*scale
		if place_civil(Models.Kind.LOADING,p,Vector2.DOWN,7.8,2.8):
			if int(y/54)%2==0:
				place_civil(Models.Kind.CARGO,Vector2(center+side*20.,float(y)+10.)*scale,Vector2.DOWN,2.7,1.2)

func dry(p:Vector2) -> bool:
	var m=view.map
	if p.x<0. or p.y<0. or p.x>=m.extent or p.y>=m.extent: return false
	return not m.tiles.is_empty() and int(m.tiles[m.index(p)]) not in [5,6]

func place_civil(kind:int,p:Vector2,dir:Vector2,half_length:float,half_width:float) -> bool:
	var along:Vector2=dir*half_length*view.METRE/SQ
	var across:Vector2=dir.orthogonal()*half_width*view.METRE/SQ
	if not clear_span(p-along,p+along,half_width*view.METRE/SQ): return false
	for q:Vector2 in [p-along-across,p-along+across,p+along-across,p+along+across,p]:
		if not dry(q): return false
		var dh:float=absf(view.floor_map.lift(q)-view.floor_map.lift(p))*UP
		if dh>1.1*view.METRE: return false
	add(kind,p,dir,0.)
	# Reserve the footprint for subsequent facilities.
	var yaw:float=dir.angle()
	var half:Vector2=Vector2(half_length,half_width)*view.METRE/SQ
	var id:=barriers.size()
	barriers.append([p,p,0.,half,yaw])
	index(p-Vector2.ONE*half.length(),p+Vector2.ONE*half.length(),id)
	return true

func yard_x(x:float,r:float) -> bool:
	var scale:float=view.map.world_scale
	for yard in yard_specs:
		if absf(x-float(yard[0])*scale)<24.*scale+r: return true
	return false

func guard_road(a:Vector2,b:Vector2,width:float):
	var pad:Vector2=Vector2.ONE*(width+8.*view.map.world_scale)
	var lo:=a.min(b)-pad
	var hi:=a.max(b)+pad
	if not yard_x((lo.x+hi.x)*.5,(hi.x-lo.x)*.5): return
	var id:=barriers.size()
	barriers.append([a,b,width,Vector2.ZERO,0.])
	index(lo,hi,id)

func index(lo:Vector2,hi:Vector2,id:int):
	var a:=Vector2i((lo/CELL).floor())
	var b:=Vector2i((hi/CELL).floor())
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var k:=Vector2i(x,y)
			if not grid.has(k): grid[k]=[]
			grid[k].append(id)

func clear_point(p:Vector2,r:float) -> bool:
	var key:=Vector2i((p/CELL).floor())
	# Query neighbouring cells for the radius of the proposed object.
	var reach:=ceili(r/CELL)
	for y in range(key.y-reach,key.y+reach+1):
		for x in range(key.x-reach,key.x+reach+1):
			for id:int in grid.get(Vector2i(x,y),[]):
				var b:Array=barriers[id]
				var half:Vector2=b[3]
				if half!=Vector2.ZERO:
					var local:Vector2=(p-Vector2(b[0])).rotated(-float(b[4])).abs()
					if (local-half).maxf(0.).length()<r: return false
				else:
					var q:=Geometry2D.get_closest_point_to_segment(p,b[0],b[1])
					if p.distance_to(q)<float(b[2])+r: return false
	return true

func clear_span(a:Vector2,b:Vector2,r:float) -> bool:
	var steps:=maxi(1,ceili(a.distance_to(b)/1.1))
	for i in range(steps+1):
		if not clear_point(a.lerp(b,float(i)/steps),r+0.55): return false
	return true

func populate(a:Vector2,b:Vector2,scale:float,side:float):
	var dir:Vector2=(b-a).normalized()
	var length:=a.distance_to(b)
	var r:float=1.55*view.METRE/SQ
	var half:float=7.5*view.METRE/SQ
	var inward:Vector2=dir if side>0. else -dir
	var inland:Vector2=b if side>0. else a
	var stop:=inland-inward*2.8*scale
	if clear_span(stop-dir*1.7*scale,stop+dir*1.7*scale,r):
		add(Models.Kind.BUFFER,stop,inward,0.)
	var unit:float=15.1*view.METRE/SQ
	var n:=floori((length-22.*scale)/unit)
	# Vary consist lengths and cargo by track and switching group.
	var cursor:=0
	var group:=0
	while cursor<n:
		var group_seed:=absi(hash(Vector2i(roundi(a.x/scale),group)))
		var count:=mini(6+group_seed%5,n-cursor)
		for k in count:
			var j:=cursor+k
			var p:Vector2=a+dir*(11.*scale+(j+.5)*unit)
			if not clear_span(p-dir*half,p+dir*half,r): continue
			var seed:=absi(hash(Vector2i(j,roundi(a.x))))
			var kind:=Models.Kind.GONDOLA
			if k==(count-1 if side>0. else 0): kind=Models.Kind.SHUNTER
			else:
				match (seed/7)%10:
					0,1: kind=Models.Kind.VAN
					2,3: kind=Models.Kind.TANK
					4: kind=Models.Kind.FLAT
			add(kind,p,inward,0.)
		cursor+=count+2+group_seed%3
		group+=1
	for y in range(ceili(a.y/scale+28.),floori(b.y/scale-20.),96):
		var p:=Vector2(a.x,float(y)*scale)+dir.orthogonal()*2.1*scale
		if clear_point(p,.8*scale): add(Models.Kind.SIGNAL,p,-dir,0.)

func add(kind:int,p:Vector2,dir:Vector2,_unused:float):
	var h:float=view.floor_map.lift(p)*UP
	var tilt:=0.
	if kind in [Models.Kind.GONDOLA,Models.Kind.VAN,Models.Kind.TANK,Models.Kind.FLAT,Models.Kind.SHUNTER]:
		var delta:Vector2=dir*6.*view.METRE/SQ
		var h0:float=view.floor_map.lift(p-delta)*UP
		var h1:float=view.floor_map.lift(p+delta)*UP
		tilt=atan2(h1-h0,12.*view.METRE)
		if absf(tilt)>.06: return
		h=(h0+h1)*.5+.06*view.METRE
	var basis:Basis=Basis(Vector3.UP,-dir.angle())*Basis(Vector3.BACK,tilt)*view.METRE
	var t:=Transform3D(basis,Vector3(p.x*SQ,h,p.y*SQ))
	record(kind,t,p,h)

func add_wire(a:Vector2,b:Vector2):
	var p:Vector2=(a+b)*.5
	var h0:float=view.floor_map.lift(a)*UP
	var h1:float=view.floor_map.lift(b)*UP
	var d:=b-a
	var tilt:=atan2(h1-h0,d.length()*SQ)
	var basis:=Basis(Vector3.UP,-d.angle())*Basis(Vector3.BACK,tilt)*Basis.from_scale(Vector3(d.length()*SQ,view.METRE,view.METRE))
	var h:=(h0+h1)*.5
	record(Models.Kind.WIRE,Transform3D(basis,Vector3(p.x*SQ,h,p.y*SQ)),p,h)

func record(kind:int,t:Transform3D,p:Vector2,h:float):
	placed[kind]=int(placed.get(kind,0))+1
	var projected:Vector2=view.flat(p)-Vector2(0.,h/UP)
	var key:=Vector2i((projected/SCREEN).floor())
	var i:=records.size()
	records.append([kind,t])
	if not bins.has(key): bins[key]=[]
	bins[key].append(i)
	var cell:=Rect2i(key,Vector2i.ONE)
	bounds=cell if not bounds.has_area() else bounds.merge(cell)

# Overview keeps rolling-stock colors and large yard buildings.
static func overview(kind:int) -> String:
	var key:="goods_overview_%d"%kind
	if Geometry.models.has(key): return key
	var m:=Models.Paint.new()
	match kind:
		Models.Kind.GONDOLA: m.box(0.,0.,.6,13.6,2.8,2.8,Models.RUST)
		Models.Kind.VAN: m.box(0.,0.,.6,13.6,2.8,3.8,Models.OCHRE)
		Models.Kind.TANK: m.box(0.,0.,.6,13.6,2.6,3.3,Models.CONCRETE)
		Models.Kind.FLAT: m.box(0.,0.,.6,13.6,2.8,1.2,Models.STEEL)
		Models.Kind.SHUNTER: m.box(0.,0.,.6,13.6,2.8,3.8,Models.GREEN)
		Models.Kind.PLATFORM: m.box(0.,0.,-.1,36.,3.2,1.2,Models.CONCRETE)
		Models.Kind.DEPOT: m.box(0.,0.,-.1,12.6,7.,4.5,Models.OCHRE)
		Models.Kind.LOADING: m.box(0.,0.,-.1,15.6,5.6,2.7,Models.CONCRETE)
	return m.publish(key)

func update(rect:Rect2,zoom:float):
	if records.is_empty(): return
	var lo:=Vector2i(((rect.position-Vector2(32.,32.))/SCREEN).floor())
	var hi:=Vector2i(((rect.end+Vector2(32.,32.))/SCREEN).ceil())
	var area:=bounds if zoom<.5 else Rect2i(lo,hi-lo).intersection(bounds)
	var z:float=zoom*view.map.world_scale
	var target:=2 if z>4.1 else (1 if z>1.16 else 0)
	if area==last and target==level: return
	last=area
	level=target
	geometry.begin()
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			for id:int in bins.get(Vector2i(x,y),[]):
				var rec:Array=records[id]
				var kind:int=rec[0]
				if target==0 and kind in [Models.Kind.WIRE,Models.Kind.PORTAL,Models.Kind.SIGNAL,Models.Kind.BUFFER,Models.Kind.CARGO]: continue
				if target==1 and kind==Models.Kind.WIRE: continue
				var key:=overview(kind) if target==0 else Models.ensure(kind,target==2)
				geometry.add(key,rec[1],Color(fposmod(id*.75487766,.999),0.,1.,0.))
	geometry.finish()
	triangles=geometry.triangles
	groups=geometry.groups
