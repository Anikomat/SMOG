extends SceneTree
## Exact path, not just endpoint or cost. Include both land and amphibious
## graphs, and query across a damaged span before and after a terrain edit.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
const Maps=Profile.Maps
const Compute=preload("res://sim/compute.gd")
const Terrain=Battle.Terrain
var errors:=0
var compared:=0
var random:=RandomNumberGenerator.new()

func check(ok:bool,reason:String):
	if ok: return
	errors+=1
	if errors<8: printerr("FAIL ",reason)

func sample(m:Terrain,n:int,label:String,changed:=PackedInt32Array()):
	var timings:=[0,0,0,0]
	var points:=0
	var trimmed:=0
	var disconnected:=0
	for i in n:
		var swim:=bool(i&1)
		var graph:=m.amphibious if swim else m.land
		var packed:=m.swim_graph if swim else m.dry_graph
		var a:=random.randi_range(0,packed.points.size()-1)
		var z:=random.randi_range(0,packed.points.size()-1)
		if i<changed.size(): a=changed[i]
		if not graph.has_point(a): a=graph.get_closest_point(m.hex.point(a))
		if i%10<2: z=a
		elif i%10<5: z=clampi(a+random.randi_range(-12,12),0,packed.points.size()-1)
		if not graph.has_point(z): z=graph.get_closest_point(m.hex.point(z))
		var t0:=Time.get_ticks_usec()
		var want:=graph.get_point_path(a,z)
		var t1:=Time.get_ticks_usec()
		var got:=packed.path(a,z)
		var t2:=Time.get_ticks_usec()
		timings[0]+=t1-t0
		timings[1]+=t2-t1
		compared+=1
		check(want==got,"%s: path %s -> %s, swim %s, sizes %s / %s"%[label,a,z,swim,want.size(),got.size()])
		if want.is_empty():
			disconnected+=1
			continue
		points+=want.size()
		var start:=(want[0]+Vector2.from_angle(i*2.4)*1.3).clampf(1,m.extent-1.)
		var finish:=(want[-1]-Vector2.from_angle(i*.43)*.74).clampf(1,m.extent-1.)
		var original:=want.duplicate()
		var t3:=Time.get_ticks_usec()
		var coarse:=m.trim_samples(start,finish,want,swim)
		var t4:=Time.get_ticks_usec()
		var compact:=m.trim_corridor(start,finish,want,swim)
		var t5:=Time.get_ticks_usec()
		timings[2]+=t4-t3
		timings[3]+=t5-t4
		check(coarse==compact,"%s: bends %s -> %s, swim %s, sizes %s / %s"%[label,a,z,swim,coarse.size(),compact.size()])
		trimmed+=coarse.size()
		check(original==want,"cached path modified")
	print("ROUTES ",label," queries ",n," nodes ",points," bends ",trimmed," disconnected ",disconnected,
		" search ms %.2f / %.2f trim ms %.2f / %.2f"%[timings[0]*.001,timings[1]*.001,timings[2]*.001,timings[3]*.001]," errors ",errors)

# Unused requests may finish, but can never consume a route, dislodge an
# older cache entry or affect the following terrain revision.
func orders(b:Battle):
	var m:=b.map
	var field:=m.dry_graph
	var queries:=[]
	var expected:=[]
	for j in 30:
		var z:=m.land.get_closest_point(Vector2(m.extent*.9,m.extent*.35+37*j))
		var a:=m.land.get_closest_point(Vector2(m.extent*.1,m.extent*.72-31*j))
		queries.append(Vector2i(a,z))
		expected.append(m.land.get_point_path(a,z))
	var started:=Time.get_ticks_usec()
	for i in queries.size():
		var k:Vector2i=queries[i]
		check(field.path(k.x,k.y)==expected[i],"single corridor")
	var single:=Time.get_ticks_usec()-started
	started=Time.get_ticks_usec()
	for k:Vector2i in queries: field.dispatch(k.x,k.y)
	for i in range(queries.size()-1,-1,-1):
		var k:Vector2i=queries[i]
		check(field.get_path(k.x,k.y,m.land)==expected[i],"out-of-order completion")
	field.finish()
	var jobs:=Time.get_ticks_usec()-started
	check(field.pending.is_empty() and field.used==30,"routes joined")
	print("ROUTES burst search 30 paths single %.2f / jobs %.2f ms"%[single*.001,jobs*.001])
	Profile.deploy(b,240)
	b.time=1
	for i in queries.size():
		var u:Battle.Squad=b.living[i]
		var k:Vector2i=queries[i]
		u.leg=0
		u.pos=field.points[k.x]
		u.goals=PackedVector2Array([field.points[k.y]])
		u.route.clear()
		u.retry=0
		u.route_attempt=0
		u.staging=false
		u.swim=false
	var previous:=m.searches
	m.corridors.clear()
	m.budget=17
	b.parallel=true
	b._prime_routes()
	check(m.budget==17 and m.corridors.is_empty() and m.searches==previous,"no speculative charge")
	check(field.pending.size()==17,"only predict as many as the current budget")
	var first:Vector2i=field.pending.keys()[0] if not field.pending.is_empty() else queries[0]
	var hits:=field.used
	m.hex_route(field.points[first.x],field.points[first.y],false)
	check(field.used==hits+1 and m.searches==previous+1 and m.budget==16 and m.corridors.size()==1,"consume once")
	m.hex_route(field.points[first.x],field.points[first.y],false)
	check(m.searches==previous+1 and field.used==hits+1 and m.budget==16,"cache hit stays free")
	m.budget=0
	b._prime_routes()
	m.hex_route(field.points[queries[28].x],field.points[queries[28].y],false)
	check(m.searches==previous+1 and m.corridors.size()==1,"budget cannot be bypassed")
	# Retry only uncached long requests in their original service order.
	field.finish()
	for q:Vector2i in queries:
		m.hex_route(field.points[q.x],field.points[q.y],false)
	check(m.deferred_corridors.size()==Terrain.ROUTES_PER_STEP,"bounded retry list")
	m.budget=5
	b._retry_routes()
	check(field.pending.size()==5 and m.budget==5,"retry limit and no charge")
	for i in 5:
		var key:Vector3i=m.deferred_corridors.keys()[i]
		check(field.pending.has(Vector2i(key.x,key.y)),"retry order")
	# Leave other jobs pending to check the revision barrier in refresh().

func edge_cases():
	# Equal-cost forks are sensitive to neighbour order. Also cover an
	# isolated endpoint, a cut link, and a new route after reconnection.
	var graph:=AStar2D.new()
	var points:=[Vector2(0,1),Vector2(1,0),Vector2(1,2),Vector2(2,1),Vector2(3,1)]
	for i in points.size(): graph.add_point(i,points[i])
	for pair in [[0,2],[2,3],[0,1],[1,3]]: graph.connect_points(pair[0],pair[1])
	var field:=Terrain.Routes.new(graph,points.size())
	for phase in 4:
		if phase==1: graph.disconnect_points(2,3)
		if phase==2:
			graph.disconnect_points(0,2)
			graph.connect_points(0,2)
			graph.connect_points(2,3)
		if phase==3:
			graph.connect_points(3,4)
			graph.set_point_weight_scale(1,3.)
		if phase: field.refresh(graph,PackedInt32Array([0,1,2,3,4]))
		for i in points.size():
			for j in points.size():
				check(field.path(i,j)==graph.get_point_path(i,j),"small graph %d %d to %d"%[phase,i,j])
				compared+=1

func exercise(key:String):
	var data:=Maps.load_map(Maps.folder(key),true,false)
	var b:=Battle.new(870912,data)
	var m:=b.map
	check(m.dry_graph!=null and m.swim_graph!=null,"prepared "+key)
	if m.dry_graph==null or m.swim_graph==null: return
	sample(m,250,key)
	if key!="moscow": return
	orders(b)
	var env:=b.environment
	var span:=-1
	for i in env.props.kind.size():
		if env.props.kind[i]==env.Props.BRIDGE:
			span=i
			break
	check(span>=0,"Moscow crossing")
	if span<0: return
	for edit in 3:
		if edit==0: env.damage(span,env.props.full[span]*2.,false)
		else: env.nuclear_crater(b,b.points[edit+1],b.ranges.core,b.ranges.edge)
		var patch:=m.patch_routes(env.topology)
		env.topology.clear()
		check(m.dry_graph.pending.is_empty() and m.swim_graph.pending.is_empty(),"all old searches joined")
		check(not patch.is_empty() and m.corridors.is_empty() and m.deferred_corridors.is_empty(),"terrain revision")
		sample(m,120,key+"-edit-"+str(edit),patch)

func _init():
	if not Compute.enabled:
		printerr("Native route tests need the current accelerator.")
		quit(1)
		return
	edge_cases()
	random.seed=2012578
	for key in ["moscow","freight","four_lakes","plains"]: exercise(key)
	print("ROUTE PARITY queries ",compared," failures ",errors)
	quit(int(errors>0))
