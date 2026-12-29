extends SceneTree
# GPU evidence for the renderer and the tactical clocks. Each vignette sets
# its initial formation, then only Battle.step advances the scene.
const Main=preload("res://view/main.gd")
const B=Main.Battle
const C=B.Catalog
const CROP:=Rect2i(22,108,1216,684)
const FPS:=60
const TICKS:=[12,25,20,19,26]
const TITLE:=["山地  /  阵雨","协同机动","接敌展开","高炮拦射","全场制空"]
const DETAIL:=["SMOG","步兵与机械化","行进间射击","自行高炮  /  武装直升机","战斗机双机编队"]
const ORIGIN:=[Vector2(436,412),Vector2(137,375),Vector2(137,375),Vector2(319,462),Vector2(1000,1000)]
const ZOOM:=[10.,14.,14.,6.5,4.35]
var dir:=ProjectSettings.globalize_path("res://../work/pixels/film/")
var capture:=false
var failed:=false
var sequence:=0
var ui:Camera
var sim:Main.Session
var b:B
var args:=OS.get_cmdline_user_args()

class Camera extends Main:
	var section:=0
	func _draw():
		if frame.is_empty(): return
		draw_fire()
		var p:=Vector2(CROP.position)+Vector2(18,18)
		var wide:float=[188,168,168,168,168][section]
		box(Rect2(p,Vector2(wide,57)),INK,CYAN)
		pixel_block(Rect2(p+Vector2(1,1),Vector2(4,55)),CYAN)
		label(p.x+15,p.y+23,"0%d"%[section+1],GOLD,18)
		label(p.x+51,p.y+23,TITLE[section],LIGHT,18)
		label(p.x+15,p.y+45,DETAIL[section],CYAN,14)

func _init():
	call_deferred("run")

func camera(section:int,frac:float):
	var f:=ui.field
	var drift:Vector2=[Vector2(13,9),Vector2(5,-12),Vector2(2,-3),Vector2(38,38),Vector2(0,0)][section]
	f.center=f.project(ORIGIN[section]+drift*(frac-.5))
	f.scale_factor=ZOOM[section]
	if section==4 and not b.air.flights.is_empty():
		# Follow the leading formation and ease out over the merge point.
		var wing=b.air.flights[0].aircraft
		var lead:Vector2=wing[0].prev.lerp(wing[0].pos,ui.interp)
		var mate:Vector2=wing[1].prev.lerp(wing[1].pos,ui.interp)
		var mid:=lead.lerp(mate,.5)+Vector2(45,0)
		mid=mid.lerp(ORIGIN[section],smoothstep(.45,.70,frac))
		mid.y=lerpf(mid.y,lead.y,smoothstep(.68,.92,frac))
		f.center=Vector2(mid.x-mid.y,(mid.x+mid.y)*.5-32.)
	f.reframe()

func place(team:int,id:int,x:int,y:int,yaw:float):
	var f:=ui.field
	var g=b.groups[team]
	g.roster.append(id)
	g.size+=1
	g.org=1.
	var u:=b.spawn(g,id,f.world(Vector2(x,y)))
	u.face=yaw
	u.heading=yaw
	u.turn_from=yaw
	u.turn_before=yaw
	u.gun_yaw=yaw
	u.gun_from=yaw
	u.gun_before=yaw
	if u.people.foot:
		var p:=u.people
		for j in p.alive:
			p.offset[j]=Vector2((j%3-1)*4.7+(1 if j<3 else -1)*1.2,(-1. if j<3 else 1.)*3.65).rotated(yaw)
			p.pos[j]=p.spot(b.map,u,j)
			p.prev[j]=p.pos[j]
			p.before[j]=p.pos[j]
			p.facing[j]=yaw
			p.old_face[j]=yaw
			p.last_face[j]=yaw
	return u

func setup(section:int):
	ui=Camera.new()
	ui.section=section
	root.add_child(ui)
	ui.set_process_input(false)
	ui.set_process(false)
	ui.session.finish()
	sim=ui.session
	b=sim._battle
	ui.live=true
	ui.paused=false
	ui.cursor=Vector2(-30,-30)
	ui.message=""
	b.pilot=[false,false]
	b.air.auto_enabled=false
	for g in b.groups:
		g.replenish=false
		g.feed=false
	camera(section,0.)
	match section:
		0:
			b.environment.climate.reset("rain")
			b.environment.climate.wet=.67
			b.environment.start_hour=15.1
		1:
			var line:=Vector2(.56,-.83).normalized()
			for row in [[0,492,345],[0,728,478],[6,465,580],[1,360,440],[9,230,552],[2,306,299]]:
				var u=place(0,row[0],row[1],row[2],line.angle()+(.62 if row[0]==2 else 0.))
				u.goals=PackedVector2Array([u.pos+line*72.])
		2:
			for team in 2:
				var yaw:float=-.78+PI*team
				for row in [[0,287,331],[6,338,496],[1,280,627],[2,117,451]]:
					var u=place(team,row[0],row[1] if team==0 else 1260-row[1],row[2]+team*26,yaw)
					u.goals=PackedVector2Array([u.pos+Vector2.from_angle(yaw)*14.])
		3:
			var route:=Vector2(.60,.8)
			var rotor=place(1,C.HIND,1115,183,route.angle())
			rotor.goals=PackedVector2Array([rotor.pos+route*280.])
			rotor.velocity=route*rotor.model.speed
			rotor.seen=25
			for at in [Vector2i(213,570),Vector2i(309,700)]:
				var p:=ui.field.world(Vector2(at))
				place(0,C.GUN,at.x,at.y,p.direction_to(rotor.pos).angle())
		4:
			for t in 2:
				var id:=b.air.buy(b,t,C.FIGHTER)
				b.air.assign(b,t,id,C.CAP,-1)
			for i in 13: b.step()
	ui.frame=sim._snapshot(false)
	ui.interp=1.
	ui.refresh()
	for i in 180:
		await process_frame
		if i>6 and not ui.field.levels.is_processing(): break

func film(section:int):
	await setup(section)
	if not ui.field.volume:
		failed=true
		push_error("Expected --world3d")
		return
	var frames:=0
	var peak:=0
	var contacts:=0
	var air_frames:=0
	for tick in TICKS[section]:
		b.step()
		ui.frame=sim._snapshot(true)
		ui.refresh(false)
		var samples:=roundi(FPS*(tick+1)*B.DT/B.Pace.CLOCK)-frames
		var dt:=B.DT/samples
		ui.effects.queue_shots(ui.frame,B.DT-dt)
		# The capture camera sees the terrain. Contact filtering still belongs
		# to Battle and only detected actors can appear in its snapshot.
		ui.field.reveal(ui.frame)
		ui.field.fog.fill(Color.WHITE)
		ui.field.fog_texture.update(ui.field.fog)
		for j in samples:
			ui.interp=(j+1.)/samples
			if capture or (j==int(samples/2) and tick%4==1):
				camera(section,(tick+ui.interp)/TICKS[section])
				ui.field.present(ui.frame,ui.interp)
				ui.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var v=ui.field.volume
				peak=maxi(peak,ui.field.visible_count)
				contacts=maxi(contacts,v.particles.streaks.count)
				if v.actors.wings.instances>0: air_frames+=1
				var frame:=root.get_texture().get_image().get_region(CROP)
				if capture and frame.save_jpg(dir+"frames/%05d.jpg"%sequence,.993)!=OK: failed=true
				if j==int(samples/2) and tick%4==1:
					if frame.save_png(dir+"%d_%02d.png"%[section,tick])!=OK: failed=true
			ui.effects.advance(dt)
			frames+=1
			sequence+=1
	print("PIXEL clip ",section," frames ",frames," actors ",peak," volleys ",b.weapons.fired," bursts ",b.air.stats[0].gun," AAM ",b.air.stats[0].air_shots," streaks ",contacts," air frames ",air_frames)
	if section==1 and peak<9 or section==2 and b.weapons.fired<8 or section==3 and b.air.stats[0].gun<1 or section==4 and air_frames==0: failed=true
	ui.queue_free()
	await process_frame
	await process_frame

func run():
	capture="--record" in args
	if DisplayServer.get_name()=="headless" or root.size!=Vector2i(1440,900):
		push_error("Run on GPU at 1440x900")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(dir+"frames/")
	for section in TICKS.size():
		if "--only" in args and int(args[args.find("--only")+1])!=section: continue
		await film(section)
	print("PIXEL reel ",sequence," frames ",int(failed)," failures")
	quit(int(failed))
