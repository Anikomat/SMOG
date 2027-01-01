extends RefCounted
## Formal civic gardens. Placements follow the parterres in moscow.cjs.
const Paint=preload("res://view/volume/apartments.gd")
const Geom=preload("res://view/volume/geometry.gd")
const SQ:=1.41421356237
const UP:=1.15470053838
const BUCKET:=40.
const STONE:=Color("b6aa91")
const EDGE:=Color("d1c4a6")
const BASE:=Color("817d70")
const BRONZE:=Color("836640")
const PATINA:=Color("54766a")
const GOLD:=Color("b29761")
const IRON:=Color("384743")
const LEAF:=Color("53683c")
const LEAF2:=Color("74834a")
const WATER:=Color("398caa")
var field
var geometry:Geom
var triangles:=0
var groups:=0
var bins:Dictionary={}
var bounds:=Rect2i()
var last:=Rect2i()
var level:=-1

func _init(root:Node3D,view,structures:ShaderMaterial):
	field=view
	geometry=Geom.new(root,structures)
	if not field.landscape.data.get("city_blocks",false): return
	# The fountain occupies the center of the northern octagonal bed.
	place("fountain",Vector2(2000,1847),0.,Vector3.ONE)
	# Follow the eight diamond-shaped beds in the baked plaza texture.
	for i in 8:
		var a:=i*PI/4.
		place("petal_%d"%(i%2),Vector2(2000,1847),a,Vector3.ONE)
		for j in range(-2,3):
			shrub(Vector2(2000,1847)+Vector2(22.8,3.5*j).rotated(a),1.38)
	for sx:float in [-1.,1.]:
		for sy:float in [-1.,1.]:
			var origin:=Vector2(2000,1847)
			for j in 5:
				shrub(origin+Vector2(sx*(48+j*4),sy*6.4),1.20)
			for j in 6:
				shrub(origin+Vector2(sx*16.4,sy*(34+j*4)),1.23)
			# Flower ribbons follow the two planted borders inside each quadrant.
			flowers_along(origin+Vector2(sx*20,sy*40),origin+Vector2(sx*20,sy*50),1)
			flowers_along(origin+Vector2(sx*21,sy*50),origin+Vector2(sx*47,sy*50),1)
			flowers_along(origin+Vector2(sx*42,sy*12),origin+Vector2(sx*62,sy*12),2)
			flowers_along(origin+Vector2(sx*62,sy*16),origin+Vector2(sx*62,sy*35),2)
		for y:float in [-43.,-22.,22.,43.]:
			place("lantern",Vector2(2000+sx*12.,1847+y),0.,Vector3.ONE)
	for sx:float in [-1.,1.]:
		for x:float in [20.,46.]:
			var width:=18. if x==20. else 21.
			for y:float in [-49.,-31.,28.]:
				var center:=Vector2(2000+sx*(x+width*.5),2149+y+6.)
				# The raised flower beds occupy the inner rectangles of each lawn.
				place("bed",center,0.,Vector3((width-12.)/8.,1.,6./5.))
			for j in 6:
				shrub(Vector2(2000+sx*(x+1+j*(width-2.)/5.),2149+50.),1.42)
			for j in 10:
				shrub(Vector2(2000+sx*(x-.65),2149-53.+j*4.4),1.03)
		for i in 5:
			shrub(Vector2(2000+sx*(23+i*10),2149+4.5),1.85)
		for y:float in [-45.,-27.,-9.,9.,27.,45.]:
			place("bench",Vector2(2000+sx*11.,2149+y),PI*.5,Vector3.ONE)
		for y:float in [-56.,-20.,20.,56.]:
			place("lantern",Vector2(2000+sx*42.,2149+y),0.,Vector3.ONE)

func flowers_along(a:Vector2,b:Vector2,tone:int):
	var n:=maxi(1,roundi(a.distance_to(b)/1.6))
	for i in n:
		var p:=a.lerp(b,(i+.5)/n)
		place("flowers_%d"%tone,p,0.,Vector3.ONE)

func shrub(p:Vector2,r:float):
	place("hedge",p,0.,Vector3(r,1.,r))

func place(key:String,p:Vector2,angle:float,size:Vector3):
	p*=field.map.world_scale
	var h:float=field.map.lift(p)*UP-.035
	var basis:=Basis(Vector3.UP,-angle)*Basis.from_scale(size)
	if key=="bench": basis*=float(field.METRE)*.68
	var t:=Transform3D(basis,Vector3(p.x*SQ,h,p.y*SQ))
	var projected:Vector2=field.flat(p)-Vector2(0.,h/UP)
	var bin:=Vector2i((projected/BUCKET).floor())
	if not bins.has(bin):
		bins[bin]=[]
		var cell:=Rect2i(bin,Vector2i.ONE)
		bounds=cell if not bounds.has_area() else bounds.merge(cell)
	bins[bin].append([key,t])

func update(rect:Rect2,zoom:float):
	var lo:=Vector2i(((rect.position-Vector2(40.,22.))/BUCKET).floor())
	var hi:=Vector2i(((rect.end+Vector2(40.,24.))/BUCKET).ceil())
	var area:=bounds if zoom<.5 else Rect2i(lo,hi-lo).intersection(bounds)
	var z:float=zoom*field.map.world_scale
	var target:=2 if z>3.2 else (1 if z>1.05 else 0)
	if area==last and target==level: return
	last=area
	level=target
	geometry.begin()
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			for rec:Array in bins.get(Vector2i(x,y),[]):
				var key:String=rec[0]
				if target==0 and key not in ["fountain","bed"]: continue
				if target==1 and key.begins_with("flowers"): continue
				geometry.add(lod_key(key,target),rec[1],Color(1.,0.,0.,0.))
	geometry.finish()
	triangles=geometry.triangles
	groups=geometry.groups

static func lod_key(key:String,lod:int) -> String:
	ensure(key,lod)
	return "promenade_"+key+"_"+str(lod)

static func ensure(key:String,lod:=2):
	var name:="promenade_"+key+"_"+str(lod)
	if Geom.models.has(name): return
	var m:=Paint.new()
	if key=="fountain": fountain(m,lod)
	elif key.begins_with("petal"): parterre(m,int(key.get_slice("_",1)),lod)
	elif key=="hedge": hedge(m,lod)
	elif key=="bed": bed(m,lod)
	elif key=="lantern": lantern(m,lod)
	elif key=="bench": bench(m,lod)
	elif key.begins_with("flowers"): bloom(m,Vector3.ZERO,int(key.get_slice("_",1)),lod)
	m.publish(name)

# Lathed polygon profiles retain crisp stone and cast-metal edges.
static func profile(m,points:Array,n:int,col:Color,kind:=35):
	for j in range(points.size()-1):
		var a:=Vector2(float(points[j][0]),float(points[j][1]))
		var b:=Vector2(float(points[j+1][0]),float(points[j+1][1]))
		for i in n:
			var t:=TAU*(i+.5)/n
			var u:=TAU*(i+1.5)/n
			m.quad(Vector3(cos(t)*a.x,a.y,sin(t)*a.x),
				Vector3(cos(u)*a.x,a.y,sin(u)*a.x),
				Vector3(cos(u)*b.x,b.y,sin(u)*b.x),
				Vector3(cos(t)*b.x,b.y,sin(t)*b.x),col,kind)

static func disk(m,r:float,h:float,n:int,c:Color,kind:=35):
	for i in n:
		var a:=TAU*(i+.5)/n
		var b:=TAU*(i+1.5)/n
		m.triangle(Vector3(0,h,0),Vector3(cos(a)*r,h,sin(a)*r),Vector3(cos(b)*r,h,sin(b)*r),c,kind)

static func tube(m,a:Vector3,b:Vector3,r:float,s:float,col:Color,n:=6,kind:=38):
	var axis:=(b-a).normalized()
	var u:=axis.cross(Vector3.RIGHT if absf(axis.x)<.8 else Vector3.BACK).normalized()
	var v:=axis.cross(u)
	for i in n:
		var d:=u*cos(TAU*i/n)+v*sin(TAU*i/n)
		var e:=u*cos(TAU*(i+1)/n)+v*sin(TAU*(i+1)/n)
		m.quad(a+d*r,a+e*r,b+e*s,b+d*s,col,kind)
		m.triangle(b,b+d*s,b+e*s,col,kind)

static func fountain(m,lod:int):
	# Three granite steps, a hollow parapet and a blue water surface.
	profile(m,[[6.65,0.],[6.65,.13],[6.20,.13],[6.20,.27],[5.80,.27],[5.80,.41],[5.42,.41],[5.42,.91],[5.56,.91],[5.56,1.04],[4.95,1.04],[4.95,.57]],8,STONE)
	profile(m,[[5.46,.49],[5.46,.56]],8,BASE)
	profile(m,[[5.57,.92],[5.57,.99]],8,EDGE)
	disk(m,4.98,.69,8,WATER,37)
	if lod>0:
		for r:float in [2.8,4.15]:
			profile(m,[[r,.701],[r+.035,.704]],16,Color("77b8c4"),37)
	profile(m,[[1.28,.69],[1.28,.92],[1.05,.99],[.92,1.22],[.60,1.40],[.45,2.00],[.52,2.19],[.90,2.32],[1.57,2.56],[1.65,2.74],[1.68,2.83],[1.47,2.83],[1.39,2.65],[.51,2.48]],8,BRONZE,38)
	profile(m,[[1.64,2.73],[1.70,2.77],[1.70,2.83]],8,GOLD,38)
	disk(m,1.44,2.70,8,WATER,37)
	profile(m,[[.26,2.69],[.22,3.03],[.34,3.17],[.19,3.34],[.08,3.65],[0.,3.74]],8,PATINA,38)
	if lod<1: return
	for i in 8:
		var a:=TAU*i/8.
		var dir:=Vector3(cos(a),0.,sin(a))
		# Cast ribs and small water jets descending from the bowl.
		tube(m,dir*.56+Vector3.UP*2.22,dir*1.56+Vector3.UP*2.69,.035,.045,GOLD,5)
		if lod==2:
			var prev:=dir*1.63+Vector3.UP*2.72
			for k in range(1,6):
				var t:=k/5.
				var next:=dir*(1.63+1.20*t)+Vector3.UP*(2.72+.22*t-2.24*t*t)
				tube(m,prev,next,.035,.027,Color("8bc5ce"),4,37)
				prev=next

static func hedge(m,lod:int):
	# Low clipped crowns above a woody, slightly tapered trunk.
	tube(m,Vector3(0,0,0),Vector3(0,.55,0),.13,.09,BRONZE,5)
	profile(m,[[.63,.30],[.92,.48],[.95,.88],[.76,1.12],[.36,1.22],[0.,1.23]],8 if lod>0 else 6,LEAF,32)
	if lod==2:
		for i in 7:
			var a:=TAU*i/7.
			var p:=Vector3(cos(a)*.64,.88+.08*sin(a*3.),sin(a)*.64)
			tube(m,p-Vector3.UP*.04,p+Vector3.UP*.12,.17,.05,LEAF2,5,32)

static func bloom(m,p:Vector3,tone:int,lod:int):
	var col:Color=[Color("c96c56"),Color("d5ad55"),Color("bd7895")][posmod(tone,3)]
	var h:=.38 if lod==2 else .32
	tube(m,p,p+Vector3.UP*h,.028,.020,LEAF,4,32)
	var center:=p+Vector3.UP*h
	for i in 5:
		var a:=TAU*i/5.
		var b:=TAU*(i+1)/5.
		m.triangle(center,center+Vector3(cos(a)*.16,.035,sin(a)*.16),center+Vector3(cos(b)*.16,.035,sin(b)*.16),col,35)

static func parterre(m,tone:int,lod:int):
	var unit:=1.25*SQ
	var rim:=[Vector2(4.,0.),Vector2(14.,-4.2),Vector2(17.,0.),Vector2(14.,4.2)]
	for i in 4:
		var a:Vector2=rim[i]*unit
		var b:Vector2=rim[(i+1)%4]*unit
		tube(m,Vector3(a.x,.14,a.y),Vector3(b.x,.14,b.y),.155,.155,EDGE,5,35)
	var rng:=RandomNumberGenerator.new()
	rng.seed=5712+tone
	for i in range(1,21):
		var x:=4.+i*.60
		var half:=minf((x-4.)*.42,(17.-x)*1.4)-.30
		var n:=floori(half/.56)
		for j in range(-n,n+1):
			var p:=Vector3(x+rng.randf_range(-.10,.10),0.,j*.56+rng.randf_range(-.08,.08))*unit
			var h:=rng.randf_range(.23,.46)
			tube(m,p,p+Vector3.UP*h,.57,.39,LEAF.lerp(LEAF2,rng.randf()),5,32)
			if lod==2:
				for s:float in [-1.,1.]:
					bloom(m,p+Vector3(.12*s,h*.51,.11*s),1 if absi(j)==n else tone*2,lod)

static func bed(m,lod:int):
	m.box(0.,0.,0.,8.,5.,.26,BASE)
	m.box(0.,0.,.26,7.82,4.82,.10,EDGE)
	m.box(0.,0.,.36,7.40,4.40,.045,Color("65533b"))
	var nx:=8 if lod==2 else 4
	var nz:=5 if lod==2 else 3
	for i in nx:
		for j in nz:
			var p:=Vector3(-3.35+(i+.5)*6.7/nx,.41,-1.9+(j+.5)*3.8/nz)
			bloom(m,p,(i+j*2)%3,lod)

static func lantern(m,lod:int):
	m.box(0.,0.,0.,.72,.72,.19,BASE)
	profile(m,[[.31,.19],[.31,.31],[.23,.39],[.19,.82],[.13,.94],[.09,3.62],[.18,3.70],[.18,3.78]],8,IRON,38)
	if lod==0:
		m.box(0.,0.,3.78,.63,.63,.72,Color("d3ad72"),36)
		m.box(0.,0.,4.50,.77,.77,.12,IRON,38)
		return
	profile(m,[[.12,3.75],[.36,3.93],[.29,3.98]],6,IRON,38)
	profile(m,[[.27,3.98],[.37,4.55]],6,Color("d6b87a"),36)
	for i in 6:
		var a:=TAU*(i+.5)/6.
		var v:=Vector3(cos(a),0.,sin(a))
		tube(m,v*.27+Vector3.UP*3.98,v*.37+Vector3.UP*4.55,.025,.025,IRON,4)
	profile(m,[[.44,4.55],[.44,4.63],[.13,4.83],[.10,4.91],[0.,5.02]],6,IRON,38)

static func bench(m,lod:int):
	# Slatted timber seats on paired cast iron feet.
	for x:float in [-1.65,1.65]:
		m.box(x,0.,0.,.28,.94,.13,BASE)
		m.box(x,0.,.13,.14,.70,.54,IRON,38)
		if lod>0: tube(m,Vector3(x,.49,-.34),Vector3(x,1.38,-.53),.07,.06,IRON)
	for j in 4:
		m.box(0.,-.32+j*.215,.66,4.25,.17,.10,Color("927449"),40)
	if lod>0:
		for j in 3:
			m.box(0.,-.47-j*.035,.89+j*.20,4.25,.10,.15,Color("927449"),40)
