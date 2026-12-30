extends MultiMeshInstance3D
## One instanced, flat-shaded mesh in the terrain depth buffer. Every billow
## is a closed volume. Its phase comes from the match clock, including pause.
const Stage=preload("res://view/volume/stage.gd")
const SIZE=Stage.SIZE
const LIFETIME:=30.
const SQ:=1.41421356
var camera:Camera3D
var viewport:SubViewport
var count:=0
var last:=-1.

static func rock() -> ArrayMesh:
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var ring:=PackedVector3Array()
	for j in 5:
		var angle:=j*TAU/5.
		ring.append(Vector3(cos(angle),.5,sin(angle)).normalized())
		ring.append(Vector3(cos(angle+PI/5.),-.5,sin(angle+PI/5.)).normalized())
	for j in 10:
		var a:=ring[j]
		var m:=ring[(j+1)%10]
		var b:=ring[(j+2)%10]
		for c in [m,Vector3.DOWN if j%2 else Vector3.UP]:
			var ab:=(a+b).normalized()
			var ac:Vector3=(a+c).normalized()
			var bc:Vector3=(b+c).normalized()
			for face in [[a,ab,ac],[b,bc,ab],[c,ac,bc],[ab,bc,ac]]:
				var n:Vector3=(face[1]-face[0]).cross(face[2]-face[0]).normalized()
				if n.dot(face[0])>0.:
					face.reverse()
				else: n=-n
				for p in face:
					points.append(p)
					normals.append(n)
	var mesh:=ArrayMesh.new()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func attach(c):
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://view/nuclear_cloud.gdshader")
	material_override=mat
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	multimesh.mesh=rock()
	multimesh.instance_count=2+28*3+(23+17+11)*4+64*3+18
	multimesh.visible_instance_count=0
	if c.field.volume:
		c.field.volume.add_child(self)
		return
	# The classic renderer has no depth attachment. Rasterise the same mesh
	# with the same ortho basis in a transparent, nearest-sampled viewport.
	viewport=SubViewport.new()
	viewport.size=Vector2i(SIZE*.75)
	viewport.transparent_bg=true
	viewport.world_3d=World3D.new()
	viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
	c.add_child(viewport)
	viewport.add_child(self)
	camera=Camera3D.new()
	viewport.add_child(camera)
	camera.make_current()
	var display:=TextureRect.new()
	display.texture=viewport.get_texture()
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	display.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	display.mouse_filter=Control.MOUSE_FILTER_IGNORE
	display.show_behind_parent=true
	display.size=SIZE
	c.add_child(display)

func puff(p:Vector3,size:Vector3,heat:float,tone:float,opacity:float,spin:float):
	if opacity<.02 or size.x<.1: return
	var axis:=Vector3(sin(spin),1.,cos(spin)).normalized()
	var basis:=Basis.from_scale(size)*Basis(axis,spin)
	multimesh.set_instance_transform(count,Transform3D(basis,p))
	multimesh.set_instance_custom_data(count,Color(clampf(heat,0.,1.),clampf(tone,0.,1.),opacity,0.))
	count+=1

func update(c,target:Vector2,t:float):
	visible=t<LIFETIME
	if not visible:
		count=0
		last=-1.
		multimesh.visible_instance_count=0
	if camera:
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		if not visible: return
		var z:float=c.field.scale_factor
		var off:Vector2=(SIZE*.5-c.field.screen(target))/z
		camera.transform=Transform3D(Stage.BASIS,Stage.BASIS.x*off.x-Stage.BASIS.y*off.y+Stage.BASIS.z*1200.)
		camera.set_orthogonal(SIZE.y/z,.1,2800.)
	else:
		position=Vector3(target.x*SQ,c.field.map.lift(target)*1.1547,target.y*SQ)
		c.field.volume.redraw()
	if not visible or t==last: return
	last=t
	count=0
	var rise:=1.-exp(-.24*t)
	var swell:=1.-exp(-1.25*(t+.08))
	var heat:=1.-smoothstep(.5,10.,t)
	# The stem lifts clear before the cap breaks apart. Derive all motion
	# from strike age so pausing, seeking and the classic view agree.
	var loft:=smoothstep(5.,22.,t)
	var spread:=smoothstep(16.,LIFETIME,t)
	var h:=9.+47.*swell+174.*rise+1.8*t+54.*loft
	var w:=8.+66.*swell+43.*rise+1.4*t+28.*spread
	var up:=Vector3.UP
	var drift:=Vector3(1.5,0.,-.8)*t
	var crown:=up*h+drift
	var grow:=w*(1.-.5*rise)
	# White core, then a darker column pierced by the hot central updraft.
	puff(crown,Vector3(w*.76,grow*.78,w*.76),heat+.12,.41,1.-smoothstep(20.,28.,t),t*.06)
	# Low, rapidly dying incandescent foot.
	var pulse:=1.-smoothstep(.16,1.12,t)
	puff(up*12.,Vector3(1.,.58,1.)*(23.+66.*swell),1.,1.,pulse,t*.15)
	for j in 28:
		var k:=float(j)/28.
		var a:=j*2.4+t*.19
		var r:=w*(.14+.27*pow(absf(k-.37),1.6)+.034*sin(a*2.))
		var lifted:=k+(1.-k)*.66*loft
		var fade:=1.-smoothstep(7.+6.*k,14.+6.*k,t)
		var p:=up*(h*lifted)+drift*lifted*lifted+Vector3(cos(a),0,sin(a))*w*.084
		puff(p,Vector3(r,r*1.7,r),heat*(.84+.2*cos(a))-.08,.15+.14*k,fade,a)
		for q in 2:
			var v:=a+q*2.32
			var l:=r*(.25+.19*absf(sin(v)))
			var offset:=Vector3(cos(v),.25*sin(a),sin(v))*r*.92
			puff(p+offset,Vector3(l,l*1.8,l),heat*(.72+.36*sin(a*3.4)),.29,fade,v)
	# Rolling rim, hot underside and a second tier of rising cauliflower.
	for band in 3:
		var n:int=[23,17,11][band]
		for j in n:
			var a:=TAU*j/n+band*1.7
			var wave:=sin(j*43.71+band*6.3+t*.46)
			var age:=t-.55*sin(j*3.7)
			var fade:=1.-smoothstep(20.+1.6*band,27.4+band,age)
			var roll:=t*.28+wave*.38
			var r:=w*(.264+.065*wave+.041*band)
			var rad:float=w*([.77,.58,.3][band]+.048*cos(roll)+.05*sin(j*3.7))
			var p:=crown+Vector3(cos(a)*rad,grow*(-.14+.34*band+.12*sin(roll)+.12*wave),sin(a)*rad)
			var hot:=heat*(1.1-.23*band+.21*wave)-.21*rise+.26*exp(-t*.6)
			puff(p,Vector3(r,r*(.76+.15*wave),r),hot,.16+band*.27+wave*.17,fade,j*2.2+roll)
			for z in 3:
				var phase:=j*5.21+z*1.94+band*1.24
				var ang:=a+1.2*sin(phase)
				var offset:=Vector3(cos(ang),.71*sin(phase*2.+roll),sin(ang))*r*.68
				var rr:=r*(.41+.26*absf(cos(phase*3.14)))
				puff(p+offset,Vector3(rr,rr*.92,rr),hot-.07+.115*cos(phase),.19+band*.22+.09*wave,fade,phase+roll*.53)
	# Outward-moving, shallow debris front and slower dust at the base.
	for j in 64:
		var a:=TAU*j/64.
		var dir:=Vector3(cos(a),0.,sin(a))
		var noise:=sin(a*17.+t*.48)+.54*cos(a*7.)
		var rim:=1.-smoothstep(.9,2.7,t)
		var rad:=234.*(1.-exp(-1.12*t))
		puff(dir*rad+up*3.,Vector3(12.8,1.1,12.8),.78+.22*rim,.85,rim,0.)
		var width:=swell*(20.+6.*noise)
		var base:=dir*(14.+(1.-exp(-t*.73))*(76.+10.*noise+30.*cos(j*4.45)))
		base+=up*(22.+5.*sin(a*7.))*smoothstep(2.,11.,t)
		var phase:=1.3*sin(a*17.)+.7*cos(a*7.)
		var dust:=1.-smoothstep(2.5+phase,9.+phase,t)
		puff(base+up*(3.+noise),Vector3(width*1.6,width*.32,width*1.6),heat*.29+.08*noise,.27+.18*noise,dust,j*3.74)
		puff(base*.78+up*8.,Vector3(width,width*.6,width),heat*.47,.21+.19*noise,dust,j*2.45)
	for j in 18:
		var a:=TAU*j/18.
		var p:=Vector3(cos(a),.18,sin(a))*w*(.30+.12*sin(a*8.))
		var r:=w*(.225+.10*sin(j*3.8+t*.58))
		var lift:=smoothstep(4.,18.,t)
		p+=up*(109.+14.*sin(a*8.))*lift+drift*lift*.5
		puff(p,Vector3(r,r*.67,r),heat*.47,.22,1.-smoothstep(6.,16.+sin(a*7.),t),a+t*.05)
	multimesh.visible_instance_count=count
