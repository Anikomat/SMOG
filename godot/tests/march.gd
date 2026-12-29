extends SceneTree
# Deterministic 25 Hz replay of a 5 Hz simulation. Check the same instant
# against either side of a snapshot handoff, including the animation phase.
const Session=preload("res://sim/session.gd")
const Field=preload("res://view/field.gd")
const Main=preload("res://view/main.gd")
func _init():
	call_deferred("run")

func run():
	var session := Session.new()
	var b := session._battle
	var field := Field.new()
	root.add_child(field)
	field.setup(b.map)
	b.pilot[1]=false
	var g := b.groups[0]
	var at := Vector2(85,390)
	var types := [2,0,1,6,3,0,5,8]
	g.size=types.size()
	for i in types.size():
		var start:=at+Vector2(-25-(i%2)*19,(i/2-1.5)*17)
		var u:=b.spawn(g,types[i],start)
		u.goals=PackedVector2Array([start+Vector2(150,0)])
	field.scale_factor=7.5
	field.center=b.map.project(at)
	field.reframe()
	for i in 160:
		if not field.levels.is_processing(): break
		await process_frame
	var gpu:=DisplayServer.get_name()!="headless"
	var capture := gpu and "--capture" in OS.get_cmdline_user_args()
	var path := ProjectSettings.globalize_path("res://../work/migration/march_frames")
	if capture: DirAccess.make_dir_recursive_absolute(path)
	var worst := 0.0
	var phases := {}
	var prev: Dictionary
	for j in 32:
		b.step()
		var frame := session._snapshot(true)
		if j>0:
			field.present(prev,1-Main.BUFFER_TICKS)
			var pos := field.mesh.get_instance_transform_2d(0).origin if gpu else field.hover_points[0]
			field.present(frame,-Main.BUFFER_TICKS)
			var next := field.mesh.get_instance_transform_2d(0).origin if gpu else field.hover_points[0]
			worst=maxf(worst,pos.distance_to(next))
		prev=frame
		for k in 5:
			field.present(frame,k*.2-Main.BUFFER_TICKS)
			# Dummy rendering servers cannot read MultiMesh back. Use the
			# same packed pose retained for picking; cross-check on GPU.
			var pose:=field.hover_poses[1]&1023
			if gpu and pose!=int(field.mesh.get_instance_custom_data(1).r):
				printerr("Pose differs from the submitted instance")
				quit(1)
				return
			phases[pose]=true
			if capture and j>=2:
				await RenderingServer.frame_post_draw
				var crop:=root.get_texture().get_image().get_region(Rect2i(230,225,800,450))
				crop.save_png(path+"/%03d.png"%((j-2)*5+k))
	print("handoff drift px ",worst," infantry poses ",phases.size()," near tiles ",field.levels.active.size())
	quit(int(worst>.001 or phases.size()<4 or field.levels.active.is_empty()))
