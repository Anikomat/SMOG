extends RefCounted
## Immutable records are Vector4(world x, world y, core radius, impact tick).
## All renderers use the same bowl and ejecta profile as the gameplay grid.
const CLEAR:=1.5
const PIT_RADIUS:=.42
const EDGE:=1.16
const DEPTH:=9.
const ASH:=1.65
const BIN:=128.

static func lift(f:float) -> float:
	if f>=EDGE: return 0.
	return -DEPTH*(1.-smoothstep(.03,.84,f))+1.65*smoothstep(.63,.89,f)*(1.-smoothstep(.89,EDGE,f))

# Keep the two closest profiles at each sample. Overlaps still deepen the
# bowl, but a long match cannot turn it into a vertical shaft or unbounded
# ridge. The result is independent of shot order and stays continuous.
static func include_ratio(pair:Vector2,f:float) -> Vector2:
	return Vector2(f,pair.x) if f<pair.x else Vector2(pair.x,minf(f,pair.y))

static func displacement(p:Vector2,craters:PackedVector4Array) -> float:
	var pair:=Vector2.INF
	for c in craters:
		var d2:=p.distance_squared_to(Vector2(c.x,c.y))
		if d2<c.z*c.z*EDGE*EDGE: pair=include_ratio(pair,sqrt(d2)/c.z)
	return lift(pair.x)+lift(pair.y)

static func swept(p:Vector2,craters:PackedVector4Array,born:=-1) -> bool:
	for c in craters:
		if c.w>=born and p.distance_squared_to(Vector2(c.x,c.y))<=c.z*c.z*CLEAR*CLEAR: return true
	return false

# Display-only, shared by the ground and bridge deck. Allocate on first
# impact. The packed CPU heights and the texture use the same exact 1/64
# steps. GBA describes the nearest ash pattern relative to the texel.
var pitch:float
var width:int
var image:Image
var heights:=PackedFloat32Array()
var nearest:={}
var bins:={}
var records:=PackedVector4Array()

func _init(extent:int):
	pitch=maxf(2.,ceilf(extent/1250.))
	width=ceili(extent/pitch)+1
	image=Image.create(width,width,false,Image.FORMAT_RGBAH)
	heights.resize(width*width)

func sync(events:PackedVector4Array):
	var start:=records.size()
	if start>0 and (events.size()<start or events.slice(0,start)!=records):
		start=0
		heights.fill(0.)
		image.fill(Color(0,0,0,0))
		nearest.clear()
		bins.clear()
	for i in range(start,events.size()):
		stamp(events[i])
	records=events.duplicate()

func stamp(event:Vector4):
	var center:=Vector2(event.x,event.y)
	var radius:=event.z
	var reach:=Vector2.ONE*(radius*ASH+pitch)
	var lo:=Vector2i(((center-reach)/BIN).floor())
	var hi:=Vector2i(((center+reach)/BIN).floor())
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var key:=Vector2i(x,y)
			if not bins.has(key): bins[key]=[]
			bins[key].append(event)
	lo=Vector2i(((center-reach)/pitch).floor()).clampi(0,width-1)
	hi=Vector2i(((center+reach)/pitch).ceil()).clampi(0,width-1)
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var offset:=center-Vector2(x,y)*pitch
			var f:=offset.length()/radius
			if f>ASH+pitch/radius: continue
			var k:=x+y*width
			var old:Vector2=nearest.get(k,Vector2.INF)
			if f>=old.y: continue
			var pair:=include_ratio(old,f)
			nearest[k]=pair
			var shift:=roundf((lift(pair.x)+lift(pair.y))*64.)/64.
			heights[k]=shift
			var value:=Color(shift,offset.x,offset.y,radius)
			if f>=old.x:
				value=image.get_pixel(x,y)
				value.r=shift
			image.set_pixel(x,y,value)

func cleared(p:Vector2) -> bool:
	for c:Vector4 in bins.get(Vector2i((p/BIN).floor()),[]):
		if p.distance_squared_to(Vector2(c.x,c.y))<=c.z*c.z*CLEAR*CLEAR: return true
	return false

func sample(p:Vector2) -> float:
	var q:=(p/pitch).clampf(0,width-1)
	var x:=mini(int(q.x),width-2)
	var y:=mini(int(q.y),width-2)
	var k:=x+y*width
	return lerpf(lerpf(heights[k],heights[k+1],q.x-x),lerpf(heights[k+width],heights[k+width+1],q.x-x),q.y-y)
