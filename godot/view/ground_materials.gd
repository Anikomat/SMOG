extends RefCounted
# Shared, world-fixed grain. Material maps are visual only. They never enter
# the simulation, navigation grid, occlusion model or ownership layer.
const BRUSHES:=["slab","asphalt","grit","meadow","litter","scree","snow","water","specks"]
const CELL:=8.
const WIDTH:=1024
const NEARBY:=32
static var atlas:Texture2DArray
var spans:=0
var plots:=0
var side:=0
var busy:=0
var clipped:=0
var lookup:ImageTexture
var cover:ImageTexture
var urban_cover:=PackedByteArray()
var urban_chart:=PackedByteArray()
var entries:=0
const ENTRY_LIMIT:=650000

static func brush_set() -> Texture2DArray:
	if atlas: return atlas
	var sources:Array[Image]=[]
	for key:String in BRUSHES:
		var file:="res://assets/lod/grain_"+key+".png"
		if not FileAccess.file_exists(file): return null
		var im:=Image.load_from_file(ProjectSettings.globalize_path(file))
		if im==null or im.get_size()!=Vector2i(1024,1024): return null
		im.convert(Image.FORMAT_RGBA8)
		im.generate_mipmaps()
		sources.append(im)
	var result:=Texture2DArray.new()
	if result.create_from_images(sources)!=OK: return null
	atlas=result
	return atlas

static func numeric(row:Variant,n:int) -> bool:
	if not row is Array or row.size()!=n: return false
	for x in row:
		if not (x is int or x is float) or not is_finite(x) or absf(x)>65536.: return false
	return true

func scatter(bins:Array,ref:int,lo:Vector2,hi:Vector2,ends:Vector4,is_path:bool,half:=Vector2.ZERO,reach:=11.):
	var a:=Vector2i((lo/CELL).floor()).maxi(0)
	var b:=Vector2i((hi/CELL).floor()).mini(side-1)
	var first:=Vector2(ends.x,ends.y)
	var last:=Vector2(ends.z,ends.w)
	var belt:=(absf(last.x)+absf(last.y))*CELL*.5+.05
	if a.x>b.x or a.y>b.y: return
	for y in range(a.y,b.y+1):
		if entries>=ENTRY_LIMIT:
			clipped+=1
			return
		var left:=a.x
		var right:=b.x
		if is_path and absf(last.y-first.y)>.01:
			# A diagonal road crosses a narrow strip, not its whole bounding box.
			var h:=(y+.5)*CELL
			var s:=clampf((h-reach-first.y)/(last.y-first.y),0.,1.)
			var t:=clampf((h+reach-first.y)/(last.y-first.y),0.,1.)
			var u:=lerpf(first.x,last.x,s)
			var v:=lerpf(first.x,last.x,t)
			left=maxi(a.x,floori((minf(u,v)-reach)/CELL))
			right=mini(b.x,floori((maxf(u,v)+reach)/CELL))
		for x in range(left,right+1):
			if is_path:
				var p:=Vector2(x+.5,y+.5)*CELL
				var closest:=Geometry2D.get_closest_point_to_segment(p,first,last)
				if p.distance_squared_to(closest)>reach*reach: continue
			else:
				# The AABB covers large empty triangles on rotated fields. Test
				# both parcel axes so they cannot evict other crops in dense bins.
				var d:=Vector2(x+.5,y+.5)*CELL-first
				if absf(d.dot(last))>half.x+belt or absf(d.cross(last))>half.y+belt: continue
			var key:=x+side*y
			if bins[key]==null: bins[key]=[]
			var bucket:Array=bins[key]
			if bucket.size()<NEARBY:
				bucket.append(ref)
				entries+=1
			else: clipped+=1

# R holds surface coverage, G a smooth signed distance to the shoreline.
# Validate dimensions before decoding an optional player-generated payload.
static func read_cover(raw:Variant,n:int) -> Image:
	if not raw is String or raw.length()<44 or raw.length()>8388608: return null
	var bytes:=Marshalls.base64_to_raw(raw)
	if bytes.size()<33 or bytes.decode_u32(0)!=0x474e5089 or bytes.decode_u32(12)!=0x52444849: return null
	var dim:=mini(n*2,3200)
	for pos in [16,20]:
		if bytes[pos]!=0 or bytes[pos+1]!=0 or bytes[pos+2]*256+bytes[pos+3]!=dim: return null
	var im:=Image.new()
	if im.load_png_from_buffer(bytes)!=OK or im.get_size()!=Vector2i(dim,dim): return null
	im.convert(Image.FORMAT_RG8)
	return im

# Each cell has two short lists. Store two texels per line/plot so a
# fragment does not have to scan the other side of town. Reject oversized
# records in an optional custom map layer before allocating any buckets.
func build(data:Dictionary,n:int):
	spans=0
	plots=0
	side=0
	busy=0
	clipped=0
	lookup=null
	cover=null
	urban_cover=PackedByteArray()
	urban_chart=PackedByteArray()
	entries=0
	if n<=0 or n>4000 or data.get("version")!=1: return
	var mask:=read_cover(data.get("mask"),n)
	if mask:
		cover=ImageTexture.create_from_image(mask)
		if data.has("streets"): urban_cover=mask.get_data()
	var routes=data.get("paths")
	var fields=data.get("plots")
	if not routes is Array or not fields is Array: return
	if routes.size()>2500 or fields.size()>40000 or (routes.is_empty() and fields.is_empty()): return
	side=ceili(n/CELL)
	var lines:Array=[]
	var beds:Array=[]
	lines.resize(side*side)
	beds.resize(side*side)
	var records:=PackedVector4Array()
	var widths=data.get("widths",[])
	var measured:bool=widths is Array and widths.size()==routes.size()
	for i in routes.size():
		var row=routes[i]
		if entries>=ENTRY_LIMIT: break
		if not numeric(row,6) or row[4]<0 or row[4]>3 or row[4]!=roundf(row[4]): continue
		var a:=Vector2(row[0],row[1])
		var b:=Vector2(row[2],row[3])
		if a.distance_squared_to(b)<.0001: continue
		if maxf(a.abs().x,a.abs().y)>n*2. or maxf(b.abs().x,b.abs().y)>n*2.: continue
		var ends:=Vector4(a.x,a.y,b.x,b.y)
		var width:=0.
		if measured and (widths[i] is int or widths[i] is float) and is_finite(widths[i]):
			width=clampf(widths[i],0.,20.)
		var apron:=maxf(5.,width+(4.2 if measured and row[4]!=3 else 1.))
		scatter(lines,records.size(),a.min(b)-Vector2.ONE*apron,a.max(b)+Vector2.ONE*apron,ends,true,Vector2.ZERO,apron+6.)
		records.append(ends)
		records.append(Vector4(row[4],row[5],a.distance_to(b),width))
		spans+=1
	# Extra, strictly visual records. Endpoints run from curb to curb.
	# A terminating road never creates another arm across the intersection.
	var walks=data.get("walks",[])
	if measured and walks is Array and walks.size()<=10000:
		for walk in walks:
			if not numeric(walk,5) or walk[4]<1. or walk[4]>20.: continue
			var center:=Vector2(walk[0],walk[1])
			var along:=Vector2(walk[2],walk[3])
			if absf(along.length_squared()-1.)>.001: continue
			var half:float=walk[4]
			var delta:=Vector2(-along.y,along.x)*half
			var a:=center-delta
			var b:=center+delta
			var ends:=Vector4(a.x,a.y,b.x,b.y)
			var pad:=Vector2.ONE*4.1
			scatter(lines,records.size(),center-delta.abs()-pad,center+delta.abs()+pad,ends,true,Vector2.ZERO,10.)
			records.append(ends)
			records.append(Vector4(4.,0.,2.*half,1.))
	for row in fields:
		if entries>=ENTRY_LIMIT: break
		if not numeric(row,7) or row[6]<0 or row[6]>5 or row[4]<=0. or row[5]<=0. or row[4]>120. or row[5]>120.: continue
		var center:=Vector2(row[0],row[1])
		var axis:=Vector2(row[2],row[3])
		if absf(axis.length_squared()-1.)>.01: continue
		var radius:=axis.abs()*float(row[4])+axis.orthogonal().abs()*float(row[5])+Vector2.ONE*.25
		var plot:=Vector4(center.x,center.y,axis.x,axis.y)
		scatter(beds,records.size(),center-radius,center+radius,plot,false,Vector2(row[4],row[5]))
		records.append(plot)
		records.append(Vector4(row[4],row[5],row[6],0.))
		plots+=1
	if records.is_empty():
		side=0
		return
	var table:=PackedVector4Array()
	table.resize(side*side)
	for key in side*side:
		var start:=table.size()
		if lines[key]!=null:
			for ref:int in lines[key]:
				table.append(records[ref])
				table.append(records[ref+1])
		var mid:=table.size()
		if beds[key]!=null:
			# The painter takes the last overlapping plot first.
			var parcels:Array=beds[key]
			for j in range(parcels.size()-1,-1,-1):
				var ref:int=parcels[j]
				table.append(records[ref])
				table.append(records[ref+1])
		busy=maxi(busy,maxi(mid-start,table.size()-mid)/2)
		table[key]=Vector4(start,(mid-start)/2,mid,(table.size()-mid)/2)
	var height:=ceili(float(table.size())/WIDTH)
	table.resize(WIDTH*height)
	var raw:=table.to_byte_array()
	if data.has("streets"): urban_chart=raw
	lookup=ImageTexture.create_from_image(Image.create_from_data(WIDTH,height,false,Image.FORMAT_RGBAF,raw))

func apply(mat:ShaderMaterial,source_extent:int,data:Dictionary):
	var grain:=brush_set()
	if not grain: return
	build(data,source_extent)
	mat.set_shader_parameter("brushes",grain)
	mat.set_shader_parameter("grain_ready",true)
	mat.set_shader_parameter("lot_scale",Vector2(5.,4.) if data.get("industrial",false)==true else Vector2(3.,2.2))
	mat.set_shader_parameter("chart_side",side)
	mat.set_shader_parameter("urban",data.has("streets") and data.has("widths"))
	if lookup: mat.set_shader_parameter("chart",lookup)
	mat.set_shader_parameter("cover_ready",cover!=null)
	if cover: mat.set_shader_parameter("soil_map",cover)
