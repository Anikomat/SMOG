extends RefCounted
## Moscow recreation grounds. Source coordinates follow the painted fields.
const Paint=preload("res://view/volume/apartments.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const SQ:=1.41421356237
const UP:=1.15470053838
const CELL:=48.
const STEEL:=Color("526461")
const DARK:=Color("34433f")
const WHITE:=Color("ddd9c4")
const NET:=Color("a9b4a0")
const CONCRETE:=Color("92968a")
const EDGE:=Color("b5b5a1")
const WOOD:=Color("986d47")
const RED:=Color("9a5845")
const BLUE:=Color("587e86")
var view
var geometry:Geometry
var records:Array=[]
var bins:Dictionary={}
var bounds:=Rect2i()
var last:=Rect2i()
var level:=-1
var triangles:=0
var groups:=0

func _init(stage:Node3D,field,structures:ShaderMaterial,ground:Dictionary):
	view=field
	geometry=Geometry.new(stage,structures)
	if not view.map or view.map.source_extent!=4000: return
	for row in ground.get("pitches",[]):
		if not row is Array or row.size()<3: continue
		var p:=Vector2(float(row[0]),float(row[1]))
		var yaw:=float(row[2])
		add_record(p,yaw,false)
	for p:Vector2 in [Vector2(1600,1440),Vector2(2320,2320)]:
		add_record(p,0.,true)

func add_record(source:Vector2,yaw:float,stadium:bool):
	var scale:float=view.map.world_scale
	var p:=source*scale
	var h:float=view.map.lift(p)
	# Source horizontal axes map to the world X/Z plane. Small pitches follow
	# the local grade; the stadium terraces sample the terrain individually.
	var basis:=Basis(Vector3.UP,-yaw)
	if stadium:
		var key:="stadium_%d_%d"%[int(source.x),int(source.y)]
		if not Geometry.models.has(key):
			var m:=Paint.new()
			build_stadium(m,source,h/scale)
			m.publish(key)
		var far_key:=key+"_far"
		if not Geometry.models.has(far_key):
			var m:=Paint.new()
			stadium_tiers(m,source,h/scale,false)
			stadium_equipment(m,source,h/scale,false)
			for i in 8:
				var a:=PI-.48+float(i)*.96/8.
				var b:=PI-.48+float(i+1)*.96/8.
				m.quad(oval_point(source,h/scale,a,45.05,62.,5.4),
					oval_point(source,h/scale,b,45.05,62.,5.4),
					oval_point(source,h/scale,b,41.,58.,5.05),
					oval_point(source,h/scale,a,41.,58.,5.05),BLUE,38)
			m.publish(far_key)
		store_record(p,h,basis*Basis.from_scale(Vector3(SQ,UP,SQ)*scale),key,far_key,true)
	else:
		var dx:float=(view.map.lift(p+Vector2.RIGHT*scale*4.)-view.map.lift(p-Vector2.RIGHT*scale*4.))/(8.*scale)
		var dz:float=(view.map.lift(p+Vector2.DOWN*scale*4.)-view.map.lift(p-Vector2.DOWN*scale*4.))/(8.*scale)
		var x:=Vector3(SQ,dx*UP,0.)
		var z:=Vector3(0.,dz*UP,SQ)
		var grade:=Basis(x,Vector3(0.,UP,0.),z)
		var unit:float=view.METRE/scale
		store_record(p,h,grade*basis*scale,ensure_pitch(true,unit),ensure_pitch(false,unit),false)

func store_record(p:Vector2,h:float,basis:Basis,near_key:String,far_key:String,stadium:bool):
	var t:=Transform3D(basis,Vector3(p.x*SQ,h*UP+.025,p.y*SQ))
	var q:Vector2=view.flat(p)-Vector2(0.,h)
	var cell:=Vector2i((q/CELL).floor())
	if not bins.has(cell):
		bins[cell]=[]
		var patch:=Rect2i(cell,Vector2i.ONE)
		bounds=bounds.merge(patch) if bounds.has_area() else patch
	bins[cell].append(records.size())
	records.append({"transform":t,"near":near_key,"far":far_key,"stadium":stadium})

static func rod(m,a:Vector3,b:Vector3,r:float,c:Color,kind:=38):
	var d:Vector3=(b-a).normalized()
	var u:=d.cross(Vector3.UP)
	if u.length_squared()<.01: u=d.cross(Vector3.RIGHT)
	u=u.normalized()*r
	var v:=d.cross(u).normalized()*r
	var corners:=[u+v,-u+v,-u-v,u-v]
	for i in 4:
		var j:=(i+1)%4
		m.quad(a+corners[i],a+corners[j],b+corners[j],b+corners[i],c,kind)
	m.quad(b+corners[0],b+corners[1],b+corners[2],b+corners[3],c,kind)

# Flat, narrow strips retain a light net silhouette without thousands of
# subpixel cylinders. The solid frame remains visible from every direction.
static func strand(m,a:Vector3,b:Vector3,side:Vector3,c:Color):
	m.quad(a-side,a+side,b+side,b-side,c,37)

static func goal(m,base:Vector3,along:Vector3,across:Vector3,w:float,h:float,depth:float,detail:bool):
	var l:=base-across*w*.5
	var r:=base+across*w*.5
	var up:=Vector3.UP*h
	var back:=along*depth
	rod(m,l,l+up,.055,WHITE)
	rod(m,r,r+up,.055,WHITE)
	rod(m,l+up,r+up,.055,WHITE)
	for p:Vector3 in [l,r]:
		rod(m,p,p+back,.035,STEEL)
		rod(m,p+back,p+back+up*.76,.032,WHITE)
		rod(m,p+up,p+back+up*.76,.032,WHITE)
	rod(m,l+back,r+back,.03,STEEL)
	rod(m,l+back+up*.76,r+back+up*.76,.03,WHITE)
	var n:=12 if detail else 4
	for i in range(1,n):
		var p:=l.lerp(r,float(i)/n)
		strand(m,p+back,p+back+up*.76,across*.013,NET)
		strand(m,p+up,p+back+up*.76,across*.013,NET)
	for i in range(1,5 if detail else 3):
		var t:=float(i)/(5. if detail else 3.)
		strand(m,l+back+up*.76*t,r+back+up*.76*t,Vector3.UP*.013,NET)
		for p:Vector3 in [l,r]:
			strand(m,p+up*t,p+back+up*.76*t,Vector3.UP*.013,NET)

static func fence(m,a:Vector3,b:Vector3,h:float,detail:bool):
	var d:=b-a
	var count:=ceili(d.length()/3.5)
	for i in count+1:
		var p:=a.lerp(b,float(i)/count)
		m.box(p.x,p.z,-.08,.25,.25,.22,CONCRETE)
		rod(m,p,p+Vector3.UP*h,.045,STEEL)
	for y:float in [.22,h]:
		rod(m,a+Vector3.UP*y,b+Vector3.UP*y,.027,STEEL)
	var n:=ceili(d.length()/(.55 if detail else 1.75))
	var axis:=d.normalized()*.012
	for i in range(1,n):
		var p:=a.lerp(b,float(i)/n)
		strand(m,p+Vector3.UP*.22,p+Vector3.UP*h,axis,NET)
	for i in range(1,5 if detail else 3):
		var y:=lerpf(.22,h,float(i)/(5. if detail else 3.))
		strand(m,a+Vector3.UP*y,b+Vector3.UP*y,Vector3.UP*.012,NET)

static func bench(m,x:float,z:float,detail:bool):
	for dx:float in [-.90,.90]:
		m.box(x+dx,z,0.,.10,.50,.48,STEEL,38)
		if detail: m.box(x+dx,z+.21,.35,.075,.075,.62,STEEL,38)
	for dz:float in [-.17,.02,.21]:
		m.box(x,z+dz,.46,2.45,.15,.09,WOOD,40)
	if detail:
		for y:float in [.70,.88]: m.box(x,z+.23,y,2.45,.09,.13,WOOD,40)

static func mast(m,p:Vector3,dir:Vector3,h:float,detail:bool):
	m.box(p.x,p.z,p.y-.12,1.,1.,.36,CONCRETE)
	rod(m,p+Vector3.UP*.18,p+Vector3.UP*h,.105 if h<8. else .16,STEEL)
	var top:=p+Vector3.UP*h
	var side:=dir.cross(Vector3.UP).normalized()
	rod(m,top-side*1.05,top+side*1.05,.07,STEEL)
	for i in 3:
		var q:=top+side*(i-1)*.72
		# Pale lens and a dark metal housing, aimed into the ground.
		m.box(q.x,q.z,q.y-.10,.53,.48,.32,DARK,38)
		var c:=q+dir*.26
		strand(m,c-side*.21,c+side*.21,Vector3.UP*.12,Color("d1d7c5"))
	if detail:
		for y in range(1,roundi(h)):
			rod(m,p+Vector3(-.22,y,0.),p+Vector3(.22,y,0.),.023,STEEL)

# Fixtures have physical dimensions but their anchors follow the field
# markings. Convert each fixture about its own base, never the pitch centre.
static func fit(m,first:int,anchor:Vector3,unit:Vector3):
	for i in range(first,m.vertices.size()):
		m.vertices[i]=anchor+(m.vertices[i]-anchor)*unit

static func ensure_pitch(detail:bool,unit:float) -> String:
	var key:="moscow_pitch_%d_%s"%[int(detail),unit]
	if Geometry.models.has(key): return key
	var m:=Paint.new()
	if not detail:
		# The distant version preserves the frame and overall fence outline.
		for s:float in [-1.,1.]:
			var x:=s*12.
			var half:=1.50*unit
			var h:=2.0*unit
			rod(m,Vector3(x,0.,-half),Vector3(x,h,-half),.06*unit,WHITE)
			rod(m,Vector3(x,0.,half),Vector3(x,h,half),.06*unit,WHITE)
			rod(m,Vector3(x,h,-half),Vector3(x,h,half),.06*unit,WHITE)
		var corners:=[Vector3(-13.75,0.,-7.75),Vector3(13.75,0.,-7.75),Vector3(13.75,0.,7.75),Vector3(-13.75,0.,7.75)]
		for i in 4:
			var a:Vector3=corners[i]
			var b:Vector3=corners[(i+1)%4]
			for j in 4:
				var p:=a.lerp(b,float(j)/4.)
				strand(m,p,p+Vector3.UP*2.1,(b-a).normalized()*.045,STEEL)
			for y:float in [.4,2.1]:
				strand(m,a+Vector3.UP*y,b+Vector3.UP*y,Vector3.UP*.032,STEEL)
		for s:float in [-1.,1.]:
			var p:=Vector3(s*13.35,0.,s*7.25)
			rod(m,p,p+Vector3.UP*5.5,.105,STEEL)
			m.box(p.x,p.z,5.4,1.8,.48,.32,DARK,38)
		return m.publish(key)
	for x:float in [-12.,12.]:
		var sign_dir:=signf(x)
		var first:int=m.vertices.size()
		var base:=Vector3(x,.04,0.)
		goal(m,base,Vector3(sign_dir,0.,0.),Vector3.BACK,3.,2.,1.05,detail)
		fit(m,first,base,Vector3.ONE*unit)
	var corners:=[Vector3(-13.75,0.,-7.75),Vector3(13.75,0.,-7.75),Vector3(13.75,0.,7.75),Vector3(-13.75,0.,7.75)]
	for i in 4: fence(m,corners[i],corners[(i+1)%4],2.1,detail)
	for x:float in [-4.,4.]:
		var first:int=m.vertices.size()
		bench(m,x,7.05,detail)
		fit(m,first,Vector3(x,0.,7.05),Vector3.ONE*unit)
	for s:float in [-1.,1.]:
		mast(m,Vector3(s*13.35,0.,s*7.25),Vector3(-s,0.,-s).normalized(),5.5,detail)
	return m.publish(key)

# Stadium terraces use the same oval as the ground artwork. Heights are sampled
# at each corner, keeping the concrete foundations embedded in sloping ground.
func oval_point(center:Vector2,base:float,a:float,rx:float,ry:float,y:float) -> Vector3:
	var d:=Vector2(cos(a)*rx,sin(a)*ry)
	var scale:float=view.map.world_scale
	var ground:float=view.map.lift((center+d)*scale)/scale-base
	return Vector3(d.x,ground+y,d.y)

func stadium_tiers(m,center:Vector2,base:float,detail:bool):
	var n:=64 if detail else 32
	for i in n:
		var a:=TAU*i/n
		var b:=TAU*(i+1)/n
		# Four entrances at the ends of the principal axes.
		var mid:=(a+b)*.5
		if absf(sin(mid*2.))<.13: continue
		var tiers:=5 if detail else 2
		for j in tiers:
			var f:=float(j)/tiers
			var g:=float(j+1)/tiers
			var x0:=lerpf(40.8,45.4,f)
			var x1:=lerpf(40.8,45.4,g)
			var z0:=lerpf(57.8,62.4,f)
			var z1:=lerpf(57.8,62.4,g)
			var h:=.22+g*2.1
			var p0:=oval_point(center,base,a,x0,z0,h)
			var p1:=oval_point(center,base,b,x0,z0,h)
			var p2:=oval_point(center,base,b,x1,z1,h)
			var p3:=oval_point(center,base,a,x1,z1,h)
			m.quad(p0,p1,p2,p3,CONCRETE,35)
			var q0:=oval_point(center,base,a,x0,z0,-.22 if j==0 else .22+f*2.1)
			var q1:=oval_point(center,base,b,x0,z0,-.22 if j==0 else .22+f*2.1)
			m.quad(q0,q1,p1,p0,CONCRETE.darkened(.13),35)
			if detail:
				# Painted timber seating strips leave aisles between blocks.
				var sa:=lerpf(a,b,.12)
				var sb:=lerpf(a,b,.88)
				var seat:=RED if (i/4)%2==0 else BLUE
				var r0:=oval_point(center,base,sa,lerpf(x0,x1,.26),lerpf(z0,z1,.26),h+.19)
				var r1:=oval_point(center,base,sb,lerpf(x0,x1,.26),lerpf(z0,z1,.26),h+.19)
				var r2:=oval_point(center,base,sb,lerpf(x0,x1,.72),lerpf(z0,z1,.72),h+.19)
				var r3:=oval_point(center,base,sa,lerpf(x0,x1,.72),lerpf(z0,z1,.72),h+.19)
				m.quad(r0,r1,r2,r3,seat,40)
				m.quad(r0-Vector3.UP*.15,r1-Vector3.UP*.15,r1,r0,seat.darkened(.12),40)
		if detail:
			var p:=oval_point(center,base,a,45.35,62.35,2.32)
			var q:=oval_point(center,base,b,45.35,62.35,2.32)
			rod(m,p,p+Vector3.UP*.94,.042,STEEL)
			rod(m,p+Vector3.UP*.94,q+Vector3.UP*.94,.035,STEEL)

func stadium_equipment(m,center:Vector2,base:float,detail:bool):
	var scale:float=view.map.world_scale
	for s:float in [-1.,1.]:
		var local:=Vector2(0.,s*32.)
		var h:float=view.map.lift((center+local)*scale)/scale-base
		var first:int=m.vertices.size()
		var pivot:=Vector3(0.,h+.05,s*32.)
		goal(m,pivot,Vector3(0.,0.,s),Vector3.RIGHT,7.32,2.44,2.,detail)
		fit(m,first,pivot,Vector3.ONE*view.METRE/(Vector3(SQ,UP,SQ)*scale))
		for end:float in [-1.,1.]:
			var pos:=Vector2(s*43.,end*25.)
			var floor_h:float=view.map.lift((center+pos)*scale)/scale-base
			var dir:=Vector3(-s,0.,-end*.4).normalized()
			mast(m,Vector3(pos.x,floor_h,pos.y),dir,11.,detail)

func build_stadium(m,center:Vector2,base:float):
	stadium_tiers(m,center,base,true)
	stadium_equipment(m,center,base,true)
	# Raised inner kerb of the running track, following the terrain.
	for i in 96:
		var a:=TAU*i/96.
		var b:=TAU*(i+1)/96.
		var p:=oval_point(center,base,a,34.82,51.82,.12)
		var q:=oval_point(center,base,b,34.82,51.82,.12)
		var r:=oval_point(center,base,b,35.13,52.13,.12)
		var s:=oval_point(center,base,a,35.13,52.13,.12)
		m.quad(p,q,r,s,EDGE,35)
		m.quad(p-Vector3.UP*.16,q-Vector3.UP*.16,q,p,CONCRETE,35)
	# Covered main stand on the west side. The canopy follows the oval and
	# remains inside the stadium parcel, clear of the adjacent buildings.
	for i in 12:
		var a:=PI-.48+float(i)*.96/12.
		var b:=PI-.48+float(i+1)*.96/12.
		var p:=oval_point(center,base,a,45.05,62.,2.3)
		var q:=oval_point(center,base,b,45.05,62.,2.3)
		rod(m,p,p+Vector3.UP*3.1,.075,STEEL)
		var back_a:=p+Vector3.UP*3.1
		var back_b:=q+Vector3.UP*3.1
		var front_a:=oval_point(center,base,a,41.,58.,5.05)
		var front_b:=oval_point(center,base,b,41.,58.,5.05)
		m.quad(back_a,back_b,front_b,front_a,BLUE,38)
		rod(m,front_a,front_b,.055,STEEL)
		if i%2==0: rod(m,back_a-Vector3.UP*.6,front_a,.055,STEEL)

func update(rect:Rect2,zoom:float):
	if records.is_empty(): return
	var lo:=Vector2i(((rect.position-Vector2(210.,170.))/CELL).floor())
	var hi:=Vector2i(((rect.end+Vector2(210.,210.))/CELL).ceil())
	var area:=bounds if zoom<.5 else Rect2i(lo,hi-lo).intersection(bounds)
	var target:=1 if zoom*view.map.world_scale>1.45 else 0
	if area==last and target==level: return
	last=area
	level=target
	geometry.begin()
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			for id:int in bins.get(Vector2i(x,y),[]):
				var rec:Dictionary=records[id]
				geometry.add(rec.near if target else rec.far,rec.transform,Color(0.,0.,1.,0.))
	geometry.finish()
	triangles=geometry.triangles
	groups=geometry.groups
