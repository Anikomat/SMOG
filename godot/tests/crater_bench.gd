extends SceneTree
## 100 km², real session and map. Only the microbenchmarks use private
## scratch elevation arrays. No editor, renderer or packaged game required.
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps
const Terrain=Session.Battle.Terrain
const Strike=preload("res://sim/nuclear_strike.gd")
var checks:=0
var failures:=0
var route_patch:={}

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func open_site(m:Terrain) -> Vector2:
	for y in range(110,m.width-18,7):
		for x in range(110,m.width-23,7):
			var p:=(Vector2(x,y)+Vector2.ONE*.5)*m.pitch
			var q:=p+Vector2(100.,0.)
			if m.tiles[m.index(p)] or m.tiles[m.index(q)]: continue
			if m.clear(p,q,true) and m.passable(p,q,false) and absf(m.altitude(p)-m.altitude(q))<=3.: return p
	return Vector2.INF

func house_site(m:Terrain,first:Vector2) -> Vector2:
	for id:int in m.structures.boxes:
		var box:Rect2=m.structures.boxes[id]
		var p:=box.get_center()
		if first.distance_to(p)<400. or not m.structures.closed[id]: continue
		if m.ground_segment(p-Vector2(4,0),p+Vector2(4,0),false): return p
	return Vector2.INF

func scratch(m:Terrain) -> Terrain:
	return Terrain.new({"extent":m.extent,"source_extent":m.source_extent,"display_source":m})

func verify_relief(m:Terrain,tag:String):
	# Compare every plane, traversability flag and sight prefix to a clean,
	# full-map rebuild. Explicitly reset sharing and the old relief flag.
	var full:=scratch(m)
	full.tiles=m.tiles.duplicate()
	full.steep=PackedByteArray()
	full.planes=PackedVector4Array()
	full.relief_area=PackedInt32Array()
	full.has_relief=false
	full.prepare_slopes()
	check(m.steep==full.steep,tag+" collision edges")
	check(m.planes==full.planes,tag+" bilinear planes")
	check(m.relief_area==full.relief_area,tag+" sight prefix")
	check(m.has_relief==full.has_relief,tag+" relief flag")
	check(m.ray_height==full.ray_height,tag+" highest ray")

func edge_cases():
	const N:=48
	var cells:=PackedByteArray()
	var h:=PackedInt32Array()
	cells.resize(N*N)
	h.resize(N*N)
	var centers:=[Vector2(5,5),Vector2(5,5),Vector2(17,21),Vector2(479,0),Vector2(0,479),Vector2(479,479),Vector2(235,235),Vector2(237,246)]
	for flat in [true,false]:
		if not flat:
			for k in cells.size():
				cells[k]=5 if k%17==0 else (6 if k%19==0 else 0)
				h[k]=(k*43)%21-10
			h[0]=27 # Unique peak is removed on the first strike.
		var m:=Terrain.new({"extent":480,"source_extent":N*8,"grid":cells,"elevation":h})
		for i in centers.size():
			var p:Vector2=centers[i]
			var prior:=scratch(m)
			var expected:=h.duplicate()
			var count:=0
			for k in expected.size():
				var sample_at:=(Vector2(k%N,k/N)+Vector2.ONE*.5)*m.pitch
				var distances:Array[float]=[]
				for j in i+1: distances.append(sample_at.distance_to(centers[j])/Strike.CORE)
				distances.sort()
				for j in mini(2,distances.size()): expected[k]+=roundi(Terrain.Crater.lift(distances[j]))
				if expected[k]!=m.heights[k]: count+=1
			var patch:=m.excavate(Vector4(p.x,p.y,Strike.CORE,i))
			check(patch.size()==count and m.heights==expected,"edge and overlap height field")
			check(prior.craters.size()==i and prior.heights!=m.heights,"old projection detached")
			if flat and i==0: check(m.altitude(p)==-27. and m.has_relief,"flat ground excavated below zero")
			if flat and i==1: check(m.altitude(p)==-54.,"stacking at origin")
			verify_relief(m,"flat=%s shot=%d"%[flat,i])
			verify_relief(prior,"old flat=%s shot=%d"%[flat,i])

func report(label:String,samples:Array):
	samples.sort()
	print(label," median_ms=",samples[samples.size()/2]," min=",samples.front()," max=",samples.back())

func profile(m:Terrain,p:Vector2):
	var copies:=[]
	var slopes:=[]
	var traces:=[]
	for i in 7:
		var a:=scratch(m)
		var t0:=Time.get_ticks_usec()
		a.heights=a.heights.duplicate()
		a.heights[0]+=1 # Force the backing store to detach.
		a.heights[0]-=1
		var t1:=Time.get_ticks_usec()
		a.steep=PackedByteArray()
		a.planes=PackedVector4Array()
		a.relief_area=PackedInt32Array()
		a.prepare_slopes()
		var t2:=Time.get_ticks_usec()
		var d:=scratch(m)
		var t3:=Time.get_ticks_usec()
		var patch:=d.excavate(Vector4(p.x,p.y,Strike.CORE,40.))
		var t4:=Time.get_ticks_usec()
		if i==0: print("PATCH cells=",patch.size()," total=",m.tiles.size())
		copies.append((t1-t0)*.001)
		slopes.append((t2-t1)*.001)
		traces.append((t4-t3)*.001)
	report("height copy",copies)
	report("full prepare_slopes",slopes)
	report("excavate",traces)

func profile_refresh(b):
	# Re-run the same invalidation on the final field. Exclude soil changes,
	# snapshots and property damage from these routing measurements.
	var graph:=[]
	var links:=[]
	var front:=[]
	for i in 5:
		var a:=Time.get_ticks_usec()
		var patch:PackedInt32Array=b.map.patch_routes(route_patch)
		var c:=Time.get_ticks_usec()
		b.front.refresh_routes(b.map,patch)
		var d:=Time.get_ticks_usec()
		b.front.update(b)
		var e:=Time.get_ticks_usec()
		graph.append((c-a)*.001)
		links.append((d-c)*.001)
		front.append((e-d)*.001)
	report("local graph patch",graph)
	report("supply links",links)
	report("front.update",front)

func verify_graph(m:Terrain,site:Vector2):
	var bad:=0
	var edges:=0
	var weights:=0
	var checked:={}
	for y in range(-10,11):
		for x in range(-10,11):
			var id:=m.hex.cell(site+Vector2(x,y)*m.pitch)
			if checked.has(id): continue
			checked[id]=true
			for graph:AStar2D in [m.land,m.amphibious]:
				if not graph.has_point(id): continue
				var a:=graph.get_point_position(id)
				var tile:=m.tiles[m.index(a)]
				if tile==0 and not is_equal_approx(graph.get_point_weight_scale(id),1.): weights+=1
				for n in m.hex.adjacent(id):
					if not graph.has_point(n): continue
					edges+=1
					var valid:=m.ground_segment(a,graph.get_point_position(n),graph==m.amphibious)
					if graph.are_points_connected(id,n)!=valid: bad+=1
	print("NAV directed_edges=",edges," mismatch=",bad," open_cost_mismatch=",weights)
	check(edges>0 and bad==0 and weights==0,"terrain matches land and amphibious AStar")

func run_shot(s:Session,p:Vector2,team:int):
	var b:=s._battle
	var m:=b.map
	var view:=s.terrain
	var epoch:=m.routing_epoch
	var oldh:=m.altitude(p)
	var old_ui_h:=view.altitude(p)
	var old_view_tiles:=view.tiles.duplicate()
	var old_view_shape:=view.heights.duplicate()
	var q:=p+Vector2(100.,0.)
	var line_before:=m.clear(p,q,true)
	var a:=p-Vector2(4,0)
	var z:=p+Vector2(4,0)
	var before:=m.passable(a,z,false)
	b.points[team]=p
	var frame0:Dictionary=s._snapshot(false).environment
	var launch:=b.support.nukes[team]
	check(launch.request(b,p),"strike authorized")
	b.time=launch.due
	m.budget=10
	m.route(p-Vector2(100,0),q,false)
	var t0:=Time.get_ticks_usec()
	launch.step(b)
	var t1:=Time.get_ticks_usec()
	route_patch=b.environment.topology.duplicate()
	b.environment.flush(b)
	var t2:=Time.get_ticks_usec()
	var frame:Dictionary=s._snapshot(false).environment
	var t3:=Time.get_ticks_usec()
	check(m.routing_epoch==epoch+1 and m.corridors.is_empty(),"navigation updated and cached routes invalidated")
	check(view.heights==old_view_shape and view.tiles==old_view_tiles and view.altitude(p)==old_ui_h,"worker does not write the UI map")
	check(frame0.craters.size()==team,"previous frame retains crater state")
	if team>0: check(frame0.relief.heights==old_view_shape,"second crater preserves previous shape")
	var t4:=Time.get_ticks_usec()
	view.show_relief(frame.craters,frame.relief)
	var t5:=Time.get_ticks_usec()
	check(view.altitude(p)==m.altitude(p) and view.craters.size()==team+1,"explicit display synchronization")
	var after:=m.passable(a,z,false)
	var line_after:=m.clear(p,q,true)
	m.budget=10
	var route:=m.route(p-Vector2(100,0),q,false)
	print("SHOT ",team," p=",p," height_m=",oldh," -> ",m.altitude(p)," walk=",before," -> ",after," LoS=",line_before," -> ",line_after," waypoints=",route.size())
	print("TIMES ms strike=",(t1-t0)*.001," flush=",(t2-t1)*.001," frame=",(t3-t2)*.001," UI_relief=",(t5-t4)*.001," total=",(t3-t0)*.001)
	check(oldh-m.altitude(p)>=24.,"bowl lowered")
	if team==0:
		check(line_before and not line_after,"rim blocks low sight")
		check(before and after and not route.is_empty(),"ordinary bowl remains traversable")
	else: check(not before and after,"building collision removed")
	verify_graph(m,p)
	verify_relief(m,"four_lakes shot %d"%team)

func _init():
	edge_cases()
	var data:=Maps.load_map(Maps.folder("four_lakes"))
	var s:=Session.new(data)
	var b:=s._battle
	b.escalation.level=1
	b.pilot=[false,false]
	var m:=b.map
	print("MAP extent=",m.extent," width=",m.width," native=",m.native," bridges=",b.environment.props.spans.size()," props=",b.environment.props.pos.size())
	check(m.width==500 and m.extent==5000,"four lakes at 100 km²")
	var raw_heights:=m.heights.duplicate()
	var raw_grid:=m.tiles.duplicate()
	var field:=open_site(m)
	var house:=house_site(m,field)
	check(field.is_finite() and house.is_finite(),"two test sites")
	if field.is_finite() and house.is_finite():
		profile(m,field)
		run_shot(s,field,0)
		run_shot(s,house,1)
		check(PackedInt32Array(s.data.elevation)==raw_heights and PackedByteArray(s.data.grid)==raw_grid,"session replay source stays pristine")
		profile_refresh(b)
	print("CRATER BENCH checks ",checks," failures ",failures)
	quit(1 if failures else 0)
