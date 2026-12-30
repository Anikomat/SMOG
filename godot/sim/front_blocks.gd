extends RefCounted
## Contract connected, neutral cells within each block. Every boundary
## edge still points to its original cell. Split permanently before a
## cell changes hands, becomes disputed or has its road links edited.
## This keeps the ordinary hex flood exact at the moving front.
const SIDE:=20
var root:=PackedInt32Array()
var seeds:=PackedInt32Array()
var members:={}
var exits:={}
var margin:=PackedByteArray()
# Every intact component shares its representative's reach bit. Start
# from the previous dense mask so unchanged interiors cost one test.
var _last:=[PackedByteArray(),PackedByteArray()]

func _init(width:int,links:Array,edge:PackedByteArray):
	root.resize(links.size())
	root.fill(-1)
	margin=edge.duplicate()
	for i in links.size():
		if root[i]>=0: continue
		seeds.append(i)
		root[i]=i
		if links[i].is_empty(): continue
		var group:=PackedInt32Array([i])
		var ends:=PackedInt32Array()
		var left:=i%width/SIDE*SIDE
		var top:=i/width/SIDE*SIDE*width
		var bottom:=top+SIDE*width
		var cursor:=0
		while cursor<group.size():
			var cell:=group[cursor]
			cursor+=1
			if edge[cell]: margin[i]=1
			for n:int in links[cell]:
				if root[n]==i: continue
				if n<top or n>=bottom or n%width<left or n%width>=left+SIDE:
					ends.append(n)
				elif root[n]<0:
					group.append(n)
					root[n]=i
		if group.size()>1:
			members[i]=group
			exits[i]=ends

func split(cell:int,edge:PackedByteArray):
	var id:=root[cell]
	if not members.has(id): return
	for n:int in members[id]:
		root[n]=n
		if n!=id: seeds.append(n)
	margin[id]=edge[id]
	members.erase(id)
	exits.erase(id)

func pockets(front,disputed:Dictionary,supply):
	var zones:PackedByteArray=front.zones
	var checked:=PackedByteArray()
	checked.resize(zones.size())
	for idx in seeds.size():
		var seed:=seeds[idx]
		if zones[seed] or checked[seed]: continue
		var queue:=PackedInt32Array([seed])
		checked[seed]=1
		var boundary:=0
		var cursor:=0
		while cursor<queue.size():
			var i:=queue[cursor]
			cursor+=1
			if margin[i] or disputed.has(i): boundary=3
			for target:int in exits.get(i,front.neighbors[i]):
				var n:=root[target]
				if zones[n]: boundary|=zones[n]
				elif not checked[n]:
					checked[n]=1
					queue.append(n)
		if boundary!=1 and boundary!=2: continue
		for i in queue:
			if members.has(i):
				for cell:int in members[i]:
					zones[cell]=boundary
					supply.split(cell,front.edge)
				split(i,front.edge)
			else:
				zones[i]=boundary
				supply.split(i,front.edge)
	front.zones=zones

func reachable(front,gates:PackedInt32Array,side:int) -> PackedByteArray:
	var queue:=PackedInt32Array()
	var old:PackedByteArray=_last[side]
	var reach:PackedByteArray=old.duplicate()
	if old.is_empty(): reach.resize(root.size())
	else:
		for i:int in seeds: reach[i]=0
	var blocked:=2-side
	var zones:PackedByteArray=front.zones
	var links:Array=front.supply_links
	for gate in gates:
		var i:=root[gate]
		if zones[i]!=blocked and not reach[i]:
			queue.append(i)
			reach[i]=1
	var cursor:=0
	while cursor<queue.size():
		var i:=queue[cursor]
		cursor+=1
		for target:int in exits.get(i,links[i]):
			var n:=root[target]
			if not reach[n] and zones[n]!=blocked:
				reach[n]=1
				queue.append(n)
	# Preserve the public dense mask consumed by deployment and the UI.
	for i:int in members:
		var value:=reach[i]
		if old.is_empty() or value!=old[i]:
			for cell:int in members[i]: reach[cell]=value
	_last[side]=reach
	return reach
