extends SceneTree
## Repeatable, fixed-pose material closeups. The units are actual battle
## actors. Fog can be lifted for art review without changing game discovery.
const Main=preload("res://view/main.gd")
class Lens extends Main:
	func _draw(): pass

const SHOTS:=[
	["freight","yard",359.5,394.5,24.,1.0],
	["freight","turn",432.,408.,23.,1.0],
	["freight","garage",338.,398.,17.,4.1],
	["freight","highway",420.,441.,24.,1.0],
	["freight","junction",393.,438.,13.,1.0],
	["freight","sidings",367.,417.,24.,1.0],
	["freight","tracks",432.,411.,8.,2.0],
	["freight","far",400.,400.,1.25,0.],
	["freight","forest",412.,466.,20.,1.],
	["freight","quay",556.,420.,22.,1.],
	["freight","marsh",573.,468.,24.,0.],
	["freight","canal",580.,357.,18.,0.],
	["plains","wheat",919.,829.,24.,1.],
	["plains","dirt",942.,849.,24.,1.],
	["plains","grove",843.,793.,23.,0.],
	["plains","village",816.,785.,16.,4.],
	["crossing","river",400.,400.,18.,1.],
	["crossing","westbank",383.,399.,21.,0.],
	["crossing","wood",335.,357.,22.,1.],
	["basin","taiga",774.,765.,20.,2.],
	["basin","rough",816.,780.,24.,1.],
	["lake","ridge",450.,383.,22.,1.],
	["west","snow",481.,229.,24.,1.],
	["west","clock",495.,227.,18.,4.1],
]
var ui:Lens
var failures:=0
var checks:=0
var args:=OS.get_cmdline_user_args()
var classic:="--world2d" in args
var capture:="--capture" in args
var path:=""
var current:=""

func _init(): call_deferred("review")

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<=12: printerr("FAIL ",why)

func option(name:String,default_value:String) -> String:
	var n:=args.find(name)
	if n<0 or n>=args.size()-1: return default_value
	return args[n+1]

func deploy(centre:Vector2):
	var b=ui.session._battle
	var g=b.groups[0]
	for spec in [[2,Vector2(1,-1),.21],[1,Vector2(3.,10.),-.3],[0,Vector2(-9.,-5.),.44]]:
		var pos:Vector2=centre*b.map.world_scale+spec[1]
		g.size+=1
		g.roster.append(spec[0])
		var u=b.spawn(g,spec[0],pos)
		u.heading=spec[2]
		u.face=u.heading
		u.turn_from=u.heading
		u.turn_before=u.heading
		u.gun_yaw=u.heading-.28
		u.gun_from=u.gun_yaw
		u.gun_before=u.gun_yaw
		if u.people.foot:
			for j in u.people.pos.size():
				var p:=pos+Vector2(j/3*2.2,j%3*2.1)
				u.people.pos[j]=p
				u.people.prev[j]=p
				u.people.before[j]=p
				u.people.facing[j]=.75
				u.people.old_face[j]=.75
				u.people.last_face[j]=.75

func open(key:String):
	if key==current: return
	if ui:
		ui.queue_free()
		await process_frame
		await process_frame
	var started:=Time.get_ticks_msec()
	Main.map_folder=Main.Maps.folder(key)
	ui=Lens.new()
	# Lens suppresses the HUD and does not instantiate main.tscn. Match its
	# exported world_3d flag explicitly, including in the single-EXE probe.
	ui.world_3d=not classic
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.live=true
	ui.paused=true
	ui.cursor=Vector2(-300,-300)
	ui.selected.clear()
	current=key
	var b=ui.session._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	check(ui.session.data.map_id==key,"preset "+key)
	check((ui.field.volume==null)==classic,"renderer")
	var f:=ui.field
	if "--previous" in args:
		check(f.get("ground_art")==null,"reference executable predates close materials")
	else:
		var art=f.get("ground_art")
		var n:int=f.map.source_extent
		var atlas:Texture2DArray=f.land.get_shader_parameter("brushes")
		check(atlas!=null and atlas.get_layers()==9 and atlas.has_mipmaps(),"complete texture set "+key)
		check(f.land.get_shader_parameter("grain_ready")==true,"detail enabled")
		check(f.land.get_shader_parameter("cover_ready")==true,"cover enabled")
		check(art.lookup!=null and art.cover!=null,"loaded both tables "+key)
		check(art.spans>0 and art.busy>0 and art.clipped==0,"no dropped alignments "+key)
		if art.lookup and art.cover:
			check(art.cover.get_width()==mini(n*2,3200) and art.cover.get_format()==Image.FORMAT_RG8,"two-channel cover")
			var bytes:int=art.lookup.get_width()*art.lookup.get_height()*16+art.cover.get_width()*art.cover.get_height()*2
			var summary:=[key,art.spans,art.plots,art.entries,art.busy,art.clipped,bytes,Time.get_ticks_msec()-started]
			print("GROUND_MAP %s paths %d plots %d entries %d peak %d clipped %d bytes %d load_ms %d"%summary)
		if f.volume:
			check(f.volume.structures.get_shader_parameter("brushes")==atlas,"shared bridge material")
		if "--baseline" in args: enable(false)
	if "--clean" not in args:
		match key:
			"freight":
				deploy(Vector2(359.5,394.5))
				deploy(Vector2(420,441))
			"plains": deploy(Vector2(919,829))
			"west": deploy(Vector2(481,229))
	b.time=7
	b.environment.time=b.time
	ui.frame=ui.session._snapshot(true)
	ui.refresh(false)
	ui.interp=1.
	await process_frame

func aim(p:Vector2,z:float,lift:float):
	var f:=ui.field
	f.center=f.project(p*f.map.world_scale)-Vector2(0.,lift)
	f.scale_factor=z
	f.reframe()
	f.reveal(ui.frame)
	f.eyes.fill(Color.WHITE)
	f.fog.fill(Color.WHITE)
	f.fog_texture.update(f.fog)
	f.present(ui.frame,ui.interp)
	ui.queue_redraw()

func settle():
	var f:=ui.field
	for n in 180:
		await process_frame
		if n>6 and not f.levels.is_processing(): break
	check(not f.levels.is_processing(),"terrain ready")
	if f.volume: f.volume.redraw()
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw

func photo() -> Image:
	return root.get_texture().get_image().get_region(Rect2i(10,90,1280,720))

func save(tag:String):
	var pic:=photo()
	check(pic.save_png(path+tag+".png")==OK,"capture "+tag)

func enable(on:bool):
	ui.field.land.set_shader_parameter("grain_ready",on)
	if ui.field.volume:
		ui.field.volume.structures.set_shader_parameter("grain_ready",on)
		ui.field.volume.redraw()
	ui.queue_redraw()

func distance(a:Image,b:Image,shift:=Vector2i.ZERO) -> float:
	var n:=0
	var delta:=0.
	for y in range(90,630,13):
		for x in range(120,1160,13):
			var d:=a.get_pixel(x+shift.x,y+shift.y)-b.get_pixel(x,y)
			delta+=absf(d.r)+absf(d.g)+absf(d.b)
			n+=3
	return delta*255./n

func break_deck():
	var f:=ui.field
	var id:int=f.landscape.data.kind.find(2)
	check(id>=0,"bridge exists")
	if id<0:return
	var deck:Vector2=f.landscape.data.positions[id]
	var skin:Image=f.get("ground_art").cover.get_image()
	var uv:=Vector2i((deck/f.extent)*skin.get_width())
	var sample:=skin.get_pixelv(uv)
	check(sample.r<.01 and sample.g<.5,"road cut and water below deck")
	var intact:=photo()
	var reflected:Image
	if f.volume:
		var v=f.volume
		check(v.reflection.size==v.window.size and v.mirror.is_current(),"orthographic mirror viewport")
		reflected=v.reflection.get_texture().get_image()
		f.land.set_shader_parameter("reflecting",false)
		await settle()
		var delta:=distance(intact,photo())
		print("WATER reflection delta ",delta)
		check(delta>.15,"mirror contributes to water")
		f.land.set_shader_parameter("reflecting",true)
	f.landscape.write_prop(id,3,8)
	if f.volume:
		var v=f.volume
		v.districts.update(v.rect,f.scale_factor,f.landscape.known)
		check(v.terrain.bridges[id].broken,"broken bridge exposed")
	await settle()
	var broken:=photo()
	check(distance(broken,intact)>.2,"visible gap at the span")
	if reflected:
		check(distance(reflected,f.volume.reflection.get_texture().get_image())>.2,"collapsed span disappears from mirror")
	if capture: save("cut")
	f.landscape.write_prop(id,0,9)
	if f.volume:
		var v=f.volume
		v.districts.update(v.rect,f.scale_factor,f.landscape.known)
		check(not v.terrain.bridges[id].broken,"bridge repair")
	await settle()
	check(distance(photo(),intact)<.1,"repair reproduces the deck")

func settings():
	var f:=ui.field
	var p:=Vector2(359.5,394.5)
	aim(p,24.,1.)
	await settle()
	var rich:=photo()
	enable(false)
	await settle()
	var delta:=distance(photo(),rich)
	check(delta>1.2,"material affects close view")
	enable(true)
	await settle()
	check(distance(photo(),rich)<.08,"stable close view after rebind")
	var origin:Vector2=f.ground.position
	var shift:=Vector2i(72,24)
	f.center+=Vector2(shift)/24.
	f.reframe()
	f.present(ui.frame,1.)
	await settle()
	check((f.ground.position-origin+Vector2(shift)).length()<.1,"integer pan")
	var drift:=distance(rich,photo(),shift)
	check(drift<1.8,"world-locked brush phase")
	aim(p,24.,1.)
	await settle()
	check(distance(photo(),rich)<.08,"return after panning")
	print("GROUND_TEXTURE close %.4f pan %.4f"%[delta,drift])
	f.landscape.set_quality(false)
	aim(p,24.,1.)
	await settle()
	var simple:=photo()
	if f.volume:
		check(not f.volume.occlusion.visible and not f.land.get_shader_parameter("reflecting"),"F9 disables depth and mirror passes")
	if capture: save("basic")
	enable(false)
	await settle()
	check(distance(photo(),simple)<.08,"no hidden layer with F9 off")
	enable(true)
	f.landscape.set_quality(true)
	aim(Vector2(400,400),1.25,0.)
	await settle()
	var far:=photo()
	enable(false)
	await settle()
	var far_delta:=distance(photo(),far)
	check(far_delta<.01,"far view unchanged")
	print("GROUND_TEXTURE distant %.6f"%far_delta)
	enable(true)
	for mode in [1,2,3,4,5,6,0]:
		f.scaler.set_mode(mode)
		aim(Vector2(420,441),24.,1.)
		await settle()
		check(f.scaler.mode==mode,"upscaler "+str(mode))
		check(f.scaler.internal.x>=650,"internal scale")
		if capture: save("mode_"+str(mode))
		if f.volume:
			var profile:Vector4=f.land.get_shader_parameter("pixel_profile")
			check(absf(profile.w-f.scaler.internal.y/900.)<.005,"mip scale follows upscaler")
			check(f.volume.reflection.size==f.scaler.internal,"mirror follows upscaler")
	var b=ui.session._battle
	var env=b.environment
	env.climate.reset("squall")
	env.climate.wet=.89
	env.clock_hour=15.
	ui.frame=ui.session._snapshot(false)
	aim(Vector2(420.,441.),21.,1.)
	await settle()
	check(f.land.get_shader_parameter("surface_state").x>.79,"wet surface")
	if capture: save("squall")
	env.clock_hour=21.5
	ui.frame=ui.session._snapshot(false)
	if f.volume:
		var v=f.volume
		var district=v.districts
		var sites:Array=district.entrances.keys()
		check(not sites.is_empty(),"powered buildings in freight district")
		if sites.is_empty(): return
		var target:Vector2=district.data.positions[sites[0]]
		aim(target/f.map.world_scale,17.,0.)
		await settle()
		var first:OmniLight3D=district.lamps[0]
		check(first.visible,"lit entrance in freight district")
		if first.visible:
			var pos:=first.position
			var id:int=district.entrances.find_key(pos)
			var layer=f.landscape
			var changed:Dictionary=ui.frame.environment.duplicate(true)
			changed.revision+=1
			changed.changes.append(id)
			changed.stages[id]=3
			f.eyes.fill(Color.TRANSPARENT)
			layer.sync_props(changed)
			district.update(v.rect,f.scale_factor,layer.known)
			v.redraw()
			check(first.visible and first.position==pos and layer.known[id]==0,"unseen damage cannot switch lights")
			f.eyes.fill(Color.WHITE)
			layer.sync_props(changed)
			district.update(v.rect,f.scale_factor,layer.known)
			v.redraw()
			check(layer.known[id]==3 and (not first.visible or first.position!=pos),"observed ruin loses power")
			layer.write_prop(id,0,0)
	aim(Vector2(572.,420.),19.,1.)
	await settle()
	if capture: save("night")

# Time the identical camera pan in both directions. The simulation is
# deliberately frozen and no images are read back inside a measured run.
func benchmark():
	var f:=ui.field
	Engine.max_fps=0
	for sample in [["yard",359.5,394.5,24.],["tracks",432.,411.,8.],["far",400.,400.,1.25]]:
		var p:=Vector2(sample[1],sample[2])
		aim(p,sample[3],1.)
		await settle()
		for on in [false,true,true,false]:
			enable(on)
			var times:=PackedFloat64Array()
			var last:=Time.get_ticks_usec()
			for j in 135:
				var t:=j*.061
				f.center=f.project(p*f.map.world_scale)+Vector2(sin(t)*4.3,cos(t)*2.1)
				f.reframe()
				f.present(ui.frame,1.)
				ui.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var now:=Time.get_ticks_usec()
				if j>=27: times.append((now-last)*.001)
				last=now
			times.sort()
			print("GROUND_BENCH %s enabled %d frames %d median %.3f p95 %.3f"%[sample[0],int(on),times.size(),times[54],times[102]])
	enable(true)

func review():
	var label:=option("--label","review")
	if not label.is_valid_filename():
		quit(2)
		return
	path=ProjectSettings.globalize_path("res://../work/ground/local/"+label+("/2d/" if classic else "/3d/"))
	if "--output" in args: path=option("--output","").path_join("ground")+"/"
	if capture: DirAccess.make_dir_recursive_absolute(path)
	if "--bench" in args:
		await open("freight")
		await benchmark()
		print("GROUND checks ",checks," failures ",failures)
		quit(int(failures>0))
		return
	var subset:=option("--shots","").split(",",false)
	var count:=0
	for shot in SHOTS:
		if subset.size()>0 and not shot[1] in subset: continue
		await open(shot[0])
		var p:=Vector2(shot[2],shot[3])
		aim(p,shot[4],shot[5])
		await settle()
		if capture: save(shot[1])
		var f:=ui.field
		var pos:Vector2=p*f.map.world_scale
		var tile:int=f.map.tiles[f.map.index(pos)]
		if shot[4]>7.:
			check((not f.levels.active.is_empty()) if classic else (not f.levels.live.is_empty()),"painted pages "+shot[1])
		print("MATERIAL ",shot[1]," land ",tile," zoom ",shot[4]," scale ",f.scaler.internal," fine ",f.landscape.enhanced)
		count+=1
		if (subset.is_empty() or "--thorough" in args) and not "--baseline" in args and not "--previous" in args:
			if shot[1]=="canal": await settings()
			if shot[1]=="river": await break_deck()
	check(count>0,"capture selection")
	print("GROUND checks ",checks," scenes ",count," failures ",failures)
	quit(int(failures>0))
