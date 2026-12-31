extends RefCounted
## Read-only search input for the default AStar2D hex graph. Never share
## AStar2D's mutable open/closed marks across simultaneous path queries.
## Copy neighbour order, including the ordering after a link is repaired.
const DEGREE:=6
var points:=PackedVector2Array()
var costs:=PackedFloat32Array()
var edges:=PackedInt32Array()

func _init(graph:AStar2D,count:int):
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
var launched:=0
var used:=0

func _calculate(job:Query,key:Vector2i):
	job.result=path(key.x,key.y)

func dispatch(first:int,last:int):
	var key:=Vector2i(first,last)
	if pending.has(key): return
	var job:=Query.new()
	pending[key]=job
	job.id=WorkerThreadPool.add_task(_calculate.bind(job,key),true,"Hex route")
	launched+=1

func get_path(first:int,last:int,graph:AStar2D) -> PackedVector2Array:
	if not pending.is_empty():
		var key:=Vector2i(first,last)
		var job:Query=pending.get(key)
		if job:
			WorkerThreadPool.wait_for_task_completion(job.id)
			pending.erase(key)
			used+=1
			return job.result
	# Engine searches avoid allocating the full table for nearby turns.
	if first==last: return PackedVector2Array([points[first]])
	if points[first].distance_squared_to(points[last])<96.*96.:
		return graph.get_point_path(first,last)
	return path(first,last)

func finish():
	if pending.is_empty(): return
	for job:Query in pending.values():
		WorkerThreadPool.wait_for_task_completion(job.id)
	pending.clear()
