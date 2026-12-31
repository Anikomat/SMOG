extends RefCounted
## Screen-size variants of roadside fittings. Coordinates remain in metres.
const Furniture=preload("res://view/volume/street_furniture.gd")
const LEAF=[Color("567342"),Color("67834a"),Color("49663a"),Color("738b51")]
const WOOD=Color("70533a")
const IRON=Color("435654")
const STEEL=Color("75827e")
const DARK=Color("293535")
const BLUE=Color("24658a")
const PALE=Color("c6c6ae")
const RED=Color("a94831")

static func lobe(m,center:Vector3,r:Vector3,n:int,seed:int):
	for i in n:
		var a:=TAU*i/n
		var b:=TAU*(i+1)/n
		var v:=center+Vector3(cos(a)*r.x,0,sin(a)*r.z)
		var w:=center+Vector3(cos(b)*r.x,0,sin(b)*r.z)
		m.face(center+Vector3.UP*r.y,v,w,center+Vector3.UP*r.y,LEAF[(seed+i)%4],32)
		m.face(center-Vector3.UP*r.y,w,v,center-Vector3.UP*r.y,LEAF[(seed+1)%4],32)

static func tree(m,level:int):
	if level==0:
		m.tube(Vector3(0,0,0),Vector3(0,3.8,0),.15,.065,WOOD,3,35)
		lobe(m,Vector3(0,4.35,0),Vector3(1.36,1.55,1.32),5,1)
	else:
		m.box(0,-.045,0,1.54,.065,1.54,IRON)
		m.tube(Vector3(0,0,0),Vector3(.02,4.2,.04),.17,.05,WOOD,5,35)
		for i in 3:
			var a:=TAU*i/3.+.3
			var tip:=Vector3(cos(a)*.76,3.91+(i%2)*.27,sin(a)*.76)
			m.tube(Vector3(0,2.1+i*.2,0),tip,.06,.025,WOOD,3,35)
			lobe(m,tip+Vector3.UP*.22,Vector3(.72,.92,.72),5,i)
		lobe(m,Vector3(.02,4.75,.04),Vector3(.78,.92,.76),6,2)

static func lamp(m,double_arm:bool,level:int):
	m.tube(Vector3(0,-.05,0),Vector3(0,8.12,0),.12,.06,STEEL,3 if level==0 else 5,38)
	if level>0: m.box(0,-.06,0,.48,.22,.48,IRON,38)
	for s:float in ([-1.,1.] if double_arm else [1.]):
		m.tube(Vector3(0,7.8,0),Vector3(0,8.5,1.85*s),.065,.044,STEEL,3,38)
		m.box(0,8.32,2.02*s,.4,.19,.8,Color("f4d79a"),36)

static func simple(m,k:int,level:int):
	match k:
		0,1: lamp(m,k==1,level)
		22: tree(m,level)
		2,3,4:
			m.tube(Vector3.ZERO,Vector3(0,3.35 if k==2 else 6.5,0),.1,.07,STEEL,3,38)
			m.box(0,2.26,.105,.43,1.08,.20,DARK)
			if level>0:
				for i in 3: m.disc(0,3.13-i*.31,.28,.086,[RED,Color("b78a39"),Color("508877")][i],45+i)
			if k>2:
				var arm:float=-4.7 if k==3 else -7.3
				m.tube(Vector3(0,6.4,0),Vector3(arm,6.4,0),.08,.06,STEEL,3,38)
				m.box(arm,5.04,0,.63,1.39,.28,DARK)
		5:
			m.tube(Vector3.ZERO,Vector3(0,2.75,0),.052,.044,STEEL,3,38)
			m.box(0,2.04,.03,.73,.73,.075,BLUE)
			m.face(Vector3(-.265,2.17,.075),Vector3(.265,2.17,.075),Vector3(0,2.68,.075),Vector3(0,2.68,.075),PALE)
		6:
			m.box(0,2.7,0,4.62,.12,2.06,BLUE)
			m.box(0,.22,-.79,4.,1.98,.047,Color("53757d"),36)
			for x:float in [-2.,2.]:
				m.tube(Vector3(x,0,.73),Vector3(x,2.7,.73),.06,.06,IRON,3,38)
			if level>0: m.bench()
		7:
			m.box(0,.47,0,1.78,.10,.59,WOOD)
			m.box(0,.64,-.29,1.78,.38,.07,WOOD)
			for x:float in [-.67,.67]: m.box(x,0,0,.12,.48,.59,IRON,38)
		8,9:
			m.box(0,0,0,1.88,1.0,.88,IRON)
			m.box(0,2.27,0,2.24,.12,1.34,BLUE)
			for x:float in [-.91,.91]:
				m.tube(Vector3(x,.9,0),Vector3(x,2.3,0),.04,.04,IRON,3,38)

static func finish(m) -> ArrayMesh:
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=m.vertices
	arrays[Mesh.ARRAY_COLOR]=m.colors
	arrays[Mesh.ARRAY_INDEX]=m.indices
	var result:=ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return result

# Merge nearby vertices within the same paint/material group. Preserve the
# color channel used by the scenery shader and discard collapsed triangles.
static func clustered(source:Mesh,step:float) -> ArrayMesh:
	var src:=[source.surface_get_arrays(0)]
	var verts:PackedVector3Array=src[0][Mesh.ARRAY_VERTEX]
	var cols:PackedColorArray=src[0][Mesh.ARRAY_COLOR]
	var inds:PackedInt32Array=src[0][Mesh.ARRAY_INDEX]
	var m:=Furniture.new()
	var lookup:={}
	var remap:=PackedInt32Array()
	remap.resize(verts.size())
	for i in verts.size():
		var v:=verts[i]
		var c:=cols[i]
		var cell:=Vector3i((v/step).round())
		var key:=Vector4i(cell.x,cell.y,cell.z,int(c.to_rgba32()))
		if not lookup.has(key):
			lookup[key]=m.vertices.size()
			m.vertices.append(Vector3(cell)*step)
			m.colors.append(c)
		remap[i]=lookup[key]
	var seen:={}
	for i in range(0,inds.size(),3):
		var a:=remap[inds[i]]
		var b:=remap[inds[i+1]]
		var c:=remap[inds[i+2]]
		if a==b or b==c or a==c: continue
		var key:=Vector3i(a,b,c)
		if seen.has(key): continue
		seen[key]=true
		m.indices.append_array(PackedInt32Array([a,b,c]))
	if m.indices.is_empty(): return source
	return finish(m)

static func make(source:Mesh,k:int,level:int) -> Mesh:
	if k<=9 or k==22:
		var m:=Furniture.new()
		simple(m,k,level)
		return finish(m)
	var size:=source.get_aabb().size
	var step:=maxf(.16 if level>0 else .4, maxf(size.x,maxf(size.y,size.z))*(.035 if level>0 else .075))
	return clustered(source,step)
