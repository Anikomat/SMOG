extends "res://tests/moscow_ui.gd"
const SHOTS:=[
	[1960,1400,6.4,"north"],
	[1865,1266,23.,"flowers"],
	[1960,1345,22.,"coffee"],
	[1959,1424,17.5,"shops"],
	[2040,1480,11.8,"mall"],
	[2040,1494,23.,"parking"],
	[1960,2520,12.,"southmall"],
	[1884,2279,22.,"play"],
	[1880,2520,9.,"south"],
	[1640,1258,15.,"west"],
	[1640,1242,22.,"books"],
	[2280,2043,19.,"metro"],
	[2360,2041,13.,"terminal"],
	[2200,2116,13.,"east"],
	[2280,2120,10.,"arcades"],
	[1920,1490,16.,"verge"],
	[2000,1675,4.3,"corridor"],
	[2280,2196,15.,"cafe"]
]

func plants_in_disk(meadow,at:Vector2,r:float) -> int:
	var count:=0
	for entry:Dictionary in meadow.active.values():
		for node:MultiMeshInstance3D in entry.nodes:
			var mm:=node.multimesh
			var data:=mm.buffer
			for j in mm.visible_instance_count:
				var p:Vector2=Vector2(data[j*12+3],data[j*12+11])/meadow.SQ
				if p.distance_squared_to(at)<=r*r: count+=1
	return count

func run():
	set_field_viewport()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,true))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,true)
	var b:=game._battle
	var env=b.environment
	b.pilot=[false,false]
	game._apply(["hour",14.])
	state=game._snapshot(false)
	var opening:=state
	var v=f.volume
	var d=v.districts
	var rows:=0
	var stores:=0
	var origin:=Vector2(2040,1480)*1.25
	var store:=-1
	for j in d.sites.size():
		var kind:int=d.sites[j]/1000
		if kind==d.Sites.Kind.FRONTAGE: rows+=1
		if kind==d.Sites.Kind.SUPERSTORE:
			stores+=1
			if f.landscape.data.positions[j].distance_to(origin)<18.: store=j
	print("WARD attached ",rows," supermarkets ",stores," fixtures ",v.streets.model_counts)
	check(rows>600 and stores>=4 and store>=0,"commercial plots")
	for s in SHOTS:
		await show_at(Vector2(s[0],s[1])*1.25,s[2],"south-"+s[3])
		check(v.streets.count>0 and v.focus.visible==(s[2]>4.5),"city view "+s[3])
		print("WARD ",s[3]," ",v.statistics())
	# A lawn surrounded by pavement, with the camera fixed throughout.
	var lawn:=Vector2(1874,2274)*1.25
	await show_at(lawn,23.,"south-yard")
	var before:=plants_in_disk(v.meadow,lawn,3.)
	check(before>0,"grass rooted in the courtyard lawn")
	b.time+=1
	env.time=b.time
	env.mark(lawn,env.MARK_SOIL,8.)
	env.flush(b)
	state=game._snapshot(false)
	f.present(state,1.)
	await process_frame
	await RenderingServer.frame_post_draw
	print("WARD lawn plants before ",before," after ",plants_in_disk(v.meadow,lawn,3.))
	check(plants_in_disk(v.meadow,lawn,3.)==0 and v.meadow.triangles>0,"stationary camera clears only the grass inside the pit")
	await show_at(lawn,23.,"south-yardpit")
	await show_at(origin,2.1,"south-intact")
	await show_at(origin,15.,"south-before")
	check(d.current.has(store),"supermarket visible")
	var cart_pos:=Vector2(2040,1480)
	for e in v.streets.entries:
		if e.kind==15 and e.p.distance_to(origin)<28.: cart_pos=e.p
	check(cart_pos.distance_to(origin)<28.,"cart return found")
	var initial:int=v.streets.count
	b.time+=5
	env.time=b.time
	env.mark(cart_pos,env.MARK_PAVEMENT,12.)
	env.flush(b)
	state=game._snapshot(false)
	await show_at(origin,15.,"south-pit")
	check(f.landscape.clearings.contains(cart_pos) and v.streets.count<initial,"ordinary pit removes forecourt props")
	check(d.current.has(store),"store outside small pit")
	b.time+=5
	env.nuclear_crater(b,origin,110.,200.)
	env.flush(b)
	state=game._snapshot(false)
	await show_at(origin,4.4,"south-blast")
	check(f.landscape.known[store]==4 and not d.current.has(store),"building erased")
	check(b.map.structures.first(origin,origin).y<0.,"no invisible blocker")
	await show_at(origin,.21,"south-overview-blast")
	check(d.overview and not d.current.has(store),"no erased store in cached overview")
	await show_at(origin,2.1,"south-rim")
	check(not d.overview and not d.current.has(store),"no resurrection when returning to the street")
	await show_at(origin,22.,"south-bowl")
	check(v.streets.count==0 and not v.streets.lights.any(func(l): return l.visible),"no surviving fittings or lights")
	check(v.meadow.triangles==0,"no plants")
	check(v.pick(Field.SIZE*.5)==-1,"no phantom picking")
	state=opening
	f.present(state,1.)
	check(d.current.has(store),"stationary camera restores cleared store")
	await show_at(origin,15.,"south-restored")
	check(f.landscape.clearings.empty and v.streets.count==initial and d.current.has(store),"rewind restores street")
	await show_at(origin,.21,"south-overview-rewind")
	check(d.overview and d.current.has(store),"rewind restores cached overview")
	print("WARD checks ",checks," failures ",failures)
	quit(int(failures>0))
