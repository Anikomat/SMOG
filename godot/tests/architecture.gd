extends SceneTree
# Matched cameras in real preset maps. Keep the player's files untouched.
const Main=preload("res://view/main.gd")
const Props=preload("res://sim/field_objects.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const VIEWS:={
	"plains":[["town",815,788,11.5],["cottages",1238,1235,14.],["hamlet",458,1039,11.],["market",820,782,22.],["apartment",379,501,19.]],
	"crossing":[["riverside",482,412,12.]],
	"basin":[["pass",336,701,11.],["halls",1289.73,126.89,15.]],
	"west":[["west",611,280,13.],["clock",497.26,227.39,22.]],
	"lake":[["lakeside",304,684,13.]],
	"freight":[["freight",689,317,5.55],["docks",708,313,9.65],["oil",126,351,5.4],["works",394,373,5.05],["office",378,541,11.],["scrap",356,389,24.],["bus",340,318,24.],["embankment",434,410,24.]],
}
var ui:Main
var errors:=0
var checks:=0
var folder:=""
var args:=OS.get_cmdline_user_args()

func _init():call_deferred("run")

func check(ok:bool,note:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",note)

func rest():
	for i in 180:
		await process_frame
		if i>7 and not ui.field.levels.is_processing(): break
	if ui.field.volume: ui.field.volume.redraw()
	ui.queue_redraw()
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw

func show(tag:String,focus:Vector2,scale:float):
	var f:=ui.field
	f.center=f.map.project(focus)-Vector2(0.,30./scale)
	f.scale_factor=scale
	f.reframe()
	ui.refresh()
	f.eyes.fill(Color.WHITE)
	f.landscape.aftermath.dirty=true
	f.fog.fill(Color.WHITE)
	f.fog_texture.update(f.fog)
	f.present(ui.frame,1.)
	await rest()
	if f.volume:
		var districts=f.volume.districts
		print(tag," ",districts.count," visible, ",districts.geometry.triangles," tris / ",districts.geometry.groups," batches, ",f.landscape.aftermath.wrecks," cars, ",f.landscape.aftermath.bodies," bodies")
	if "--capture" in args:
		check(root.get_texture().get_image().save_png(folder+tag+".png")==OK,tag+" captured")

func run():
	var part:="before" if "--baseline" in args else "after"
	var world:="2d" if "--world2d" in args else "3d"
	folder=ProjectSettings.globalize_path("res://../work/architecture/local/"+part+"/"+world+"/")
	DirAccess.make_dir_recursive_absolute(folder)
	for key in VIEWS:
		if "--compact" in args and key not in ["plains","freight"]: continue
		Main.map_folder=Main.Maps.folder(key)
		ui=Main.new()
		root.add_child(ui)
		ui.set_process_input(false)
		ui.set_process(false)
		ui.cursor=Vector2(-120,-120)
		ui.paused=true
		var f:=ui.field
		check((f.volume!=null)==(world=="3d"),"world "+world)
		await rest()
		for spec in VIEWS[key]:
			await show(spec[0],Vector2(spec[1],spec[2])*f.map.world_scale,spec[3])
		ui.queue_free()
		await process_frame
		await process_frame
	print("ARCHITECTURE checks ",checks," failures ",errors)
	quit(int(errors>0))
