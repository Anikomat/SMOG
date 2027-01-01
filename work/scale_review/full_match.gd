extends SceneTree
## Godot Movie Maker, 25 fps. Each 0.2 s of game time occupies one frame.
## Keep the normal player view, effects, fog and game audio. Camera keys
## affect presentation alone. No seeking, scenario edits or extra orders.
const Game=preload("res://view/main.gd")
var ui:Game
var shot:=0
# Ease between the overview, the arriving convoy, the goods yard and
# the river crossings. The mini-map, score and clock stay in view.
const FREIGHT:=[
	[0,500,500,.58], [90,500,500,.58],
	[270,245,560,2.2], [410,245,560,2.2],
	[690,438,574,1.52], [880,438,574,1.52],
	[1080,525,485,1.05], [1320,525,485,1.05],
	[1580,602,531,2.1], [1860,602,531,2.1],
	[2120,550,451,1.14], [2470,550,451,1.14],
	[2680,484,403,2.0], [2920,484,403,2.0],
	[3130,543,463,1.12], [3330,543,463,1.12],
	[3470,640,548,1.57], [3670,640,548,1.57],
	[3920,558,461,1.03], [4140,558,461,1.03],
	[4450,532,258,1.7], [4830,532,258,1.7],
	[5150,533,437,1.13], [5600,533,437,1.13],
	[5940,500,500,.58]]

func _init():
	call_deferred("record")

func camera(tick:int):
	var f:=ui.field
	if ui.session.data.map_id!="freight":
		if tick==0: f.fit_map()
		return
	if shot+1>=FREIGHT.size(): return
	var a:Array=FREIGHT[shot]
	var z:Array=FREIGHT[shot+1]
	if tick>=z[0]: shot+=1
	if tick>0 and a[1]==z[1] and a[2]==z[2] and a[3]==z[3]: return
	var alpha:=smoothstep(a[0],z[0],tick)
	f.scale_factor=exp(lerpf(log(a[3]),log(z[3]),alpha))
	f.focus_on(Vector2(a[1],a[2]).lerp(Vector2(z[1],z[2]),alpha))

func close():
	ui.free()
	quit()

func record():
	var preview:="--preview" in OS.get_cmdline_user_args()
	Game.profile_dir=OS.get_user_data_dir().path_join("film")
	DirAccess.make_dir_recursive_absolute(Game.profile_dir)
	ui=Game.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=ui.session
	sim.finish()
	var b:=sim._battle
	sim._apply(["pilot",true])
	ui.paused=false
	ui.live=true
	ui.speed=5
	ui.interp=1.
	ui.cursor=Vector2(-20,-20)
	ui.message=""
	ui.popup=""
	if not b.pilot[0] or not b.pilot[1] or not ui.field.volume or not b.map.native or b.time!=0:
		printerr("Invalid recording setup")
		quit(1)
		return
	print("START ",sim.data.map_id," tick ",b.time," ",b.points," pilots ",b.pilot," window ",root.size)
	ui.frame=sim._snapshot(false)
	camera(0)
	ui.refresh()
	for i in 50:
		await RenderingServer.frame_post_draw
	var ticks:=0
	while b.winner<0 and b.time<18000:
		b.step()
		ticks+=1
		ui.frame=sim._snapshot(true)
		if b.time!=ticks or ui.frame.tick!=ticks or not b.pilot[0] or not b.pilot[1]:
			printerr("Lost simulation step ",ticks)
			quit(1)
			return
		ui.effects.advance(Game.Battle.DT)
		ui.effects.queue_shots(ui.frame,0.)
		camera(ticks)
		ui.paused=b.winner>=0
		ui.refresh()
		ui.combat_audio.update(ui.field,ui.big_map,ui.effects.events,ui.frame)
		for n in b.support.nukes:
			if n.impact==b.time: print("IMPACT ",b.time," ",n.disabled," ",ui.field.screen(n.target))
		if ticks%125==0 or b.winner>=0:
			print("MATCH ",ticks," ",b.scores," units ",b.living.size()," sounds ",ui.combat_audio.played)
		await RenderingServer.frame_post_draw
		if preview and ticks==25:
			close()
			return
	if b.winner<0 or ui.frame.winner!=b.winner:
		printerr("No result")
		quit(1)
		return
	for i in 125:
		await RenderingServer.frame_post_draw
	print("FINAL ",b.time," winner ",b.winner," scores ",b.scores," sounds ",ui.combat_audio.played)
	close()
