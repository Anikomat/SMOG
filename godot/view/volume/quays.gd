extends RefCounted
## Stone embankments, river stairs and ironwork on the Moscow channel.
## Local +Z faces the promenade. The sloping face extends toward the water.
const Paint=preload("res://view/volume/apartments.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const SQ:=1.41421356237
const UP:=1.15470053838
const LENGTH:=40.
const BUCKET:=40.
const STONE:=Color("a39988")
const FACE:=Color("897f71")
const CAP:=Color("bdb09c")
const DARK:=Color("605d53")
const IRON:=Color("414e4c")
const BRONZE:=Color("74694e")
var view
var geometry:Geometry
var triangles:=0
var groups:=0
var records:Array=[]
var bins:Dictionary={}
var bounds:=Rect2i()
var last:=Rect2i()
var level:=-1

func _init(stage:Node3D,field,structures:ShaderMaterial,ground:Dictionary):
	view=field
	geometry=Geometry.new(stage,structures)
	# The channel alignment belongs to the Moscow source map. Other maps
	# have no corresponding embankment.
	if not ground.get("industrial",false) or int(field.map.source_extent)!=4000: return
	build()

static func smooth(t:float) -> float:
	var u:=clampf(t,0.,1.)
	return u*u*(3.-2.*u)

static func axis(y:float) -> float:
	if y<680.: return 2980.-772.*smooth((680.-y)/555.)
	if y<1080.: return 2980.-20.*smooth((y-765.)/315.)
	if y>3320.: return 2900.+270.*smooth((y-3320.)/615.)
	if y>2840.: return 2960.-60.*smooth((y-2840.)/390.)
	return 2960.+24.*smooth((y-1240.)/330.)-48.*smooth((y-1610.)/340.)+24.*smooth((y-2050.)/490.)

static func half_width(y:float) -> float:
	var d:=INF
	for c:float in [720.,1200.,2000.,2800.,3280.]: d=minf(d,absf(y-c))
	return 36.+smooth((d-45.)/125.)*(12.+6.*sin(y/49.)+7.*cos(y/125.))

static func bank(y:float,side:float) -> Vector2:
	return Vector2(axis(y)+side*half_width(y),y)

func record(kind:int,p:Vector2,dir:Vector2,length:float,grounded:=false):
	var scale:float=view.map.world_scale
	var q:=p*scale
	if q.x<0. or q.y<0. or q.x>=view.map.extent or q.y>=view.map.extent: return
	# A single coping height joins consecutive spans across the
	# stepped 20 m relief samples and exposes five treads above water.
	var h:=2.04
	if grounded:
		h=view.map.lift(q)*UP-.04
	var basis:=Basis(Vector3.UP,-dir.angle())*Basis.from_scale(Vector3(length,1.,1.))
	# Keep the continuous embankment and stairs aligned to the survey.
	if kind==5: basis*=float(view.METRE)*.80
	elif kind==4: basis*=float(view.METRE)
	var t:=Transform3D(basis,Vector3(q.x*SQ,h,q.y*SQ))
	var projected:Vector2=view.flat(q)-Vector2(0.,h/UP)
	var key:=Vector2i((projected/BUCKET).floor())
	if not bins.has(key): bins[key]=[]
	bins[key].append(records.size())
	records.append({"kind":kind,"transform":t})
	var cell:=Rect2i(key,Vector2i.ONE)
	bounds=cell if not bounds.has_area() else bounds.merge(cell)

func build():
	# Keep the approaches and bridge decks clear. A few river landings
	# interrupt the railing; the stairs run down toward the water.
	var crossings:=[720.,1200.,2000.,2800.,3280.]
	for side:float in [-1.,1.]:
		var landings:Array=[]
		for y in range(1100+(42 if side>0. else 0),2900,180):
			var clear:=true
			for c:float in crossings:
				if absf(y-c)<36.: clear=false
			if clear: landings.append(float(y))
		var cuts:Array=[1060.,2940.]
		for c:float in crossings:
			if c<1060. or c>2940.: continue
			cuts.append(c-23.)
			cuts.append(c+23.)
		for c:float in landings:
			cuts.append(c-1.75)
			cuts.append(c+1.75)
		cuts.sort()
		for k in range(cuts.size()-1):
			var a:float=cuts[k]
			var b:float=cuts[k+1]
			var mid:=(a+b)*.5
			var gap:=false
			for c:float in crossings:
				if absf(mid-c)<23.: gap=true
			for c:float in landings:
				if absf(mid-c)<1.75: gap=true
			if gap: continue
			var n:=ceili((b-a)/18.)
			for j in n:
				var y0:=lerpf(a,b,float(j)/n)
				var y1:=lerpf(a,b,float(j+1)/n)
				# Orient local +Z toward the promenade on either bank.
				var p0:=bank(y0,side)
				var p1:=bank(y1,side)
				var dir:Vector2=(p1-p0).normalized()*(-1. if side>0. else 1.)
				var p:Vector2=(p0+p1)*.5
				var len:float=p0.distance_to(p1)*scale_world()*SQ
				record(0,p,dir,len/LENGTH)
				if j%3==1:
					record(2,p+Vector2(side*1.6,0.),dir,1.)
		for y:float in landings:
			var p:=bank(y,side)
			var dir:Vector2=(bank(y+.1,side)-bank(y-.1,side)).normalized()*(-1. if side>0. else 1.)
			record(1,p,dir,1.)
		# Outer reaches retain a low, planted shore.
		for y in range(8,3992,8):
			var yy:=float(y)
			if crossings.any(func(c): return absf(yy-c)<32.): continue
			var p:=bank(yy,side)
			var tangent:Vector2=(bank(yy+.1,side)-bank(yy-.1,side)).normalized()*(-1. if side>0. else 1.)
			if yy<1056. or yy>2944.:
				record(6,p+Vector2(-side*.65,0.),tangent,1.,true)
				if y%24==0:
					record(7,p+Vector2(side*1.8,0.),tangent,1.,true)
			else:
				# Trees occupy the line seven source units inland.
				if y%32==0:
					record(5,p+Vector2(side*3.5,0.),tangent,1.,true)
				if y%48==0:
					record(4,p+Vector2(side*10.,0.),tangent,1.,true)
		# Bridgehead pylons and lamps stand beyond the roadway.
		for c:float in crossings:
			var road_half:=16. if c==2000. else 11.
			for sign_y:float in [-1.,1.]:
				var yy:=c+sign_y*(road_half+5.)
				var p:=bank(yy,side)
				var tangent:Vector2=(bank(yy+.1,side)-bank(yy-.1,side)).normalized()*(-1. if side>0. else 1.)
				record(3,p+Vector2(side*2.,0.),tangent,1.,true)
				record(4,p+Vector2(side*10.,sign_y*3.),tangent,1.,true)

func scale_world() -> float:
	return view.map.world_scale

static func member(m,a:Vector3,b:Vector3,r:float,col:Color):
	var d:Vector3=(b-a).normalized()
	var u:=d.cross(Vector3.UP)
	if u.length_squared()<.01: u=d.cross(Vector3.RIGHT)
	u=u.normalized()*r
	var v:=d.cross(u).normalized()*r
	var corners:=[u+v,-u+v,-u-v,u-v]
	for i in 4:
		var j:=(i+1)%4
		m.quad(a+corners[i],a+corners[j],b+corners[j],b+corners[i],col,38)
	m.quad(b+corners[0],b+corners[1],b+corners[2],b+corners[3],col,38)

static func wall(m,detail:int):
	# Continuous batter, a broad granite coping and a low stone plinth.
	var x0:=-LENGTH*.5
	var x1:=LENGTH*.5
	var a:=Vector3(x0,-2.8,-3.5)
	var b:=Vector3(x1,-2.8,-3.5)
	var c:=Vector3(x1,.07,-.38)
	var d:=Vector3(x0,.07,-.38)
	m.quad(a,b,c,d,FACE)
	m.box(0.,3.31,-2.4,LENGTH+.035,6.,2.45,STONE)
	m.quad(Vector3(x0,.05,6.3),Vector3(x1,.05,6.3),Vector3(x1,-2.45,10.),Vector3(x0,-2.45,10.),STONE)
	m.quad(d,c,Vector3(x1,.07,.85),Vector3(x0,.07,.85),STONE)
	m.box(0.,.16,.06,LENGTH,1.08,.18,CAP)
	m.box(0.,.16,.24,LENGTH,.58,.32,STONE)
	if detail>0:
		# Staggered dressed blocks follow the batter. Recessed joints
		# expose the darker continuous face underneath.
		for row in 4:
			var t0:=(row+.045)/4.
			var t1:=(row+.955)/4.
			var z0:=lerpf(-3.5,-.38,t0)-.018
			var z1:=lerpf(-3.5,-.38,t1)-.018
			var h0:=lerpf(-2.8,.07,t0)
			var h1:=lerpf(-2.8,.07,t1)
			for i in range(-1,11):
				var u:=maxf(x0,x0+i*4.+(2. if row%2 else 0.)+.035)
				var v:=minf(x1,x0+(i+1)*4.+(2. if row%2 else 0.)-.035)
				if v<=u: continue
				var col:=STONE.darkened(.08+float(posmod(i*7+row*3,5))*.018)
				m.quad(Vector3(u,h0,z0),Vector3(v,h0,z0),Vector3(v,h1,z1),Vector3(u,h1,z1),col)
	# Posts and rails remain visible in the middle distance.
	for y:float in [.83,1.52]:
		m.box(0.,.16,y,LENGTH,.085,.09,IRON,38)
	var posts:=8
	for i in posts:
		var x:=x0+LENGTH*i/posts
		m.box(x,.16,.54,.17,.17,1.15,IRON,38)
		if detail>0:
			m.box(x,.16,1.65,.25,.25,.13,CAP)
			for j in 3:
				var u:=x+(j+1)*LENGTH/posts/4.
				m.box(u,.16,.58,.065,.065,.95,IRON,38)
				if detail>1:
					m.box(u,.16,1.46,.11,.11,.15,BRONZE,38)

static func stairs(m,detail:int):
	# The landing spans the break in the coping. Six broad treads
	# descend toward the water and terminate in a small apron.
	m.box(0.,3.3,-2.4,6.22,6.,2.45,STONE)
	m.box(0.,.18,-.23,7.7,1.55,.48,CAP)
	for i in 6:
		var z:=-.68-(i+.5)*.55
		var top:=.02-(i+1)*.34
		m.box(0.,z,-3.05,5.8,.56,top+3.05,STONE)
		m.box(0.,z,top-.08,5.93,.56,.09,CAP)
	m.box(0.,-4.34,-3.05,6.3,1.12,1.01,DARK)
	m.box(0.,-4.34,-2.08,6.3,1.12,.08,CAP)
	for x:float in [-3.27,3.27]:
		for i in 6:
			var z:=-.68-(i+.5)*.55
			var top:=.42-i*.34
			m.box(x,z,-3.05,.54,.56,top+3.05,FACE)
			m.box(x,z,top-.04,.65,.56,.12,CAP)
		if detail>0:
			var a:=Vector3(x,1.48,.20)
			var b:=Vector3(x,-.52,-3.55)
			member(m,a,b,.055,IRON)
			for i in 3:
				var t:=float(i)/2.
				var top:=a.lerp(b,t)
				member(m,top-Vector3.UP*1.05,top,.055,IRON)

static func bollard(m,detail:int):
	m.box(0.,0.,-.08,.82,.82,.18,DARK)
	m.box(0.,0.,.10,.62,.62,.12,STONE)
	m.box(0.,0.,.21,.32,.32,.65,IRON,38)
	m.box(0.,0.,.78,.64,.44,.19,IRON,38)
	if detail>0:
		for x:float in [-.23,.23]:
			for z:float in [-.23,.23]:
				m.box(x,z,.22,.09,.09,.08,BRONZE,38)

# Granite bridge markers with a tapered shaft and bronze inset panels.
static func pylon(m,detail:int):
	m.box(0.,0.,-.35,2.5,2.5,.65,DARK)
	m.box(0.,0.,.30,2.15,2.15,.27,CAP)
	m.box(0.,0.,.57,1.70,1.70,.76,STONE)
	m.box(0.,0.,1.33,1.95,1.95,.18,CAP)
	var low:=[Vector3(-.72,1.51,-.72),Vector3(.72,1.51,-.72),Vector3(.72,1.51,.72),Vector3(-.72,1.51,.72)]
	var high:=[Vector3(-.46,4.25,-.46),Vector3(.46,4.25,-.46),Vector3(.46,4.25,.46),Vector3(-.46,4.25,.46)]
	for i in 4:
		var j:=(i+1)%4
		m.quad(low[i],low[j],high[j],high[i],STONE)
	m.box(0.,0.,4.25,1.16,1.16,.20,CAP)
	m.box(0.,0.,4.45,.78,.78,.35,BRONZE,38)
	if detail>0:
		for z:float in [-.86,.86]:
			m.box(0.,z,.78,.72,.045,.39,BRONZE,38)

# Cast iron lamps with a framed warm glass lantern.
static func lamp(m,detail:int):
	m.box(0.,0.,-.25,.9,.9,.42,STONE)
	m.box(0.,0.,.17,.50,.50,.52,IRON,38)
	m.box(0.,0.,.69,.20,.20,3.85,IRON,38)
	m.box(0.,0.,4.35,.65,.65,.16,BRONZE,38)
	m.box(0.,0.,4.51,.54,.54,.88,Color("c6b782"))
	m.box(0.,0.,5.39,.83,.83,.18,IRON,38)
	m.box(0.,0.,5.57,.42,.42,.20,IRON,38)
	if detail>0:
		for x:float in [-.26,.26]:
			for z:float in [-.26,.26]: m.box(x,z,4.51,.065,.065,.88,IRON,38)

static func bench(m,detail:int):
	var wood:=Color("88674e")
	for x:float in [-.95,.95]:
		m.box(x,0.,-.14,.25,.77,.70,IRON,38)
		m.box(x,.33,.50,.13,.13,.80,IRON,38)
	for j in 4:
		m.box(0.,-.32+j*.21,.55,2.65,.17,.12,wood)
	for j in 3:
		m.box(0.,.35,.78+j*.21,2.65,.12,.16,wood)
	if detail>1:
		for x:float in [-1.08,1.08]: m.box(x,0.,.90,.10,.70,.10,IRON,38)

# Irregular, low faceted shoreline stones. The base penetrates the bank.
static func cobbles(m,detail:int):
	for k in 3:
		var x:=-1.5+k*1.42
		var z:=sin(k*2.7)*.38
		var col:=FACE.lightened(.035*k)
		var n:=5 if detail>0 else 4
		for i in n:
			var a:=TAU*i/n
			var b:=TAU*(i+1)/n
			var u:=Vector3(x+cos(a)*.85,-.32,z+sin(a)*.59)
			var v:=Vector3(x+cos(b)*.85,-.32,z+sin(b)*.59)
			var t:=Vector3(x+cos(a)*.47,.34+k*.13,z+sin(a)*.36)
			var w:=Vector3(x+cos(b)*.47,.34+k*.13,z+sin(b)*.36)
			m.quad(u,v,w,t,col)
			m.triangle(t,w,Vector3(x,.48+k*.13,z),col.lightened(.04))

static func reeds(m,detail:int):
	var leaf:=Color("69784e")
	var n:=15 if detail>0 else 7
	for i in n:
		var a:=i*2.39996
		var r:=sqrt(float(i)/n)*.85
		var base:=Vector3(cos(a)*r,-.20,sin(a)*r*.55)
		var tip:=base+Vector3(cos(a)*.28,1.05+fposmod(i*.37,.85),sin(a)*.28)
		var across:=Vector3(-sin(a),0.,cos(a))*.085
		m.triangle(base-across,base+across,tip,leaf.lightened(float(i%4)*.035))
		if detail>1 and i%3==0:
			m.box(tip.x,tip.z,tip.y-.24,.12,.12,.27,BRONZE)

static func model(kind:int,detail:int) -> String:
	var key:="moscow_quay_%d_%d"%[kind,detail]
	if Geometry.models.has(key): return key
	var m:=Paint.new()
	match kind:
		0: wall(m,detail)
		1: stairs(m,detail)
		2: bollard(m,detail)
		3: pylon(m,detail)
		4: lamp(m,detail)
		5: bench(m,detail)
		6: cobbles(m,detail)
		7: reeds(m,detail)
	return m.publish(key)

# Continuous batter and coping preserve the river edge at map scale.
static func overview(kind:int) -> String:
	var key:="quay_overview_%d"%kind
	if Geometry.models.has(key): return key
	var m:=Paint.new()
	match kind:
		0:
			m.quad(Vector3(-20.,-2.8,-3.5),Vector3(20.,-2.8,-3.5),Vector3(20.,.07,-.38),Vector3(-20.,.07,-.38),FACE)
			m.quad(Vector3(-20.,.07,-.38),Vector3(20.,.07,-.38),Vector3(20.,.07,6.3),Vector3(-20.,.07,6.3),STONE)
		1:
			m.quad(Vector3(-3.,-2.1,-4.4),Vector3(3.,-2.1,-4.4),Vector3(3.,.1,1.),Vector3(-3.,.1,1.),CAP)
		3:
			m.box(0.,0.,-.1,1.7,1.7,1.6,STONE)
			m.box(0.,0.,1.5,1.1,1.1,3.3,STONE)
	return m.publish(key)

func update(rect:Rect2,zoom:float):
	if records.is_empty(): return
	var lo:=Vector2i(((rect.position-Vector2(28.,24.))/BUCKET).floor())
	var hi:=Vector2i(((rect.end+Vector2(28.,24.))/BUCKET).ceil())
	var area:=bounds if zoom<.5 else Rect2i(lo,hi-lo).intersection(bounds)
	var z:float=zoom*view.map.world_scale
	var detail:=2 if z>2.2 else (1 if z>.75 else (0 if z>.65 else -1))
	if area==last and detail==level: return
	last=area
	level=detail
	geometry.begin()
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			for i:int in bins.get(Vector2i(x,y),[]):
				var rec:Dictionary=records[i]
				if detail<=0 and rec.kind in [2,4,5,7]: continue
				if detail<0 and rec.kind==6: continue
				var key:=overview(rec.kind) if detail<0 else model(rec.kind,detail)
				geometry.add(key,rec.transform,Color(fposmod(i*.75487766,.999),0.,1.,0.))
	geometry.finish()
	triangles=geometry.triangles
	groups=geometry.groups
