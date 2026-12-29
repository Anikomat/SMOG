extends SceneTree

# Four short replays on the shipped terrain. The test chooses opening
# positions and a camera. The regular simulation handles the entire pass.
const Main=preload("res://view/main.gd")
const B=Main.Battle
const C=B.Catalog
const Jet=B.Airspace.Jet
const FPS:=60
const CROP:=Rect2i(22,108,1216,684)
const START:=[15,17,11,0]
const STOP:=[57,51,31,16]
const HEAD:=["巡场侦察","近地支援","地空导弹","自行高炮"]
const NOTE:=["沿途开视野，飞离后恢复迷雾","一次通场，最多两轮攻击","雷达跟踪与拦截","短点射与低空拦射"]
var args:=OS.get_cmdline_user_args()
var dir:=ProjectSettings.globalize_path("res://../work/sortie/film/")
var capture:=false
var trace:=false
var sequence:=0
var failed:=false
var ui:Camera
var sim:Main.Session
var b:B
var subject:B.Squad

class Camera extends Main:
	var section:=0
	var hud:=false
	func _draw():
		if frame.is_empty(): return
		if hud:
			super._draw()
			return
		draw_fire()
		var p:=Vector2(CROP.position)+Vector2(18,18)
		box(Rect2(p,Vector2(252,57)),Color(INK,.92),CYAN)
		pixel_block(Rect2(p+Vector2.ONE,Vector2(4,55)),CYAN)
		label(p.x+15,p.y+23,"0%d"%[section+1],GOLD,18)
		label(p.x+51,p.y+23,HEAD[section],LIGHT,18)
		label(p.x+15,p.y+45,NOTE[section],CYAN,14)

func _init():
	call_deferred("run")

func unit(team:int,id:int,at:Vector2,yaw:=0.) -> B.Squad:
	var g=b.groups[team]
	g.size+=1
	g.roster.append(id)
	var u=b.spawn(g,id,at)
	u.heading=yaw
	u.turn_from=yaw
	u.turn_before=yaw
	u.face=yaw
	u.gun_yaw=yaw
	u.gun_from=yaw
	u.gun_before=yaw
	return u

func sortie(team:int,kind:int,mission:int,sector:=-1,era:=1):
	var id=b.air.buy(b,team,kind,true,era)
	if not b.air.assign(b,team,id,mission,sector): failed=true

func deploy(section:int):
	b=sim._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	for g in b.groups:
		g.replenish=false
		g.feed=false
		g.size=0
	match section:
		0:
			sortie(0,C.FIGHTER,C.CAP)
			for x in [740.,812.,884.,1020.,1120.]:
				unit(1,2,Vector2(x,983),PI)
				unit(1,1,Vector2(x+18,1028),PI)
				unit(1,0,Vector2(x+24,1050),PI)
		1:
			sortie(0,C.STRIKER,C.CAS,b.air.region(Vector2(755,750)),2)
			for x in [650.,830.,957.]:
				unit(1,2,Vector2(x,739),PI*.5)
				unit(1,1,Vector2(x+12.,762),PI*.5)
				unit(0,2,Vector2(x-8.,839),-PI*.5)
				unit(0,6,Vector2(x+23.,865),-PI*.5)
		2:
			sortie(1,C.FIGHTER,C.CAP)
			for x in [1190.,1295.]:
				unit(0,B.Eras.sku(C.SAM,2),Vector2(x,1007),0.)
		3:
			var line:=Vector2(.60,.8)
			subject=unit(1,C.HIND,Vector2(315,384),line.angle())
			subject.goals=PackedVector2Array([subject.pos+line*280.])
			subject.velocity=line*subject.model.speed
			for p in [Vector2(305,504),Vector2(329,520)]:
				unit(0,C.GUN,p,p.direction_to(subject.pos).angle())

func report(section:int):
	var detail:=[]
	if section==3:
		detail.append([Vector2i(subject.pos),roundi(subject.hp),subject.seen>=b.time])
	else:
		for p in b.air.flights[0].aircraft:
			detail.append([Vector2i(p.pos),Jet.STATUS[p.state],p.attacks(),p.seen>=b.time])
	var events:=[]
	for fall in b.air.falls:
		events.append([fall.start,fall.end,Vector2i(fall.pos),Vector2i(fall.dest)])
	var s:Dictionary=b.air.stats[0]
	print("TRACK ",section," t",b.time," ",detail," heat ",[s.air_shots,s.gun,s.sam,s.strikes,s.assist,s.kills]," wreck ",events," visible ",sim._snapshot(false).pos.size())

func camera(section:int,clock:float):
	var f:=ui.field
	var center:=Vector2.ZERO
	var zoom:=2.1
	var lift:=35.
	match section:
		0:
			center=Vector2(lerpf(650.,1400.,smoothstep(16.,48.,clock)),1000.)
			zoom=1.85-.45*smoothstep(40.,55.,clock)
			lift=76.
		1:
			center=Vector2(415.+(clock-19.)*21.2,749.)
			zoom=4.05-.86*smoothstep(42.,51.,clock)
			lift=42.
		2:
			var follow:=smoothstep(15.,26.,clock)
			center=Vector2(lerpf(1448.,1262.,follow),lerpf(1000.,1054.,follow))
			zoom=2.32+3.6*follow
			lift=lerpf(84.,27.,follow)
		3:
			center=Vector2(329,462)
			zoom=5.72
			lift=8.
	f.center=f.project(center)-Vector2(0,lift/zoom)
	f.scale_factor=zoom
	f.reframe()

func draw_sample(section:int,clock:float,save:bool):
	camera(section,clock)
	ui.field.present(ui.frame,ui.interp)
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var shot:=root.get_texture().get_image().get_region(CROP)
	if capture and shot.save_jpg(dir+"frames/%05d.jpg"%sequence,.992)!=OK: failed=true
	if save:
		if shot.save_png(dir+"%d_%02d.png"%[section,b.time])!=OK: failed=true

func film(section:int):
	if trace:
		sim=Main.Session.new()
	else:
		ui=Camera.new()
		ui.section=section
		root.add_child(ui)
		ui.set_process(false)
		ui.set_process_input(false)
		ui.session.finish()
		sim=ui.session
		ui.live=true
		ui.paused=false
		ui.cursor=Vector2(-20,-20)
		ui.message=""
		ui.air_mode=section<2
	deploy(section)
	if not trace:
		ui.interp=1.
		camera(section,START[section])
		ui.frame=sim._snapshot(false)
		ui.refresh()
		for k in 190:
			await process_frame
			if k>5 and not ui.field.levels.is_processing(): break
	var frames:=0
	var revealed:=false
	var lost:=false
	for i in STOP[section]:
		b.step()
		if trace:
			if i%3==0 or not b.air.falls.is_empty(): report(section)
			continue
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		if section==0:
			if ui.frame.pos.size()>0: revealed=true
			elif revealed: lost=true
		# Preserve the live player's terrain memory even during pre-roll.
		ui.field.reveal(ui.frame)
		if i<START[section]: continue
		var samples:=roundi((i+1-START[section])*FPS*B.DT/B.Pace.CLOCK)-frames
		var dt:=B.DT/samples
		ui.effects.queue_shots(ui.frame,B.DT-dt)
		for j in samples:
			ui.interp=(j+1.)/samples
			var save:bool=j==int(samples/2) and (i%4==0 or not b.air.falls.is_empty())
			if capture or save:
				await draw_sample(section,b.time-1.+ui.interp,save)
			ui.effects.advance(dt)
			frames+=1
			sequence+=1
		if not capture and b.time==[30,37,22,10][section]:
			ui.hud=true
			camera(section,b.time)
			ui.refresh()
			await process_frame
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(dir+"hud%d.png"%section)!=OK: failed=true
			ui.hud=false
	var s:Dictionary=b.air.stats[0]
	print("SORTIE clip ",section," frames ",frames," revealed ",revealed," obscured ",lost," strikes ",s.strikes," hits ",s.assist," gun ",s.gun," sam ",s.sam," kills ",s.kills)
	if not trace:
		if section==0 and (not revealed or not lost): failed=true
		if section==1 and (s.strikes<1 or s.assist<1): failed=true
		if section>=2 and s.kills<1: failed=true
		ui.queue_free()
		await process_frame
		await process_frame

func run():
	trace="--trace" in args
	capture="--record" in args
	if "--world2d" in args: dir=ProjectSettings.globalize_path("res://../work/sortie/legacy/")
	if not trace and (DisplayServer.get_name()=="headless" or root.size!=Vector2i(1440,900)):
		push_error("Run with --resolution 1440x900 or use -- --trace")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir+"frames/")
	for section in START.size():
		if "--only" in args and int(args[args.find("--only")+1])!=section: continue
		await film(section)
	print("SORTIE reel ",sequence," frames ",int(failed)," failures")
	quit(int(failed))