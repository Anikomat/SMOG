extends RefCounted
# One depth-tested batch for the duration of the draw. The regular volley
# scheduler still defines the flight, ammunition variant and emission times.
# Ortho projection lets us retain the exact pixel footprint while moving
# each sample along its camera ray to its actual position in the scene.
const Geometry=preload("res://view/volume/geometry.gd")
const Geo=preload("res://view/model_geo.gd")
const Era=preload("res://sim/eras.gd")
const SQ:=1.41421356237
const UP:=1.15470053838
var stage
var field
var right:Vector3
var rise:Vector3
var front:Vector3
var fire:Geometry.Batch
var dust:Geometry.Batch
var streaks:Geometry.Batch
var inv:=1.
var origin:=Vector2.ZERO
var first:=0.
var last:=0.
var distance:=0.
var level:=0.
var ready:=false
var previous:=0

func _init(root:Node3D,f):
	stage=root
	field=f
	right=root.axes.x
	rise=root.axes.y
	front=root.axes.z
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE
	var material:=ShaderMaterial.new()
	material.shader=preload("res://view/volume/smoke.gdshader")
	var rubble:ShaderMaterial=material.duplicate()
	rubble.set_shader_parameter("rubble",true)
	fire=Geometry.Batch.new(root,material,quad,2)
	dust=Geometry.Batch.new(root,rubble,quad,2)
	var m:=ShaderMaterial.new()
	m.shader=preload("res://view/volume/sparks.gdshader")
	m.render_priority=1
	streaks=Geometry.Batch.new(root,m,quad,2)
	for g:Geometry.Batch in [fire,dust,streaks]:
		g.node.layers=2 # Screen-aligned quads belong to the main camera only.
		g.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.node.name="Burning"
	dust.node.name="Demolition"
	streaks.node.name="Ballistics"

func column(batch:Geometry.Batch,p:Vector2,span:float,info:Color):
	var smoke:=batch==fire
	var at:Vector3=stage.spatial_point(p)
	at.y+=span*(.39 if smoke else .22)*UP
	var basis:=Basis(right*span,Vector3.UP*span*UP*(1. if smoke else .88),right.cross(Vector3.UP))
	batch.add(Transform3D(basis,at+front*.48),info)

func begin(atlas:Texture2D):
	if not ready:
		streaks.node.material_override.set_shader_parameter("pins",atlas)
		ready=true
	streaks.count=0
	inv=1./field.scale_factor
	origin=field.ground.position

func finish():
	if streaks.count>0 or previous>0:
		streaks.flush()
		stage.redraw()
	previous=streaks.count

func weapon(pos:Vector2,shot:Vector4,kind:String,offset:Vector2,screen:Vector2,sku:=-1):
	var h:=maxf(field.METRE,field.HULL_MIN*inv)
	var i:=int(shot.x)
	if i<0:
		h*=1.7
	elif i==18: h=maxf(h*1.37,-offset.y*inv*UP)
	elif sku>=Era.SIDE_SIZE and i<19 and shot.y==0.: h*=field.west_height(sku)
	elif i>=19: h*=2.82
	elif Geo.BODY[i]<0: h=maxf(h,field.PERSON_MIN*inv)*(1.43-.42*shot.z)
	elif shot.y>0.: h*=Geo.MOUNTS[i].y+(.95 if kind in ["hmg","missile"] else .47)
	else: h*=Geo.MUZZLES[i].y
	first=front.dot(stage.spatial_point(pos))+offset.y*inv*1.732051+2.*h
	distance=first+.19
	level=screen.y

func target(p:Vector2,armor:bool):
	last=front.dot(stage.spatial_point(p))+(1.19 if armor else .32)

func fly(t:float,lift:float,screen:Vector2):
	distance=lerpf(first,last,t)+lift*inv*.57735027
	level=screen.y

func impact(at:Vector2):
	distance=last
	level=at.y

func air(p:Vector2,elevation:float,screen:Vector2):
	distance=front.dot(Vector3(p.x*SQ,elevation,p.y*SQ))+.52
	level=screen.y

func point(p:Vector2) -> Vector3:
	var q:Vector2=(p-origin)*inv
	# Upward debris actually gains altitude, rather than drifting backwards.
	return right*q.x-rise*q.y+front*(distance+(level-p.y)*inv*.57735027)

func stamp(row:int,id:int,p:Vector2,r:float,alpha:float):
	var size:=2.*maxf(1.,roundf(r))*inv
	var b:=Basis(right*size,rise*size,front)
	streaks.add(Transform3D(b,point(p.round())),Color(float(id&7),float(row),0.,roundf(alpha*12.)/12.))

func pixel_mark(p:Vector2,n:float,color:Color):
	var b:=Basis(right*n*inv,rise*n*inv,front)
	streaks.add(Transform3D(b,point(p.round())),Color(color.r,color.g,color.b,-color.a))

func pixel_trace(a:Vector2,b:Vector2,color:Color,width:=1.):
	if color.a<=0.: return
	var d:=b-a
	if d.length_squared()<.36:
		pixel_mark(a,width,color)
		return
	var along:=(right*d.x-rise*d.y)*inv
	var side:=front.cross(along).normalized()*maxf(width,1.16)*inv
	streaks.add(Transform3D(Basis(along,side,front),point((a+b)*.5)),Color(color.r,color.g,color.b,-color.a))
