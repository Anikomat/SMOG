extends RefCounted
## Read-only search input for the default AStar2D hex graph. Never share
## AStar2D's mutable open/closed marks across simultaneous path queries.
## Copy neighbour order, including the ordering after a link is repaired.
const DEGREE:=6
var points:=PackedVector2Array()
var costs:=PackedFloat32Array()
var edges:=PackedInt32Array()

func _init(graph:AStar2D,count:int):
	cache_capacity=clampi(count/2,4096,32768)
	cache_point_limit=clampi(count*16,262144,4194304)
	points.resize(count)
	costs.resize(count)
	edges.resize(count*DEGREE)
	edges.fill(-1)
	for id in count:
		if graph.has_point(id): record(graph,id)

func record(graph:AStar2D,id:int):
	points[id]=graph.get_point_position(id)
	costs[id]=graph.get_point_weight_scale(id)
	var adjacent:=graph.get_point_connections(id)
	assert(adjacent.size()<=DEGREE)
	var start:=id*DEGREE
	for i in adjacent.size(): edges[start+i]=adjacent[i]

func refresh(graph:AStar2D,patch:PackedInt32Array):
	finish()
	_spare.clear()
	_chains.clear()
	cache_points=0
	for id in patch:
		costs[id]=0.
		for j in DEGREE: edges[id*DEGREE+j]=-1
		if graph.has_point(id): record(graph,id)

func path(start:int,finish:int) -> PackedVector2Array:
	return ClassDB.class_call_static(&"SmogKernel",&"hex_corridor",points,costs,edges,start,finish)

# These jobs are pure lookups. Only a request actually consumed in
# Terrain.hex_route can spend budget, evict an entry or alter a unit.
class Query:
	var id:int
	var result:PackedVector2Array

var pending:={}
# A vehicle can stop to shoot or board just after a prediction. Keep a
# bounded set of unused chains outside the gameplay corridor cache. Only
# a real cache miss may consume one, after Terrain charges that search.
const MAX_SPARES:=48
const MAX_SPARE_POINTS:=1024
var _spare:={}
var launched:=0
var used:=0
var used_later:=0

# Longer-lived raw search results, local to this graph revision. This FIFO
# is distinct from Terrain's gameplay FIFO. A hit here never bypasses the
# search budget. Packed results are shared read-only with both shorter queues.
# Cap both metadata (including unreachable routes) and 2..32 MiB of points
# per graph. No allocation up front. Only the simulation thread writes here.
const RESERVED_CHAIN:=-2
var _chains:={}
var cache_capacity:int
var cache_point_limit:int
var cache_points:=0
var cache_hits:=0
var cache_evictions:=0

func _remember(key:Vector2i,chain:PackedVector2Array):
	if cache_capacity<=0 or chain.size()>cache_point_limit or _chains.has(key): return
	while _chains.size()>=cache_capacity or cache_points+chain.size()>cache_point_limit:
		var oldest:Vector2i
		for k:Vector2i in _chains:
			oldest=k
			break
		cache_points-=_chains[oldest].size()
		_chains.erase(oldest)
		cache_evictions+=1
	_chains[key]=chain
	cache_points+=chain.size()

func _calculate(job:Query,key:Vector2i):
	job.result=path(key.x,key.y)

func dispatch(first:int,last:int):
	var key:=Vector2i(first,last)
	if pending.has(key): return
	if _spare.has(key):
		# Reserve the same position in the retry batch without repeating A*.
		pending[key]=_spare[key]
		_spare.erase(key)
		return
	var job:=Query.new()
	pending[key]=job
	if _chains.has(key):
		# A cached retry still occupies one slot in the original dispatch order.
		job.id=RESERVED_CHAIN
		job.result=_chains[key]
		return
	job.id=WorkerThreadPool.add_task(_calculate.bind(job,key),true,"Hex route")
	launched+=1

func get_path(first:int,last:int,graph:AStar2D) -> PackedVector2Array:
	var key:=Vector2i(first,last)
	var job:Query=pending.get(key)
	if job: pending.erase(key)
	elif not _spare.is_empty():
		job=_spare.get(key)
		if job: _spare.erase(key)
	if job:
		if job.id>=0:
			WorkerThreadPool.wait_for_task_completion(job.id)
			_remember(key,job.result)
		elif job.id==RESERVED_CHAIN: cache_hits+=1
		else: used_later+=1
		used+=1
		return job.result
	if _chains.has(key):
		cache_hits+=1
		return _chains[key]
	# Engine searches avoid allocating the full table for nearby turns.
	if first==last: return PackedVector2Array([points[first]])
	var nearby:=points[first].distance_squared_to(points[last])<96.*96.
	var chain:=graph.get_point_path(first,last) if nearby else path(first,last)
	_remember(key,chain)
	return chain

func finish():
	if pending.is_empty(): return
	# Use dispatch order, independent of thread completion order.
	for key:Vector2i in pending:
		var job:Query=pending[key]
		if job.id==RESERVED_CHAIN: continue
		if job.id>=0:
			WorkerThreadPool.wait_for_task_completion(job.id)
			job.id=-1
			_remember(key,job.result)
		if job.result.size()>MAX_SPARE_POINTS: continue
		if _spare.size()>=MAX_SPARES:
			var oldest:Vector2i
			for id:Vector2i in _spare:
				oldest=id
				break
			_spare.erase(oldest)
		_spare[key]=job
	pending.clear()
