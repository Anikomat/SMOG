extends SceneTree

# Controlled effects playback with actual model trace timings and staged contact
# locations. Captures use the game renderer without post-processing.
const Main=preload("res://view/main.gd")
var ui: Main
var weapons := {}
var targets := []
var out := ProjectSettings.globalize_path("res://../work/migration/")

func _init():
	call_deferred("run")

func run():
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	var s := Main.Session.new()
	var b := s._battle
	for model in b.data.units:
		for w in model.weapons: weapons[w.kind]=w.trace
	var field := ui.field
	field.center=field.project(Vector2(116,395))
	field.scale_factor=6.5
	field.reframe()
	var formations := [[2,1,0,1,2],[10,9,3,0,12],[3,0,3,0,3]]
	for j in 3:
		var g := b.groups[j] if j<2 else b.create(0,"测试",1)
		g.size=6
		g.org=.67+.11*j
		for i in 5:
			var at := Vector2(270+65*(i%2),230+i*92) if j!=1 else Vector2(965-79*(i%2),245+i*91)
			if j==2: at+=Vector2(35,15)
			var u := b.spawn(g,formations[j][i],field.world(at))
			u.seen=100
			u.hp*=.29+.17*i
			u.heading=g.team*PI-.59
			u.turn_from=u.heading
			targets.append(u.pos)
	b.time=10
	ui.frame=s._snapshot(false)
	ui.live=true
	ui.refresh()
	for i in 120:
		if not field.levels.is_processing(): break
		await process_frame
	var capture := "--capture" in OS.get_cmdline_user_args()
	if capture: DirAccess.make_dir_recursive_absolute(out+"fx_frames")
	var offsets := {}
	var shots := [[0,4,9,"shell"],[0,2,7,"rifle"],[5,7,0,"missile"],[8,6,1,"mg"],[11,0,5,"cannon"],[16,8,3,"hmg"],[19,1,6,"auto"],[23,5,3,"light"],[26,3,9,"rocket"],[33,6,0,"rifle"],[36,4,7,"cannon"],[39,2,8,"mg"],[51,1,6,"auto"],[58,9,4,"hmg"]]
	for k in 192:
		ui.effects.advance(.02)
		for shot in shots:
			if shot[0]*2!=k: continue
			var kind: String=shot[3]
			var key: String=str(shot[1])+kind
			var start: int=offsets.get(key,0)
			ui.effects.add([targets[shot[1]],targets[shot[2]],kind,int(shot[1]>=5),true,weapons[kind],start,shot[2]!=7])
			offsets[key]=start+int(weapons[kind][0])
		ui.queue_redraw()
		await RenderingServer.frame_post_draw
		if k in [30,46,64,96]: root.get_texture().get_image().save_png(out+"salvo%d.png"%(k/2))
		if capture:
			var crop := root.get_texture().get_image().get_region(Rect2i(180,140,900,520))
			crop.save_png(out+"fx_frames/%03d.png"%k)
	ui.effects.advance(10.)
	print("weapon kinds ",weapons.size()," effects left ",ui.effects.events.size())
	quit(int(not ui.effects.events.is_empty() or weapons.size()!=9))
