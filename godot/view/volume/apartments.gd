extends RefCounted
## Instanced residential mesh family for the metropolitan district.
## The district scales each unit box to its physical footprint and roof
## height. Far and near models use the same outline and damage state.
const Geometry=preload("res://view/volume/geometry.gd")
const Walkup=preload("res://view/volume/moscow_walkup.gd")
const Slab=preload("res://view/volume/moscow_slab.gd")
const Tower=preload("res://view/volume/moscow_tower.gd")
const PanelModel=preload("res://view/volume/moscow_panel.gd")
const Point=preload("res://view/volume/moscow_point.gd")
const Roofscape=preload("res://view/volume/roofscape.gd")
const Courtyard=preload("res://view/volume/moscow_courtyard.gd")
enum Series { STANDARD, WALKUP, SLAB, TOWER, PANEL, POINT }
# Each family has two coordinated finishes. Use vertex paint, shared by
# all instances of a model, including its distant and damaged variants.
const WALLS:=[
	Color("dfc390"),Color("a3b39d"),Color("ae6e52"),Color("d9c8a8"),Color("87a2aa"),
	Color("be886a"),Color("b6b4a8"),Color("934f40"),Color("a9bfaa"),Color("66829a")]
const TRIM:=[
	Color("905943"),Color("597371"),Color("7b4436"),Color("aa8665"),Color("394e58"),
	Color("735148"),Color("828175"),Color("cf9e77"),Color("51746c"),Color("c2cbca")]
const ROOFS:=[
	Color("704836"),Color("586860"),Color("945644"),Color("b5a680"),Color("526a72"),
	Color("65534d"),Color("96938a"),Color("493630"),Color("52716a"),Color("405664")]
const STONE:=Color("696c68")
const SOOT:=Color("383536")
const BAND:=Color("d5d0bd")
const GLASS:=Color("344553")
# Window faces use the otherwise free 64..127 range in the scenery material
# byte. A room keeps its number across camera moves and variable frame rates.
const WINDOW:=64
var vertices:=PackedVector3Array()
var paint:=PackedColorArray()
var indices:=PackedInt32Array()
var glazing:=PackedVector2Array()
# The reusable mesh occupies a unit box. Resolve human-scale parts in
# metres, independently of how wide the authored parcel happens to be.
var metres:=Vector3(48.,12.,20.)

# Refit a self-contained prop around the point at which it touches the slab.
func fit_prop(first:int,pivot:Vector3,source:Vector3,target:Vector3):
	var scale:=target/(source*metres)
	for i in range(first,vertices.size()): vertices[i]=pivot+(vertices[i]-pivot)*scale

func bays(n:Vector3,span:float,pitch:float) -> int:
	return maxi(1,roundi(span*(metres.x if n.z else metres.z)/pitch))

# Local +Z entrance, centred on the original landing. Keep the jambs and
# transoms separate from the moving leaves, even on double-height lobbies.
func entry(x:float,z:float,bottom:float,width:float,state:int,near:bool,trim:Color,glass:Color,height:=2.35) -> float:
	var top:=bottom+height/metres.y
	var half:=width*.5/metres.x
	var u:=-x
	var n:=Vector3.BACK
	var rail:=.085/metres.x
	var frame:=Color("262e30")
	panel(n,z,u-half-rail,u+half+rail,bottom,top+.10/metres.y,trim)
	panel(n,z+.0008,u-half,u+half,bottom,top,frame)
	if state<2:
		for side:float in [-1.,1.]:
			var center:=u+side*half*.5
			var w:=half*.5-rail*.72
			panel(n,z+.0015,center-w,center+w,bottom+.16/metres.y,top-.09/metres.y,glass,WINDOW)
			if near:
				var y:=bottom+.94/metres.y
				panel(n,z+.002,center-w,center+w,y,y+.09/metres.y,trim)
				var handle:=u+side*.155/metres.x
				panel(n,z+.0026,handle-rail*.4,handle+rail*.4,y-.12/metres.y,y+.36/metres.y,Color("d0c7aa"))
	return top

# Front (+Z) and rear (-Z) roller doors use the same truck clearance.
func loading(x:float,z:float,bottom:float,width:float,height:float,state:int,near:bool,trim:Color):
	var n:=Vector3.BACK if z>0. else Vector3.FORWARD
	var u:=-x*n.z
	var half:=width*.5/metres.x
	var top:=bottom+height/metres.y
	var jamb:=.16/metres.x
	var dark:=Color("303636")
	panel(n,absf(z),u-half-jamb,u+half+jamb,bottom,top+.16/metres.y,dark)
	if state>=2: return
	panel(n,absf(z)+.001,u-half,u+half,bottom,top,trim)
	if near:
		for i in range(1,8):
			var y:=lerpf(bottom,top,i*.125)
			panel(n,absf(z)+.002,u-half,u+half,y,y+.045/metres.y,dark)
		for side:float in [-1.,1.]:
			var at:=u+side*(half+jamb*.5)
			panel(n,absf(z)+.002,at-jamb*.5,at+jamb*.5,bottom,bottom+.85/metres.y,Color("c5a256"))

static func profile(size:Vector3,style:int,id:int,precinct:int=0) -> int:
	var ratio:=maxf(size.x,size.y)/minf(size.x,size.y)
	var family:=id%3 if ratio>1.65 else (3 if style==9 else 4)
	var n:=size.z*1.55/3.2
	var floors:=4 if n<6. else (8 if n<10. else (12 if n<14. else (16 if n<18. else 22)))
	var code:=floors*10+family
	# A precinct shares its construction period. The finish bit supplied by the
	# district remains in the units digit, and the floor count stays intact.
	if posmod(hash(precinct),5)==0: return code
	match series(code):
		Series.SLAB: return 1000+code
		Series.TOWER, Series.POINT: return 2000+code
		Series.WALKUP, Series.PANEL: return 3000+code
	return code

static func series(type:int) -> int:
	var family:=type%5
	var floors:=(type%1000)/10
	if floors==4 and family in [0,2]: return Series.WALKUP
	if floors==4 and family==1: return Series.PANEL
	if (floors==8 and family==3) or (floors==12 and family==4): return Series.POINT
	if floors>=8 and family in [1,2]: return Series.SLAB
	if (floors in [12,16] and family==3) or (floors==22 and family==4): return Series.TOWER
	return Series.STANDARD

const BLOCK_NAMES:=["联排公寓","板式高楼","砖楼公寓","塔式住宅","玻璃塔楼"]

static func title(type:int) -> String:
	match series(type):
		Series.WALKUP: return "砖楼公寓"
		Series.SLAB: return "板式高楼"
		Series.TOWER: return "塔式住宅"
		Series.PANEL: return "板式住宅"
		Series.POINT: return "点式住宅"
	if (type%1000)/10==4: return "多层住宅"
	return BLOCK_NAMES[type%5]

# The real footprint stays fixed. Point local +Z toward the nearer street.
# Only square towers may turn 90 degrees. Long blocks can swap sides.
static func street_angle(map,p:Vector2,s:Vector3,fallback:float,yaw:=0.) -> float:
	var shortest:=INF
	var angle:=fallback
	var axes:=[Vector2.RIGHT] if s.y>s.x else [Vector2.DOWN]
	if is_equal_approx(s.x,s.y): axes.append(Vector2.RIGHT)
	for axis:Vector2 in axes:
		for sign_dir in [-1.,1.]:
			var dir:Vector2=axis.rotated(yaw)*sign_dir
			var jump:float=minf(s.x,s.y)*.5+map.pitch*.5
			for step in 6:
				var dist:float=jump+step*map.pitch
				if dist>=shortest: break
				var probe:=p+dir*dist
				if probe.x<0 or probe.x>=map.extent or probe.y<0 or probe.y>=map.extent: break
				if map.tiles[map.index(probe)]!=1: continue
				shortest=dist
				angle=(PI if sign_dir<0 else 0.)+(.5*PI if axis.x and s.x==s.y else 0.)
				break
	return angle

static func door_offset(type:int) -> float:
	if type>=1000: return 0.
	# One of the existing landings; never put a light under a blank pier.
	match series(type):
		Series.WALKUP: return .0 if Walkup.section_count(type%10)==3 else .22
		Series.PANEL: return .1125
	return .0

static func ensure(type:int,state:int,near:bool,kit:=0,size:=Vector3.ZERO) -> String:
	if not near or state>=2: kit=0
	var key:="court_%d_%d_%d"%[type,state,int(near)]
	if kit: key+="_r"+str(kit)
	# Nearby residential blocks share the same components within a small
	# size band. Far roofs and ruins do not need another mesh per lot.
	var span:=Vector3i((size/Vector3(5.,2.,5.)).round())
	if state!=3 and size!=Vector3.ZERO: key+="_%dx%dx%d"%[span.x,span.y,span.z]
	if Geometry.models.has(key): return key
	var maker:=new()
	if size!=Vector3.ZERO: maker.metres=Vector3(span)*Vector3(5.,2.,5.)
	var design:=type/1000
	var floors:=(type%1000)/10
	if design:
		Courtyard.build(maker,design,floors,type%10,state,near)
		if kit: Roofscape.detail(maker,type,kit,state)
		return maker.publish(key)
	match series(type):
		Series.WALKUP: Walkup.build(maker,type/10,type%10,state,near)
		Series.SLAB: Slab.build(maker,type/10,type%10,state,near)
		Series.TOWER: Tower.build(maker,type/10,type%10,state,near)
		Series.PANEL: PanelModel.build(maker,type/10,type%10,state,near)
		Series.POINT: Point.build(maker,type/10,8 if type%10>=5 else 3,state,near)
		_: maker.build(type/10,type%10,state,near)
	if kit: Roofscape.detail(maker,type,kit,state)
	return maker.publish(key)

func publish(key:String) -> String:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	if not glazing.is_empty():
		glazing.resize(vertices.size())
		arrays[Mesh.ARRAY_TEX_UV]=glazing
	arrays[Mesh.ARRAY_COLOR]=paint
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.resource_name=key
	Geometry.models[key]=mesh
	Geometry.weights[key]=indices.size()/3
	return key

# Points on a vertical facade. Tangent follows the same winding as apartments.
# Two triangles cover one floor. Interpolate the true window spacing
# from the close model, filtering to its mean once panes are subpixel.
func window_row(at:Vector3,half:Vector3,up:Vector3,cols:int,wall:Color):
	glazing.resize(vertices.size())
	glazing.append_array(PackedVector2Array([Vector2.ZERO,Vector2(cols,0.),Vector2(cols,1.),Vector2.DOWN]))
	quad(at-half,at+half,at+half+up,at-half+up,wall,151)

func panel(n:Vector3, distance:float, u0:float, u1:float, y0:float, y1:float, color:Color, material:=35):
	var t:=n.cross(Vector3.UP)
	var p:=n*distance
	quad(p+t*u0+Vector3.UP*y0,p+t*u1+Vector3.UP*y0,
		p+t*u1+Vector3.UP*y1,p+t*u0+Vector3.UP*y1,color,material)

# A box aligned to the facade, with its depth measured along the outward normal.
func block(n:Vector3, u:float, distance:float, y:float, width:float, depth:float, height:float, color:Color):
	var p:=n*distance+n.cross(Vector3.UP)*u
	var w:=width if n.z!=0 else depth
	var d:=depth if n.z!=0 else width
	box(p.x,p.z,y,w,d,height,color)

func triangle(a:Vector3,b:Vector3,c:Vector3,col:Color,material:=35):
	var first:=vertices.size()
	col.a=material/255.
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	for i in 3:
		paint.append(col)
		indices.append(first+i)

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,color:Color,material:=35):
	var k:=vertices.size()
	if material==WINDOW: material+=hash((a+c)*.5)&63
	color.a=material/255.
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	vertices.append(d)
	for i in 4: paint.append(color)
	indices.append_array(PackedInt32Array([k,k+1,k+2,k,k+2,k+3]))

func box(x:float,z:float,y:float,w:float,d:float,h:float,col:Color,material:=35):
	var a:=Vector3(x-w*.5,y,z-d*.5)
	var b:=a+Vector3.RIGHT*w
	var c:=b+Vector3.BACK*d
	var q:=a+Vector3.BACK*d
	var up:=Vector3.UP*h
	quad(a,b,b+up,a+up,col,material)
	quad(b,c,c+up,b+up,col,material)
	quad(c,q,q+up,c+up,col,material)
	quad(q,a,a+up,q+up,col,material)
	quad(a+up,b+up,c+up,q+up,col.lightened(.055),material)

func facade(n:Vector3,h:float,cols:int,rows:int,finish:int,stage:int,near:bool):
	var style:=finish%5
	var pane:=Color("274965") if style==4 else GLASS
	var band:Color=WALLS[finish].darkened(.20*stage)
	var axis:=n.cross(Vector3.UP)
	var base:=n*.483
	var step:=h/rows
	var end:=(rows-1 if stage==1 else rows)
	for j in end:
		var y:=(j+.26)*step
		var origin:=base+Vector3.UP*y
		var top:=Vector3.UP*(step*.51)
		if not near:
			window_row(origin,axis*.434,top,cols,band)
			continue
		for i in cols:
			var damaged:=stage>0 and ((i*17+j*7+style)%11<stage or (j>rows*.54 and i<cols*.32))
			var lit:=(i*31+j*13+style*5)%19
			var glass:=SOOT if damaged else (Color("eac994") if lit==0 else pane.lightened(.017*lit))
			var at:=origin+axis*(.90*(i+.5)/cols-.45)
			var half:=axis*(.35 if style==4 else .24)/cols
			quad(at-half,at+half,at+half+top,at-half+top,glass,WINDOW)
			if not damaged and style!=4:
				var bar:=at+n*.002-Vector3.UP*step*.05
				quad(bar-half,bar+half,bar+half+top*.1,bar-half+top*.1,BAND)
				if i%4==1 and cols>=6:
					var ledge:=bar+n*.025
					var w:=half*1.45
					quad(bar-w,bar+w,ledge+w,ledge-w,STONE)
					quad(ledge-w,ledge+w,ledge+w+top*.47,ledge-w+top*.47,TRIM[finish].lightened(.16))
	if cols>=6:
		var strip:=axis*.033
		var cap:=Vector3.UP*h
		for i in [-1,1]:
			var p:Vector3=base+axis*.224*i+n*.005
			quad(p-strip,p+strip,p+strip+cap,p-strip+cap,TRIM[finish])
	var door:=base+n*.004
	var w:=axis*(.92/(metres.x if n.z else metres.z))
	var top:=minf(step*.93,2.24/metres.y)
	quad(door-w,door+w,door+w+Vector3.UP*top,door-w+Vector3.UP*top,SOOT)
	if near:
		var p:=door+Vector3.UP*(top+.15/metres.y)
		quad(p-w*1.5,p+w*1.5,p+w*1.5+n*.065,p-w*1.5+n*.065,BAND)

func roof(h:float,finish:int,stage:int,near:bool):
	var style:=finish%5
	var rim:Color=TRIM[finish]
	var deck:Color=ROOFS[finish] if not stage else SOOT
	var plant:=BAND if not stage else STONE
	box(0,0,h,.997,.997,.019,rim)
	box(0,0,h+.019,.947,.947,.008,deck,41 if style==2 else 35)
	var top:=h+.027
	match style:
		0: # Low central service gallery with a sheet-metal cap.
			box(0,-.08,top,.73,.26,.034,plant)
			box(0,-.08,top+.034,.76,.29,.008,deck.lightened(.17))
		1: # Paired stairwell exits above the long slab.
			for x in [-.252,.252]: box(x,-.09,top,.16,.32,.042,plant)
		2: # Brick flues with a dark coping.
			for x in [-.28,.02,.29]:
				box(x,-.08,top,.074,.18,.042,rim)
				if near: box(x,-.08,top+.042,.084,.20,.005,SOOT)
		3:
			box(.09,-.16,top,.28,.36,.042,plant)
			box(-.16,-.16,top,.22,.36,.028,WALLS[finish])
			box(-.16,-.16,top+.028,.24,.39,.004,rim)
		4:
			box(.09,-.16,top,.28,.36,.042,plant)
			box(.09,-.16,top+.042,.22,.30,.025,rim)
	if not near: return
	for side in [-1.,1.]:
		box(side*.474,0,h+.025,.014,.96,.012,plant)
		box(0,side*.474,h+.025,.96,.014,.012,plant)
	# Small vents only at inspection distance. Leave the ridge clear.
	for i in (5 if style>=3 else 3):
		var x:=i*.15-.31
		box(x,.28,top,.085,.115,.018,Color("898d89"))
		box(x,.28,top+.018,.061,.084,.002,STONE)
	box(-.38,-.35,h+.026,.009,.009,.097,SOOT)
	box(-.38,-.35,h+.103,.08,.012,.004,SOOT)

func ruin(tone:Color,near:bool):
	# Low rubble retains the original footprint but opens the street.
	box(0,0,-.015,.91,.88,.039,SOOT)
	for j in (21 if near else 9):
		var x:=fposmod(j*.293,.78)-.39
		var z:=fposmod(j*.482,.77)-.38
		box(x,z,.02,.19,.17,.018+fposmod(j*.047,.059),tone.darkened(.4+.046*(j%6)))

func build(rows:int,finish:int,stage:int,near:bool):
	var style:=finish%5
	var tone:Color=WALLS[finish]
	var h:=.94
	if stage==3:
		ruin(tone,near)
		return
	if stage==2:
		rows=maxi(2,roundi(rows*.65))
		h=.62
		tone=tone.darkened(.38)
	elif stage==1: tone=tone.darkened(.2)
	box(0,0,-.015,.96,.96,h+.015,tone,39 if style==2 else 35)
	box(0,0,-.018,.974,.974,.018+.16*h/rows,STONE)
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT,Vector3.BACK,Vector3.FORWARD]:
		var cols:=6 if style>=3 else (11 if n.z else 4)
		facade(n,h,cols,rows,finish,stage,near)
	if stage<2:
		roof(h,finish,stage,near)
	else:
		box(0,0,h,.954,.95,.015,SOOT)
		for k in 5:
			var level:=.045+.042*((3*k+style)%5)
			box(k*.187-.374,-.46,h+.015,.181,.033,level,tone)
			box(k*.184-.37,.15,h+.015,.167,.39,level*.41,STONE)
	if stage:
		for i in 9:
			box(.145*fposmod(i*1.71,5.)-.35,.47,h*.60,.075,.055,.055+.047*(i%4),SOOT)
