extends RefCounted

const Terrain=preload("res://sim/terrain.gd")
enum { TREE, HOUSE, BRIDGE, SERVICE, ROCK }
const LABELS:=["tree","house","bridge","service","rock"]
const MAX_VARIANTS:=[28,27,1,6,6]
const DIMENSIONS:=[Vector3(4,4,8),Vector3(6,5,5),Vector3(48,9,3),Vector3(3,3,4),Vector3(4,3,2)]
const BIN:=32.
const FIXED:=1
const COMBUSTIBLE:=2
const FUEL:=4
const BASE_LIFE:=[21.,84.,180.,35.,300.]
const TREE_LIFE:=[1.,.76,.29,0.]
const HOUSE_LIFE:=[1.,.86,.52,0.]
var terrain:Terrain
# The first five arrays are immutable after setup and shared with the renderer.
var pos:=PackedVector2Array()
var sizes:=PackedVector3Array()
# Optional eighth field in a building row, radians in the map XY plane.
var yaw:=PackedFloat32Array()
var style:=PackedByteArray()
var kind:=PackedByteArray()
var cells:=PackedInt32Array()
var hp:=PackedFloat32Array()
var full:=PackedFloat32Array()
var stage:=PackedByteArray()
var flags:=PackedByteArray()
var bins:={}
# Rocks are excluded from normal damage queries, but a crater can remove them.
var rock_bins:={}
# Broad phase for a moving vehicle. Mark the cells intersecting an expanded
# tree point, including persistent marks for felled and regrown trees.
const TRUNK_PAD:=6.
var trunk_cells:=PackedByteArray()
var layers:={}
var spans:={}
var large_footprints:=false
var names:={}
var named:={}
var links:={}
var groups:={}
var touched:={}
var changes:=PackedInt32Array()
var cleared:={}
var stripped:={}
var changed_at:=PackedInt32Array()
var revision:=0
var catalogue:Dictionary
var city_blocks:=false

func _init(map:Terrain,source:Dictionary,cfg:Dictionary):
	terrain=map
	city_blocks=source.get("architecture","")=="moscow"
	trunk_cells.resize(map.tiles.size())
	var s:=map.world_scale
	if int(source.get("extent",map.source_extent))==map.source_extent:
		for row in source.get("objects",[]):
			if row.size()<7: continue
			create(Vector2(row[0],row[1])*s,int(row[2]),int(row[3]),Vector3(row[4],row[5],row[6])*s,float(row[7]) if row.size()>7 and int(row[2])==HOUSE else 0.)
	for spec in cfg.get("objects",[]):
		var k:=LABELS.find(str(spec.get("kind","house")))
		var p=spec.get("at",[])
		if k<0 or p.size()!=2: continue
		var dims:Vector3=DIMENSIONS[k]*s
		var size=spec.get("size",[])
		if size.size()==3: dims=Vector3(size[0],size[1],size[2])
		var idx:=create(Vector2(p[0],p[1]),k,int(spec.get("variant",0)),dims,float(spec.get("yaw",0.)))
		if idx>=0: configure(idx,spec)
	for spec in cfg.get("overrides",[]):
		var idx:=resolve(spec)
		if idx>=0: configure(idx,spec)
		else: push_warning("Unknown landscape target "+str(spec.get("target",spec.get("target_at",null))))
	for i in layers:
		if map.ground_type[i] not in [0,1]: continue
		var value:=standing_cover(i)
		if value.x>0.: map.shelter[i]=value.x
	# Street wrecks and pre-existing bodies are a visual survey, outside
	# the interactive object table and all collision and damage queries.
	var street:=[]
	if int(source.get("extent",map.source_extent))==map.source_extent:
		for row in source.get("street",[]):
			if not row is Array or row.size()!=5: continue
			var item:=int(row[3])
			if item<0 or item>8: continue
			street.append({"p":Vector2(row[0],row[1])*s,"yaw":float(row[2]),"kind":item,"seed":int(row[4])})
	catalogue={"street":street,"positions":pos,"dimensions":sizes,"yaw":yaw,"kind":kind,"style":style,"names":named.duplicate(),"flags":flags}
	if city_blocks: catalogue.city_blocks=true

func create(p:Vector2,k:int,v:int,dims:Vector3,angle:=0.) -> int:
	if k<0 or k>=LABELS.size() or not p.is_finite() or p.x<0 or p.y<0 or p.x>=terrain.extent or p.y>=terrain.extent: return -1
	var id:=pos.size()
	var cell:=terrain.index(p)
	v=clampi(v,0,MAX_VARIANTS[k]-1)
	var life:float=BASE_LIFE[k]
	var traits:=0
	match k:
		TREE:
			traits=COMBUSTIBLE
			life*=clampf(dims.z*.10,.55,1.45)
		HOUSE:
			traits=COMBUSTIBLE
			life*=1.42 if v>=18 else (.69 if v<3 or v/3==4 else 1.)
			if city_blocks and v in [9,10]:
				life*=clampf(dims.z/(8.*terrain.world_scale),1.,2.35)
		BRIDGE:
			var deck:=PackedInt32Array()
			var a:=terrain.cell(p-Vector2(dims.x*.5+terrain.pitch,dims.y*.5+terrain.pitch))
			var b:=terrain.cell(p+Vector2(dims.x*.5+terrain.pitch,dims.y*.5+terrain.pitch))
			for y in range(a.y,b.y+1):
				for x in range(a.x,b.x+1):
					var i:=x+terrain.width*y
					if terrain.ground_type[i]==6: deck.append(i)
			spans[id]=deck
		SERVICE:
			if v==0: traits=COMBUSTIBLE|FUEL
			if v in [2,4,5]: traits=COMBUSTIBLE
			if v==5: life=12.
		ROCK: traits=FIXED
	pos.append(p)
	kind.append(k)
	sizes.append(dims.clampf(.25,128.))
	yaw.append(angle if k==HOUSE and is_finite(angle) else 0.)
	if k in [HOUSE,SERVICE] and Vector2(dims.x,dims.y).length()>18.*terrain.world_scale:
		large_footprints=true
	style.append(v)
	flags.append(traits)
	cells.append(cell)
	hp.append(life)
	full.append(life)
	stage.append(0)
	changed_at.append(-200)
	# Retain the numeric ID in older maps, but retire it from spatial queries.
	var key:=Vector2i((p/BIN).floor())
	if k==ROCK:
		if not rock_bins.has(key): rock_bins[key]=[]
		rock_bins[key].append(id)
		return id
	if not bins.has(key): bins[key]=[]
	bins[key].append(id)
	if k==TREE:
		var lo:=terrain.cell(p-Vector2.ONE*TRUNK_PAD)
		var hi:=terrain.cell(p+Vector2.ONE*TRUNK_PAD)
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1): trunk_cells[y*terrain.width+x]=1
	if k in [TREE,HOUSE,SERVICE]:
		if not layers.has(cell): layers[cell]=[]
		layers[cell].append(id)
	return id

func configure(i:int,spec:Dictionary):
	if spec.has("id"):
		var key:=str(spec.id)
		if not key.is_empty() and not names.has(key):
			names[key]=i
			named[i]=key
		else: push_warning("Invalid or duplicate landscape ID "+key)
	if spec.has("hp"):
		full[i]=maxf(1.,float(spec.hp))
		hp[i]=full[i]
	if spec.has("breakable"):
		flags[i]=flags[i]&~FIXED if spec.breakable else flags[i]|FIXED
	if spec.has("flammable"):
		flags[i]=flags[i]|COMBUSTIBLE if spec.flammable else flags[i]&~COMBUSTIBLE
	if spec.has("on_destroy") and spec.on_destroy is Array: links[i]=spec.on_destroy.duplicate(true)
	if spec.has("tag"):
		var tag:=str(spec.tag)
		if not groups.has(tag): groups[tag]=[]
		groups[tag].append(i)

# Coordinate anchors survive re-bakes that reorder the static catalogue.
func resolve(spec:Dictionary) -> int:
	if not spec.has("target_at"): return lookup(spec.get("target",-1))
	var v=spec.target_at
	if not v is Array or v.size()!=2: return -1
	var k:=LABELS.find(str(spec.get("kind","")))
	if k<0: return -1
	var at:=Vector2(v[0],v[1])
	var radius:=clampf(float(spec.get("tolerance",2.)),.01,32.)
	var candidate:=-1
	var best:=INF
	for i in nearby(at,radius):
		if kind[i]!=k: continue
		var d:=pos[i].distance_squared_to(at)
		if d<best:
			best=d
			candidate=i
	return candidate

func lookup(key) -> int:
	if key is int or key is float:
		var j:=int(key)
		return j if j>=0 and j<pos.size() else -1
	return int(names.get(str(key),-1))

func nearby(p:Vector2,r:float) -> PackedInt32Array:
	var ids:=PackedInt32Array()
	var a:=Vector2i(((p-Vector2.ONE*r)/BIN).floor())
	var b:=Vector2i(((p+Vector2.ONE*r)/BIN).floor())
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var key:=Vector2i(x,y)
			if not bins.has(key): continue
			for i:int in bins[key]:
				if p.distance_squared_to(pos[i])<=r*r: ids.append(i)
	return ids

# Craters also remove fixed objects, including rocks, which normal combat
# queries deliberately omit. Keep their index separate from those queries.
func crater_nearby(p:Vector2,r:float) -> PackedInt32Array:
	var ids:=nearby(p,r)
	var a:=Vector2i(((p-Vector2.ONE*r)/BIN).floor())
	var b:=Vector2i(((p+Vector2.ONE*r)/BIN).floor())
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			for i:int in rock_bins.get(Vector2i(x,y),[]):
				if p.distance_squared_to(pos[i])<=r*r: ids.append(i)
	return ids

func distance(p:Vector2,i:int) -> float:
	var offset:Vector2=p-pos[i]
	if yaw[i]: offset=offset.rotated(-yaw[i])
	offset=offset.abs()
	if kind[i]==TREE: return maxf(0.,offset.length()-sizes[i].x*.27)
	return (offset-Vector2(sizes[i].x,sizes[i].y)*.5).maxf(0.).length()

func set_stage(i:int,value:int,now:int):
	if stage[i]==value: return
	stage[i]=value
	changed_at[i]=now
	if not touched.has(i):
		touched[i]=true
		changes.append(i)
	revision+=1

# x is small-arms cover, y is canopy/wall density and z is obstruction.
# Open fields can contain an isolated tree, without becoming a solid forest.
func standing_cover(cell:int) -> Vector3:
	if stripped.has(cell): return Vector3.ZERO
	var t:=terrain.ground_type[cell]
	if not layers.has(cell): return Vector3(1.,1.,0.) if t in [2,3] else Vector3.ZERO
	var foliage:=0.
	var walls:=0.
	var trees:=0
	var houses:=0
	var clutter:=0.
	var fences:=0.
	for i:int in layers[cell]:
		if cleared.has(i): continue
		var k:=kind[i]
		var v:=stage[i]
		if k==TREE:
			trees+=1
			foliage+=TREE_LIFE[v]
			if v>=2: clutter+=.037
		elif k==HOUSE:
			houses+=1
			walls+=HOUSE_LIFE[v]
			clutter=maxf(clutter,[0.,.04,.18,.38][v])
		elif style[i]!=5:
			fences=maxf(fences,.26 if v<2 else .13)
	var cover:=maxf(minf(.42,foliage*.14),minf(.80,walls*.72))
	var density:=1.
	if t in [2,3]:
		density=(foliage+walls*2.)/maxf(1.,trees+houses*2.) if trees+houses>0 else 1.
		cover=lerpf(.16 if t==2 else .64,1.,density)
	elif houses>0: cover=maxf(cover,.45)
	if t in [4,5,6]: return Vector3.ZERO
	return Vector3(maxf(fences,cover),density,minf(.54,clutter))
