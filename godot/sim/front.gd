extends "res://sim/hex_grid.gd"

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
var previous_gates:=PackedInt32Array()
var previous_disputed:={}
var edge:=PackedByteArray()

func _init(map):
	super(map.extent)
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

	if zones.size()>40000: enable_blocks()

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

func update(b):
	# Replays and drills may directly restore ownership outside update().
	if neutral and previous_zones!=zones and (not previous_zones.is_empty() or zones.count(0)!=zones.size()):
		for i in zones.size():
			if zones[i]: split_cell(i)
	pressure.fill(0)
	var touched:=PackedInt32Array()
	for u in b.living:
		if u.state!=0 or u.embarked() or u.aerial or u.defence or u.model.k>=4 or u.hp<=0 or b.groups[u.group].retreat: continue
		var idx := cell(u.pos)
		var value := 1 if u.team==0 else -1
		if pressure[idx]==0: touched.append(idx)
		pressure[idx]+=value*3
		for n in neighbors[idx]:
			if pressure[n]==0: touched.append(n)
			pressure[n]+=value
	var disputed:={}
	for i in touched:
		if neutral: split_cell(i)
		if pressure[i]!=0: zones[i]=1 if pressure[i]>0 else 2
		elif not zones[i]: disputed[i]=true
	if previous_zones!=zones or disputed!=previous_disputed:
		if neutral: neutral.pockets(self,disputed,supply)
		else: fill_pockets(disputed)
		previous_disputed=disputed
	# Supply depends only on the ownership raster and entry cells. A stationary
	# front can reuse both flood fills, but moving squads still need isolation.
	var gates:=PackedInt32Array()
	for side in b.data.entries:
		for gate in side: gates.append(cell(Vector2(gate[0],gate[1])))
	var reuse:=zones==previous_zones and gates==previous_gates
	if not reuse:
		previous_zones=zones.duplicate()
		previous_gates=gates
	for s in 2:
		if reuse: break
		if supply:
			var offset:int=0 if not s else b.data.entries[0].size()
			linked[s]=supply.reachable(self,gates.slice(offset,offset+b.data.entries[s].size()),s)
			continue
		var queue := PackedInt32Array()
		var reach := PackedByteArray()
		reach.resize(zones.size())
		for gate in b.data.entries[s]:
			var i := cell(Vector2(gate[0],gate[1]))
			if zones[i]!=2-s:
				queue.append(i)
				reach[i]=1
		var cursor := 0
		while cursor<queue.size():
			for n in supply_links[queue[cursor]]:
				if not reach[n] and dry[n] and zones[n]!=2-s:
					reach[n]=1
					queue.append(n)
			cursor+=1
		linked[s]=reach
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
