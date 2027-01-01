extends RefCounted
## Residential play areas and shared services, located on the painted ground.
const Geometry=preload("res://view/volume/geometry.gd")
const Playsets=preload("res://view/volume/playsets.gd")
const SQ:=1.41421356237
const UP:=1.15470053838
const CELL:=24.
const BUCKET:=40.
const RADII:=[2.15,2.45,1.85,1.78,1.15,.34,.82,2.1]
var field
var geometry:Geometry
var triangles:=0
var groups:=0
var obstacles:Dictionary={}
var reserved:Dictionary={}
var bins:Dictionary={}
var records:Array=[]
var bounds:=Rect2i()
var last:=Rect2i()
var level:=-1
var soil:=PackedByteArray()
var soil_size:=Vector2i.ZERO
var chart:=PackedByteArray()
var chart_side:=0
var batches:Dictionary={}
var mat:ShaderMaterial

func _init(root:Node3D,view,structures:ShaderMaterial):
	field=view
	mat=structures
	geometry=Geometry.new(root,structures)
	if not field.landscape.data.get("city_blocks",false): return
	prepare()
	if soil.is_empty(): return
	var data:Dictionary=field.landscape.data
	var positions:PackedVector2Array=data.positions
	var dims:PackedVector3Array=data.dimensions
	for i in positions.size():
		if data.kind[i] not in [0,1,3]: continue
		var p:=positions[i]
		var s:=dims[i]
		var yaw:=float(data.yaw[i]) if data.has("yaw") else 0.
		var half:=Vector2(s.x,s.y)*.5
		var reach:=Vector2.ONE*(half.length()+5.)
		var lo:=Vector2i(((p-reach)/CELL).floor())
		var hi:=Vector2i(((p+reach)/CELL).floor())
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var cell:=Vector2i(x,y)
				if not obstacles.has(cell): obstacles[cell]=[]
				obstacles[cell].append([p,half,yaw])
	# One shared play area per selected residential block. Nearby buildings
	# compete for the same ground through the reservation grid.
	for i in positions.size():
		if data.kind[i]!=1 or data.style[i] not in [9,10]: continue
		var seed_value:=hash(Vector2i(i,73))
		if posmod(seed_value,3)==0: continue
		var p:=positions[i]
		var s:=dims[i]
		var yaw:=float(data.yaw[i]) if data.has("yaw") else 0.
		var axis:=Vector2.from_angle(yaw)
		var half:=Vector2(s.x,s.y)*.5
		if half.y>half.x:
			axis=axis.orthogonal()
			half=Vector2(half.y,half.x)
		var cross:=axis.orthogonal()
		var side:=1. if (seed_value&1)==0 else -1.
		# Probe along the long facade and move outward to find a lawn.
		var found:=false
		for distance:float in [8.,13.,19.,27.,36.]:
			if found: break
			for offset:float in [0.,-.30,.30,-.55,.55]:
				var q:=p+axis*(half.x*offset)+cross*side*(half.y+distance)
				if not suitable(q,3.1,true): continue
				var dir:=axis*side
				var made:=0
				# The equipment is arranged in a loose arc, with benches
				# facing the play space and a litter bin at the edge.
				for spec:Array in [[0,Vector2(-3.4,0.)],[1,Vector2(3.2,1.8)],[3,Vector2(2.3,-3.2)],[2,Vector2(-2.2,-4.2)],[4,Vector2(-3.4,3.8)],[5,Vector2(-5.1,3.8)]]:
					var local:Vector2=spec[1]
					var at:Vector2=q+(dir*local.x+dir.orthogonal()*local.y)*field.METRE/SQ
					var facing:Vector2=-dir if int(spec[0])==4 else dir
					if place(int(spec[0]),at,facing,true): made+=1
				if made>=2:
					found=true
					break
		# Utility cabinets and drying frames sit separately from play areas.
		if (seed_value&3)!=0:
			var service:=p-cross*side*(half.y+5.5)+axis*half.x*.42
			place(6,service,axis,false)
			place(7,service+axis*3.8,axis,true)
			place(4,service-axis*2.5,axis,false)
	obstacles.clear()
	reserved.clear()
	soil=PackedByteArray()
	chart=PackedByteArray()

func prepare():
	var art=field.ground_art
	chart_side=art.side
	chart=art.urban_chart
	soil=art.urban_cover
	if art.cover: soil_size=art.cover.get_size()

func suitable(p:Vector2,r:float,lawn:bool) -> bool:
	if p.x<r or p.y<r or p.x>field.map.extent-r or p.y>field.map.extent-r: return false
	var key:=Vector2i((p/CELL).floor())
	for item:Array in obstacles.get(key,[]):
		var d:Vector2=(p-item[0]).rotated(-float(item[2])).abs()
		var h:Vector2=item[1]
		if Vector2(maxf(0.,d.x-h.x),maxf(0.,d.y-h.y)).length()<r: return false
	var rk:=Vector2i((p/8.).floor())
	for y in range(rk.y-1,rk.y+2):
		for x in range(rk.x-1,rk.x+2):
			for item:Array in reserved.get(Vector2i(x,y),[]):
				if p.distance_to(item[0])<r+float(item[1]): return false
	# Sample the perimeter as well as the center, including painted roads.
	for n in 9:
		var q:=p
		if n>0: q+=Vector2.from_angle(TAU*(n-1)/8.)*r
		if q.x<0. or q.y<0. or q.x>=field.map.extent or q.y>=field.map.extent: return false
		var tile:int=field.map.ground_type[field.map.index(q)]
		if tile in [1,4,5,6]: return false
		if lawn:
			var uv:Vector2=(q/float(field.map.extent)).clampf(0.,.999999)
			var xy:=Vector2i(uv*Vector2(soil_size))
			var k:=(xy.x+xy.y*soil_size.x)*2
			if k+1>=soil.size() or soil[k]!=130: return false
		if chart.is_empty() or chart_side<=0: continue
		var raw:Vector2=q/field.map.world_scale
		var cell:=Vector2i((raw/8.).floor()).clampi(0,chart_side-1)
		var idx:=(cell.x+cell.y*chart_side)*16
		if idx+15>=chart.size(): return false
		var first:=int(chart.decode_float(idx))
		var count:=mini(32,int(chart.decode_float(idx+4)))
		if int(chart.decode_float(idx+12))>0: return false
		for j in count:
			var at:=(first+j*2)*16
			if at<0 or at+27>=chart.size(): continue
			var a:=Vector2(chart.decode_float(at),chart.decode_float(at+4))
			var b:=Vector2(chart.decode_float(at+8),chart.decode_float(at+12))
			var typ:=chart.decode_float(at+16)
			var width:=chart.decode_float(at+28)
			var close:=Geometry2D.get_closest_point_to_segment(raw,a,b)
			if raw.distance_to(close)<(width if width>0. else (1.60 if typ==3. else 1.85+typ*.935))+.3: return false
	return true

func place(kind:int,p:Vector2,dir:Vector2,lawn:bool) -> bool:
	var radius:float=RADII[kind]*field.METRE/SQ
	if not suitable(p,radius,lawn): return false
	var h:float=field.map.lift(p)*UP-.035
	var basis:Basis=Basis(Vector3.UP,-dir.angle())*field.METRE
	var world:=Transform3D(basis,Vector3(p.x*SQ,h,p.y*SQ))
	var projected:Vector2=field.flat(p)-Vector2(0.,h/UP)
	var bin:=Vector2i((projected/BUCKET).floor())
	if not bins.has(bin): bins[bin]=[]
	bins[bin].append(records.size())
	records.append([kind,world])
	var cell:=Vector2i((p/8.).floor())
	if not reserved.has(cell): reserved[cell]=[]
	reserved[cell].append([p,radius])
	var area:=Rect2i(bin,Vector2i.ONE)
	bounds=area if not bounds.has_area() else bounds.merge(area)
	return true

func update(rect:Rect2,zoom:float):
	if records.is_empty(): return
	var lo:=Vector2i(((rect.position-Vector2(12.,12.))/BUCKET).floor())
	var hi:=Vector2i(((rect.end+Vector2(12.,16.))/BUCKET).ceil())
	var area:=Rect2i(lo,hi-lo).intersection(bounds)
	var z:float=zoom*field.map.world_scale
	var target:=2 if z>2.35 else (1 if z>1.22 else 0)
	if target==0: area=Rect2i()
	if area==last and target==level: return
	last=area
	level=target
	geometry.begin()
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			for id:int in bins.get(Vector2i(x,y),[]):
				var rec:Array=records[id]
				var kind:int=rec[0]
				if target==1 and kind>=4: continue
				if not geometry.batches.has(kind):
					var mesh:=Playsets.new().make_court(kind)
					var idx:PackedInt32Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
					var batch:=Geometry.Batch.new(geometry.root,mat,mesh,idx.size()/3)
					batch.node.name="Courtyard%d"%kind
					geometry.batches[kind]=batch
				if geometry.clearings and not geometry.clearings.empty and geometry.clearings.intersects(rec[1],geometry.batches[kind].table.mesh.get_aabb()): continue
				geometry.batches[kind].add(rec[1],Color(fposmod(id*.75487766,.999),0.,1.,0.))
	geometry.finish()
	triangles=geometry.triangles
	groups=geometry.groups
