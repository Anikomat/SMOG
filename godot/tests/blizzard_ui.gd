extends "res://tests/ingame_ui.gd"
const Storm=preload("res://sim/blizzard.gd")
const Effect=preload("res://view/blizzard_effect.gd")

func publish():
	ui.frame=ui.session._snapshot(true)
	ui.field.present(ui.frame,1.)
	ui.queue_redraw()
	await frame()

func run():
	Main.map_folder=Main.Maps.folder("freight")
	ui=load("res://main.tscn").instantiate()
	ui.world_3d="--world2d" not in OS.get_cmdline_user_args()
	root.add_child(ui)
	current_scene=ui
	await frame()
	await frame()
	ui.set_process(false)
	var b=ui.session._battle
	b.pilot=[false,false]
	b.escalation.level=2
	var p:Vector2=b.points[2]
	var f=ui.field
	f.center=f.project(p)
	f.scale_factor=1.65
	f.reframe()
	await publish()
	await frame()
	var effect:Effect=ui.support.storms[0]
	var storm:Storm=b.support.blizzards[0]
	ui.session._apply(["blizzard",p])
	check(storm.due==b.time+Storm.WARNING,"authorize")
	await publish()
	check(not effect.patch,"no premature overlay")
	for t in range(b.time+1,storm.due+21):
		b.time=t
		b.support.step(b)
	await publish()
	await frame()
	var active:=root.get_texture().get_image()
	if capture: check(Capture.save(root,"blizzard","active"),"capture")
	# Compare the exact same tick, UI, warning ring and terrain. Only the
	# storm layer is hidden for the reference image.
	effect.patch.visible=false
	await frame()
	var before:=root.get_texture().get_image()
	effect.patch.visible=true
	var cold:=0
	var outside:=0
	var pixels:=Vector2(active.get_size())/Main.Hud.WINDOW
	for y in range(210,690,7):
		for x in range(180,1120,7):
			var dist:=p.distance_to(f.world(Vector2(x,y)))
			var pixel:=Vector2i(Vector2(x,y)*pixels)
			var prior:=before.get_pixelv(pixel)
			var current:=active.get_pixelv(pixel)
			if current.b-prior.b>.04:
				if dist<Storm.RADIUS*.8: cold+=1
				if dist>Storm.RADIUS*1.12: outside+=1
	check(cold>500 and outside==0,"local cool tint")
	var phase:float=effect.mat.get_shader_parameter("phase")
	var surface:=effect.patch.mesh
	var center:=(Effect.CELLS+1)*(Effect.CELLS/2)+Effect.CELLS/2
	var old:Vector2=surface.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][center]
	b.time+=5
	b.support.step(b)
	await publish()
	check(effect.mat.get_shader_parameter("phase")>phase and effect.patch.mesh==surface,"match time and mesh reuse")
	b.environment.nuclear_crater(b,p,60.,110.)
	b.environment.flush(b)
	await publish()
	var fresh:Vector2=effect.patch.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][center]
	check(effect.patch.mesh!=surface and fresh.y>old.y and fresh.distance_to(f.project(p))<.1,"follow new crater")
	b.time=storm.end
	b.support.step(b)
	await publish()
	check(not effect.patch.visible,"end")
	print("BLIZZARD UI ",checks," failures ",errors," cold ",cold," outside ",outside)
	quit(int(errors>0))
