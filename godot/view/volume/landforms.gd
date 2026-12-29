extends RefCounted
const Geom=preload("res://view/volume/geometry.gd")
const SQ:=1.41421356237
var field
var root:Node3D
var meshes:={}
var tile_edge:float
var across:int
var last_bounds:=Rect2i()
var last_level:=-1
var count:=0
var triangles:=0
var max_h:=0.
var bridges:Dictionary={}
var walk_texture:ImageTexture
const Map=preload("res://sim/terrain.gd")

func _init(node:Node3D,view):
	field=view
	root=node
	across=ceili(field.map.source_extent/50.)
	tile_edge=float(field.extent)/across
	# The highest peak bounds visible panels and cursor ray intersections.
	for h in field.map.heights: max_h=maxf(max_h,h*field.map.world_scale)
	max_h=maxf(45.*field.map.world_scale,max_h+35.*field.map.world_scale)

func refresh(view_rect:Rect2,zoom:float):
	# All patches switch together. Common vertices prevent LOD cracks.
	var z:float=zoom*field.map.world_scale
	var steps:=50 if z>4. else (25 if z>1.65 else (10 if z>.7 else 5))
	var lo:=(view_rect.position/tile_edge).floor()
	var hi:=(view_rect.end/tile_edge).ceil()
	var snap:=Rect2i(Vector2i(lo),Vector2i(hi-lo))
	if last_level==steps and last_bounds==snap: return
	last_bounds=snap
	last_level=steps
	for key in meshes: meshes[key].node.visible=key==steps
	if not meshes.has(steps):
		var plane:=PlaneMesh.new()
		plane.size=Vector2.ONE
		plane.subdivide_depth=steps-1
		plane.subdivide_width=steps-1
		var patch:=Geom.Batch.new(root,field.land,plane,steps*steps*2)
		patch.node.name="HeightTiles"+str(steps)
		patch.node.extra_cull_margin=max_h*1.21
		patch.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meshes[steps]=patch
	var group:Geom.Batch=meshes[steps]
	group.count=0
	var basis:=Basis.from_scale(Vector3(tile_edge*SQ,1.,tile_edge*SQ))
	for y in across:
		for x in across:
			var projected:=(x-y)*tile_edge
			if projected<(lo.x-1.)*tile_edge or projected>(hi.x+1.)*tile_edge: continue
			var depth:=(x+y+1)*tile_edge*.5
			if depth<(lo.y-.5)*tile_edge or depth>(hi.y+.5)*tile_edge+max_h: continue
			var center:=Vector3(x+.5,0,y+.5)*(tile_edge*SQ)
			group.add(Transform3D(basis,center),Color.WHITE)
	group.flush()
	count=group.count
	triangles=count*steps*steps*2

func contact(q:Vector2) -> Vector2:
	# Follow the fixed camera ray from high to low. The heightmap is shared
	# with the vertex shader. Keep screen-space commands on the same surface.
	var flat:=Vector2(q.y+q.x*.5,q.y-q.x*.5)
	# A ray that crosses an elevated bridge has two valid roots. Select
	# the solid span before trying the lower, continuous land surface.
	for bridge in bridges.values():
		var deck:float=bridge.level
		var hit:=flat+Vector2(deck,deck)
		var local:Vector2=(hit-bridge.p).abs()
		if local.x>bridge.half.x or local.y>bridge.half.y: continue
		if bridge.broken and local.x<bridge.half.x*.276: continue
		if absf(field.floor_map.lift(hit)-deck)<.0007: return hit
	var h:float=field.floor_map.lift(flat)
	for i in 8:
		var pt:=flat+Vector2(h,h)
		var next:float=field.floor_map.lift(pt)
		if absf(next-h)<.0007: return pt.clampf(1.,field.extent-1.)
		h=next
	var hi:=max_h
	var lo:=0.
	for j in 19:
		h=(lo+hi)*.5
		if field.floor_map.lift(flat+Vector2(h,h))>h: lo=h
		else: hi=h
	return (flat+Vector2(h,h)).clampf(1.,field.extent-1.)

# The channel is kept below the deck in the real terrain and depth buffer.
# A display-only copy of the elevation grid supplies the camera, people and
# movement interpolation. Do not teach the simulation about unseen damage.
func span(index:int,p:Vector2,dim:Vector3) -> float:
	var bank:=Vector2(dim.x*.442,0.)
	var half:=Vector2(dim.x*.5,dim.y*.485)
	var level:float=maxf(field.map.lift(p-bank),field.map.lift(p+bank))+.18*field.map.world_scale
	level=roundf(level*64./field.map.world_scale)*field.map.world_scale/64.
	bridges[index]={"p":p,"half":half,"level":level,"broken":false}
	return level

func set_deck(index:int,broken:bool):
	if not bridges.has(index) or bridges[index].broken==broken: return
	bridges[index].broken=broken
	rebuild_decks()
	root.actors.wreck_dirty=true
	field.frames.key_zoom=-1.

func rebuild_decks():
	if bridges.is_empty(): return
	var base:Map=field.map
	var s:=base.world_scale
	var n:=base.source_extent
	if field.floor_map==base:
		field.floor_map=Map.new({"extent":base.extent,"source_extent":n,"display_source":base})
	var deck:Map=field.floor_map
	var raw:=base.surface_data.duplicate()
	for bridge in bridges.values():
		var c:Vector2=bridge.p/s
		var half:Vector2=bridge.half/s
		var h:=roundi(bridge.level*64./s)
		for y in range(maxi(0,ceili(c.y-half.y)),mini(n+1,floori(c.y+half.y)+1)):
			for x in range(maxi(0,ceili(c.x-half.x)),mini(n+1,floori(c.x+half.x)+1)):
				if bridge.broken and absf(x-c.x)<half.x*.276: continue
				var k:=(y*(n+1)+x)*2
				if (raw[k]<<8)+raw[k+1]>=h: continue
				raw[k]=h>>8
				raw[k+1]=h&255
	deck.surface_data=raw
	deck.surface=Image.create_from_data(n+1,n+1,false,Image.FORMAT_RG8,raw)
	if not walk_texture:
		walk_texture=ImageTexture.create_from_image(deck.surface)
		root.moving.set_shader_parameter("heights",walk_texture)
		root.edge.set_shader_parameter("heights",walk_texture)
	else: walk_texture.update(deck.surface)
	if field.frames.enabled:
		field.frames.heights=walk_texture
		field.batch.material.set_shader_parameter("elevation_map",walk_texture)
