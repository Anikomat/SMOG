extends "res://sim/hex_grid.gd"

const Compute=preload("res://sim/compute.gd")
var native:=Compute.enabled
var _neighbors:=PackedInt32Array()
var _links:=PackedInt32Array()
var _votes:=PackedByteArray()
const Blocks=preload("res://sim/front_blocks.gd")
var neutral:Blocks
var supply:Blocks
var zones := PackedByteArray()
var pressure := PackedInt32Array()
var linked := [PackedByteArray(),PackedByteArray()]
var dry := PackedByteArray()
var neighbors := []
var supply_links := []
var previous_zones:=PackedByteArray()
# Indirect claims are never votes for their next neighbour.
var inferred:={}
var last_margin_pressure:={}
var previous_gates:=PackedInt32Array()
var rear_edges:=[PackedInt32Array(),PackedInt32Array()]
var previous_disputed:={}
var edge:=PackedByteArray()

func _init(map):
	super(map.extent)
	for team in 2:
		for row in rows:
			var id:=cell(Vector2(1. if team==0 else map.extent-1.,minf(row*DY,map.extent-1.)))
			if rear_edges[team].is_empty() or rear_edges[team][-1]!=id: rear_edges[team].append(id)
	for idx in width*rows:
		var passable: bool=map.land.has_point(idx)
		dry.append(int(passable))
		supply_links.append(map.land.get_point_connections(idx) if passable else PackedInt64Array())
		zones.append(0)
		pressure.append(0)
		neighbors.append(adjacent(idx))
		var p:=point(idx)
		edge.append(int(neighbors[idx].size()<6 or p.x<=DX*.5 or p.y<=R or p.x>=map.extent-DX*.5 or p.y>=map.extent-R))
		linked[0].append(1)
		linked[1].append(1)

	if native:
		_neighbors=Compute.rows(neighbors)
		_links=Compute.rows(supply_links)
	elif zones.size()>12000: enable_blocks()

func enable_blocks():
	neutral=Blocks.new(width,neighbors,edge)
	supply=Blocks.new(width,supply_links,edge)

func split_cell(idx:int):
	neutral.split(idx,edge)
	supply.split(idx,edge)

func refresh_routes(map,patch:PackedInt32Array):
	previous_zones.clear()
	for idx in patch:
		if supply: supply.split(idx,edge)
		var passable:bool=map.land.has_point(idx)
		dry[idx]=int(passable)
		supply_links[idx]=map.land.get_point_connections(idx) if passable else PackedInt64Array()

	if native and not supply:
		_links=Compute.patch_links(_links,supply_links,patch)
	else: _links.clear()

# White components sealed by exactly one colour inherit it in this same
# supply pass. Contact ties, mixed borders and open edges stay neutral.
func fill_pockets(disputed:={}):
	var checked:=PackedByteArray()
	checked.resize(zones.size())
	var region:=PackedInt32Array()
	for seed in zones.size():
		if zones[seed] or checked[seed]: continue
		region.clear()
		region.append(seed)
		checked[seed]=1
		var boundary:=0
		var cursor:=0
		while cursor<region.size():
			var i:=region[cursor]
			cursor+=1
			if edge[i] or disputed.has(i): boundary=3
			for j in neighbors[i]:
				if zones[j]:
					boundary|=zones[j]
				elif not checked[j]:
					checked[j]=1
					region.append(j)
		if boundary==1 or boundary==2:
			for i in region: zones[i]=boundary

var parallel:=Compute.parallel
var _masks:=[PackedByteArray(),PackedByteArray()]

func _reach(gates:PackedInt32Array,side:int):
	if native and not supply:
		_masks[side]=ClassDB.class_call_static(&"SmogKernel",&"reach",zones,_links,gates,side)
		return
	if supply:
		_masks[side]=supply.reachable(self,gates,side)
		return
	var queue:=PackedInt32Array()
	var reach:=PackedByteArray()
	reach.resize(zones.size())
	var blocked:=2-side
	for i in gates:
		if zones[i]!=blocked and not reach[i]:
			queue.append(i)
			reach[i]=1
	var cursor:=0
	while cursor<queue.size():
		for n:int in supply_links[queue[cursor]]:
			if not reach[n] and dry[n] and zones[n]!=blocked:
				reach[n]=1
				queue.append(n)
		cursor+=1
	_masks[side]=reach

# The six neighbours are stored NW, NE, W, E, SW, SE. Two opposite
# banks enclose a narrow slit. Three votes close a concave bend, and
# two separated flanks beat a single uncontested boundary. Evaluate all
# votes before writing, so a colour cannot crawl across an empty map.
static func margin_vote(blue:int,red:int,bm:int,rm:int) -> int:
	if blue==red or maxi(blue,red)<2: return 0
	var side:=1 if blue>red else 2
	var mask:=bm if blue>red else rm
	var opposed:bool=mask in [33,18,12]
	var open_corner:bool=mini(blue,red)==1 and mask not in [3,10,40,48,20,5]
	if maxi(blue,red)<3 and not opposed and not open_corner: return 0
	return side

# Each of the six neighbours casts one of three votes. Calculate all
# patterns with our ordinary rule, once per battlefield, on first restore.
func restore_gaps(guarded:Dictionary):
	if _votes.is_empty():
		for code in 729:
			var value:=code
			var blue:=0
			var red:=0
			var bm:=0
			var rm:=0
			for j in 6:
				match value%3:
					1:
						blue+=1
						bm|=1<<j
					2:
						red+=1
						rm|=1<<j
				value=value/3
			_votes.append(margin_vote(blue,red,bm,rm))
	var edits:PackedInt32Array=ClassDB.class_call_static(&"SmogKernel",&"restore_gaps",zones,_neighbors,edge,dry,PackedInt32Array(guarded.keys()),_votes)
	for edit in edits:
		zones[edit>>1]=1+(edit&1)
		inferred[edit>>1]=true

func close_gaps(candidates:Dictionary,guarded:Dictionary):
	var edits:={}
	for i:int in candidates:
		if edge[i] or not dry[i] or guarded.has(i): continue
		var blue:=0
		var red:=0
		var bm:=0
		var rm:=0
		var links:PackedInt32Array=neighbors[i]
		for j in 6:
			var n:=links[j]
			if not dry[n] or inferred.has(n): continue
			if zones[n]==1:
				blue+=1
				bm|=1<<j
			elif zones[n]==2:
				red+=1
				rm|=1<<j
		var side:=margin_vote(blue,red,bm,rm)
		if side and zones[i]!=side: edits[i]=side
	for i:int in edits:
		if neutral: split_cell(i)
		zones[i]=edits[i]
		inferred[i]=true

func update(b):
	var restored:bool=previous_zones!=zones and (not previous_zones.is_empty() or zones.count(0)>0 and zones.count(0)!=zones.size())
	if restored: inferred.clear()
	# Replays and drills may directly restore ownership outside update().
	if neutral and previous_zones!=zones and (not previous_zones.is_empty() or zones.count(0)!=zones.size()):
		for i in zones.size():
			if zones[i]: split_cell(i)
	pressure.fill(0)
	var touched:=PackedInt32Array()
	var protected_cells:={}
	for u in b.living:
		if u.embarked() or u.aerial or u.hp<=0: continue
		var idx := cell(u.pos)
		protected_cells[idx]=true
		if u.state!=0 or u.defence or u.model.k>=4: continue
		if b.groups[u.group].retreat and not b.groups[u.group].covering(u): continue
		var value := 1 if u.team==0 else -1
		if pressure[idx]==0: touched.append(idx)
		pressure[idx]+=value*3
		for n in neighbors[idx]:
			if pressure[n]==0: touched.append(n)
			pressure[n]+=value
	var disputed:={}
	var changed:={}
	var scan_all:=restored and native and not neutral and not _neighbors.is_empty()
	if restored and not scan_all:
		for i in zones.size():
			if zones[i]: changed[i]=true
	for i in touched:
		protected_cells[i]=true
		if pressure[i]!=0:
			var side:=1 if pressure[i]>0 else 2
			if zones[i]!=side or inferred.has(i): changed[i]=true
			inferred.erase(i)
		if neutral and not zones[i]: split_cell(i)
		if pressure[i]!=0: zones[i]=1 if pressure[i]>0 else 2
		elif not zones[i]: disputed[i]=true
	# Recheck a vacated tile and both sides of each changed boundary.
	for old:int in last_margin_pressure:
		if not protected_cells.has(old): changed[old]=true
	last_margin_pressure=protected_cells
	if scan_all: restore_gaps(protected_cells)
	elif not changed.is_empty():
		var candidates:={}
		for i:int in changed:
			candidates[i]=true
			for n in neighbors[i]: candidates[n]=true
		close_gaps(candidates,protected_cells)
	if previous_zones!=zones or disputed!=previous_disputed:
		if neutral: neutral.pockets(self,disputed,supply)
		elif native:
			if _neighbors.is_empty(): _neighbors=Compute.rows(neighbors)
			zones=ClassDB.class_call_static(&"SmogKernel",&"pockets",zones,_neighbors,edge,PackedInt32Array(disputed.keys()))
		else: fill_pockets(disputed)
		previous_disputed=disputed
	# Supply depends only on the ownership raster and home edges. A stationary
	# front can reuse both flood fills, but moving squads still need isolation.
	var gates:=PackedInt32Array()
	var cut:=0
	for team in 2:
		for id in rear_edges[team]:
			if dry[id]: gates.append(id)
		if team==0: cut=gates.size()
	var reuse:=zones==previous_zones and gates==previous_gates
	if not reuse:
		previous_zones=zones.duplicate()
		previous_gates=gates
		if native and not supply and _links.is_empty(): _links=Compute.rows(supply_links)
		var blue:=gates.slice(0,cut)
		var red:=gates.slice(cut)
		# Ownership, terrain and the contracted graph stay frozen until both
		# fills have returned. Neither worker ever writes a live control mask.
		if parallel and zones.size()>=3500:
			var task:=WorkerThreadPool.add_task(_reach.bind(blue,0),true,"Supply")
			_reach(red,1)
			WorkerThreadPool.wait_for_task_completion(task)
		else:
			_reach(blue,0)
			_reach(red,1)
		linked[0]=_masks[0]
		linked[1]=_masks[1]
	for g in b.groups:
		if not g.alive: continue
		var active:=0
		var trapped:=0
		for u in g.units:
			if u.aerial: continue
			var lost:bool=not linked[g.team][cell(u.pos)]
			if u.isolated!=lost:
				u.isolated=lost
				u.next_plan=mini(u.next_plan,b.time+1)
			if u.state!=0 or u.staging or u.hp<=0: continue
			active+=1
			if lost: trapped+=1
		var fraction:=float(trapped)/maxi(1,active)
		if (fraction>=.5)!=(g.isolation>=.5): g.plan_due=0
		g.isolation=fraction
		g.cut=active>0 and trapped==active

func weakest(b, g) -> Vector2:
	var best := INF
	var dest := Vector2.INF
	for i in zones.size():
		if zones[i]!=2-g.team or not dry[i]: continue
		var p := point(i).clampf(1,b.map.extent-1)
		var intrusion: float = p.x if g.team==0 else b.map.extent-p.x
		if intrusion>b.map.extent*.48: continue
		var score := intrusion+p.distance_to(g.center)*.4+absf(pressure[i])*5
		if score < best:
			best=score
			dest=p
	return dest
