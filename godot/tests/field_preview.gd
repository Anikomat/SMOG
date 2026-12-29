extends SceneTree
# Repeatable in-engine view of the central approach. No scripted shot or
# visibility override, just one order to each side and normal resolution.
const Main=preload("res://view/main.gd")
const Session=Main.Session
const OUT="res://../work/field/"
var ui:Main

func _init():
	call_deferred("run")

func picture(name:String,at:Vector2,zoom:float):
	ui.field.scale_factor=zoom
	ui.field.center=ui.field.project(at)
	ui.field.reframe()
	ui.refresh()
	for i in 160:
		if not ui.field.levels.is_processing(): break
		await process_frame
	ui.queue_redraw()
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	var err:=img.save_png(ProjectSettings.globalize_path(OUT+name+".png"))
	if err!=OK: push_error("failed to capture")

func run():
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	var s:=Session.new()
	var b=s._battle
	b.pilot=[false,false]
	var center:Vector2=b.points[2]
	for team in 2:
		var g=b.groups[team]
		var side:=1-2*team
		var kit:=[3,0,1,0,2,6,8,0,2,7,0,1,5,4]
		g.size=kit.size()
		for i in kit.size():
			var id:=Main.Era.sku(kit[i],(i+1)%3)
			g.roster.append(id)
			var p:=center+Vector2(-side*(220+21*(i%3)),(i-6.5)*14.)
			b.spawn(g,id,p)
		var mark:=center+Vector2(-side*25.,0.)
		b.issue(g,b.ADVANCE,PackedVector2Array([mark+Vector2(0,-108),mark+Vector2(0,108)]))
	for i in 240:
		b.step()
		if i>110 and not b.weapons.shots.is_empty(): break
	ui.frame=s._snapshot(false)
	ui.live=true
	ui.interp=1.
	for shot in b.weapons.shots: ui.effects.add(shot,.04)
	await picture("front",center-Vector2(36.,0.),3.5)
	await picture("detail",b.groups[0].center,7.4)
	print("field capture tick ",b.time," positions ",ui.frame.pos.size()," LOD ",ui.field.levels.active.size())
	quit(int(ui.field.levels.active.is_empty()))
