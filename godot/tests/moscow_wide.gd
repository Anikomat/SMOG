extends SceneTree
## Spectator recording only. Neither the battle nor either AI receives the
## observer's positions, firing events or camera schedule. One step per frame.
## Run at --resolution 1440x900 --disable-vsync -s res://tests/moscow_wide.gd
## -- --world3d --map=moscow --sim-serial. Encode frames at 25 fps for 5x.
const Game=preload("res://view/main.gd")
const FIRST:=2680
const COUNT:=3000
const DIR:="res://../work/moscow-wide/"

class Observer extends Game:
	const SKY:=Color("4ee5ff")
	const FIRE:=Color("ff6754")
	const BACK:=Color("07161ef5")
	const PALE:=Color("e9f4f3")
	var face:=SystemFont.new()
	var trails:=[]
	var sector:="战场总览"
	var frame_shots:=0
	var on_screen:=0
	var sides:=[0,0]
	var ready_for_film:=false

	func caption(x:int,y:int,content:String,ink:Color=PALE,px:int=21):
		draw_string(face,Vector2(x,y),content,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

	func collect():
		var b:=session._battle
		while trails.size() and trails[0][0]<b.time-6: trails.pop_front()
		frame_shots=0
		for q in b.weapons.shots:
			trails.append([b.time,q[0],q[1],q[3]])
			frame_shots+=1

	func _draw():
		if not ready_for_film or frame.is_empty(): return
		var b:=session._battle
		support.update(self)
		draw_points()
		draw_fire()
		var area:=Rect2(0,135,1300,635)
		sides=[0,0]
		for u in b.living:
			if u.staging or u.embarked() or u.hp<=0: continue
			var p:=field.screen(u.pos)
			if not area.has_point(p): continue
			sides[u.team]+=1
			var ink:=SKY if u.team==0 else FIRE
			if u.team:
				draw_colored_polygon(PackedVector2Array([p+Vector2(0,-6),p+Vector2(-5,4),p+Vector2(5,4)]),BACK)
				draw_colored_polygon(PackedVector2Array([p+Vector2(0,-4),p+Vector2(-3,3),p+Vector2(3,3)]),ink)
			else:
				draw_rect(Rect2(p-Vector2(4,4),Vector2(8,8)),BACK)
				draw_rect(Rect2(p-Vector2(3,3),Vector2(6,6)),ink)
		on_screen=0
		for shot in trails:
			var age:=int(b.time)-int(shot[0])
			var a:=field.screen(shot[1])
			var d:=field.screen(shot[2])
			if not (area.has_point(a) or area.has_point(d)): continue
			if age==0: on_screen+=1
			var fade:=1.-age/7.
			var hue:=Color("fff4a6") if shot[3]==0 else Color("ff9a54")
			draw_line(a,d,Color("371900",fade*.52),3.,true)
			draw_line(a,d,Color(hue,fade*.95),1.65,true)
			if age<=2:
				draw_circle(a,4.-age,Color("fff4a9",fade))
				draw_circle(d,3.5+age,Color(hue,fade*.85),false,1.7,true)
		support.designator(self)
		draw_rect(Rect2(0,84,1300,53),BACK)
		draw_rect(Rect2(0,135,1300,2),Color("66858b"))
		caption(20,120,"SMOG",SKY,28)
		caption(132,119,"莫斯科   /   "+sector,PALE,22)
		caption(516,119,"蓝方  %03d"%b.scores[0],SKY,22)
		caption(682,119,"%03d  红方"%b.scores[1],FIRE,22)
		caption(966,119,"AI 托管    5×",Color("ffdc84"),22)
		caption(1200,119,"%02d:%02d"%[b.time/300,(b.time/5)%60],PALE,22)
		draw_rect(Rect2(0,770,1300,46),BACK)
		caption(19,801,"DEFCON   %d"%b.escalation.level,Color("ffb275"),21)
		caption(202,801,"在场单位   %d"%b.living.size(),PALE,20)
		caption(410,801,"本局开火   %d"%b.weapons.fired,PALE,20)
		caption(885,801,"■  蓝方",SKY,20)
		caption(1011,801,"▲  红方",FIRE,20)
		caption(1144,801,"全局观战",PALE,20)
		var note:=""
		var newest:=-1
		for n in b.support.nukes:
			if n.due<0: continue
			var who:="蓝方" if n.team==0 else "红方"
			if n.impact<0:
				note=who+"战术核打击     距落地 %.1f 秒"%((n.due-b.time)*.2)
				break
			if b.time-n.impact<89 and n.impact>newest:
				newest=n.impact
				note=who+"战术核打击已落地"
				if n.disabled!="": note+="    据点 "+n.disabled+" 失效"
		if note!="":
			draw_rect(Rect2(409,151,482,44),Color("42150df5"))
			draw_string(face,Vector2(409,182),note,HORIZONTAL_ALIGNMENT_CENTER,482,22,Color("ffdc9b"))

var ui:Observer
var folder:=ProjectSettings.globalize_path(DIR)
# Camera keys for the default Moscow seed, each with tick, focus, zoom and label.
const TRACK:=[
	[2680,2500,2500,0.302,"战场总览"],
	[2790,2500,2500,0.35,"战场总览"],
	[2890,1960,3020,0.48,"西侧战线"],
	[3020,1650,3480,0.69,"西侧战线"],
	[3200,1750,3460,0.63,"西侧战线"],
	[3300,2110,2930,0.37,"多线交火"],
	[3440,2460,2540,0.53,"中央广场"],
	[3580,2490,2400,0.59,"中央广场"],
	[3710,2480,2270,0.5,"中央战线"],
	[3785,2300,2870,0.43,"南部战线"],
	[3862,2120,3156,0.78,"D 点"],
	[3908,2120,3156,0.86,"D 点"],
	[3980,2100,3135,0.77,"D 点"],
	[4010,2280,2840,0.47,"中央战线"],
	[4055,2490,2350,0.72,"中央广场"],
	[4097,2480,2343,0.83,"中央广场"],
	[4170,2460,2320,0.73,"中央广场"],
	[4270,2440,1950,0.52,"北部战线"],
	[4340,2530,1770,0.6,"北部战线"],
	[4460,2260,1770,0.52,"北部战线"],
	[4600,2000,1580,0.56,"北部战线"],
	[4680,1630,1510,0.43,"西北战线"],
	[4738,1250,1485,0.71,"F 点"],
	[4784,1250,1485,0.86,"F 点"],
	[4806,1250,1485,0.83,"F 点"],
	[4807,3820,3450,0.61,"I 点"],
	[4847,3820,3450,0.8,"I 点"],
	[4924,3815,3450,0.68,"I 点"],
	[5020,2910,2520,0.32,"东侧战线"],
	[5130,2600,1900,0.51,"北部战线"],
	[5240,2450,1770,0.56,"北部战线"],
	[5400,2500,2140,0.39,"中央战线"],
	[5560,2500,2410,0.3,"战场总览"],
	[5679,2500,2500,0.19,"战场总览"],
]
func _init():
	call_deferred("run")

func camera(t:int):
	var key:Array=TRACK[0]
	var next:Array=key
	for row in TRACK:
		if row[0]>t:
			next=row
			break
		key=row
		next=row
	var f:=0. if key==next else smoothstep(float(key[0]),float(next[0]),float(t))
	var pt:=Vector2(key[1],key[2]).lerp(Vector2(next[1],next[2]),f)
	ui.sector=key[4]
	ui.field.scale_factor=lerpf(key[3],next[3],f)
	ui.field.center=ui.field.project(pt)
	ui.field.reframe()

func run():
	DirAccess.make_dir_recursive_absolute(folder+"frames")
	Game.map_folder=Game.Maps.folder("moscow")
	ui=Observer.new()
	ui.face.font_names=PackedStringArray(["Microsoft YaHei","SimHei"])
	ui.face.font_weight=650
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	ui.session.finish()
	var sim:=ui.session
	var b:=sim._battle
	sim._apply(["pilot",true])
	ui.paused=false
	ui.live=true
	ui.speed=5
	ui.interp=1.
	ui.cursor=Vector2(-20,-20)
	ui.message=""
	ui.popup=""
	ui.selected=[]
	if not b.pilot[0] or not b.pilot[1] or b.map.extent!=5000 or not ui.field.volume:
		quit(1)
		return
	while b.time<FIRST-1 and b.winner<0:
		b.step()
		if b.time%200==0: print("Seek ",b.time)
		if b.time%50==0: await process_frame
	ui.frame=sim._snapshot(false)
	camera(FIRST)
	ui.ready_for_film=true
	ui.refresh()
	for i in 20:
		await process_frame
		await RenderingServer.frame_post_draw
	var data:=FileAccess.open(folder+"metrics.csv",FileAccess.WRITE)
	data.store_line("tick,living,shots,visible,blue,red,defcon")
	for i in COUNT:
		if b.winner>=0: break
		b.step()
		ui.frame=sim._snapshot(true)
		ui.effects.advance(Game.Battle.DT)
		ui.effects.queue_shots(ui.frame,0.)
		ui.collect()
		camera(b.time)
		ui.refresh()
		await process_frame
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		img=img.get_region(Rect2i(0,84,1300,732))
		if img.save_jpg(folder+"frames/%04d.jpg"%i,.93)!=OK:
			quit(1)
			return
		data.store_line("%d,%d,%d,%d,%d,%d,%d"%[b.time,b.living.size(),ui.frame_shots,ui.on_screen,ui.sides[0],ui.sides[1],b.escalation.level])
		for n in b.support.nukes:
			if n.impact==b.time or n.due==b.time+40: print("NUKE ",n.team," tick ",b.time," frame ",i," at ",n.target," disabled ",n.disabled)
		if i%50==0 or i==COUNT-1:
			data.flush()
			print("Wide ",i," tick ",b.time," live ",b.living.size()," fired ",b.weapons.fired," DEFCON ",b.escalation.level," sides ",ui.sides)
	quit()
