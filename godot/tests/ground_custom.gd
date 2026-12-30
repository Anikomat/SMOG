extends "res://tests/ground_detail.gd"
## Load the same custom battle with and without the optional alignment data.
## The 3D check also accepts actual maps written by the two Windows builds.
const LOCAL:="res://../work/ground/local/"
const PLAYER:="res://../work/delivery/qa-full/profile/Roaming/Godot/app_userdata/SMOG/"
var plain:Image
var enhanced:Image

func old_copy(source:String) -> String:
	# Use an isolated profile and never rewrite the source map.
	var dest:=ProjectSettings.globalize_path("user://legacy-ground")
	for sub in ["","/lod","/lod/surface3d"]:
		if not DirAccess.dir_exists_absolute(source+sub): continue
		if DirAccess.make_dir_recursive_absolute(dest+sub)!=OK: return ""
		for file in DirAccess.get_files_at(source+sub):
			var part:String=sub+"/"+file
			if part=="/lod/levels.json": continue
			if DirAccess.copy_absolute(source+part,dest+part)!=OK: return ""
	var data:=Main.Maps.read_json(source+"/lod/levels.json")
	if not data.erase("ground"): return ""
	var out:=FileAccess.open(dest+"/lod/levels.json",FileAccess.WRITE)
	if not out: return ""
	out.store_string(JSON.stringify(data))
	out.close()
	return dest

func load_fixture(folder:String,aligned:bool):
	if ui:
		ui.queue_free()
		await process_frame
		await process_frame
	Main.map_folder=folder
	ui=Lens.new()
	ui.world_3d=not classic
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.live=true
	ui.paused=true
	ui.cursor=Vector2(-300,-300)
	ui.selected.clear()
	var b=ui.session._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.time=7
	b.environment.time=7
	ui.frame=ui.session._snapshot(true)
	ui.refresh(false)
	ui.interp=1.
	await process_frame
	var f:=ui.field
	var art=f.ground_art
	check(Main.map_folder==folder and ui.session.data.seed==74219,"requested custom folder")
	check(f.map.source_extent==800 and f.extent==1000,"10 km")
	check((f.volume==null)==classic,"renderer")
	check(f.land.get_shader_parameter("grain_ready")==true,"generic textures available")
	check(f.land.get_shader_parameter("cover_ready")==aligned,"cover mode")
	if aligned:
		check(art.spans==150 and art.plots==1564 and art.clipped==0,"expected routes and crops")
		check(art.lookup!=null and art.cover!=null,"loaded local alignment")
	else:
		check(art.side==0 and art.spans==0 and art.plots==0,"no stale vectors")
		check(art.lookup==null and art.cover==null,"no stale textures")
	aim(Vector2(382.,399.),20.,1.)
	await settle()
	check((not f.levels.active.is_empty()) if classic else (not f.levels.live.is_empty()),"loaded terrain pages")
	var rich:=photo()
	var label:="generated" if aligned else "legacy"
	if capture: save(label)
	enable(false)
	await settle()
	var base:=photo()
	var effect:=distance(rich,base)
	print("CUSTOM ",label," sample change ",effect)
	check(effect>.5,"grain visible in "+label)
	if aligned:
		plain=base
		enhanced=rich
	else:
		var delta:=distance(base,plain)
		print("CUSTOM baseline difference ",delta," alignment difference ",distance(rich,enhanced))
		check(delta<.1,"same underlying terrain")
		check(distance(rich,enhanced)>.5,"road aligns only with current data")

func review():
	var source:=ProjectSettings.globalize_path(LOCAL+"generated").simplify_path()
	var legacy:=""
	path=ProjectSettings.globalize_path(LOCAL+("compat-2d/" if classic else "compat-3d/"))
	if capture: DirAccess.make_dir_recursive_absolute(path)
	if "--portable" in args and not classic:
		source=""
		for slot in Main.Maps.SLOTS:
			var dir:=ProjectSettings.globalize_path(PLAYER+slot).simplify_path()
			var meta:=Main.Maps.read_json(dir+"/lod/levels.json")
			if meta.is_empty(): continue
			if meta.has("ground"): source=dir
			else: legacy=dir
	else:
		legacy=old_copy(source)
	if source.is_empty() or legacy.is_empty():
		printerr("Missing current/legacy pair for custom ground test. See docs/30.")
		quit(2)
		return
	await load_fixture(source,true)
	await load_fixture(legacy,false)
	print("GROUND CUSTOM checks ",checks," failures ",failures)
	quit(int(failures>0))
