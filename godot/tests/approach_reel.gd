extends SceneTree
# Capture actual snapshots with interpolated motion. The exercise only
# initializes two deployments. No overrides to vision, combat or movement.
const Main=preload("res://view/main.gd")
const Drill=preload("res://tests/fixtures/approach.gd")
const SUB:=6
var ui:Main
var out:=ProjectSettings.globalize_path("res://../work/approach/")
var record:=false
var stills:=[34,64,91,99,104,112,125,134,139,154,158,174,192]
var frames:=0

func _init():
	call_deferred("run")

func camera(t:float):
	var a:=smoothstep(44.,87.,t)
	var b:=smoothstep(115.,137.,t)
	var c:=smoothstep(147.,188.,t)
	var at:=Vector2(664,610).lerp(Vector2(686,580),a).lerp(Vector2(696,633),b).lerp(Vector2(727,611),c)
	var zoom:=lerpf(4.7,11.8,a)
	zoom=lerpf(zoom,13.4,b)
	zoom=lerpf(zoom,5.7,c)
	ui.field.center=ui.field.project(at)
	ui.field.scale_factor=zoom
	ui.field.reframe()
	ui.inspect_actions=(t>=88. and t<117.) or (t>=130. and t<159.)

func run():
	var args:=OS.get_cmdline_user_args()
	record="--record" in args
	var prior:bool="--prior" in args
	if prior: out+="prior/"
	DirAccess.make_dir_recursive_absolute(out+("frames" if record else ""))
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=Main.Session.new()
	var battle=sim._battle
	if prior: battle.tactics.approach.configure("base")
	Drill.setup(battle)
	ui.frame=sim._snapshot(false)
	ui.paused=false
	ui.live=true
	ui.message=""
	ui.cursor=Vector2(-50,-50)
	ui.refresh()
	camera(Drill.START)
	for j in 140:
		if not ui.field.levels.is_processing(): break
		await process_frame
	while battle.time<193:
		battle.step()
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		ui.effects.queue_shots(ui.frame,Main.Battle.DT*(1.-1./SUB))
		for j in SUB:
			ui.interp=float(j+1)/SUB
			var t:float=battle.time+ui.interp-1.
			var still:bool=j==SUB-1 and battle.time in stills
			if record or still:
				camera(t)
				ui.field.present(ui.frame,ui.interp)
				if battle.time==104 and not record:
					for i in ui.field.hover_count:
						var p:=ui.field.hover_points[i]
						if ui.frame.squads[ui.field.hover_ids[i]]==2 and p.x>45 and p.x<890:
							ui.cursor=p
							break
				else: ui.cursor=Vector2(-50,-50)
				ui.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var img:=root.get_texture().get_image()
				if record:
					if img.save_png(out+"frames/%04d.png"%frames)!=OK: push_error("capture")
					frames+=1
				if still:
					var name:="roster" if battle.time==104 and not record else "field%03d"%battle.time
					if img.save_png(out+name+".png")!=OK: push_error("still")
			ui.effects.advance(Main.Battle.DT/SUB)
	print("Capture ",frames," shots ",battle.weapons.fired," ",battle.tactics.approach.audit())
	quit(int(record and frames!=SUB*(193-Drill.START)))
