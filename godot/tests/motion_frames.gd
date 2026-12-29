extends SceneTree
# Read the actual silhouette of a translating vehicle and compare a
# generated frame with the ordinary CPU-projected view at the same instant.
const Session=preload("res://sim/session.gd")
const Field=preload("res://view/field.gd")
var field:Field
var failures:=0
var checks:=0
var frame:Dictionary
var maximum:=0.
var poses:=0

func _init(): call_deferred("run")

func check(ok:bool,tag:String):
	checks+=1
	if not ok:
		failures+=1
		push_error(tag)

func compare_motion(key:Image,mid:Image,reference:Image,center:Vector2):
	# Match real hull edges. Sampling changed pixels prevents the static
	# background dominating the fit when the tank is small in the frame.
	var pixels:=PackedVector2Array()
	var x0:=roundi(center.x)
	var y0:=roundi(center.y)
	for y in range(y0-37,y0+35):
		for x in range(x0-58,x0+58):
			if absf(key.get_pixel(x,y).get_luminance()-reference.get_pixel(x,y).get_luminance())>.073:
				pixels.append(Vector2(x,y))
	check(pixels.size()>60,"moving vehicle changed the captured image")
	if pixels.is_empty(): return
	var best:=INF
	var shift:=Vector2i.ZERO
	var old_error:=0.
	for v in pixels:
		old_error+=absf(key.get_pixelv(v).get_luminance()-reference.get_pixelv(v).get_luminance())
	for dy in range(-2,3):
		for dx in range(-2,3):
			var distance:=0.
			var offset:=Vector2(dx,dy)
			for v in pixels:
				distance+=absf(mid.get_pixelv(v+offset).get_luminance()-reference.get_pixelv(v).get_luminance())
			if distance<best:
				best=distance
				shift=Vector2i(dx,dy)
	maximum=maxf(maximum,shift.length())
	poses+=1
	check(shift.length()<=1.45,"GPU hull reprojection "+str(shift))
	check(best<old_error*.50,"interpolated hull closer to reference than key %.2f / %.2f"%[best,old_error])

func draw_phase(alpha:float):
	await process_frame
	field.present(frame,alpha)
	await RenderingServer.frame_post_draw

func sample(mode:int,start:float,end:float,offset:Vector2):
	field.scaler.set_mode(mode)
	field.reframe()
	await draw_phase(start)
	check(not field.frames.intermediate,"first key")
	var a:=root.get_texture().get_image()
	field.center+=offset
	field.reframe()
	await draw_phase(end)
	var mid:=root.get_texture().get_image()
	check(field.frames.intermediate,"generated")
	var start_pos:Vector2=frame.prev[0] if end>=0. else Vector2(frame.history[0].x,frame.history[0].y)
	var stop_pos:Vector2=frame.pos[0] if end>=0. else frame.prev[0]
	var t:=end if end>=0. else end+1.
	var tick:int=frame.tick-int(end<0.)
	if frame.starts.get(0,-100)==tick:
		var delay:=Field.Rhythm.delay(frame.squads[0]*8,tick)
		t=maxf(0.,t-delay)/(1.-delay)
	var pos:=start_pos.lerp(stop_pos,t)
	var weapon:=field.weapon_origin(8*frame.squads[0],Vector2.INF)
	check(weapon.is_equal_approx(pos),"weapon origin")
	var hover:=field.hover_pixel(0)
	check(field.person_at(hover)==0,"hit test")
	await draw_phase(end)
	var exact:=root.get_texture().get_image()
	check(not field.frames.intermediate,"reference")
	check(hover.distance_to(field.hover_pixel(0))<.33,"hover position")
	compare_motion(a,mid,exact,hover)

func run():
	var session:=Session.new()
	var b=session._battle
	var u=b.spawn(b.groups[0],2,Vector2(754,637))
	b.time=12
	u.pos=Vector2(754,637)
	u.prev=Vector2(748,641)
	u.before=Vector2(741,642)
	frame=session._snapshot(true)
	field=Field.new()
	root.add_child(field)
	field.setup(session.terrain,"",session.scenery)
	field.scale_factor=10.
	field.center=field.project(u.prev)
	field.reframe()
	field.frames.configure(field,true)
	for i in 120:
		await process_frame
		if i>4 and not field.levels.is_processing(): break
	for m in field.scaler.NAMES.size():
		await sample(m,.16,.50,Vector2(.33,.25))
		await sample(m,-.69,-.27,Vector2(-.33,-.25))
	# Cross the visual start during a generated frame. Both copies of the
	# interval must be identical, whether it is current or in history.
	u.motion_start=b.time
	frame=session._snapshot(true)
	await sample(0,0.,.49,Vector2.ZERO)
	var last:=field.hover_pixel(0)
	u.before=u.prev
	u.prev=u.pos
	u.pos+=Vector2(3,-1)
	b.time+=1
	u.orient(b.time)
	frame=session._snapshot(true)
	await sample(0,-1.,-.51,Vector2.ZERO)
	check(last.distance_to(field.hover_pixel(0))<.01,"first step survives snapshot handoff")
	await draw_phase(.05)
	check(not field.frames.intermediate,"interval cut")
	field.center+=Vector2(25.,0.)
	field.reframe()
	await draw_phase(.25)
	check(not field.frames.intermediate,"camera cut")
	field.scale_factor=8.
	field.reframe()
	await draw_phase(.35)
	check(not field.frames.intermediate,"zoom cut")
	u.hp=0
	b.recover()
	frame=session._snapshot(true)
	await draw_phase(.5)
	check(not field.frames.intermediate and field.visible_count==0,"do not revive casualties")
	print("MOTION checks ",checks," failures ",failures," visible midpoints ",poses," max error px ",maximum)
	quit(1 if failures else 0)
