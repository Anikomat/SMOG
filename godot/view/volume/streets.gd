extends RefCounted
## Roadside models share the scenery shader and its depth and fog passes.
const Furniture=preload("res://view/volume/street_furniture.gd")
const Lod=preload("res://view/volume/street_lod.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const SQ=1.41421356237
const UP=1.15470053838
const ROAD_CELL=32.
const VIEW_CELL=64.
# Crossings extend along each approach beyond the edge of the joining road.
# Include the footprint of roadside objects when reserving this pavement.
const CROSSING_CLEARANCE=3.1
const Clearings=preload("res://view/volume/clearings.gd")
var clearings:Clearings
const MODEL_COUNT=68
const MAX_LIGHTS=10
var field
var root:Node3D
var mat:ShaderMaterial
var road_bins:Dictionary={}
var obstacles:Dictionary={}
var bins:Dictionary={}
var segments:Array=[]
var entries:Array=[]
var batches:Dictionary={}
var meshes:Array[Mesh]=[]
var lights:Array[OmniLight3D]=[]
var triangles=0
var groups=0
var count=0
var road_count=0
var junction_count=0
var model_counts=PackedInt32Array()
var last_area=Rect2i()
var close_details:=false
var detail_level:=-1
var lod_meshes:Dictionary={}
var last_rect=Rect2()
var last_zoom=0.
var sky_state=Vector4.ZERO
var enhanced=false
var light_revision=false

func _init(stage:Node3D,view,structures:ShaderMaterial,ground:Dictionary):
	root=stage
	field=view
	mat=structures
	model_counts.resize(MODEL_COUNT)
	if not field.map or field.map.source_extent!=4000: return
	var roads=ground.get("streets",[])
	if not roads is Array or roads.is_empty(): return
	build_obstacles()
	# On the far sidewalk of a T there is no side-road segment to test
	# against. Reserve the actual walk exits at both ends instead.
	var scale:float=field.map.world_scale
	for line in ground.get("walks",[]):
		if not line is Array or line.size()!=5: continue
		var dir:=Vector2(line[2],line[3])
		for side:float in [-1.,1.]:
			var p:Vector2=(Vector2(line[0],line[1])+dir.orthogonal()*side*(float(line[4])+1.8))*scale
			var half:=Vector2(1.24,2.1)*scale
			var pad:=Vector2.ONE*(half.length()+2.)
			bin_segment(obstacles,p-pad,p+pad,entries.size())
			entries.append({"p":p,"half":half,"angle":dir.angle(),"obstacle":true})
	for row in roads:
		if not row is Array or row.size()!=2 or not row[0] is Array: continue
		var width=float(row[1])*field.map.world_scale
		if width<2. or width>50.: continue
		var line:Array=row[0]
		var rid=road_count
		road_count+=1
		var chain:=0.
		for i in range(1,line.size()):
			var a=Vector2(float(line[i-1][0]),float(line[i-1][1]))*field.map.world_scale
			var b=Vector2(float(line[i][0]),float(line[i][1]))*field.map.world_scale
			if a.distance_squared_to(b)<.01: continue
			var id=segments.size()
			segments.append({"a":a,"b":b,"width":width,"road":rid,"chain":chain})
			chain+=a.distance_to(b)
			var pad=Vector2.ONE*(width*.5+6.5)
			bin_segment(road_bins,a.min(b)-pad,a.max(b)+pad,id)
	if segments.is_empty(): return
	build_junctions()
	build_kerbs()
	for placement in ground.get("retail",[]):
		if not placement is Array or placement.size()!=5: continue
		var kind:=int(placement[2])
		if kind<0 or kind>MODEL_COUNT-11: continue
		var model:=kind+10 if kind>=10 else kind if kind>=6 else (10+posmod(int(placement[3]),5) if kind==0 else 14+kind)
		var location:=Vector2(placement[0],placement[1])*float(field.map.world_scale)
		add_model(location,Vector2.DOWN.rotated(float(placement[4])),model)
	plant_walks()
	obstacles.clear()
	road_bins.clear()
	# Drop the temporary building/trunk records. Street bins only index
	# actual street models after this point.
	var start:=0
	while start<entries.size() and entries[start].has("obstacle"): start+=1
	if start:
		entries=entries.slice(start)
		for cell in bins:
			var ids:Array=bins[cell]
			for i in ids.size(): ids[i]-=start
	for kind in MODEL_COUNT:
		meshes.append(Furniture.new().make(kind))
	for i in MAX_LIGHTS:
		var lamp=OmniLight3D.new()
		lamp.name="StreetLight%d"%i
		lamp.visible=false
		lamp.omni_range=17.*field.METRE
		lamp.omni_attenuation=.78
		lamp.light_color=Color("ffbf78")
		lamp.shadow_enabled=false
		root.add_child(lamp)
		lights.append(lamp)

func bin_segment(table:Dictionary,lo:Vector2,hi:Vector2,id:int):
	var a=Vector2i((lo/ROAD_CELL).floor())
	var b=Vector2i((hi/ROAD_CELL).floor())
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var k=Vector2i(x,y)
			if not table.has(k): table[k]=[]
			table[k].append(id)

func build_obstacles():
	var data:Dictionary=field.landscape.data
	if data.is_empty(): return
	var positions=data.get("positions",PackedVector2Array())
	var dims=data.get("dimensions",PackedVector3Array())
	var kinds=data.get("kind",PackedByteArray())
	for i in positions.size():
		# Ignore bridges and service objects, retain trunks and buildings.
		if kinds[i] not in [0,1,3]: continue
		var p:Vector2=positions[i]
		var s:Vector3=dims[i]
		var angle:float=data.yaw[i] if data.has("yaw") else 0.
		var id=entries.size()
		entries.append({"p":p,"half":Vector2(s.x,s.y)*.5,"angle":angle,"obstacle":true})
		var radius=Vector2(s.x,s.y).length()*.5+2.
		bin_segment(obstacles,p-Vector2.ONE*radius,p+Vector2.ONE*radius,id)

func free_ground(p:Vector2,r:float) -> bool:
	if p.x<r or p.y<r or p.x>field.extent-r or p.y>field.extent-r: return false
	var cell=field.map.index(p)
	if field.map.tiles[cell] in [4,5,6]: return false
	var key=Vector2i((p/ROAD_CELL).floor())
	if not obstacles.has(key): return true
	for id:int in obstacles[key]:
		var o:Dictionary=entries[id]
		var d:Vector2=(p-o.p).rotated(-float(o.angle)).abs()
		var closest=Vector2(maxf(0.,d.x-o.half.x),maxf(0.,d.y-o.half.y))
		if closest.length_squared()<r*r: return false
	return true

func near_road(p:Vector2,ignore:int,extra:float) -> bool:
	var key=Vector2i((p/ROAD_CELL).floor())
	if not road_bins.has(key): return false
	for id:int in road_bins[key]:
		var s:Dictionary=segments[id]
		if s.road==ignore: continue
		var q=Geometry2D.get_closest_point_to_segment(p,s.a,s.b)
		if p.distance_squared_to(q)<pow(float(s.width)*.5+extra,2.): return true
	return false

func add_model(p:Vector2,forward:Vector2,kind:int,phase:=0.):
	var h:float=field.floor_map.lift(p)
	var origin=Vector3(p.x*SQ,h*UP-.045,p.y*SQ)
	var basis=Basis(Vector3.UP,atan2(forward.x,forward.y))*field.METRE
	var item={"p":p,"world":Transform3D(basis,origin),"kind":kind,"phase":phase}
	var id=entries.size()
	entries.append(item)
	model_counts[kind]+=1
	var projected:Vector2=field.project(p)
	var key=Vector2i((projected/VIEW_CELL).floor())
	if not bins.has(key): bins[key]=[]
	bins[key].append(id)

func build_junctions():
	var seen:Dictionary={}
	for i in segments.size():
		var a:Dictionary=segments[i]
		var lo=Vector2i((a.a.min(a.b)/ROAD_CELL).floor())
		var hi=Vector2i((a.a.max(a.b)/ROAD_CELL).floor())
		var tested:Dictionary={}
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var key=Vector2i(x,y)
				if not road_bins.has(key): continue
				for j:int in road_bins[key]:
					if j<=i or tested.has(j): continue
					tested[j]=true
					var b:Dictionary=segments[j]
					if a.road==b.road or minf(a.width,b.width)<7.*field.map.world_scale: continue
					var da:Vector2=(a.b-a.a).normalized()
					var db:Vector2=(b.b-b.a).normalized()
					if absf(da.cross(db))<.42: continue
					var hit=Geometry2D.segment_intersects_segment(a.a,a.b,b.a,b.b)
					if hit==null: continue
					var p:Vector2=hit
					var cell=Vector2i((p/4.).round())
					if seen.has(cell): continue
					seen[cell]=true
					junction_count+=1
					for spec in [[da,a.road,b.width],[db,b.road,a.width]]:
						var dir:Vector2=spec[0]
						for sign_dir:float in [-1.,1.]:
							var travel=dir*sign_dir
							var approach:Dictionary=a if spec[1]==a.road else b
							# A T junction has three incoming lanes, not four.
							if maxf((p-approach.a).dot(travel),(p-approach.b).dot(travel))<1.: continue
							var right=Vector2(-travel.y,travel.x)
							var at=p-travel*(float(spec[2])*.5+4.95*field.map.world_scale)+right*(float(a.width if spec[1]==a.road else b.width)*.5+1.0)
							if free_ground(at,.6) and not near_road(at,spec[1],CROSSING_CLEARANCE+.6):
								var phase:float=posmod(hash(cell),54)+(27. if spec[1]!=a.road else 0.)
								var span:float=approach.width/field.map.world_scale
								add_model(at,-travel,4 if span>=19. else (3 if span>=11. else 2),phase)
								var sign_at=at-travel*1.8
								if free_ground(sign_at,.5) and not near_road(sign_at,spec[1],CROSSING_CLEARANCE+.5): add_model(sign_at,-travel,5)

func plant_walks():
	# Match city_walk's planted bays across bends. Reserve the shop terraces,
	# bus stops and signal approaches before planting along the inner streets.
	var occupied:={}
	for i in entries.size():
		var item:Dictionary=entries[i]
		if item.has("obstacle"): continue
		var pad:=Vector2.ONE*(3.7 if item.kind in [6,8,9] else 2.2)
		bin_segment(occupied,item.p-pad,item.p+pad,i)
	var scale:float=field.map.world_scale
	for s:Dictionary in segments:
		if s.width<6.9*scale: continue
		var d:Vector2=s.a.direction_to(s.b)
		var perp:=Vector2(-d.y,d.x)
		var length:float=s.a.distance_to(s.b)
		var step:=11.2*scale
		var t:=fposmod(4.*scale-s.chain,step)
		while t<length:
			var center:Vector2=s.a+d*t
			t+=step
			if center.distance_squared_to(Vector2(2000,2000)*scale)>pow(830.*scale,2): continue
			for side:float in [-1.,1.]:
				var p:Vector2=center+perp*side*(s.width*.5+1.03*scale)
				if near_road(p,s.road,maxf(3.*scale,CROSSING_CLEARANCE+1.65)) or not free_ground(p,1.65): continue
				var ok:=true
				for id:int in occupied.get(Vector2i((p/ROAD_CELL).floor()),[]):
					var other:Dictionary=entries[id]
					if p.distance_squared_to(other.p)<(13.6 if other.kind in [6,8,9] else 4.84):
						ok=false
						break
				if not ok: continue
				add_model(p,-perp*side,22)
				bin_segment(occupied,p-Vector2.ONE*2.2,p+Vector2.ONE*2.2,entries.size()-1)

func build_kerbs():
	for s:Dictionary in segments:
		var a:Vector2=s.a
		var b:Vector2=s.b
		var length=a.distance_to(b)
		var d=(b-a)/length
		var perp=Vector2(-d.y,d.x)
		var width:float=s.width
		var scale:float=field.map.world_scale
		var interval:float=(12. if width>=12.*scale else 16.)*scale
		var start=fposmod(float(hash(Vector2i((a*2.).round()))),1000.)/1000.*interval
		var t=start
		var n=0
		while t<length:
			var side=1. if n%2==0 else -1.
			var p=a+d*t+perp*side*(width*.5+1.05*scale)
			if not near_road(p,s.road,CROSSING_CLEARANCE+.6) and free_ground(p,.38):
				add_model(p,-perp*side,1 if width>18.*scale and n%4==0 else 0)
			# Shelters occupy the same pavement, with room behind the kerb.
			if width>=9.*scale and n%7==3:
				var q=a+d*t-perp*side*(width*.5+1.35*scale)
				if not near_road(q,s.road,maxf(1.4*scale,CROSSING_CLEARANCE+1.9)) and free_ground(q,1.9):
					add_model(q,perp*side,6)
					# Keep the boarding area clear. Place vendors farther
					# along the pavement on selected stretches of road.
					var roll:=posmod(hash(Vector2i(q.round())),7)
					var stall:Vector2=q+d*4.5-perp*side*.5
					if roll<2 and t+6.<length and not near_road(stall,s.road,CROSSING_CLEARANCE+1.8) and free_ground(stall,1.8):
						add_model(stall,perp*side,8+roll)
			elif n%5==2 and width<12.*scale:
				var seat:Vector2=a+d*t-perp*side*(width*.5+1.7*scale)
				if not near_road(seat,s.road,CROSSING_CLEARANCE+1.1) and free_ground(seat,1.1):
					add_model(seat,perp*side,7)
			t+=interval
			n+=1

func update(rect:Rect2,zoom:float):
	if last_rect.get_center().distance_squared_to(rect.get_center())>16. or absf(last_zoom-zoom)>.1: light_revision=true
	last_rect=rect
	last_zoom=zoom
	var lo=Vector2i(((rect.position-Vector2(8.,12.))/VIEW_CELL).floor())
	var hi=Vector2i(((rect.end+Vector2(8.,8.))/VIEW_CELL).ceil())
	var area=Rect2i(lo,hi-lo)
	var show=zoom*field.map.world_scale>=1.65
	if not show: area=Rect2i()
	var close_now:bool=zoom>=4.
	# The map uses an orthographic view. Zoom therefore determines the
	# projected size of every fitting, independent of camera position.
	var level:=2 if close_now else (1 if zoom*field.map.world_scale>=2.35 else 0)
	if area==last_area and level==detail_level:
		light(sky_state,enhanced)
		return
	close_details=close_now
	detail_level=level
	last_area=area
	for batch:Geometry.Batch in batches.values(): batch.count=0
	count=0
	if show:
		for y in range(area.position.y,area.end.y):
			for x in range(area.position.x,area.end.x):
				var cell=Vector2i(x,y)
				if not bins.has(cell): continue
				for id:int in bins[cell]:
					var item:Dictionary=entries[id]
					var k:int=item.kind
					if k>=34 and k<58 and not close_details and k not in [38,40,46,52,56]: continue
					if clearings and not clearings.empty and clearings.intersects(item.world,meshes[k].get_aabb()): continue
					var batch_key:int=k+level*MODEL_COUNT
					if not batches.has(batch_key):
						var mesh:Mesh=meshes[k]
						if level<2:
							if not lod_meshes.has(batch_key):
								lod_meshes[batch_key]=Lod.make(mesh,k,level)
							mesh=lod_meshes[batch_key]
						# Indexed geometry has three indices per triangle.
						var idx:PackedInt32Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
						var batch=Geometry.Batch.new(root,mat,mesh,idx.size()/3)
						batch.node.name="StreetFurniture%dLOD%d"%[k,level]
						batches[batch_key]=batch
					var ink=Color(fposmod(float(id)*.75487766,1.),0.,1.,1. if k in [0,1,40] else 0.)
					if k in [2,3,4]: ink=Color(ink.r,0.,7.,item.phase)
					batches[batch_key].add(item.world,ink)
					count+=1
	triangles=0
	groups=0
	for batch:Geometry.Batch in batches.values():
		batch.flush()
		if batch.count:
			groups+=1
			triangles+=batch.count*batch.faces
	light_revision=true
	light(sky_state,enhanced)

func light(sky:Vector4,full:bool):
	if sky==sky_state and full==enhanced and not light_revision: return
	sky_state=sky
	enhanced=full
	light_revision=false
	var strength:float=(1.-sky.z)*smoothstep(4.,8.,last_zoom) if full else 0.
	var nearest:Array[Vector2]=[]
	if strength>.01 and last_area.has_area():
		for y in range(last_area.position.y,last_area.end.y):
			for x in range(last_area.position.x,last_area.end.x):
				var cell=Vector2i(x,y)
				if not bins.has(cell): continue
				for id:int in bins[cell]:
					var item:Dictionary=entries[id]
					if item.kind not in [0,1,40]: continue
					if clearings and not clearings.empty and clearings.intersects(item.world,meshes[item.kind].get_aabb()): continue
					var p:Vector2=field.project(item.p)
					if last_rect.grow(8.).has_point(p):
						nearest.append(Vector2(p.distance_squared_to(last_rect.get_center()),id))
		nearest.sort()
	for i in lights.size():
		var lamp=lights[i]
		lamp.visible=i<nearest.size()
		if lamp.visible:
			var item:Dictionary=entries[int(nearest[i].y)]
			var lantern:bool=item.kind==40
			lamp.position=item.world*(Vector3(0,3.94,.32) if lantern else Vector3(0,8.3,1.8))
			lamp.omni_range=(10. if lantern else 17.)*field.METRE
			lamp.light_energy=strength*(3.6 if lantern else 8.)
