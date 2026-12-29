extends SceneTree
# Older maps can still contain decoration records. They must not allocate
# render instances, cast shadows, be picked or enter the simulation bins.
const Main=preload("res://view/main.gd")
const Props=preload("res://sim/field_objects.gd")
var args:=OS.get_cmdline_user_args()
var errors:=0
var total:=0
var output:=ProjectSettings.globalize_path("res://../work/pixels/mountains/")

func _init():
	call_deferred("run")

func check(ok:bool,reason:String):
	if not ok:
		push_error(reason)
		errors+=1

func verify_bins(kinds:PackedByteArray,bins:Dictionary,reason:String):
	var ids:={}
	for list in bins.values():
		for i:int in list: ids[i]=true
	check(ids.size()==kinds.size()-kinds.count(Props.ROCK),reason+" count")
	for j in kinds.size():
		if ids.has(j)==(kinds[j]==Props.ROCK):
			check(false,reason+" index "+str(j))
			break

func inspect(key:String,folder:String):
	Main.map_folder=folder
	var ui:=Main.new()
	root.add_child(ui)
	ui.set_process_input(false)
	ui.set_process(false)
	ui.session.finish()
	ui.live=true
	ui.message=""
	ui.cursor=Vector2(-50,-50)
	var b:=ui.session._battle
	var f:=ui.field
	var data:=ui.session.scenery
	var kinds:PackedByteArray=data.kind
	var count:=kinds.count(Props.ROCK)
	total+=count
	verify_bins(kinds,b.environment.props.bins,key+" simulation")
	check((f.volume!=null)==("--world3d" in args),key+" requested renderer")
	if f.volume:
		verify_bins(kinds,f.volume.districts.bins,key+" spatial")
	else:
		verify_bins(kinds,f.landscape.hit_bins,key+" sprite")
		check(f.landscape.instances.instance_count==kinds.size()-count,key+" sprite instances")
	var area:={}
	var most:=0
	var focus:=Vector2.ZERO
	for i in kinds.size():
		if kinds[i]!=Props.ROCK: continue
		var p:Vector2=data.positions[i]
		var bucket:=Vector2i((p/52.).floor())
		area[bucket]=area.get(bucket,0)+1
		if area[bucket]>most and f.map.ground_type[f.map.index(p)]==4:
			most=area[bucket]
			focus=p
	print("MOUNTAINS ",key," retired ",count," active ",kinds.size()-count," focus ",focus)
	if most>0:
		f.center=f.project(focus)
		for z in [1.1,3.6,11.]:
			f.scale_factor=z
			f.reframe()
			f.present(ui.frame,1.)
			if f.volume:
				for i:int in f.volume.districts.current:
					if kinds[i]==Props.ROCK: check(false,key+" rock in visible batch")
			var row:=f.landscape.pick(f.screen(focus))
			check(row<0 or kinds[row]!=Props.ROCK,key+" Alt inspection")
		if "--capture" in args:
			# Document the revealed hillside as well as its hidden state.
			f.fog.fill(Color.WHITE)
			f.fog_texture.update(f.fog)
			f.landscape.last_tick=-1
			f.present(ui.frame,1.)
			ui.cursor=f.screen(focus)
			ui.conditions.inspect=true
			ui.queue_redraw()
			for i in 240:
				await process_frame
				if i>8 and not f.levels.is_processing(): break
			if f.volume: f.volume.redraw()
			await RenderingServer.frame_post_draw
			var file:=key+("_3d" if f.volume else "_2d")+".png"
			check(root.get_texture().get_image().save_png(output+file)==OK,"save "+file)
	ui.queue_free()
	await process_frame
	await process_frame

func run():
	DirAccess.make_dir_recursive_absolute(output)
	if "--custom-test" in args:
		await inspect("generated",ProjectSettings.globalize_path("res://../work/pixels/generated"))
	await inspect("home","")
	await inspect("crossing",Main.crossing_folder())
	for i in Main.WINTER.size():
		await inspect(Main.WINTER[i][0],Main.winter_folder(i))
	print("MOUNTAINS ",total," legacy records, ",errors," failures")
	quit(int(errors>0))
