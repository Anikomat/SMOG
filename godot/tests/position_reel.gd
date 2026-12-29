extends SceneTree
# Two identical encounters until one tick before a natural decision.
# No inputs are sent to the squads. Only the blue team's placement switch
# differs between runs. The camera, tags and shot counters are read-only.
const Main=preload("res://view/main.gd")
const B=Main.Battle
const Drill=preload("res://tests/fixtures/position.gd")
const FPS:=60
const COUNT:=17
const CROP:=Rect2i(246,234,768,432)

class Camera extends Main:
	var track:Battle.Squad
	var seat:=-1
	var feature:=false
	var desc:=""
	var slot:=0
	var rounds:=[]
	var ident:=""
	var tick0:=0

	func shot(b,u,_target,i:int,j:int,retained:float,chance:float,hit:bool):
		if u!=track or j!=seat or i!=slot: return
		rounds.append([b.time-tick0,snappedf(retained,.0001),snappedf(chance,.0001),hit])

	func _draw():
		if frame.is_empty() or not track: return
		draw_fire()
		var ink:Color=GOLD if feature else CYAN
		var p:=Vector2(CROP.position)
		var row:=-1
		for n in field.hover_count:
			var j:int=field.hover_ids[n]
			if frame.squads[j]!=track.id or frame.members[j]!=seat: continue
			row=j
			var at:Vector2=field.hover_pixel(n)
			var tag:=at+Vector2(0,roundf(field.scale_factor*(1.05 if seat>=0 else 2.9))+5)
			pixel_block(Rect2(tag-Vector2(6,2),Vector2(13,5)),INK)
			pixel_block(Rect2(tag-Vector2(5,1),Vector2(11,3)),ink)
			if frame.site_marks.has(j): Coordination.site_marker(self,at,frame.site_marks[j],j,[])
			break
		box(Rect2(p+Vector2(12,12),Vector2(177,26)),INK,ink)
		label(p.x+21,p.y+29,("选位开启" if feature else "选位关闭")+"    "+ident,ink)
		var speed_text:="离开视野"
		if row>=0:
			var state:=FireReadout.state(frame,row,FireReadout.disturbance(frame,row,track.model))
			var wait:=FireReadout.pending(frame,row)
			speed_text=state+"   "+wait if wait!="" else state
		box(Rect2(p+Vector2(12,394),Vector2(744,25)),INK)
		label(p.x+22,p.y+411,desc,LIGHT)
		label(p.x+157,p.y+411,speed_text,ink)
		var details:=str(track.model.weapons[slot].name)
		if not rounds.is_empty():
			var latest:Array=rounds[-1]
			details+="   开火精度保留 %d%%"%roundi(100.*latest[1])
		label(p.x+346,p.y+411,details,LIGHT)
		label(p.x+666,p.y+411,"开火 %d"%rounds.size(),ink)

var folder:=ProjectSettings.globalize_path("res://../work/positions/film/")
var record:=false
var failed:=false

func _init():
	call_deferred("run")

func take(index:int,up:bool):
	var preset:Dictionary=Drill.CASES[index]
	var ui:=Camera.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=ui.session
	sim.finish()
	var b:=sim._battle
	if b.time!=0 or not ui.field.volume or root.size!=Vector2i(1440,900):
		printerr("FAIL expected --world3d without an exercise")
		quit(1)
		return
	Drill.setup(b,preset.start-1,preset.origin)
	ui.tick0=b.time
	ui.track=Drill.actor(b,preset.unit)
	ui.feature=up
	ui.seat=0 if ui.track.people.foot else -1
	ui.slot=preset.slot
	ui.desc=preset.label
	ui.ident=ui.track.model.name
	ui.live=true
	ui.paused=false
	ui.cursor=Vector2(-60,-60)
	var prefix:=str(index)+("_on" if up else "_off")
	var out:=folder+prefix+"/"
	DirAccess.make_dir_recursive_absolute(out)
	var start:Vector2=ui.track.pos if ui.seat<0 else ui.track.people.pos[ui.seat]
	ui.field.scale_factor=[20.,20.,14.][index]
	ui.field.center=ui.field.project(start+[Vector2(7,0),Vector2(6,1),Vector2(12,0)][index])
	ui.field.reframe()
	b.tactics.positions.enabled[0]=up
	b.weapons.recorder=ui
	ui.frame=sim._snapshot(true)
	ui.interp=1.
	ui.refresh()
	for warm in 70:
		await process_frame
		if warm>=5 and not ui.field.levels.is_processing(): break
	var frames:=0
	var marks:=[]
	var trace:=[]
	for t in COUNT:
		b.step()
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		var n:=roundi(FPS*(t+1)*B.DT/B.Pace.CLOCK)-frames
		var step:=B.DT/n
		ui.effects.queue_shots(ui.frame,B.DT-step)
		var site:=ui.track.fire_site
		if site:
			marks.append([b.time,site.member,site.slot,site.stop,site.arrived])
			if not up or site.member!=ui.seat or site.slot!=ui.slot:
				printerr("FAIL film tracked mount mismatch ",index," ",site.member,"/",site.slot)
				failed=true
		var pos:Vector2=ui.track.pos if ui.seat<0 else ui.track.people.pos[ui.seat]
		trace.append([b.time,snappedf(pos.x,.01),snappedf(pos.y,.01),ui.track.hp])
		for j in n:
			ui.interp=float(j+1)/n
			var still:bool=frames in [0,32,75,105,166,225]
			if record or still:
				ui.field.present(ui.frame,ui.interp)
				ui.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var image:=root.get_texture().get_image().get_region(CROP)
				if still and image.save_png(folder+prefix+"_%03d.png"%frames)!=OK: failed=true
				if record and image.save_jpg(out+"%04d.jpg"%frames,.99)!=OK: failed=true
			ui.effects.advance(step)
			frames+=1
	var stats:=FileAccess.open(folder+prefix+".json",FileAccess.WRITE)
	stats.store_string(JSON.stringify({"index":index,"enabled":up,"start":[start.x,start.y],"samples":trace,"marks":marks,"shots":ui.rounds,"frames":frames}))
	stats.close()
	if up and marks.is_empty(): failed=true
	print("POSITION FILM ",prefix," ",frames," frames ",start," marks ",marks.size()," shots ",ui.rounds)
	b.weapons.recorder=null
	ui.queue_free()
	await process_frame

func run():
	record="--record" in OS.get_cmdline_user_args()
	for i in 3:
		if "--only-infantry" in OS.get_cmdline_user_args() and i!=1: continue
		for variant in [false,true]: await take(i,variant)
	if failed: printerr("FAIL recording")
	quit(int(failed))
