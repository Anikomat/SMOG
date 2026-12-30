extends "res://tests/ground_detail.gd"
## Camera motion is rendered again for every frame. The three driving shots
## follow actual order execution. Other shots tour the ground at simulation
## speed with fog lifted. Nothing from this fixture enters the distribution.
const SHOT_LENGTH:=90
const CAMERA:=[
	["freight","road",Vector2(409,439.96),Vector2(496,450.63),16.5,24.,2],
	["freight","yard",Vector2(353,392),Vector2(362,396),19.,24.,-1],
	["freight","rail",Vector2(361,416),Vector2(369,418),23.,22.,-1],
	["plains","field",Vector2(908,828),Vector2(965,834),21.,24.,1],
	["crossing","shore",Vector2(329,355),Vector2(341,360),19.,23.,-1],
	["crossing","bridge",Vector2(389,399),Vector2(456,399),20.,18.,2],
	["freight","water",Vector2(577,466),Vector2(568,470),21.,24.,-1],
	["basin","rocks",Vector2(810,782),Vector2(823,779),18.,23.,-1],
	["west","clock",Vector2(480,228),Vector2(488,227),24.,17.,-1]
]
var stream:=0
var full:="--record" in args
var takes:=[]

func take(spec:Array):
	var key:String=spec[0]
	var name:String=spec[1]
	var from:Vector2=spec[2]
	var to:Vector2=spec[3]
	var start:float=spec[4]
	var finish:float=spec[5]
	var model:int=spec[6]
	current=""
	await open(key)
	var b=ui.session._battle
	var f:=ui.field
	var scale:float=f.map.world_scale
	var actor
	var direction:Vector2=from.direction_to(to)
	if model>=0:
		var group=b.groups[0]
		group.size+=1
		group.roster.append(model)
		group.center=from*scale
		actor=b.spawn(group,model,group.center)
		actor.face=direction.angle()
		actor.heading=actor.face
		actor.gun_yaw=actor.face
		b.issue(group,b.MOVE,PackedVector2Array([to*scale]))
		for i in 7: b.step()
	elif name=="yard":
		deploy(Vector2(359.5,394.5))
	elif name=="clock":
		deploy(Vector2(481.,229.))
	var begin:Vector2=actor.pos if actor!=null else Vector2.ZERO
	var min_zoom:=minf(start,finish)
	if name=="water":
		b.environment.climate.reset("squall")
		b.environment.climate.wet=.85
	var missed:=0
	var j0:=stream
	for j in SHOT_LENGTH:
		if j%6==0:
			if actor!=null: b.step()
			else:
				b.time+=1
				b.environment.step(b)
			ui.frame=ui.session._snapshot(true)
			ui.refresh(false)
		var marker:=j in [0,SHOT_LENGTH/2,SHOT_LENGTH-1]
		if not marker and not full:continue
		var t:=float(j)/(SHOT_LENGTH-1)
		var u:=.48*t+.52*smoothstep(0.,1.,t)
		ui.interp=(j%6+1.)/6.
		var target:=from.lerp(to,u)
		if actor!=null:
			target=actor.prev.lerp(actor.pos,ui.interp)/scale+direction*lerpf(.67,2.45,u)
		var height:=1.31 if name!="clock" else 2.95
		if j==0:
			aim(target,min_zoom,height)
			await settle()
		aim(target,lerpf(start,finish,smoothstep(0.,1.,t)),height)
		if f.levels.is_processing():
			missed+=1
			await settle()
		else:
			await process_frame
			await RenderingServer.frame_post_draw
		var pic:=photo()
		if marker: check(pic.save_png(path+name+str(j)+".png")==OK,"keyframe")
		if full:
			check(pic.save_jpg(path+"frames/%04d.jpg"%stream,.99)==OK,"frame")
			stream+=1
	var distance_driven:=0.
	if actor!=null:
		distance_driven=actor.pos.distance_to(begin)
		check(distance_driven>.2,"movement "+name)
	takes.append({"map":key,"name":name,"frame":j0,"distance":distance_driven,"extra_waits":missed})
	print("CAMERA ",name," frame ",stream," moved ",distance_driven," page waits ",missed)

func review():
	if not "--clean" in args:
		printerr("Run with --world3d --clean to control positions")
		quit(2)
		return
	path=ProjectSettings.globalize_path("res://../work/ground/local/reel/")
	DirAccess.make_dir_recursive_absolute(path+"frames")
	for spec in CAMERA: await take(spec)
	if full:
		check(stream==CAMERA.size()*SHOT_LENGTH,"full reel")
		if failures==0:
			var out:=FileAccess.open(path+"record.json",FileAccess.WRITE)
			out.store_string(JSON.stringify({"frames":stream,"fps":30,"shots":takes},"  "))
			out.close()
	print("REEL ",stream," frames checks ",checks," failures ",failures)
	quit(int(failures>0))
