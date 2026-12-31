extends RefCounted
## Rasterise the observations already in the presentation snapshot. This
## never consults live units or affects detection in the simulation.
const Hex=preload("res://sim/hex_grid.gd")
const Compute=preload("res://sim/compute.gd")
const DIM:=Color(.38,.38,.38,1.)
const MAX_BRUSHES:=192
var native:=Compute.enabled and ClassDB.class_has_method(&"SmogKernel",&"vision")
var _sources:=PackedInt32Array()
var _explored:Image
var brushes := {}

# Filled hex rows are cached separately for even and odd observers.
func vision_stamp(sight: int,parity: int) -> Array:
	var key := sight*2+parity
	if not brushes.has(key):
		# Weather can produce many consecutive integer radii. Retain a
		# bounded set of matching masks without rounding their extents.
		if brushes.size()>=MAX_BRUSHES: brushes.clear()
		brushes[key]=make_stamp(sight,parity)
	return brushes[key]

static func make_stamp(sight:int,parity:int) -> Array:
	var n := ceili(sight/Hex.DY)
	var mask := Image.create(n*2+1,n*2+1,false,Image.FORMAT_RGBA8)
	var dim := mask.duplicate() as Image
	var origin:=Hex.center(0,parity)
	var radius2:=sight*sight
	for y in range(-n,n+1):
		var dy:=y*Hex.DY
		if dy*dy>radius2: continue
		var half:=sqrt(radius2-dy*dy)/Hex.DX
		var shift:=(((y+parity)&1)-parity)*.5
		# A disk intersects a row in one interval. Refine both ends with
		# the original float32 centre test, including odd and negative rows.
		var left:=maxi(-n,ceili(-shift-half)-1)
		var right:=mini(n,floori(-shift+half)+1)
		while left<=right and Hex.center(left,y+parity).distance_squared_to(origin)>radius2: left+=1
		while right>=left and Hex.center(right,y+parity).distance_squared_to(origin)>radius2: right-=1
		if left>right: continue
		var line:=Rect2i(left+n,y+n,right-left+1,1)
		mask.fill_rect(line,Color.WHITE)
		dim.fill_rect(line,DIM)
	return [mask,dim,Rect2i(0,0,2*n+1,2*n+1),Vector2i(n,n)]


func add(cell:Vector2i,radius:int):
	_sources.append(cell.x)
	_sources.append(cell.y)
	_sources.append(radius)

var terrain_vision:=preload("res://sim/terrain_vision.gd").new()

func remember(eyes:Image,memory:Image):
	var size:=eyes.get_size()
	if not _explored or _explored.get_size()!=size:
		_explored=Image.create(size.x,size.y,false,Image.FORMAT_RGBA8)
		_explored.fill(DIM)
	memory.blit_rect_mask(_explored,eyes,Rect2i(Vector2i.ZERO,size),Vector2i.ZERO)

func paint(frame:Dictionary,eyes:Image,memory:Image,map=null):
	if map!=null:
		var pixels:PackedByteArray=frame.get("vision_pixels",PackedByteArray())
		if pixels.size()==eyes.get_width()*eyes.get_height()*4:
			eyes.set_data(eyes.get_width(),eyes.get_height(),false,Image.FORMAT_RGBA8,pixels)
		else:
			# Offline snapshots and older peers have no precomputed mask.
			terrain_vision.paint(frame,eyes,map)
		remember(eyes,memory)
		return
	# Map-free disk rasterizer for comparison tests.
	_sources.clear()
	var lingering:Dictionary=frame.get("lingering",{})
	var observers:Dictionary=frame.get("observers",{})
	for i in frame.pos.size():
		if frame.sprites[i]>=576:
			if not lingering.has(frame.squads[i]): add(Hex.at(frame.pos[i]),0)
			continue
		if frame.sight[i]==0: continue
		# The sensor belongs to the squad, not its first surviving rifleman.
		var at:Vector2=frame.pos[i]
		if not observers.is_empty(): at=observers.get(frame.squads[i],at)
		add(Hex.at(at),roundi(frame.sight[i]))
	for plane in frame.get("air",{}).get("planes",[]):
		if plane.team==0 and plane.get("sight",0.)>0.:
			add(Hex.at(plane.pos),roundi(plane.sight))
	if native and not _sources.is_empty():
		var size:=eyes.get_size()
		var pixels:PackedByteArray=ClassDB.class_call_static(&"SmogKernel",&"vision",_sources,size.x,size.y,Hex.DX,Hex.DY)
		eyes.set_data(size.x,size.y,false,Image.FORMAT_RGBA8,pixels)
		remember(eyes,memory)
		return
	eyes.fill(Color(0.,0.,0.,0.))
	for i in range(0,_sources.size(),3):
		var cell:=Vector2i(_sources[i],_sources[i+1])
		var radius:=_sources[i+2]
		if radius==0:
			if Rect2i(Vector2i.ZERO,eyes.get_size()).has_point(cell):
				eyes.set_pixelv(cell,Color.WHITE)
				memory.set_pixelv(cell,DIM)
			continue
		var pair:=vision_stamp(radius,cell.y&1)
		eyes.blit_rect_mask(pair[0],pair[0],pair[2],cell-pair[3])
		memory.blit_rect_mask(pair[1],pair[0],pair[2],cell-pair[3])
