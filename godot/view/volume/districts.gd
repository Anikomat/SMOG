extends RefCounted
# Fixed projection buckets are just a cheap culling index. Faces and occlusion
# are rasterized in the same 3D depth buffer as the vehicles and infantry.
const Geometry=preload("res://view/volume/geometry.gd")
const Props=preload("res://sim/field_objects.gd")
const STEP:=40.
const SQ:=1.41421356237
const UP:=1.15470053838
var field
var data:Dictionary
var geometry:Geometry
var bins:={}
var transforms:Array[Transform3D]=[]
var footprints:Array[AABB]=[]
var picks:={}
var last:=Rect2i()
# Only the buckets crossing their projected size threshold need to be
# swapped during a zoom. Never rebuild an entire wood or street at once.
const STEPS:=8.
const MAX_LEVEL:=64
var level:=-1
var details:=PackedByteArray()
var bands:={}
var current:Dictionary={}
var changes:Dictionary={}
var members:Dictionary={}
var names:Dictionary={}
var indices:=PackedInt32Array()
var operations:=0
var changed:=true
var props:=0
var count:=0

func _init(root:Node3D,f,mat:ShaderMaterial):
	field=f
	geometry=Geometry.new(root,mat)

func build(source:Dictionary):
	data=source
	if data.is_empty(): return
	props=data.positions.size()
	indices.resize(props)
	details.resize(props)
	transforms.resize(props)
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
			var threshold:=(20.+variation*6.)/maxf(1.,span)
			if k==Props.TREE: threshold=(25.+variation*8.)/maxf(1.,span)
			var weight:float=field.map.world_scale
			var boundary:=clampf(threshold,(2.19 if k==Props.TREE else 1.5)/weight,(5.6 if k==Props.TREE else 3.2)/weight)
			var band:=clampi(ceili(boundary*STEPS),1,MAX_LEVEL)
			details[j]=band
			if not bands.has(band): bands[band]=[]
			bands[band].append(j)
		var ry:float=0.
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
		var pos:=Vector3(p.x*SQ,h*UP,p.y*SQ)
		var basis:=Basis(Vector3.UP,ry)*Basis.from_scale(Vector3(sx,sy,sz))
		# Turn the ridge along the long side without rotating the simulation footprint.
		if k==Props.HOUSE and s.y>s.x:
			basis=basis*Basis(Vector3.UP,PI*.5)
		transforms[j]=Transform3D(basis,pos)
		var dim:=Vector3(sx,sy,sz)
		if k==Props.BRIDGE: dim.y*=.47
		if k==Props.SERVICE and data.style[j]==4: dim.x*=1.93
		# House bounds reject distant rays only. Include tower caps, eaves
		# and stacks. Exact mesh picking below keeps courtyards clickable.
		if k==Props.HOUSE: dim*=Vector3(1.25,1.54,1.25)
		footprints[j]=AABB(pos-Vector3(dim.x*.5,.04,dim.z*.5),dim)
		var q:=Vector2(p.x-p.y,(p.x+p.y)*.5-h)
		var bin:=Vector2i((q/STEP).floor())
		if not bins.has(bin): bins[bin]=[]
		bins[bin].append(j)
	field.volume.terrain.rebuild_decks()

func set_stage(i:int):
	if current.has(i):
		changes[i]=true
		changed=true
	if data.kind[i]==Props.BRIDGE: field.volume.terrain.set_deck(i,field.landscape.known[i]==3)

func key_for(k:int,v:int,b:int,near:bool) -> String:
	var id:=(int(near)<<12)|(k<<8)|(v<<2)|b
	if names.has(id): return names[id]
	if not near and k==Props.TREE:
		v=2 if v<12 else (13 if v<17 else (19 if v<21 else 24))
	var name:=("near" if near else "far")+"%d_%d_%d"%[k,v,b]
	names[id]=name
	return name

func insert(j:int,known:PackedByteArray):
	var k:int=data.kind[j]
	var key:=key_for(k,data.style[j],known[j],level>=details[j])
	if not members.has(key): members[key]=[]
	var ids:Array=members[key]
	indices[j]=ids.size()
	ids.append(j)
	geometry.add(key,transforms[j],Color(fposmod(j*.75487766,.999),known[j],k,0.))
	current[j]=key
	operations+=1

func remove(j:int):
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

func update(rect:Rect2,zoom:float,known:PackedByteArray):
	# Include the offscreen casters of the low evening sun. The fixed camera
	# makes these bounds stable between changes in simulation time.
	var lo:=Vector2i(((rect.position-Vector2(50,36))/STEP).floor())
	var hi:=Vector2i(((rect.end+Vector2(50,36))/STEP).ceil())
	var bucket:=Rect2i(lo,hi-lo)
	var z:float=zoom*sqrt(clampf(float(field.scaler.internal.y)/900.,.61,2.25))
	var target:=clampi(floori(z*STEPS),0,MAX_LEVEL)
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
		for cell:Vector2i in bins:
			if not last.has_point(cell) or bucket.has_point(cell): continue
			for j:int in bins[cell]: remove(j)
	if not rebuild:
		for j:int in changes:
			if not current.has(j): continue
			remove(j)
			insert(j,known)
	if rebuild or last!=bucket:
		for cell:Vector2i in bins:
			if not bucket.has_point(cell) or (not rebuild and last.has_point(cell)): continue
			for j:int in bins[cell]: insert(j,known)
	last=bucket
	changes.clear()
	changed=false
	geometry.finish()
	count=geometry.instances

func pick(origin:Vector3,dir:Vector3,projected:Vector2,known:PackedByteArray) -> int:
	var cell:=Vector2i((projected/STEP).floor())
	var found:=-1
	var nearest:=INF
	for dy in range(-1,2):
		for dx in range(-1,2):
			var group:Vector2i=cell+Vector2i(dx,dy)
			if not bins.has(group): continue
			for i:int in bins[group]:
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
