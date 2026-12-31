extends SceneTree
## Secondary storage must never change Terrain's budget, FIFO or retry order.
const Battle=preload("res://sim/battle.gd")
const Routes=Battle.Terrain.Routes
var errors:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if ok: return
	errors+=1
	if errors<8: printerr("FAIL ",label)

func replay():
	var m:=Battle.new(734,Battle.Maps.load_map(Battle.Maps.folder("freight"),true,false)).map
	var graph:=m.swim_graph
	var ids:=m.amphibious.get_point_ids()
	var count:=1100
	check(ids.size()>count,"enough endpoints")
	if ids.size()<=count: return
	var expected:=[]
	var end:=ids[-1]
	var start:=Time.get_ticks_usec()
	for pass_id in 2:
		m.budget=count
		for i in count:
			var first:=ids[i]
			var result:=m.anchored_route(graph.points[first],graph.points[end],true,first,end)
			if not pass_id: expected.append(result)
			else: check(result==expected[i],"same trimmed route")
		var elapsed:=Time.get_ticks_usec()-start
		print("ROUTE CACHE pass ",pass_id," us ",elapsed," hits ",graph.cache_hits," points ",graph.cache_points)
		check(graph.cache_hits==count*pass_id,"secondary hits after terrain FIFO eviction")
		check(m.budget==0 and m.searches==count*(pass_id+1),"same search charges")
		check(m.corridors.size()==1024,"primary bound")
		check(m.corridor_ends.size()==1024 and not m.corridor_ends.has(ids[0]*2+1) and
			m.corridor_ends[ids[count-1]*2+1]==PackedInt32Array([end]),"exit index follows FIFO")
		check(m.corridors.keys()[0]==Vector3i(ids[count-1024],end,1),"unchanged FIFO order")
		var first:=ids[0]
		var denied:=m.anchored_route(graph.points[first],graph.points[end],true,first,end)
		check(denied.is_empty() and m.deferred_corridors.has(Vector3i(first,end,1)),"exhaustion still defers")
		check(graph.cache_hits==count*pass_id,"no free hit")
		start=Time.get_ticks_usec()
	var p:Vector2=graph.points[ids[0]]+Vector2(.125,.25)
	var point:=m.safe_point(p,false)
	var origin:=m.anchor(p,false)
	var land_hits:=m.landing_hits
	var anchor_hits:=m.anchor_hits
	check(m.safe_point(p,false)==point and m.landing_hits==land_hits+1,"repeated safe point")
	check(m.anchor(p,false)==origin and m.anchor_hits==anchor_hits+1,"repeated anchor")
	m.safe_point(p,false,Battle.Terrain.Structures.HULL)
	m.safe_point(p,true)
	check(m.landing_hits==land_hits+1,"foot, hull and swim are independent")
	m.structures.revision+=1
	m.safe_point(p,false)
	check(m.landing_hits==land_hits+1 and m._landings[1].is_empty(),"structure revision invalidates landings")
	var patch:={}
	patch[m.index(p)]=true
	m.patch_routes(patch)
	check(m._anchors[0].is_empty() and m._landings[0].is_empty() and m.corridor_ends.is_empty(),"route patch invalidates point and exit caches")
	var exits:PackedInt32Array=ClassDB.class_call_static(&"SmogKernel",&"retry_exits",
		PackedInt32Array([0,1,0,-1,0,0]),PackedInt32Array([9,9,-2,9,4,9]),PackedByteArray([1,0]),PackedInt32Array([9]))
	check(exits==PackedInt32Array([3,0,2,5]),"keep open exits, direct links and original order")

func revisions():
	var graph:=AStar2D.new()
	var n:=Routes.MAX_SPARE_POINTS+2
	for i in n:
		graph.add_point(i,Vector2(10*i,0))
		if i: graph.connect_points(i-1,i)
	var field:=Routes.new(graph,n)
	for i in Routes.MAX_SPARES+1: field.dispatch(i,i+200)
	field.dispatch(0,n-1)
	field.finish()
	check(not field._spare.has(Vector2i(0,200)),"older than short reserve")
	var jobs:=field.launched
	field.dispatch(0,200)
	field.dispatch(0,n-1)
	check(field.pending.size()==2 and jobs==field.launched,"both retries reserve slots without new workers")
	check(field.get_path(0,n-1,graph)==graph.get_point_path(0,n-1),"oversize prefetch reused")
	check(field.get_path(0,200,graph)==graph.get_point_path(0,200),"old prefetch reused")
	check(field.cache_hits==2,"joined predictions charge once")
	field.dispatch(0,200)
	field.dispatch(1,305)
	graph.disconnect_points(49,50)
	field.refresh(graph,PackedInt32Array([49,50]))
	check(field.pending.is_empty() and field._chains.is_empty() and field.cache_points==0,"revision barrier")
	field.cache_capacity=3
	field.cache_point_limit=40
	for i in 5: check(field.get_path(i,200,graph).is_empty(),"cut route")
	check(field._chains.size()==3 and field.cache_evictions==2,"empty paths consume metadata")
	field.get_path(4,200,graph)
	check(field.cache_hits==3,"unreachable route cached")
	graph.connect_points(49,50)
	field.refresh(graph,PackedInt32Array([49,50]))
	check(field.get_path(4,200,graph).size()==197 and field.cache_points==0,"repair clears negative result, long path bypasses storage")
	field.get_path(0,20,graph)
	field.get_path(1,21,graph)
	check(field.cache_points==21 and field._chains.size()==1,"point cap evicts oldest")

func _init():
	if not Battle.Compute.enabled:
		printerr("Native route tests need SmogKernel")
		quit(1)
		return
	revisions()
	replay()
	print("ROUTE CACHE checks ",checks," failures ",errors)
	quit(int(errors>0))
