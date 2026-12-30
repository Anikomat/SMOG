extends RefCounted
# A fallen figure has no selection pass. Opaque parts use the same light,
# shadow, weather and depth buffer as the street. Batch by part, not person.
const Doll=preload("res://view/ragdoll.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const SQUARE:=1.41421356237
const HEIGHT:=1.15470053838

static func place(field,p:Vector2) -> Vector3:
	return Vector3(p.x*SQUARE,field.floor_map.lift(p)*HEIGHT,p.y*SQUARE)

static func slope(field,p:Vector2) -> Vector3:
	var d:=.74
	var x:=Vector2(d,0.)
	var z:=Vector2(0.,d)
	var dx:float=field.floor_map.lift(p+x)-field.floor_map.lift(p-x)
	var dz:float=field.floor_map.lift(p+z)-field.floor_map.lift(p-z)
	return Vector3(-dx*.816497,2.*d,-dz*.816497).normalized()

static func wreck(field,m:Geometry,item:Dictionary):
	var base:=place(field,item.p)
	var normal:=slope(field,item.p)
	var turning:=Basis(Quaternion(Vector3.UP,normal))*Doll.basis(item.yaw)
	m.add("civil"+str(item.kind),Transform3D(turning*field.METRE,base-normal*.051),Color(item.seed/65536.,0.,5.,0.))

static func rod(stream:Geometry,key:String,root:Vector3,q:PackedVector3Array,a:int,b:int,flank:Vector3,scale:float,ink:Color):
	var span:=q[a].distance_to(q[b])
	var shape:=Doll.basis_for(q[a],q[b],flank)
	shape.y*=span
	stream.add(key,Transform3D(shape*scale,root+q[a]*scale),ink)

static func draw_body(field,stream:Geometry,item:Dictionary):
	var q:PackedVector3Array=item.joints
	var origin:=place(field,item.p)
	var scale:float=field.METRE
	var civil:bool=item.kind<9
	var ink:=Color(item.seed/65536.,float(item.team),6.,0.)
	var side:=(q[6]-q[5])+(q[4]-q[3])
	var axial:=Doll.basis_for(q[0],q[1],side)
	var head:=Doll.basis_for(q[1],q[2],side)
	axial.y*=q[0].distance_to(q[1])/.475
	stream.add("fall_torso_civil" if civil else "fall_torso",Transform3D(axial*scale,origin+q[0]*scale),ink)
	stream.add("fall_head_civil" if civil else "fall_head",Transform3D(head*scale,origin+q[2]*scale),ink)
	for i in 2:
		rod(stream,"fall_thigh",origin,q,3+i,7+i,side,scale,ink)
		rod(stream,"fall_shin",origin,q,7+i,9+i,side,scale,ink)
		rod(stream,"fall_sleeve_civil" if civil else "fall_sleeve",origin,q,5+i,11+i,side,scale,ink)
		rod(stream,"fall_arm",origin,q,11+i,13+i,side,scale,ink)
	if not civil:
		rod(stream,"fall_launcher" if item.event.kit in [2,3] else "fall_rifle",origin,q,15,16,Vector3.UP,scale,ink)

# Classic canvas version, projected from exactly the same 3D joint positions.
static func xy(p:Vector3) -> Vector2:
	return Vector2((p.x-p.z)*.70710678,(p.x+p.z)*.35355339-p.y*.8660254)

static func vehicle_2d(n:Node2D,texture:Texture2D,item:Dictionary,at:Vector2,scale:float,tint:Color):
	var col:=posmod(roundi(item.yaw*24./TAU),24)
	var uv:=Vector2(col%12,2*item.kind+col/12)*128.
	var step:=scale*.70710678/11.1
	n.draw_texture_rect_region(texture,Rect2(at-Vector2(64,73)*step,Vector2.ONE*128.*step),Rect2(uv,Vector2.ONE*128.),tint)

static func corpse_2d(n:Node2D,item:Dictionary,at:Vector2,scale:float,tint:Color):
	var q:PackedVector3Array=item.joints
	var pts:=PackedVector2Array()
	for p in q: pts.append(at+xy(p)*scale)
	var cloth:Color=[Color("808453"),Color("937755"),Color("536c8b"),Color("974c3e"),Color("bca180")][item.team]*tint
	var pants:Color=Color("5e6241")*tint if item.team<2 else Color("45494e")*tint
	var skin:=Color("bd8c69")*tint
	var ink:=Color("292522")*tint
	for i in 2:
		n.draw_line(pts[3+i],pts[7+i],pants,.213*scale)
		n.draw_line(pts[7+i],pts[9+i],pants.darkened(.11),.174*scale)
		n.draw_circle(pts[9+i],.113*scale,ink)
		n.draw_line(pts[5+i],pts[11+i],cloth,.195*scale)
		n.draw_line(pts[11+i],pts[13+i],cloth.darkened(.16),.158*scale)
		n.draw_circle(pts[13+i],.077*scale,skin)
	n.draw_line(pts[0],pts[1],cloth,.41*scale)
	n.draw_circle(pts[0],.164*scale,pants)
	n.draw_circle(pts[2],.176*scale,ink if item.team>=2 else cloth.darkened(.29))
	n.draw_circle(pts[2]-Vector2(0.,.019),.137*scale,skin if item.team>=2 else cloth)
	if item.team<2:
		n.draw_line(pts[15],pts[16],ink,(.15 if item.event.kit in [2,3] else .087)*scale)
		n.draw_circle(pts[5].lerp(pts[11],.44),.097*scale,Color("a95432" if item.team==1 else "4b8799")*tint)
