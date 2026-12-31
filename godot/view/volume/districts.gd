extends RefCounted
# Fixed projection buckets are just a cheap culling index. Faces and occlusion
# are rasterized in the same 3D depth buffer as the vehicles and infantry.
const Geometry=preload("res://view/volume/geometry.gd")
const Props=preload("res://sim/field_objects.gd")
const Sites=preload("res://view/volume/city_sites.gd")
const Apartments=preload("res://view/volume/apartments.gd")
const Skyline=preload("res://view/volume/skyline.gd")
const STEP:=40.
const SQ:=1.41421356237
const UP:=1.15470053838
var field
var data:Dictionary
var geometry:Geometry
var bins:={}
var bounds:=Rect2i()
var transforms:Array[Transform3D]=[]
var overview_keys:=PackedStringArray()
var footprints:Array[AABB]=[]
var picks:={}
var last:=Rect2i()
# Only the buckets crossing their projected size threshold need to be
# swapped during a zoom. Never rebuild an entire wood or street at once.
const STEPS:=8.
const MAX_LEVEL:=64
var level:=-1
var details:=PackedByteArray()
var standard:=PackedByteArray()
var bands:={}
var current:Dictionary={}
var changes:Dictionary={}
var members:Dictionary={}
var names:Dictionary={}
var indices:=PackedInt32Array()
var operations:=0
var changed:=true
# The low-zoom set is cheap to draw but expensive to rebuild per wheel
# notch. Retain its GPU buffers while the street view is active and vice versa.
var overview:=false
var parked:Dictionary={}
var props:=0
var count:=0
var lamps:Array[OmniLight3D]=[]
var entrances:Dictionary={}
var last_power:=-1.
var sites:=PackedInt32Array()
var apartments:=PackedInt32Array()

static func roof_kit(j:int) -> int:
	return 1+posmod(hash(j),5)

var skyline:=36.
var lamp_rect:=Rect2()

func _init(root:Node3D,f,mat:ShaderMaterial):
	field=f
	geometry=Geometry.new(root,mat)
	for i in 8:
		var lamp:=OmniLight3D.new()
		lamp.visible=false
		lamp.omni_range=8.5
		lamp.omni_attenuation=1.28
		lamp.light_color=Color("ffb26a")
		lamp.shadow_enabled=false
		lamps.append(lamp)
		root.add_child(lamp)

func build(source:Dictionary):
	data=source
	if data.is_empty(): return
	props=data.positions.size()
	indices.resize(props)
	details.resize(props)
	standard.resize(props)
	apartments.resize(props)
	sites.resize(props)
	transforms.resize(props)
	overview_keys.resize(props)
	footprints.resize(props)
	for j in props:
		var p:Vector2=data.positions[j]
		var s:Vector3=data.dimensions[j]
		var k:int=data.kind[j]
		# Preserve legacy object indices without drawing or picking boulders.
		if k==Props.ROCK: continue
		if k!=Props.BRIDGE:
			var variation:=fposmod(j*.75487766,.999)
			var span:=maxf(s.x+s.y,s.z+.27*(s.x+s.y))
			var weight:float=field.map.world_scale
			var threshold:=(20.+variation*6.)/maxf(1.,span)
			var boundary:=clampf(threshold,1.5/weight,3.2/weight)
			if k==Props.HOUSE or k==Props.TREE:
				# Promote only when projected features become legible. Scatter
				# transitions within each size class to avoid a whole block swap.
				var mid:=clampf((32.+variation*13.)/span,.62/weight,2.75/weight)
				boundary=clampf((116.+variation*36.)/span,(3.1+variation*.7)/weight,6.8/weight)
				if k==Props.TREE:
					mid=clampf((6.8+variation*3.1)/span,.85/weight,2.2/weight)
					boundary=clampf((36.+variation*11.)/span,3.7/weight,7.2/weight)
				var first:=clampi(ceili(mid*STEPS),1,MAX_LEVEL-1)
				standard[j]=first
				if not bands.has(first): bands[first]=[]
				bands[first].append(j)
			var band:=clampi(ceili(boundary*STEPS),1,MAX_LEVEL)
			details[j]=band
			if not bands.has(band): bands[band]=[]
			bands[band].append(j)
		var ry:float=0.
		var angle:float=data.yaw[j] if k==Props.HOUSE and data.has("yaw") else 0.
		var h:float=field.map.lift(p)
		var sx:=s.x*SQ
		var sy:=s.z*UP
		var sz:=s.y*SQ
		if k==Props.TREE:
			ry=fposmod(j*2.399963,TAU)
		elif k==Props.BRIDGE:
			# Keep the road horizontal across the channel. Pier length is
			# independent of deck level, including when a section collapses.
			h=field.volume.terrain.span(j,p,s)-.060*s.z
			sz*=1.17
		elif k==Props.HOUSE:
			ry=float((data.style[j]+j)%2)*PI
			if data.get("city_blocks",false):
				sites[j]=Sites.profile(s,data.style[j],p,field.map.extent)
			if sites[j]:
				# Authored terraces and retail plots face their own pavement.
				if data.style[j] in [11,12,15]: ry=0.
				else: ry=Apartments.street_angle(field.map,p,s,ry,angle)
				skyline=maxf(skyline,s.z+(s.x+s.y)*.25+3.)
			elif data.get("city_blocks",false) and data.style[j] in [9,10]:
				# Each 200 m court shares one of two sets of facade finishes.
				# Partition once at load, leaving the real footprint untouched.
				var court:=Vector2i((p/100.).floor())
				apartments[j]=Apartments.profile(s,data.style[j],j,hash(court))+5*(hash(court)&1)
				if Apartments.series(apartments[j])!=Apartments.Series.STANDARD:
					ry=Apartments.street_angle(field.map,p,s,ry,angle)
				skyline=maxf(skyline,s.z+(s.x+s.y)*.25+3.)
		var pos:=Vector3(p.x*SQ,h*UP,p.y*SQ)
		var basis:=Basis(Vector3.UP,ry-angle)*Basis.from_scale(Vector3(sx,sy,sz))
		# Turn the ridge along the long side without rotating the simulation footprint.
		if k==Props.HOUSE and s.y>s.x:
			basis=basis*Basis(Vector3.UP,PI*.5)
		transforms[j]=Transform3D(basis,pos)
		if k==Props.HOUSE and fposmod(j*.75487766,.999)<.58:
			var face:=Vector3(0.,0.,sz*.5+.8) if sx>sz else Vector3(sx*.5+.8,0.,0.)
			if angle: face=face.rotated(Vector3.UP,-angle)
			if sites[j] or apartments[j]:
				var door:=Sites.door_offset(sites[j]) if sites[j] else Apartments.door_offset(apartments[j])
				face=basis.z*.5+basis.z.normalized()*.8+basis.x*door
			entrances[j]=pos+face+Vector3.UP*minf(sy*.43,2.15)
		var dim:=Vector3(sx,sy,sz)
		if k==Props.BRIDGE: dim.y*=.47
		if k==Props.SERVICE and data.style[j]==4: dim.x*=1.93
		# House bounds reject distant rays only. Include tower caps, eaves
		# and stacks. Exact mesh picking below keeps courtyards clickable.
		if k==Props.HOUSE:
			dim*=Vector3(1.25,1.54,1.25)
			if angle:
				var axis:=Vector2.from_angle(angle).abs()
				dim=Vector3(dim.x*axis.x+dim.z*axis.y,dim.y,dim.z*axis.x+dim.x*axis.y)
		footprints[j]=AABB(pos-Vector3(dim.x*.5,.04,dim.z*.5),dim)
		var q:Vector2=field.flat(p)-Vector2(0.,h)
		var bin:=Vector2i((q/STEP).floor())
		if not bins.has(bin):
			bins[bin]=[]
			var cell:=Rect2i(bin,Vector2i.ONE)
			bounds=cell if not bounds.has_area() else bounds.merge(cell)
		bins[bin].append(j)
	field.volume.terrain.rebuild_decks()

func invalidate():
	level=-1
	changed=true
	if not parked.is_empty(): parked.level=-1

func switch_view():
	var previous:={ "geometry":geometry,"last":last,"level":level,"current":current,
		"members":members,"indices":indices,"changes":changes }
	for batch:Geometry.Batch in geometry.batches.values(): batch.node.visible=false
	if parked.is_empty():
		geometry=Geometry.new(geometry.root,geometry.mat)
		indices=PackedInt32Array()
		indices.resize(props)
		current={}
		members={}
		last=Rect2i()
		level=-1
		changes={}
	else:
		geometry=parked.geometry
		indices=parked.indices
		current=parked.current
		members=parked.members
		last=parked.last
		level=parked.level
		changes=parked.changes
		for batch:Geometry.Batch in geometry.batches.values(): batch.node.visible=true
	parked=previous
	overview=not overview
	changed=true

func set_stage(i:int):
	if not parked.is_empty() and parked.current.has(i): parked.changes[i]=true
	if current.has(i):
		changes[i]=true
		changed=true
	if data.kind[i]==Props.BRIDGE: field.volume.terrain.set_deck(i,field.landscape.known[i]>=3)

func key_for(k:int,v:int,b:int,near:bool) -> String:
	var id:=(int(near)<<12)|(k<<8)|(v<<2)|b
	if names.has(id): return names[id]
	if not near and k==Props.TREE:
		v=2 if v<12 else (13 if v<17 else (19 if v<21 else 24))
	var name:=("near" if near else "far")+"%d_%d_%d"%[k,v,b]
	names[id]=name
	return name

func insert(j:int,known:PackedByteArray):
	if known[j]>=4: return
	var k:int=data.kind[j]
	var key:String
	var pose:=transforms[j]
	if level<standard[j]:
		if k==Props.TREE:
			key=overview_keys[j]
			if known[j]!=0 or key.is_empty():
				key=Skyline.canopy(data.style[j],known[j])
				if known[j]==0: overview_keys[j]=key
			pose.basis=Basis.from_scale(pose.basis.get_scale())
		else: key=Skyline.house(data.style[j],sites[j],apartments[j],known[j])
	elif sites[j]:
		key=Sites.ensure(sites[j],known[j],level>=details[j])
	elif apartments[j]:
		key=Apartments.ensure(apartments[j],known[j],level>=details[j],roof_kit(j))
	else:
		key=key_for(k,data.style[j],known[j],level>=details[j])
	if not members.has(key): members[key]=[]
	var ids:Array=members[key]
	indices[j]=ids.size()
	ids.append(j)
	var powered:=entrances.has(j) and known[j]==0
	geometry.add(key,pose,Color(fposmod(j*.75487766,.999),known[j],k,float(powered)))
	current[j]=key
	operations+=1

func remove(j:int):
	if not current.has(j): return
	var key:String=current[j]
	var ids:Array=members[key]
	var index:=indices[j]
	var tail:int=ids.pop_back()
	if tail!=j:
		ids[index]=tail
		indices[tail]=index
	var batch:Geometry.Batch=geometry.batches[key]
	batch.swap_remove(index)
	current.erase(j)
	operations+=1

# Only visit strips that entered or left the camera. A pan of one bin used
# to walk every key in both passes, even with most of a large map offscreen.
func visit_strip(area:Rect2i,adding:bool,known:PackedByteArray):
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var cell:=Vector2i(x,y)
			if not bins.has(cell): continue
			if adding:
				for j:int in bins[cell]: insert(j,known)
			else:
				for j:int in bins[cell]: remove(j)

func difference(full:Rect2i,shared:Rect2i,adding:bool,known:PackedByteArray):
	if full==shared: return
	visit_strip(Rect2i(full.position,Vector2i(full.size.x,shared.position.y-full.position.y)),adding,known)
	visit_strip(Rect2i(full.position.x,shared.end.y,full.size.x,full.end.y-shared.end.y),adding,known)
	visit_strip(Rect2i(full.position.x,shared.position.y,shared.position.x-full.position.x,shared.size.y),adding,known)
	visit_strip(Rect2i(shared.end.x,shared.position.y,full.end.x-shared.end.x,shared.size.y),adding,known)

func update(rect:Rect2,zoom:float,known:PackedByteArray):
	# Include the offscreen casters of the low evening sun. The fixed camera
	# makes these bounds stable between changes in simulation time.
	var lo:=Vector2i(((rect.position-Vector2(50,36))/STEP).floor())
	var hi:=Vector2i(((rect.end+Vector2(50,skyline))/STEP).ceil())
	# Keep the full overview resident when its edges are only a few
	# screen pixels outside the camera. No need to recopy the whole forest
	# every time a corner crosses one projection bucket.
	var bucket:=Rect2i(lo,hi-lo).intersection(bounds)
	if zoom<.4 and bucket.grow(ceili(96./(STEP*zoom))).encloses(bounds): bucket=bounds
	var z:float=zoom*sqrt(clampf(float(field.scaler.internal.y)/900.,.61,2.25))
	var target:=clampi(floori(z*STEPS),0,MAX_LEVEL)
	var use_map:bool=data.get("city_blocks",false) and target<4
	if use_map!=overview: switch_view()
	if use_map:
		bucket=bounds
		target=0
	if last==bucket and level==target and not changed: return
	var rebuild:=level<0 or not bucket.intersects(last)
	if not rebuild and level!=target:
		for band in range(mini(level,target)+1,maxi(level,target)+1):
			if not bands.has(band): continue
			for j:int in bands[band]:
				if current.has(j): changes[j]=true
	level=target
	if rebuild:
		geometry.begin()
		members.clear()
		current.clear()
	elif last!=bucket:
		difference(last,last.intersection(bucket),false,known)
	if not rebuild:
		for j:int in changes:
			if not current.has(j): continue
			remove(j)
			insert(j,known)
	if rebuild:
		visit_strip(bucket,true,known)
	elif last!=bucket:
		difference(bucket,last.intersection(bucket),true,known)
	last=bucket
	changes.clear()
	changed=false
	geometry.finish()
	count=geometry.instances
	last_power=-1.

# Use the same last-observed damage state as the mesh. Hidden changes in
# the simulation must never turn off an entrance light across the fog.
func illuminate(rect:Rect2,zoom:float,day:float,enhanced:bool):
	var power:float=(1.-day)*smoothstep(3.,8.,zoom) if enhanced else 0.
	if power==last_power and (power==0. or lamp_rect==rect): return
	last_power=power
	lamp_rect=rect
	var nearest:Array[Vector2]=[]
	if power>.001:
		for j:int in entrances:
			if not current.has(j) or field.landscape.known[j]!=0: continue
			var p:Vector3=entrances[j]
			var pixel:Vector2=field.flat(Vector2(p.x,p.z))*.70710678-Vector2(0.,p.y*.8660254)
			if rect.grow(9.).has_point(pixel):
				nearest.append(Vector2(pixel.distance_squared_to(rect.get_center()),j))
		nearest.sort()
	for i in lamps.size():
		var lamp:=lamps[i]
		lamp.visible=i<nearest.size()
		if lamp.visible:
			lamp.position=entrances[int(nearest[i].y)]
			lamp.light_energy=power*2.9

func pick(origin:Vector3,dir:Vector3,projected:Vector2,known:PackedByteArray) -> int:
	var cell:=Vector2i((projected/STEP).floor())
	var found:=-1
	var nearest:=INF
	for dy in range(-1,1+ceili(skyline/STEP)):
		for dx in range(-1,2):
			var group:Vector2i=cell+Vector2i(dx,dy)
			if not bins.has(group): continue
			for i:int in bins[group]:
				if known[i]>=4: continue
				var b:AABB=footprints[i]
				if known[i]==3 and data.kind[i]!=Props.BRIDGE: b.size.y*=.23
				var hit=b.intersects_ray(origin,dir)
				if hit==null: continue
				if data.kind[i]==Props.HOUSE:
					if not current.has(i): continue
					var key:String=current[i]
					if not picks.has(key): picks[key]=Geometry.model(key).generate_triangle_mesh()
					var mesh:TriangleMesh=picks[key]
					var inv:=transforms[i].affine_inverse()
					var surface:=mesh.intersect_ray(inv*origin,(inv.basis*dir).normalized())
					if surface.is_empty(): continue
					hit=transforms[i]*surface.position
				var d:=origin.distance_squared_to(hit)
				if d<nearest:
					found=i
					nearest=d
	return found
