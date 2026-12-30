extends SceneTree
const Session=preload("res://sim/session.gd")
const Maps=Session.Battle.Maps
const Field=preload("res://view/field.gd")
const Capture=preload("res://tests/capture.gd")
const Strike=preload("res://sim/nuclear_strike.gd")
var checks:=0
var errors:=0
var f:=Field.new()

func _init():
	call_deferred("run")

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",why)

func frame():
	await process_frame
	await RenderingServer.frame_post_draw

func present(state:Dictionary):
	f.reveal(state)
	f.eyes.fill(Color.WHITE)
	f.fog.fill(Color.WHITE)
	f.fog_texture.update(f.fog)
	f.present(state,1.)
	f.queue_redraw()
	await frame()
	await frame()

func run():
	var folder:=Maps.folder("freight")
	var volume:=not "--world2d" in OS.get_cmdline_user_args()
	var session:=Session.new(Maps.load_map(folder,volume))
	root.add_child(f)
	f.setup(session.terrain,folder,session.scenery,volume)
	check((f.volume!=null)==volume,"requested display mode")
	await frame()
	await frame()
	var b:=session._battle
	b.pilot=[false,false]
	b.escalation.level=1
	var sites:=[Vector2(315,335),Vector2(565,330),Vector2(565,590),Vector2(300,600)]
	for i in sites.size(): b.points[i]=sites[i]
	f.center=f.project(Vector2(455,451))
	f.scale_factor=1.28
	f.reframe()
	var opening:=session._snapshot(false)
	await present(opening)
	check(not f.map.deformation and not f.landscape.crater_texture,"empty field needs no deformation texture")
	var base:=[]
	for p:Vector2 in sites: base.append(f.floor_map.lift(p))
	var original:=root.get_texture().get_image()
	var first:Dictionary
	var final_frame:Dictionary
	for i in 6:
		var team:=i%2
		var p:Vector2=sites[mini(i,3)]
		if i<4:
			check(b.support.request(b,team,"nuclear",p),"recurring D1 strike")
			b.time+=Strike.WARNING
			b.support.step(b)
		else:
			# Further layers test the projection independently. The launch
			# interface now forbids firing on a point once it has vanished.
			check(not b.support.request(b,team,"nuclear",p),"no fire on a crater")
			b.environment.nuclear_crater(b,p,Strike.CORE,Strike.EDGE,team)
		b.environment.flush(b)
		b.time+=Strike.COOLDOWN
		var state:=session._snapshot(true)
		if i==0: first=state
		final_frame=state
		await present(state)
		check(f.map.craters.size()==i+1 and f.map.deformation==f.floor_map.deformation,"both display surfaces share complete history")
		for j in mini(i+1,sites.size()):
			var delta:float=base[j]-f.floor_map.lift(sites[j])
			var depth:=18. if j==3 and i>3 else 9.
			check(absf(delta-depth*f.map.world_scale)<.12,"retained bowl "+str(j))
			check(f.contact(f.project(sites[j])).distance_to(sites[j])<.05,"click resolves on retained crater")
	var texture:ImageTexture=f.landscape.crater_texture
	var on_gpu:=texture.get_image()
	var pitch:float=f.map.deformation.pitch
	for p:Vector2 in sites:
		var k:=Vector2i((p/pitch).round())
		check(on_gpu.get_pixelv(k).r==f.map.deformation.sample(Vector2(k)*pitch),"signed heights survive GPU upload")
	var materials:=[f.land]
	if f.volume: materials.append_array([f.volume.moving,f.volume.edge])
	else: materials.append(f.batch.material)
	for material in materials:
		check(material.get_shader_parameter("crater_map")==texture and material.get_shader_parameter("crater_pitch")==pitch,"ground and units sample same texture")
	var struck:=root.get_texture().get_image()
	for p:Vector2 in sites:
		var at:=Vector2i(f.screen(p))
		var changed:=0
		for y in range(-14,15):
			for x in range(-14,15):
				var k:=at+Vector2i(x,y)
				var a:=original.get_pixelv(k)
				var d:=struck.get_pixelv(k)
				if absf(a.r-d.r)+absf(a.g-d.g)+absf(a.b-d.b)>.12: changed+=1
		check(changed>150,"visible ash on old and new sites")
	if Capture.enabled(): check(Capture.save(root,"crater_layers","six"),"capture six")
	await present(first)
	check(f.floor_map.craters.size()==1 and absf(f.floor_map.lift(sites[2])-base[2])<.01,"partial rewind")
	await present(opening)
	check(not f.map.deformation and not f.landscape.crater_texture and f.land.get_shader_parameter("crater_pitch")==0.,"rewind releases texture")
	await present(final_frame)
	check(f.landscape.crater_texture.get_image().get_data()==on_gpu.get_data(),"replay restores identical GPU field")
	print("CRATER LAYERS HUD checks ",checks," failures ",errors)
	quit(int(errors>0))
