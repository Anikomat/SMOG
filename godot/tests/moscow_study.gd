extends "res://tests/moscow_ui.gd"
## Same city, lighting, positions and zoom levels for every asset iteration.
const Flats=preload("res://view/volume/apartments.gd")
const Geometry=preload("res://view/volume/geometry.gd")
var target_folder:="architecture_study"

func inspect_at(house:int,tag:String,zoom:float,level:int):
	var b:=game._battle
	var props:=b.environment.props
	if level:
		b.time+=5
		b.environment.damage(house,props.full[house]*[0.,.25,.40,.40][level],false)
		b.environment.flush(b)
		state=game._snapshot(true)
	f.center=f.project(props.pos[house])-Vector2.DOWN*props.sizes[house].z*.41
	f.scale_factor=zoom
	f.reframe()
	f.reveal(state)
	f.eyes.fill(Color.WHITE)
	f.fog.fill(Color.WHITE)
	f.fog_texture.update(f.fog)
	f.present(state,1.)
	for i in 130:
		await process_frame
		await RenderingServer.frame_post_draw
		if i>=5 and f.levels.jobs.is_empty() and f.levels.pending.is_empty(): break
	var key:String=f.volume.districts.current.get(house,"")
	var district=f.volume.districts
	if district.level<district.standard[house]:
		var expected:String=district.Skyline.house(props.style[house],0,district.apartments[house],level)
		check(key==expected and Geometry.weights[key]<=30,"overview silhouette "+tag)
	else:
		var expected:String=Flats.ensure(district.apartments[house],level,district.level>=district.details[house],district.roof_kit(house),district.transforms[house].basis.get_scale()/f.METRE)
		check(key==expected,"city instance "+tag)
	check(f.landscape.known[house]==level,"correct damage level "+tag)
	var geom:Mesh=Geometry.models[key]
	var extents:=geom.get_aabb()
	check(extents.size.is_finite() and extents.size.y<=1.12 and extents.size.x<=1.12 and extents.size.z<=1.12,"mesh bounds "+tag)
	print(tag," ",key," dimensions ",props.sizes[house]," triangles ",Geometry.weights[key]," / ",f.volume.statistics())
	if Capture.enabled(): check(Capture.save(root,target_folder,tag),"capture "+tag)

func check_lighting(house:int):
	var district=f.volume.districts
	for hour:float in [17.5,21.,14.]:
		game._apply(["hour",hour])
		state=game._snapshot(false)
		var dark:=hour>18.
		var tag:="night" if dark else ("evening" if hour>14. else "day")
		await inspect_at(house,"slab-"+tag,7.,0)
		check(state.environment.hour==hour,"actual scenario hour "+tag)
		check(f.volume.sun.shadow_enabled!=dark,"daylight shadows "+tag)
		var lit:=0
		for lamp in district.lamps:
			if lamp.visible and lamp.light_energy>0.: lit+=1
		# At dusk the lamps ramp up before the sun disappears.
		check((lit>0)==(hour>17.),"local entrance lamps "+tag)
		if tag=="evening": check(district.last_power>0. and district.last_power<.5,"dusk dimming")
		print("LIGHT ",tag," sun ",f.volume.sun.shadow_enabled," lamps ",lit)

func run():
	set_field_viewport()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,true))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,true)
	if not f.volume:
		printerr("FAIL 3D renderer required for architecture")
		quit(1)
		return
	var b:=game._battle
	var props:=b.environment.props
	state=game._snapshot(false)
	var totals:=[0,0,0,0,0,0]
	var known_names:=true
	var labels:=["","砖楼公寓","板式高楼","塔式住宅","板式住宅","点式住宅"]
	for code:int in f.volume.districts.apartments:
		if not code: continue
		var family:=Flats.series(code)
		totals[family]+=1
		if family and Flats.title(code)!=labels[family]: known_names=false
	print("CITY HOUSING standard / walkup / slab / tower / panel / point ",totals)
	check(totals.min()>0,"mix of old and new block types")
	check(known_names,"building labels match both finishes")
	var examples:={
		"slab":Vector2(2200,2098),"tower":Vector2(1659,1941),"walkup":Vector2(1822,1960),
		"panel":Vector2(1900,1700),"point":Vector2(1700,2200)}
	for type in examples:
		var want:Vector2=examples[type]
		var center:=want*b.map.world_scale
		var idx:=-1
		var nearest:=INF
		for j in props.pos.size():
			if not f.volume.districts.apartments[j]: continue
			if Flats.series(f.volume.districts.apartments[j])!=Flats.Series[type.to_upper()]: continue
			var d:float=props.pos[j].distance_squared_to(center)
			if d<nearest:
				nearest=d
				idx=j
		check(idx>=0,"example "+type)
		if idx<0: continue
		if type=="slab": await check_lighting(idx)
		await inspect_at(idx,type+"-district",1.03,0)
		await inspect_at(idx,type+"-street",4.1,0)
		for level in 4: await inspect_at(idx,type+"-"+str(level),14. if type in ["walkup","panel"] else (10. if type=="slab" else 9.),level)
	print("ARCHITECTURE STUDY checks ",checks," failures ",failures)
	quit(int(failures>0))
