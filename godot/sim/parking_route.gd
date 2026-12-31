extends RefCounted
## A short final approach between parked hulls. Only failed approaches
## request this local solve. Paths expire on the next order or replan,
## and stationary friendlies never alter the shared terrain graph.
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const STEP:=1.
const MARGIN:=23.
const LIMIT:=76.
const MOVING:=.01
const BASE:=2.7

static func clear(a:Vector2,z:Vector2,blockers:PackedVector2Array) -> bool:
	var delta:=z-a
	var inv:=1./maxf(.00001,delta.length_squared())
	for p in blockers:
		var t:=delta.dot(p-a)*inv
		if t<=0.: continue
		if p.distance_squared_to(a+minf(1.,t)*delta)<BASE*BASE: return false
	return true

static func block(grid:AStarGrid2D,area:Rect2,origin:Vector2):
	var first:=Vector2i(((area.position-origin)/STEP).ceil())
	var last:=Vector2i(((area.end-origin)/STEP).floor())
	var where:=Rect2i(first,last-first+Vector2i.ONE).intersection(grid.region)
	if where.has_area(): grid.fill_solid_region(where)

static func around(b,u:Squad,goal:Vector2) -> PackedVector2Array:
	var empty:=PackedVector2Array()
	var map:Terrain=b.map
	var start:=u.pos
	if start.distance_squared_to(goal)>LIMIT*LIMIT or start.distance_squared_to(goal)<4.: return empty
	var area:=Rect2(start,Vector2.ZERO).expand(goal).grow(MARGIN)
	var blockers:=PackedVector2Array()
	var road=b.traffic
	# Read the same motion snapshot as following and crossing arbitration.
	for idx in road.hulls:
		var v:Squad=road.owners[idx]
		if v==u or v.team!=u.team or v.hp<=0. or road.motions[idx].length_squared()>MOVING: continue
		var p:Vector2=road.points[idx]
		if area.has_point(p) and p.distance_squared_to(goal)>BASE*BASE: blockers.append(p)
	if blockers.is_empty() or (clear(start,goal,blockers) and map.passable(start,goal,u.swim,u.clearance)): return empty
	var origin:=area.position.max(Vector2.ONE)
	var end:=area.end.min(Vector2.ONE*(map.extent-1.))
	var grid:=AStarGrid2D.new()
	grid.region=Rect2i(Vector2i.ZERO,Vector2i(((end-origin)/STEP).floor())+Vector2i.ONE)
	grid.offset=origin
	grid.cell_size=Vector2.ONE*STEP
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_estimate_heuristic=AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for p in blockers:
		var cell:=Vector2i(((p-origin)/STEP).round())
		for y in range(maxi(0,cell.y-4),mini(cell.y+5,grid.region.size.y)):
			for x in range(maxi(0,cell.x-4),mini(cell.x+5,grid.region.size.x)):
				var node:=Vector2i(x,y)
				var d2:=p.distance_squared_to(origin+Vector2(node)*STEP)
				if d2<2.8*2.8: grid.set_point_solid(node)
				elif d2<4.5*4.5: grid.set_point_weight_scale(node,1.6)
	for key:int in map.structures.nearby(area.get_center(),area.size.length()*.5):
		if not map.structures.axes.has(key):
			block(grid,map.structures.boxes[key].grow(u.clearance),origin)
			continue
		var envelope:=map.structures.envelope(key,u.clearance)
		var lot:Rect2=map.structures.boxes[key].grow(u.clearance)
		var first:=Vector2i(((envelope.position-origin)/STEP).ceil()).maxi(0)
		var last:=Vector2i(((envelope.end-origin)/STEP).floor()).min(grid.region.end-Vector2i.ONE)
		for y in range(first.y,last.y+1):
			for x in range(first.x,last.x+1):
				if lot.has_point(map.structures.local_point(key,origin+Vector2(x,y)*STEP)):
					grid.set_point_solid(Vector2i(x,y))
	if not u.swim:
		var lo:=map.cell(origin)
		var hi:=map.cell(end)
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				if map.tiles[x+y*map.width]==5:
					block(grid,Rect2(Vector2(x,y)*map.pitch,Vector2.ONE*map.pitch),origin)
	var src:=Vector2i(((start-origin)/STEP).round()).clamp(Vector2i.ZERO,grid.region.size-Vector2i.ONE)
	var dst:=Vector2i(((goal-origin)/STEP).round()).clamp(Vector2i.ZERO,grid.region.size-Vector2i.ONE)
	grid.set_point_solid(src,false)
	grid.set_point_solid(dst,false)
	map.budget-=1
	var raw:=grid.get_point_path(src,dst)
	if raw.size()<2: return empty
	raw[-1]=goal
	# Recheck every continuous chord against actual walls, banks and hulls.
	var result:=PackedVector2Array()
	var at:=start
	var i:=0
	while i<raw.size()-1:
		var k:=raw.size()-1
		while k>i and not (clear(at,raw[k],blockers) and map.passable(at,raw[k],u.swim,u.clearance)): k-=1
		if k==i: return empty
		at=raw[k]
		result.append(at)
		i=k
	return result
