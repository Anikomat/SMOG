extends "res://tests/moscow_ui.gd"
## Same camera positions and last-observed state for every LOD sweep.
const SERIES:=[
	[2000,2000,.12,"map"],[2000,2000,.25,"region"],
	[2000,1680,.43,"city"],[2000,1680,.72,"district"],
	[2000,1680,1.05,"avenue"],[2000,1680,1.45,"avenue2"],[2000,1680,1.88,"avenue3"],
	[2000,1680,2.4,"avenue4"],[2000,1680,3.3,"avenue5"],
	[1057,2797,1.45,"green"],[1057,2797,2.5,"green2"],[1057,2797,4.,"green3"],
	[1057,2797,6.4,"green4"],[1057,2797,10.,"green5"],[1057,2797,17.,"green6"],
	[1884,2623,2.1,"old"],[1884,2623,6.,"old2"],[3036,337,2.1,"goods"],
	[361,3670,.54,"forest"],[1093,1195,2.65,"north"],[1093,1995,2.65,"middle"],[3135,1195,2.65,"east"],[3135,1995,2.65,"eastmid"],[3135,2795,2.65,"southeast"],[2000,2000,.12,"return"]
]

func run():
	set_field_viewport()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,true))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,true)
	game._apply(["hour",14.])
	state=game._snapshot(false)
	var v=f.volume
	for s in SERIES:
		await show_at(Vector2(s[0],s[1])*1.25,s[2],"lod-"+s[3])
		var d=v.districts
		var trees:=0
		var houses:=0
		for key in d.members:
			var ids:Array=d.members[key]
			if ids.is_empty(): continue
			var cost:int=d.geometry.batches[key].faces*ids.size()
			match d.data.kind[ids[0]]:
				0: trees+=cost
				1: houses+=cost
		var extras:=[]
		for layer in v.city_layers: extras.append(layer.triangles)
		var ms:=PackedFloat32Array()
		for i in 10:
			var t:=Time.get_ticks_usec()
			v.redraw()
			await process_frame
			await RenderingServer.frame_post_draw
			if i>=2: ms.append(float(Time.get_ticks_usec()-t)*.001)
		ms.sort()
		print("LOD ",s[3]," ",s[2]," house ",houses," trees ",trees," land ",v.terrain.triangles," extra ",extras," ",v.statistics()," warm ms ",snappedf(ms[4],.01))
		if s[3] in ["map","return"]:
			check(houses<80000 and trees<130000,"overview mesh budget")
			check(d.count==d.props-d.data.kind.count(d.Props.ROCK),"all overview objects")
		if s[3]=="avenue2":
			check(houses<100000 and v.streets.triangles<150000,"district mesh budget")
		check(d.count==d.current.size(),"visible list "+s[3])
		check(v.focus.visible==(s[2]>4.5),"focus "+s[3])
	# Simulate the real wheel step, including bucket updates and terrain
	# page selection. Separate CPU preparation from the renderer frame cap.
	for i in 2:
		var times:=PackedFloat32Array()
		for direction in [1.22,1./1.22]:
			for j in 20:
				var start:=Time.get_ticks_usec()
				f.zoom_at(Vector2(Field.SIZE)*.5,direction)
				var spent:=(Time.get_ticks_usec()-start)*.001
				times.append(spent)
				if i==1: print("SCROLL ",snappedf(f.scale_factor,.001)," ms ",snappedf(spent,.01)," count ",v.districts.count)
				await process_frame
				await RenderingServer.frame_post_draw
		times.sort()
		print("WHEEL ",i," ms median ",times[20]," p95 ",times[37]," max ",times[39])
	print("LOD checks ",checks," failures ",failures)
	quit(int(failures>0))
