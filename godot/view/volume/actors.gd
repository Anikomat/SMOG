extends RefCounted
const West=preload("res://view/volume/expedition.gd")
const Era=preload("res://sim/eras.gd")
const Car=preload("res://sim/squad_car.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const Geo=preload("res://view/model_geo.gd")
const Gait=preload("res://view/rhythm.gd")
const Bomber=preload("res://view/bomber.gd")
const Air=preload("res://view/air_display.gd")
const SQ:=1.414213562373
const LIFT:=1.15470053838
const ART:=[4,14,15]
const SUSPENSION:=[0.,-.010,-.018,-.008]
var field
var footprints:MultiMesh
var moving:Geometry
var wings:Geometry
var escorts:Geometry
var burnt:Geometry
var fragments:Geometry.Batch
var clock:=0.
var zoom:=1.
var detail_scale:=1.
var wreck_dirty:=true
var wreck_rect:=Rect2()
var top_keys:={}
var body_keys:={}
var pose_keys:={}
var foot_lod:Array[Geometry.Batch]=[]
var hull_lod:Array[Geometry.Batch]=[]
var gun_lod:Array[Geometry.Batch]=[]
var body_span:=0.
var foot_span:=0.
var chassis:=PackedVector4Array(Geo.MOUNTS)
var barrels:=PackedVector4Array(Geo.MUZZLES)
var cycles:=PackedFloat32Array(Geo.AXLE_CYCLE)

func _init(node:Node3D,view,shader:ShaderMaterial):
	field=view
	West.install()
	footprints=view.mesh
	moving=Geometry.new(node,shader)
	wings=Geometry.new(node,shader)
	escorts=Geometry.new(node,shader)
	burnt=Geometry.new(node,shader)
	for era in 3:
		var key:=Bomber.key(era,Bomber.C.BOMBER)
		if Geometry.models.has(key): continue
		var mesh:=Bomber.new().build(era)
		Geometry.models[key]=mesh
		Geometry.weights[key]=mesh.surface_get_array_len(0)/3
	fragments=Geometry.Batch.new(node,shader,broken_plate(),4)
	fragments.node.name="WreckFragments"
	fragments.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for id in 18:
		if Geo.BODY[id]<0: continue
		body_keys[id]="body"+str(id)
		for n in range(1,4): body_keys[id+n*64]="body%d_%d"%[id,n]
		body_keys[id+32]="small_body"+str(id)
		if Geo.MOUNTS[id].w<0: continue
		for gen in 3:
			var key:="gun%d_%d"%[id,gen]
			top_keys[id+gen*32]=key if Geometry.keys.has(key) else "gun%d_0"%id
		top_keys[id+128]="small_gun"+str(id)
	for k in 3:
		body_keys[k+19]="aa"+str(k)
		for n in range(1,4): body_keys[k+19+n*64]="aa%d_%d"%[k,n]
	for kit in 5:
		for i in Gait.PHASES:
			var index:=kit*Gait.PHASES+i
			pose_keys[index]="man%d_%d"%[kit,i]
			pose_keys[Gait.KIT_POSES+index]="small_man%d_%d"%[kit,Gait.silhouette(kit,i)]

# One folded, sheared-off panel shared by all wrecks. These pieces have
# no simulation identity and are rebuilt only with the wreck batch.
static func broken_plate() -> ArrayMesh:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector3Array([
		Vector3(-.82,0,-.3),Vector3(.65,0,-.35),Vector3(.52,.22,.02),
		Vector3(-.6,.16,.11),Vector3(.71,.04,.32),Vector3(-.4,.05,.37)])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,2,3,0,3,2,4,4,5,3])
	var paint:=PackedColorArray()
	paint.resize(6)
	paint.fill(Color(.35,.29,.246,0.))
	arrays[Mesh.ARRAY_COLOR]=paint
	var model:=ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return model

func start(frame:Dictionary,alpha:float,visible:Rect2):
	zoom=field.scale_factor
	detail_scale=zoom*sqrt(clampf(float(field.scaler.internal.y)/900.,.61,2.25))
	body_span=maxf(field.HULL_MIN,zoom*field.METRE)/zoom
	foot_span=maxf(field.PERSON_MIN,zoom*field.METRE)/zoom
	if detail_scale<4.75 and not frame.pos.is_empty() and foot_lod.is_empty():
		for i in Gait.KIT_POSES: foot_lod.append(moving.bucket(pose_keys[Gait.KIT_POSES+i]))
		hull_lod.resize(18)
		gun_lod.resize(18)
		for id in 18:
			if Geo.BODY[id]<0: continue
			hull_lod[id]=moving.bucket(body_keys[id+32])
			if chassis[id].w>=0.: gun_lod[id]=moving.bucket(top_keys[id+128])
	update_air(frame,alpha)
	if wreck_dirty or not wreck_rect.encloses(visible):
		wreck_rect=visible.grow(58.)
		rebuild_wrecks()
	moving.begin()
	update_cars(frame,alpha,visible)

func update_cars(frame:Dictionary,alpha:float,visible:Rect2):
	escorts.begin()
	for car:Array in frame.get("cars",{}).values():
		var p:Vector2=car[Car.Row.BEFORE].lerp(car[Car.Row.PREV],alpha+1.) if alpha<0. else car[Car.Row.PREV].lerp(car[Car.Row.POS],alpha)
		if not visible.has_point(field.project(p)): continue
		var center:=Vector3(p.x*SQ,field.floor_map.lift(p)*LIFT,p.y*SQ)
		var near:=detail_scale>=4.2
		var basis:=(orient(slope_at(p,body_span),car[Car.Row.YAW]) if near else facing(car[Car.Row.YAW]))*body_span
		var paint:=Color(float(car[Car.Row.SIDE]),0.,0.,0.)
		var nato:bool=car[Car.Row.NATO]
		if nato and near and car.size()>Car.Row.TRAVEL:
			var tail:Vector2=car[Car.Row.POS]
			var previous:Vector2=car[Car.Row.PREV]
			var remaining:=tail.distance_to(previous)*(1.-maxf(0.,alpha))
			if alpha<0.: remaining-=alpha*previous.distance_to(car[Car.Row.BEFORE])
			paint.b=(car[Car.Row.TRAVEL]-remaining)*SQ/field.METRE
		var model:="atv1" if nato else "atv0"
		escorts.add(model if near else "small_"+model,Transform3D(basis,center),paint)
		if nato and near and car.size()>Car.Row.OCCUPANTS:
			var n:=mini(car[Car.Row.OCCUPANTS],West.SEATS.size())
			for seat in n:
				var at:Vector3=center+basis*West.SEATS[seat]
				escorts.add("passenger",Transform3D(basis,at),paint)
	escorts.finish()

func facing(yaw:float) -> Basis:
	var d:=Vector2.from_angle(yaw)
	return Basis(Vector3(d.x,0,d.y),Vector3.UP,Vector3(-d.y,0,d.x))

func slope_at(p:Vector2,metres:float) -> Vector3:
	var h:=metres*1.35
	var ex:=Vector2(h,0)
	var ez:=Vector2(0,h)
	var dx:float=field.floor_map.lift(p+ex)-field.floor_map.lift(p-ex)
	var dz:float=field.floor_map.lift(p+ez)-field.floor_map.lift(p-ez)
	return Vector3(-dx*.816497,2.*h,-dz*.816497).normalized()

func orient(slope:Vector3,angle:float) -> Basis:
	var d:=Vector2.from_angle(angle)
	var flank:=Vector3(d.x,0.,d.y).cross(slope).normalized()
	return Basis(slope.cross(flank),slope,flank)

func vehicle(stream:Geometry,p:Vector2,where:Vector3,id:int,gen:int,hull:float,gun:float,scale:float,code:float,idx:int,now:float,pose:int,rolling:float,close:bool,nato:=false):
	var slope:=slope_at(p,scale) if close else Vector3.UP
	var basis:=(orient(slope,hull) if close else facing(hull))*scale
	var wheel:=(int(rolling*4.)&3) if close else 0
	var dead:=code>=8.
	var variant:=int(code/8.)-1
	var tilt:=1. if sin(hull*12.+gun)>0. else -1.
	if dead:
		var roll:float=[.12,.33,.20,.055][variant]
		var droop:float=[.047,.089,.19,.014][variant]
		basis=basis*Basis(Vector3.RIGHT,roll*tilt)*Basis(Vector3.BACK,-droop)
		basis.y*=[.93,.81,.73,.96][variant]
		where-=slope*(.11+.47*roll)*scale
	var tf:=Transform3D(basis,where)
	var data:=Color(code,0.,rolling,idx)
	if nato:
		var era:int=West.YEARS[gen]
		var index:=id+21*era+(0 if close else 63)
		stream.add(West.body_keys[index],tf,data)
		if id in West.TRUCKS: return
		var axis:=(orient(slope,gun) if close else facing(gun))*scale
		var place:=where+basis*West.pivot(id,era)
		var impulse:=.067 if id>=19 or (id==14 and era==2) else barrels[id].z
		var kick:=impulse*(1.-smoothstep(.04,.29,now)) if now>=0. and now<.29 else 0.
		var elevation:=0.
		if dead:
			axis*=Basis(Vector3.RIGHT,(.14+.08*variant)*tilt)
			place-=slope*.11*scale
			if id<19: elevation=-.07
		elif id>=19:
			elevation=clock*2.48
		elif West.artillery(id,era):
			# The carriage retracts to level for travel (step 4), then
			# returns to the firing angle at step 0, including recoil.
			elevation=West.ELEVATION*(1.-clampf((pose-2)*.25,0.,1.))
		stream.add(West.turret_keys[index],Transform3D(axis,place),Color(code,kick,elevation,-idx))
		return
	if id>=19:
		var kind:=0 if id==19 else (1 if gen==1 else (3 if gen==2 else 2))
		stream.add(body_keys[19+[0,1,1,2][kind]+64*wheel],tf,data)
		data.b=0. if dead else clock*2.48
		data.a=-idx
		var top:=orient(slope,gun)*scale
		if dead: top*=Basis(Vector3.RIGHT,tilt*.29)
		stream.add("aa"+str(3+kind),Transform3D(top,where),data)
		return
	stream.add(body_keys[id+64*wheel if close else id+32],tf,data)
	var mount:Vector4=Geo.MOUNTS[id]
	if mount.w<0: return
	var tip:Vector4=Geo.MUZZLES[id]
	var recoil:=0.
	if now>=0. and now<.29: recoil=tip.z*(1.-smoothstep(.044,.29,now))
	var offset:=basis*Vector3(mount.x,mount.y+SUSPENSION[wheel],0)
	var pitch:=0.
	if pose>=3 and id in ART: pitch=-asin(minf(.39,(pose-2)*(.30 if id==15 else .225)/tip.x))
	var aim:=(orient(slope,gun) if close else facing(gun))*scale
	if dead:
		aim*=Basis(Vector3.RIGHT,(.14+.08*variant)*tilt)
		pitch=-.04-.043*variant
		offset.y-=.18*scale
		if variant==2 and id in [1,2,9,10,11,13]:
			# A separated turret has its own ground contact on a slope.
			var at:=p+Vector2.from_angle(hull+tilt*1.82)*3.22*scale
			if field.map.tiles[field.map.index(at)]!=5:
				var n:=slope_at(at,scale)
				where=Vector3(at.x*SQ,field.floor_map.lift(at)*LIFT,at.y*SQ)
				aim=orient(n,gun+tilt*.9)*Basis(Vector3.RIGHT,tilt*.48)*scale
				offset=n*.3*scale
	stream.add(top_keys[id+(gen*32 if close else 128)],Transform3D(aim,where+offset),Color(code,recoil,pitch,-idx))

func distant_vehicle(id:int,place:Vector3,heading:float,gun:float,gen:float,idx:int,now:float,pose:int,roll:float):
	var dir:=Vector2.from_angle(heading)*body_span
	hull_lod[id].upright(place,dir,body_span,Vector4(gen,0.,roll,idx))
	var pivot:=chassis[id]
	var tip:=barrels[id]
	if pivot.w<0.: return
	var recoil:=0.
	if now>=0. and now<.29: recoil=tip.z*(1.-smoothstep(.044,.29,now))
	var pitch:=0.
	if pose>=3 and id in ART: pitch=-asin(minf(.39,(pose-2)*(.30 if id==15 else .225)/tip.x))
	var aim:=Vector2.from_angle(gun)*body_span
	var offset:=dir*pivot.x
	var center:=place+Vector3(offset.x,pivot.y*body_span,offset.y)
	gun_lod[id].upright(center,aim,body_span,Vector4(gen,recoil,pitch,-idx))

func unit(i:int,p:Vector2,height:float,screen:Vector2,row:int,slot:int,angle:float,gun:float,phase:int,extra:int,elapsed:float,progress:float,key:int):
	var id:=slot%21
	var gen:=slot/21%3
	var body:bool=Geo.BODY[row%18]>=0
	# Per-entity transition is stable even as the visible instance list changes.
	var near:=detail_scale>=4.75 or (detail_scale>=3.25 and detail_scale>=(3.25 if body else 3.58)+float((key*89)&255)*.00455)
	var scale:=body_span if body else foot_span
	var place:=Vector3(p.x*SQ,height*LIFT,p.y*SQ)
	var team:=float(row>=18)
	var code:=team+float(gen)*2.
	if body:
		var cycle:float=cycles[id] if id<18 else .56
		var roll:=fposmod(progress/maxf(.18,cycle),1.)
		if not near and id<18 and slot<Era.SIDE_SIZE: distant_vehicle(id,place,angle,gun,code,i+1,elapsed,phase/4,roll)
		else:
			vehicle(moving,p,place,id,gen,angle,gun,scale,code,i+1,elapsed,phase/4,progress if slot>=Era.SIDE_SIZE else roll,near,slot>=Era.SIDE_SIZE)
	else:
		var pose:=extra*Gait.PHASES+phase
		if slot>=Era.SIDE_SIZE:
			var state:int=(West.YEARS[gen]+(0 if near else 3))*Gait.KIT_POSES+pose
			moving.bucket(West.man_keys[state]).upright(place,Vector2.from_angle(angle)*scale,scale,Vector4(code,0.,0.,i+1))
		elif near:
			var tf:=Transform3D(facing(angle)*scale,place)
			moving.add(pose_keys[pose],tf,Color(code,0.,0.,i+1))
		else:
			foot_lod[pose].upright(place,Vector2.from_angle(angle)*scale,scale,Vector4(code,0.,0.,i+1))
	# One ground contact per actor, independent of health and turret elevation.
	# Keep the contact in screen space for hover and interpolation. Only
	# the ink shader needs to undo the projected elevation.
	var lift_px:=roundf(screen.y+height*zoom)-roundf(screen.y)
	footprints.set_instance_transform_2d(i,Transform2D(0.,screen.round()))
	footprints.set_instance_custom_data(i,Color(id if body else 0,angle+PI*.25,0.,lift_px))

func rebuild_wrecks():
	wreck_dirty=false
	burnt.begin()
	fragments.count=0
	for item in field.landscape.traces.known_hulks.values():
		var p:Vector2=item.p
		if not wreck_rect.has_point(field.project(p)): continue
		var at:=Vector3(p.x*SQ,field.floor_map.lift(p)*LIFT,p.y*SQ)
		var id:int=item.model
		var gen:int=[1,0,2][item.era]
		var mode:int=item.variant
		var team:float=8.*(1+mode)+item.team+2.*gen
		var factor:float=field.METRE
		if id==18 or id>=21:
			var angle:=(-1. if item.key%2 else 1.)*(.21+.23*mode)
			var tf:=Transform3D(orient(slope_at(p,factor),item.yaw)*Basis(Vector3.RIGHT,angle)*factor,at+Vector3.UP*.46)
			burnt.add("wing%d_%d"%[id,item.era] if item.get("nato",false) else ("heli" if id==18 else Bomber.key(item.era,id-21)),tf,Color(team,0.,0.,0.))
		elif id>=19 or Geo.BODY[id]>=0:
			vehicle(burnt,p,at,id,gen,item.yaw,item.turret,factor,team,0,10.,0,0.,true,item.get("nato",false))
		for i in [1,2,5,0][mode]:
			var seed_angle:float=item.key*2.39+i*1.77
			var q:=p+Vector2.from_angle(seed_angle)*(2.18+fposmod(item.key*.71+i*1.17,2.42))
			if field.map.tiles[field.map.index(q)]==5: continue
			# Loose fragments have no simulation identity. A later impact can
			# remove a fragment even when its parent wreck lies outside the pit.
			if field.landscape.clearings.contains(q): continue
			var pos:=Vector3(q.x*SQ,field.floor_map.lift(q)*LIFT+.046,q.y*SQ)
			var scale:=factor*(.57+.62*absf(sin(seed_angle*.81)))
			var piece:=orient(slope_at(q,.45),seed_angle*3.73)*scale
			fragments.add(Transform3D(piece,pos),Color(team,0.,0.,0.))
	fragments.flush()
	burnt.finish()

func update_air(frame:Dictionary,alpha:float):
	clock=(frame.tick+alpha-1.)*.2
	wings.begin()
	var aircraft:=Air.aircraft_bounds(zoom)
	var rotor_scale:=Air.pixels_per_metre(zoom,false,field.MODEL_SCALE)/zoom
	var fixed_scale:=Air.pixels_per_metre(zoom,true,field.MODEL_SCALE)/zoom
	var t:=alpha+1. if alpha<0. else alpha
	for i in frame.special:
		if frame.equipment[i]/8%21!=18: continue
		var angles:Vector3=frame.motion[i]
		var hist:Vector3=frame.history[i]
		var pos:Vector2=frame.prev[i].lerp(frame.pos[i],t) if alpha>=0 else Vector2(hist.x,hist.y).lerp(frame.prev[i],t)
		var yaw:=lerp_angle(angles.x,angles.y,t) if alpha>=0 else lerp_angle(hist.z,angles.x,t)
		var path:Vector3=frame.special[i]
		var h:=lerpf(path.y,path.z,t) if alpha>=0. else lerpf(path.x,path.y,t)
		var high:=Air.elevation(field,pos,h,false)
		if not aircraft.has_point(Air.project_air(field,pos,high)): continue
		var sku:int=frame.equipment[i]/8
		var key:="wing18_%d"%[Era.START.find(sku%Era.SIDE_SIZE-18)] if sku>=Era.SIDE_SIZE else "heli"
		wings.add(key,Transform3D(facing(yaw)*rotor_scale,Vector3(pos.x*SQ,high,pos.y*SQ)),Color(float(frame.sprites[i]>=576),0.,-clock*13.,0.))
	for plane in Air.silhouettes(frame.air):
		var pos:Vector2=plane.prev.lerp(plane.pos,t) if alpha>=0 else plane.before.lerp(plane.prev,t)
		var h:=lerpf(plane.old_alt,plane.alt,t) if alpha>=0 else lerpf(plane.last_alt,plane.old_alt,t)
		var high:=Air.elevation(field,pos,h,true)
		if not aircraft.has_point(Air.project_air(field,pos,high)): continue
		var yaw:=lerp_angle(plane.from,plane.heading,t) if alpha>=0 else lerp_angle(plane.old,plane.from,t)
		var bank:=lerpf(plane.old_bank,plane.bank,t) if alpha>=0 else lerpf(plane.last_bank,plane.old_bank,t)
		var tf:=Transform3D(facing(yaw)*Basis(Vector3.RIGHT,bank)*fixed_scale,Vector3(pos.x*SQ,high,pos.y*SQ))
		wings.add("wing%d_%d"%[21+plane.kind,plane.era] if plane.get("nato",false) else Bomber.key(plane.era,plane.kind),tf,Color(float(plane.team),0.,0.,0.))
	var tick:float=frame.tick+alpha-1.
	for d in frame.air.get("falls",[]):
		if tick>=d.end: continue
		var pose:=Air.fall_pose(field,d,tick)
		if pose.w<0. or not aircraft.has_point(Air.fall_screen(field,pose)): continue
		var roll:float=d.bank+d.roll*pose.w*2.16
		var amount:=fixed_scale if d.fixed else rotor_scale
		var basis:=facing(d.yaw)*Basis(Vector3.BACK,-pose.w*.76)*Basis(Vector3.RIGHT,roll)
		var tf:=Transform3D(basis*amount,Vector3(pose.x*SQ,pose.z,pose.y*SQ))
		var key:=Bomber.key(d.era,d.model-21) if d.fixed else "heli"
		wings.add("wing%d_%d"%[d.model,d.era] if d.get("nato",false) else key,tf,Color(float(d.team),0.,0. if d.fixed else -clock*7.,0.))
	wings.finish()
