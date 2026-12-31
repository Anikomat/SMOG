extends "res://tests/moscow_ui.gd"
## Render the field at a fixed simulation clock for the 30 fps inspection reel.
## Without --capture this runs just the upload-free warm camera benchmark.
const FPS:=30
const SHOTS:=[
	# source x, y, zoom, hour, horizontal and vertical pixels/frame
	[1960.,1400.,5.6,13.,3.,1.],
	[1869.,1266.,23.,14.,2.,1.],
	[1960.,1345.,19.,14.,-2.,-1.],
	[2040.,1480.,12.,14.,3.,-1.],
	[2040.,1494.,23.,14.,-2.,1.],
	[1640.,1258.,15.,14.,2.,1.],
	[2280.,2043.,22.,14.,2.,-1.],
	[2200.,2116.,13.,15.,3.,-1.],
	[1880.,2279.,10.,15.,2.,-1.],
	[1341.,1823.,11.8,15.,3.,-1.],
	[2000.,1847.,19.,16.,2.,1.],
	[3093.86,2976.4,20.,16.,2.,1.],
	[1849.85,1658.976,14.,20.5,2.,-1.],
	[2040.,1480.,2.1,14.,0.,0.],
	[2040.,1480.,2.1,14.,0.,0.,"crater"]
]
const LENGTH:=90
var number:=0

func move(at:Vector2,step:Vector2,i:int):
	f.center=at+step*(i-LENGTH/2.)/f.scale_factor
	f.reframe()
	# Freeze combat and keep the real environment shader clocks moving.
	for mat:ShaderMaterial in f.landscape.materials:
		mat.set_shader_parameter("seconds",float(number)/FPS)
	f.volume.redraw()
	await process_frame
	await RenderingServer.frame_post_draw

func route() -> Array: return SHOTS

func target_folder() -> String: return "res://../work/ingame/local/tour/"

func run():
	set_field_viewport()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,true))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,true)
	var capture:=Capture.enabled()
	var dir:=ProjectSettings.globalize_path(target_folder())
	if capture: check(DirAccess.make_dir_recursive_absolute(dir)==OK,"frame folder")
	for shot:Array in route():
		game._apply(["hour",shot[3]])
		var p:=Vector2(shot[0],shot[1])*game.terrain.world_scale
		if shot.size()>6 and shot[6]=="crater":
			var b:=game._battle
			b.time+=5
			b.environment.nuclear_crater(b,p,b.ranges.core,b.ranges.edge)
			b.environment.flush(b)
		state=game._snapshot(false)
		state.environment.climate.wind=Vector2(8.,-3.)
		var step:=Vector2(shot[4],shot[5])
		var at:=f.project(p)
		f.scale_factor=shot[2]
		f.center=at-step*LENGTH*.5/f.scale_factor
		f.reframe()
		f.reveal(state)
		f.eyes.fill(Color.WHITE)
		f.fog.fill(Color.WHITE)
		f.fog_texture.update(f.fog)
		f.present(state,1.)
		for i in 130:
			await move(at,step,0)
			if i>=6 and f.levels.jobs.is_empty() and f.levels.pending.is_empty(): break
		var durations:=PackedFloat32Array()
		for i in LENGTH:
			var start:=Time.get_ticks_usec()
			await move(at,step,i)
			durations.append(float(Time.get_ticks_usec()-start)/1000.)
			if capture:
				var frame:=root.get_texture().get_image()
				check(frame.save_jpg(dir.path_join("%04d.jpg"%number),.976)==OK,"frame "+str(number))
			number+=1
		durations.sort()
		print("TOUR ",p," frames ",number," median ms ",durations[LENGTH/2]," p95 ",durations[floori(LENGTH*.95)]," ",f.volume.statistics())
	check(number==LENGTH*route().size(),"tour complete")
	print("TOUR frames ",number," failures ",failures)
	quit(int(failures>0))
