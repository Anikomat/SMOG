extends RefCounted

const Compute=preload("res://sim/compute.gd")
var native:=Compute.enabled
const CELL := 8
# One source coordinate is 2.5 metres. Use the same 2 m world grid for
# terrain, navigation, capture, weapon ranges and the physical ruler.
const FIELD_SCALE:=1.25
var pitch:=float(CELL)
var source_extent:=1600
var world_scale:=1.

static func expand(data:Dictionary):
	if data.has("source_extent"): return
	var source:=int(data.get("extent",1600))
	data.source_extent=source
	data.extent=roundi(source*FIELD_SCALE)
	if not data.has("bases"): data.bases=[[source*.105,source*.5],[source*.895,source*.5]]
	for key in ["points","bases","entries","sourceStarts"]:
		if not data.has(key): continue
		var positions:Array=data[key].duplicate(true)
		data[key]=positions
		for group in (positions if key=="entries" else [positions]):
			for p in group:
				if p is Array and p.size()>=2:
					p[0]*=FIELD_SCALE
					p[1]*=FIELD_SCALE
var width := 200
var extent := 1600
var tiles: PackedByteArray
var heights: PackedInt32Array
var ray_height:=0.
const Crater=preload("res://sim/crater.gd")
var craters:=PackedVector4Array()
var crater_pairs:={}
var deformation:Crater
var relief:={}
var surface: Image
var surface_data:=PackedByteArray()
const Hex = preload("res://sim/hex_grid.gd")
var hex: Hex
var land := AStar2D.new()
var amphibious := AStar2D.new()
const ROUTES_PER_STEP:=24
const LONG_ROUTE_SQ:=150.*150.
var budget := 0
var searches := 0
var corridors := {}
# Mirror the 1024-entry gameplay FIFO by origin. Once a step can no
# longer queue searches, only these endpoints can yield cached paths.
var corridor_ends:={}
# Precise points only. Nearby coordinates can lie on opposite sides of
# the same wall. The simulation owns these tables, never a search worker.
const POINT_LIMIT:=8192
var _landings:=[{},{},{},{}]
var _anchors:=[{},{}]
var _landing_revision:=-1
var _landing_layout:Structures
var landing_hits:=0
var anchor_hits:=0
# Actual cache misses beyond this step's budget. Keep even the nearby
# keys in order, since they too may spend next step's allowance.
var deferred_corridors:={}
const Routes=preload("res://sim/route_graph.gd")
var dry_graph:Routes
var swim_graph:Routes

# Only the simulation needs search copies. Tiny test grids and the display
# terrain use AStar2D directly, without the extra storage.
func prepare_corridors():
	var count:=hex.rows*hex.width
	if not native or count<256 or count>1500000: return
	dry_graph=Routes.new(land,count)
	swim_graph=Routes.new(amphibious,count)

# Summed area of sight-blocking tiles on the immutable battle raster.
# Authored test grids may be edited at runtime and stay on the ray path.
var blockers:=PackedInt32Array()
# Runtime changes are local to the simulation. Original soil and elevation
# never change. Mutable buffers are separate from the display's snapshots.
var ground_type:=PackedByteArray()
var shelter:=PackedFloat32Array()
var debris:=PackedFloat32Array()
var obscurity:=PackedByteArray()
var smoke:=PackedByteArray()
# Prefix counts over 4x4 raster blocks. Distant clouds must not turn the
# entire rectangle between them into an expensive line-of-sight test.
const SMOKE_SHIFT:=2
var smoke_stride:=0
var smoke_area:=PackedInt32Array()
var atomic_visibility:=1.
var visibility:=1.
var routing_epoch:=0
const Structures=preload("res://sim/structures.gd")
var structures:=Structures.new()
var steep:=PackedByteArray()
var has_relief:=false
var relief_area:=PackedInt32Array()
var planes:=PackedVector4Array()

# Read the same integer source under headless and GPU play.
func altitude(p:Vector2) -> float:
	if not has_relief: return heights[index(p)]*3.
	var q:Vector2=(p/pitch-Vector2.ONE*.5).clampf(0,width-1)
	var x:=int(q.x)
	var y:=int(q.y)
	var coeff:=planes[x+y*width]
	return coeff.x+(q.x-x)*(coeff.y+coeff.w*(q.y-y))+coeff.z*(q.y-y)

func excavate(record:Vector4) -> Dictionary:
	# Frames in flight and the UI still reference the old arrays. Replace
	# the height field atomically and never edit the baked map or another game.
	craters=craters.duplicate()
	craters.append(record)
	heights=heights.duplicate()
	var p:=Vector2(record.x,record.y)
	var reach:=Vector2.ONE*record.z*Crater.EDGE
	var lo:=cell(p-reach)
	var hi:=cell(p+reach)
	var changed:={}
	var peak:=maxi(10,roundi(ray_height/world_scale)-35)
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var k:=x+y*width
			var sample_at:=(Vector2(x,y)+Vector2.ONE*.5)*pitch
			var f:=p.distance_to(sample_at)/record.z
			if f>=Crater.EDGE: continue
			var old:Vector2=crater_pairs.get(k,Vector2.INF)
			if f>=old.y: continue
			var pair:=Crater.include_ratio(old,f)
			crater_pairs[k]=pair
			var offset:=roundi(Crater.lift(pair.x))+roundi(Crater.lift(pair.y))-roundi(Crater.lift(old.x))-roundi(Crater.lift(old.y))
			if offset==0: continue
			heights[k]+=offset
			peak=maxi(peak,heights[k])
			changed[k]=true
	# If the former highest sample disappeared the peak can only have
	# fallen by the depth of this crater. Keep the original 45-unit floor.
	while peak>10 and not heights.has(peak): peak-=1
	ray_height=peak*world_scale+35.*world_scale
	patch_slopes(lo,hi)
	if surface: sync_deformation(craters)
	relief={"heights":heights,"planes":planes,"steep":steep,"area":relief_area,
		"ray_height":ray_height,"has_relief":has_relief}
	return changed

func patch_slopes(lo:Vector2i,hi:Vector2i):
	# A changed sample touches the four bilinear planes sharing it and
	# the collision edges of its direct neighbours. Keep old frames intact.
	steep=steep.duplicate()
	planes=planes.duplicate()
	var first:=(lo-Vector2i.ONE).max(Vector2i.ZERO)
	var last:=(hi+Vector2i.ONE).mini(width-1)
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var k:=x+y*width
			var nx:=k+1 if x<width-1 else k
			var dy:=width if y<width-1 else 0
			planes[k]=Vector4(heights[k],heights[nx]-heights[k],heights[k+dy]-heights[k],heights[nx+dy]-heights[k+dy]-heights[nx]+heights[k])*3.
			steep[k]=0
			if tiles[k] in [5,6]: continue
			if x>0 and cliff(k,k-1): steep[k]|=1
			if x<width-1 and cliff(k,k+1): steep[k]|=2
			if y>0 and cliff(k,k-width): steep[k]|=4
			if y<width-1 and cliff(k,k+width): steep[k]|=8
	patch_relief_area(lo,last)

func cliff(k:int,other:int) -> bool:
	return tiles[other] not in [5,6] and absi(heights[k]-heights[other])>=9

func patch_relief_area(lo:Vector2i,last:Vector2i):
	# The relief prefix table counts changes to the left or above. Only
	# this rectangle has new samples. Past its right/bottom edge, each
	# row/column keeps the same prefix correction through the map boundary.
	relief_area=relief_area.duplicate()
	var stride:=width+1
	var delta:=PackedInt32Array()
	delta.resize(last.x-lo.x+1)
	for y in range(lo.y,width):
		var start:=(y+1)*stride+lo.x+1
		for i in delta.size():
			var j:=start+i
			if y<=last.y:
				var k:=y*width+lo.x+i
				var edge:=(lo.x+i>0 and heights[k]!=heights[k-1]) or (y>0 and heights[k]!=heights[k-width])
				var value:=relief_area[j-1]+relief_area[j-stride]-relief_area[j-stride-1]+int(edge)
				delta[i]=value-relief_area[j]
			relief_area[j]+=delta[i]
		var tail:=delta[-1]
		if tail!=0:
			for j in range(start+delta.size(),(y+2)*stride):
				relief_area[j]+=tail
	has_relief=relief_area[-1]>0

func sync_deformation(events:PackedVector4Array):
	if events.is_empty():
		deformation=null
		return
	if not deformation: deformation=Crater.new(extent)
	deformation.sync(events)

func show_relief(events:PackedVector4Array,shape:Dictionary,shared:Crater=null):
	craters=events
	if shared: deformation=shared
	elif surface or deformation: sync_deformation(events)
	if shape.is_empty(): return
	heights=shape.heights
	steep=shape.steep
	planes=shape.planes
	relief_area=shape.area
	has_relief=shape.has_relief
	ray_height=shape.ray_height

func prepare_slopes():
	ray_height=0.
	steep.resize(tiles.size())
	steep.fill(0)
	planes.resize(tiles.size())
	relief_area.resize((width+1)*(width+1))
	var n:=0
	for k in tiles.size():
		ray_height=maxf(ray_height,heights[k]*world_scale)
		var nx:=k+1 if k%width!=width-1 else k
		var dy:=width if k+width<tiles.size() else 0
		planes[k]=Vector4(heights[k],heights[nx]-heights[k],heights[k+dy]-heights[k],heights[nx+dy]-heights[k+dy]-heights[nx]+heights[k])*3.
		if k%width==0: n=0
		var j:=(k/width+1)*(width+1)+k%width+1
		if heights[k]!=heights[0]: has_relief=true
		if (k%width and heights[k]!=heights[k-1]) or (k>=width and heights[k]!=heights[k-width]): n+=1
		relief_area[j]=n+relief_area[j-width-1]
		if tiles[k] in [5,6]: continue
		if k%width and tiles[k-1] not in [5,6] and absi(heights[k]-heights[k-1])>=9:
			steep[k]|=1
			steep[k-1]|=2
		if k>=width and tiles[k-width] not in [5,6] and absi(heights[k]-heights[k-width])>=9:
			steep[k]|=4
			steep[k-width]|=8

	ray_height=maxf(45.*world_scale,ray_height+35.*world_scale)

func passable(a:Vector2,b:Vector2,swim:bool,pad:=Structures.FOOT) -> bool:
	if native and not structures.rows.is_empty():
		return ClassDB.class_call_static(&"SmogKernel",&"passable",a,b,swim,pad,width,pitch,has_relief,tiles,
			steep,structures.stride,Structures.BIN,structures.rows,structures.bounds_data,structures.standing)
	return ground_segment(a,b,swim) and structures.first(a,b,pad).y<0.

func formation(anchor_pos:Vector2,focus:Vector2,flags:int,gap:float,candidates:PackedFloat64Array,probes:PackedVector2Array,nearby:PackedVector2Array) -> PackedVector2Array:
	return ClassDB.class_call_static(&"SmogKernel",&"formation",anchor_pos,focus,flags,float(extent-1),gap,Structures.FOOT,
		candidates,probes,nearby,steep,shelter,width,pitch,has_relief,planes,relief_area,tiles,obscurity,smoke,
		structures.stride,Structures.BIN,structures.rows,structures.bounds_data,structures.standing)

func safe_point(p:Vector2,swim:bool,pad:=Structures.FOOT) -> Vector2:
	if not native or not dry_graph or (pad!=Structures.FOOT and pad!=Structures.HULL):
		return structures.outside(self,p if swim else bank_point(p),swim,pad)
	if _landing_revision!=structures.revision or _landing_layout!=structures:
		for bucket:Dictionary in _landings: bucket.clear()
		_landing_layout=structures
		_landing_revision=structures.revision
	var cache:Dictionary=_landings[int(swim)*2+int(pad==Structures.HULL)]
	if cache.has(p):
		landing_hits+=1
		return cache[p]
	var point:=structures.outside(self,p if swim else bank_point(p),swim,pad)
	if cache.size()>=POINT_LIMIT: cache.clear()
	cache[p]=point
	return point


func cover_at(i:int) -> float:
	if shelter[i]>=0.: return shelter[i]
	return 1. if tiles[i] in [2,3] else 0.

func sheltered(p:Vector2) -> bool:
	return cover_at(index(p))>=.34

# Re-evaluate just the cells at the changed banks. This is equivalent to
# build_navigation(), including nearest dry and deck samples, without
# blocking the simulation worker on a map-size rebuild.
func refresh_node(id:int):
	var center:=hex.point(id)
	var p:=center.clampf(1,extent-1)
	if hex.cell(p)!=id: return
	var deck:=Vector2.INF
	var bank:=Vector2.INF
	var a:=cell(center-Vector2.ONE*(Hex.R+pitch))
	var b:=cell(center+Vector2.ONE*(Hex.R+pitch))
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var sample_at:=(Vector2(x,y)+Vector2.ONE*.5)*pitch
			var tile:=tiles[x+y*width]
			if tile==5 or hex.cell(sample_at)!=id: continue
			if center.distance_squared_to(sample_at)<center.distance_squared_to(bank): bank=sample_at
			if tile==6 and center.distance_squared_to(sample_at)<center.distance_squared_to(deck): deck=sample_at
	if deck.is_finite(): p=deck
	var material:=tiles[index(p)]
	var weight:=1.28 if material in [2,3,4] else 1.
	amphibious.set_point_position(id,p)
	amphibious.set_point_weight_scale(id,3. if material==5 else weight)
	if land.has_point(id): land.remove_point(id)
	if material!=5: land.add_point(id,p,weight)
	elif bank.is_finite(): land.add_point(id,bank,1.2)

func patch_routes(changed:Dictionary) -> PackedInt32Array:
	var patch:={}
	for k:int in changed:
		var center:=(Vector2(k%width,k/width)+Vector2.ONE*.5)*pitch
		var id:=hex.cell(center)
		patch[id]=true
		for n in hex.adjacent(id): patch[n]=true
	for id:int in patch: refresh_node(id)
	var supply:=patch.duplicate()
	for id:int in patch:
		for n in hex.adjacent(id):
			supply[n]=true
			if n>id and patch.has(n): continue
			if amphibious.has_point(id) and amphibious.has_point(n):
				var connected:=amphibious.are_points_connected(id,n)
				var valid:=ground_segment(amphibious.get_point_position(id),amphibious.get_point_position(n),true)
				if connected and not valid: amphibious.disconnect_points(id,n)
				if not connected and valid: amphibious.connect_points(id,n)
			if land.has_point(id) and land.has_point(n) and ground_segment(land.get_point_position(id),land.get_point_position(n),false):
				land.connect_points(id,n)
	var changed_rows:=PackedInt32Array(supply.keys())
	if dry_graph:
		dry_graph.refresh(land,changed_rows)
		swim_graph.refresh(amphibious,changed_rows)
	corridors.clear()
	corridor_ends.clear()
	for cache:Dictionary in _anchors: cache.clear()
	for cache:Dictionary in _landings: cache.clear()
	deferred_corridors.clear()
	routing_epoch+=1
	return changed_rows

func put_smoke(values:PackedByteArray,cells:=PackedInt32Array()):
	smoke=values
	if values.is_empty() or blockers.is_empty(): return
	var size:=((width-1)>>SMOKE_SHIFT)+2
	smoke_stride=size
	if smoke_area.size()!=size*size: smoke_area.resize(size*size)
	smoke_area.fill(0)
	for k in cells:
		if values[k]>0:
			smoke_area[((k%width)>>SMOKE_SHIFT)+1+(((k/width)>>SMOKE_SHIFT)+1)*size]=1
	for y in range(1,size):
		var count:=0
		for idx in range(y*size+1,(y+1)*size):
			count+=smoke_area[idx]
			smoke_area[idx]=count+smoke_area[idx-size]

func _init(data: Dictionary):
	extent = int(data.get("extent",1600))
	source_extent=int(data.get("source_extent",extent))
	world_scale=float(extent)/source_extent
	pitch=CELL*world_scale
	width = source_extent/CELL
	if data.has("display_source"):
		var source=data.display_source
		hex=source.hex
		tiles=source.ground_type.duplicate()
		ground_type=source.ground_type
		heights=source.heights
		ray_height=source.ray_height
		steep=source.steep
		has_relief=source.has_relief
		relief_area=source.relief_area
		planes=source.planes
		# UI copies never route. The worker may now repair AStar edges even
		# on maps with no bridges after a strike.
		craters=source.craters
		deformation=source.deformation
		shelter.resize(tiles.size())
		shelter.fill(-1.)
		debris.resize(tiles.size())
		obscurity.resize(tiles.size())
		blockers=source.blockers
		return
	assert(data.grid.size()==width*width)
	tiles = PackedByteArray(data.grid)
	ground_type=tiles.duplicate()
	shelter.resize(tiles.size())
	shelter.fill(-1.)
	debris.resize(tiles.size())
	obscurity.resize(tiles.size())
	heights = PackedInt32Array(data.elevation)
	if heights.size()!=tiles.size(): heights.resize(tiles.size())
	hex=Hex.new(extent)
	prepare_slopes()
	build_navigation()
	if data.has("source_extent"): build_sight_table()

func build_sight_table():
	var stride:=width+1
	blockers.resize(stride*stride)
	for y in width:
		var row:=0
		for x in width:
			var tile:=tiles[y*width+x]
			if tile>=2 and tile<=4: row+=1
			var idx:=y*stride+x+1
			blockers[idx+stride]=blockers[idx]+row

# A node belongs to one tactical hex. Prefer bridge decks over a submerged
# center. The source raster is used for collision and material sampling only.
func build_navigation():
	var count := hex.rows*hex.width
	land.reserve_space(count)
	amphibious.reserve_space(count)
	var bridges := {}
	var banks := {}
	for idx in tiles.size():
		if tiles[idx]==6:
			var pos := (Vector2(idx%width,idx/width)+Vector2.ONE*.5)*pitch
			var id := hex.cell(pos)
			if not bridges.has(id) or pos.distance_to(hex.point(id))<hex.point(id).distance_to(bridges[id]):
				bridges[id]=pos
	for id in count:
		var p := hex.point(id).clampf(1,extent-1)
		if hex.cell(p)!=id: continue
		if bridges.has(id): p=bridges[id]
		var tile := tiles[index(p)]
		var weight := 1.28 if tile in [2,3,4] else 1.0
		amphibious.add_point(id,p,3.0 if tile==5 else weight)
		if tile==5:
			banks[id]=true
			continue
		land.add_point(id,p,weight)
	# Recover coastal hexes from their own dry samples in one pass, so a
	# large lake never causes repeated outward searches from its interior.
	if not banks.is_empty():
		for idx in tiles.size():
			if tiles[idx]==5: continue
			var p := (Vector2(idx%width,idx/width)+Vector2.ONE*.5)*pitch
			var id := hex.cell(p)
			if not banks.has(id): continue
			if not land.has_point(id) or hex.point(id).distance_squared_to(p)<hex.point(id).distance_squared_to(land.get_point_position(id)):
				land.add_point(id,p,1.2)
	for id in count:
		if not amphibious.has_point(id): continue
		for n in hex.adjacent(id):
			if n>=id or not amphibious.has_point(n): continue
			if not has_relief or ground_segment(amphibious.get_point_position(id),amphibious.get_point_position(n),true): amphibious.connect_points(id,n)
			if land.has_point(id) and land.has_point(n) and ground_segment(land.get_point_position(id),land.get_point_position(n),false):
				land.connect_points(id,n)

func cell(p: Vector2) -> Vector2i:
	return Vector2i(p / pitch).clampi(0, width - 1)

func index(p: Vector2) -> int:
	var c := Vector2i(p / pitch).clampi(0, width - 1)
	return c.x + c.y * width

# Continuous feet and cursor heights use the same elevation as the painter.
func load_surface(folder: String):
	surface=null
	surface_data=PackedByteArray()
	var path := folder+"/height.png"
	if FileAccess.file_exists(path):
		surface=Image.load_from_file(ProjectSettings.globalize_path(path))
		if not surface or surface.get_size()!=Vector2i.ONE*(source_extent+1):
			surface=null
			return
		# Keep the 16 encoded bits. A 2-byte stride lets all four bilinear
		# samples be read directly, with no Image calls in the unit loop.
		surface.convert(Image.FORMAT_RG8)
		surface_data=surface.get_data()
		if not craters.is_empty(): sync_deformation(craters)

func sample(x: int,y: int) -> float:
	if surface:
		var h := surface.get_pixel(x,y)
		return (h.r8*256+h.g8)/64.0
	return heights[x+y*width]

func lift(p: Vector2) -> float:
	var h:=baked_lift(p)
	if surface and deformation: h+=world_scale*deformation.sample(p)
	return h

func baked_lift(p:Vector2) -> float:
	var q := p/world_scale if surface else p/pitch-Vector2.ONE*.5
	var last := source_extent if surface else width-1
	q=q.clampf(0,last)
	var x := mini(int(q.x),last-1)
	var y := mini(int(q.y),last-1)
	if not surface_data.is_empty():
		var stride:=(last+1)*2
		var a:=y*stride+x*2
		var b:=a+stride
		var ax:=(surface_data[a]<<8)+surface_data[a+1]
		var bx:=(surface_data[a+2]<<8)+surface_data[a+3]
		var ay:=(surface_data[b]<<8)+surface_data[b+1]
		var by:=(surface_data[b+2]<<8)+surface_data[b+3]
		return (world_scale/64.)*lerpf(lerpf(ax,bx,q.x-x),lerpf(ay,by,q.x-x),q.y-y)
	return world_scale*lerpf(lerpf(sample(x,y),sample(x+1,y),q.x-x),
		lerpf(sample(x,y+1),sample(x+1,y+1),q.x-x),q.y-y)

func project(p: Vector2) -> Vector2:
	return Vector2(p.x - p.y, (p.x + p.y) * 0.5 - lift(p))

# One inverse projection for clicks in both renderers. Fixed iteration
# counts used to send slightly different orders on the same slope.
func unproject(p: Vector2,view_sign:=1.) -> Vector2:
	var flat:=Vector2(p.y+p.x*.5,p.y-p.x*.5)*view_sign
	var h:=lift(flat)
	for i in 8:
		var pt:=flat+Vector2(h,h)*view_sign
		var next:=lift(pt)
		if absf(next-h)<.00025: return pt.clampf(1.,extent-1.)
		h=next
	# Steep ground can make the fixed-point iteration oscillate.
	var hi:=ray_height
	var lo:=-Crater.DEPTH*world_scale*mini(craters.size(),2)
	for j in 19:
		h=(lo+hi)*.5
		if lift(flat+Vector2(h,h)*view_sign)>h: lo=h
		else: hi=h
	return (flat+Vector2(h,h)*view_sign).clampf(1.,extent-1.)

func dry(p: Vector2) -> Vector2:
	return safe_point(p,false)

func bank_point(p:Vector2) -> Vector2:
	var a := cell(p)
	if tiles[index(p)]!=5:
		return p
	for radius in range(1, 40):
		for dx in range(-radius, radius + 1):
			for sign_y in [-1, 1]:
				var n := a + Vector2i(dx, sign_y * (radius - absi(dx)))
				if n.x>=0 and n.y>=0 and n.x<width and n.y<width and tiles[n.x+n.y*width]!=5:
					return (Vector2(n)+Vector2.ONE*.5)*pitch
	return p

func landing(goal: Vector2, swim: bool, unit_id: int,pad:=Structures.FOOT) -> Vector2:
	var p := safe_point(goal,swim,pad)
	var id := hex.cell(p)
	var graph := amphibious if swim else land
	if not graph.has_point(id):
		id=graph.get_closest_point(p)
		if id<0: return p
	var center := graph.get_point_position(id)
	# Preserve formation offsets, with a stable spread when squads share a hex.
	var offset := (p-center)*.58+Vector2.RIGHT.rotated(unit_id*2.399963)*3.7
	for i in 6:
		var dest := (center+offset.limit_length(7.2)).clampf(1,extent-1)
		if hex.cell(dest)==id and ground_segment(center,dest,swim) and structures.first(dest,dest,pad).y<0.: return dest
		offset=offset.rotated(1.0472)*.85
	return safe_point(center,swim,pad)

# Walk every terrain sample touched by the segment, including narrow banks.
func traversable(a: Vector2,b: Vector2) -> bool:
	return passable(a,b,false)

func ground_segment(a:Vector2,b:Vector2,swim:bool) -> bool:
	if swim and not has_relief: return true
	if native and a.distance_squared_to(b)>pitch*pitch*4.:
		return ClassDB.class_call_static(&"SmogKernel",&"ground_segment",a,b,swim,width,pitch,has_relief,tiles,steep)
	var c := Vector2i(a/pitch).clampi(0,width-1)
	var end := Vector2i(b/pitch).clampi(0,width-1)
	if c==end: return swim or tiles[c.x+c.y*width]!=5
	# One edge crossing has no intermediate cells. A diagonal still goes
	# through the normal corner test, preserving single-tile river banks.
	if not has_relief and absi(c.x-end.x)+absi(c.y-end.y)==1:
		return tiles[c.x+c.y*width]!=5 and tiles[end.x+end.y*width]!=5
	var d := b-a
	var step := Vector2i(d.sign())
	var sx := pitch/absf(d.x) if d.x else INF
	var sy := pitch/absf(d.y) if d.y else INF
	var tx := ((c.x+int(d.x>0))*pitch-a.x)/d.x if d.x else INF
	var ty := ((c.y+int(d.y>0))*pitch-a.y)/d.y if d.y else INF
	while true:
		var k:=c.x+c.y*width
		if not swim and tiles[k]==5: return false
		if c==end: return true
		if c.x!=end.x and c.y!=end.y and absf(tx-ty)<.000001:
			if not swim and (tiles[k+step.x]==5 or tiles[k+step.y*width]==5): return false
			if steep[k]&(1 if step.x<0 else 2): return false
		if c.y==end.y or (c.x!=end.x and tx<ty):
			if steep[k]&(1 if step.x<0 else 2): return false
			c.x+=step.x
			tx+=sx
		else:
			if steep[k]&(4 if step.y<0 else 8): return false
			c.y+=step.y
			ty+=sy
	return false

func rough(a:Vector2,b:Vector2) -> bool:
	if not has_relief: return false
	var l:=clampi(int(minf(a.x,b.x)/pitch)-1,0,width-1)
	var r:=clampi(int(maxf(a.x,b.x)/pitch)+3,1,width)
	var y0:=clampi(int(minf(a.y,b.y)/pitch)-1,0,width-1)*(width+1)
	var y1:=clampi(int(maxf(a.y,b.y)/pitch)+3,1,width)*(width+1)
	return relief_area[y1+r]-relief_area[y1+l]!=relief_area[y0+r]-relief_area[y0+l]

# A terrain crest can occlude even a visible contact. Return segment time
# so an errant impact is drawn and resolved on the near face of the ridge.
func obstruction(a:Vector2,b:Vector2,za:float,zb:float,origin:=-1,target:=-1,arc:=0.) -> float:
	var best:=structures.first(a,b,0.,za,zb,origin,target,arc).x
	if not rough(a,b): return best
	if native:
		return ClassDB.class_call_static(&"SmogKernel",&"terrain_hit",a,b,za,zb,arc,best,width,pitch,planes)
	var steps:=maxi(2,ceili(a.distance_to(b)/(pitch*.36)))
	for i in range(1,steps):
		var t:=float(i)/steps
		if t>=best: break
		var p:=a.lerp(b,t)
		var z:=lerpf(za,zb,t)+4.*arc*t*(1.-t)
		var q:=(p/pitch-Vector2.ONE*.5).clampf(0,width-1)
		var x:=int(q.x)
		var y:=int(q.y)
		var coeff:=planes[x+y*width]
		if coeff.x+(q.x-x)*(coeff.y+coeff.w*(q.y-y))+coeff.z*(q.y-y)+.08>z: return t
	return best

func clear(a:Vector2,b:Vector2,sight:bool,origin:=-1,target:=-1,ha:=1.85,hb:=1.85) -> bool:
	if not sight: return traversable(a,b)
	if native: return ground_sight(a,b,ha,hb,origin,target,false)
	if (not structures.bins.is_empty() or has_relief) and obstruction(a,b,altitude(a)+ha,altitude(b)+hb,origin,target)<1.: return false
	return foliage(a,b)

func observe(p:Vector2,height:float,garrison:int,sensors:PackedFloat64Array) -> int:
	return ClassDB.class_call_static(&"SmogKernel",&"observe",p,height,garrison,sensors,heights,
		width,pitch,has_relief,planes,relief_area,tiles,obscurity,smoke,structures.stride,Structures.BIN,
		structures.rows,structures.bounds_data,structures.standing)

func ground_sight(a:Vector2,b:Vector2,start:float,end:float,origin:int,target:int,absolute:bool) -> bool:
	return ClassDB.class_call_static(&"SmogKernel",&"sight",a,b,start,end,origin,target,absolute,
		width,pitch,has_relief,planes,relief_area,tiles,obscurity,smoke,structures.stride,Structures.BIN,
		structures.rows,structures.bounds_data,structures.standing)

func foliage(a:Vector2,b:Vector2) -> bool:
	var count := ceili(a.distance_to(b) / 5.0)
	# The first and last samples can never block a hill, and the foliage
	# threshold is three full woodland samples. Very short rays need no terrain lookups.
	if count<=3: return true
	var plume:=not smoke.is_empty()
	if (plume or count>8) and not blockers.is_empty():
		var left:=clampi(int((minf(a.x,b.x)-.01)/pitch),0,width-1)
		var right:=clampi(int((maxf(a.x,b.x)+.01)/pitch)+1,1,width)
		var top:=clampi(int((minf(a.y,b.y)-.01)/pitch),0,width-1)
		var bottom:=clampi(int((maxf(a.y,b.y)+.01)/pitch)+1,1,width)
		if plume and smoke_stride>0:
			var x0:=left>>SMOKE_SHIFT
			var x1:=((right-1)>>SMOKE_SHIFT)+1
			var y0:=(top>>SMOKE_SHIFT)*smoke_stride
			var y1:=(((bottom-1)>>SMOKE_SHIFT)+1)*smoke_stride
			plume=smoke_area[y1+x1]-smoke_area[y1+x0]!=smoke_area[y0+x1]-smoke_area[y0+x0]
		if not plume:
			top*=width+1
			bottom*=width+1
			if blockers[bottom+right]-blockers[bottom+left]==blockers[top+right]-blockers[top+left]:
				return true
	if native and count>8:
		return ClassDB.class_call_static(&"SmogKernel",&"foliage_clear",a,b,count,width,pitch,has_relief,tiles,obscurity,smoke if plume else PackedByteArray(),not structures.bins.is_empty())
	var woods := 0
	for j in range(1, count):
		# Inner loop of every sight and firing ray. Avoid two script calls per sample.
		var point:=a.lerp(b,float(j)/count)
		var i:=clampi(int(point.x/pitch),0,width-1)+width*clampi(int(point.y/pitch),0,width-1)
		var t:=tiles[i]
		if t == 4 and not has_relief and j > 1 and j < count - 1:
			return false
		# On authored maps windows and walls already have exact footprints.
		if t==2 or (t==3 and structures.bins.is_empty()):
			woods += 4-obscurity[i]
			if t==2 and obscurity[i]<3: woods+=2
		if plume: woods+=smoke[i]
		if woods>=16: return false
	return true

func anchor(p: Vector2,swim: bool) -> int:
	if not native or not dry_graph: return _find_anchor(p,swim)
	var cache:Dictionary=_anchors[int(swim)]
	if cache.has(p):
		anchor_hits+=1
		return cache[p]
	var result:=_find_anchor(p,swim)
	if cache.size()>=POINT_LIMIT: cache.clear()
	cache[p]=result
	return result

func _find_anchor(p:Vector2,swim:bool) -> int:
	var id := hex.cell(p)
	if swim: return id if amphibious.has_point(id) else amphibious.get_closest_point(p)
	if land.has_point(id) and ground_segment(p,land.get_point_position(id),false): return id
	var best := -1
	var distance := INF
	for n in hex.adjacent(id):
		if not land.has_point(n): continue
		var point := land.get_point_position(n)
		var d := point.distance_squared_to(p)
		if d<distance and ground_segment(p,point,false):
			best=n
			distance=d
	return best

func route(a:Vector2,b:Vector2,swim:bool,pad:=Structures.FOOT) -> PackedVector2Array:
	var base:=hex_route(a,safe_point(b,swim,pad),swim)
	return refine_route(a,base,swim,pad)

# A long, dry shortcut can cross a block of houses with no short local
# detour. On a failed foot approach, recover the turns of the same hex
# path. The graph takes care of disconnected banks. Re-check each step
# against the current walls and terrain before dropping redundant bends.
func foot_bends(a:Vector2,b:Vector2,swim:bool,pad:float) -> PackedVector2Array:
	var result:=PackedVector2Array()
	if structures.bins.is_empty(): return result
	var goal:=safe_point(b,swim,pad)
	var key:=Vector3i(anchor(a,swim),anchor(goal,swim),int(swim))
	if not corridors.has(key): return result
	var chain:PackedVector2Array=corridors[key]
	if chain.is_empty(): return result
	var steps:=chain.duplicate()
	steps.append(goal)
	var path:=refine_route(a,steps,swim,pad)
	var start:=a
	var i:=0
	while i<path.size():
		var stop:=mini(path.size()-1,i+8)
		while stop>i and not passable(start,path[stop],swim,pad):
			stop=i+(stop-i)/2
		result.append(path[stop])
		start=path[stop]
		i=stop+1
	return result

func refine_route(a:Vector2,base:PackedVector2Array,swim:bool,pad:float) -> PackedVector2Array:
	if base.is_empty() or structures.bins.is_empty(): return base
	var result:=PackedVector2Array()
	var from:=a
	for p in base:
		var dest:=safe_point(p,swim,pad)
		if passable(from,dest,swim,pad): result.append(dest)
		else:
			var part:=structures.detour(self,from,dest,swim,pad)
			if part.is_empty(): return PackedVector2Array()
			result.append_array(part)
		from=dest
	return result

func hex_route(a: Vector2,b: Vector2,swim: bool) -> PackedVector2Array:
	if a.distance_squared_to(b)<=Hex.DX*Hex.DX and ground_segment(a,b,swim):
		return PackedVector2Array([b])
	return anchored_route(a,b,swim,anchor(a,swim),anchor(b,swim))

# Anchor lookup is reusable for a fixed endpoint. All callers still pay
# the same search budget and observe the same FIFO and retry order.
func anchored_route(a:Vector2,b:Vector2,swim:bool,start:int,finish:int) -> PackedVector2Array:
	var result:=PackedVector2Array()
	if start<0 or finish<0: return result
	var graph := amphibious if swim else land
	# Share only the static hex chain. Unit positions and final offsets differ.
	var key := Vector3i(start,finish,int(swim))
	if not corridors.has(key):
		if budget<=0:
			if dry_graph and deferred_corridors.size()<ROUTES_PER_STEP:
				deferred_corridors[key]=a.distance_squared_to(b)>=LONG_ROUTE_SQ
			return result
		budget-=1
		searches+=1
		if corridors.size()>=1024:
			# Evict in insertion order without materializing 1,024 keys.
			var oldest:Vector3i
			for id:Vector3i in corridors:
				oldest=id
				break
			corridors.erase(oldest)
			var old_origin:=oldest.x*2+oldest.z
			var old_ends:PackedInt32Array=corridor_ends[old_origin]
			old_ends.remove_at(old_ends.find(oldest.y))
			if old_ends.is_empty(): corridor_ends.erase(old_origin)
		var origin:=start*2+int(swim)
		if not corridor_ends.has(origin): corridor_ends[origin]=PackedInt32Array()
		corridor_ends[origin].append(finish)
		var cached:=swim_graph if swim else dry_graph
		corridors[key]=cached.get_path(start,finish,graph) if native and cached else graph.get_point_path(start,finish)
	var chain:PackedVector2Array=corridors[key]
	if chain.is_empty(): return result
	return trim_corridor(a,b,chain,swim)

func trim_corridor(a:Vector2,b:Vector2,chain:PackedVector2Array,swim:bool) -> PackedVector2Array:
	if native:
		return ClassDB.class_call_static(&"SmogKernel",&"trim_corridor",a,b,chain,swim,Hex.DX*.92,width,pitch,has_relief,tiles,steep)
	return trim_samples(a,b,chain,swim)

func trim_samples(a:Vector2,b:Vector2,chain:PackedVector2Array,swim:bool) -> PackedVector2Array:
	var result:=PackedVector2Array()
	# The endpoint is private to this order. A packed array assignment
	# aliases the cached corridor and would append a new point on every hit.
	var path:=chain.duplicate()
	var crosses_water := false
	if swim:
		for p in path:
			if tiles[index(p)]==5:
				crosses_water=true
				break
	# A* chooses the corridor. Keep only meaningful bends, bridges and the
	# final sub-hex point. Open land can be crossed at any continuous bearing.
	path.append(b)
	var from := a
	var i := 0
	while i<path.size():
		var stop := path.size()-1
		while stop>i:
			if not ground_segment(from,path[stop],crosses_water):
				stop=i+(stop-i)/2
				continue
			var direction := from.direction_to(path[stop])
			var bend := -1
			var worst := Hex.DX*.92
			for j in range(i,stop):
				var d := absf((path[j]-from).cross(direction))
				if d>worst:
					worst=d
					bend=j
			if bend<0: break
			stop=bend
		if not ground_segment(from,path[stop],swim): return PackedVector2Array()
		if stop==0 and path.size()>1 and ground_segment(a,path[1],swim):
			i=1
			continue
		from=path[stop]
		result.append(from)
		i=stop+1
	return result

# Heights here belong to the simulation, not the camera's relief texture.
# Cover in the observer's and target's own cell is dealt with on impact.
func air_clear(a:Vector2,ha:float,b:Vector2,hb:float,origin:=-1,target:=-1) -> bool:
	var count:=ceili(a.distance_to(b)/5.)
	var source:=index(a)
	var dest:=index(b)
	var start:=altitude(a)+ha
	var end:=altitude(b)+hb
	if structures.first(a,b,0.,start,end,origin,target).y>=0.: return false
	if native and count>8:
		var flags:=int(structures.bins.is_empty())+2*int(has_relief)
		return ClassDB.class_call_static(&"SmogKernel",&"air_clear",a,b,start,end,count,width,pitch,flags,heights,tiles,obscurity,smoke)
	for j in range(1,count):
		var t:=float(j)/count
		var i:=index(a.lerp(b,t))
		if i==source or i==dest: continue
		var barrier:=heights[i]*3.
		match tiles[i]:
			2: barrier+=18.-4.*obscurity[i]
			3: barrier+=19.-4.*obscurity[i] if structures.bins.is_empty() else 0.
			4: barrier+=24. if not has_relief else 0.
		if not smoke.is_empty() and smoke[i]>=5:
			barrier=maxf(barrier,heights[i]*3.+2.*smoke[i])
		if lerpf(start,end,t)<barrier: return false
	return true
