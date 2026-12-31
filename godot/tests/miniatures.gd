extends SceneTree

# Render with --resolution 1440x900 --script tests/miniatures.gd -- --world2d --capture
# The test uses the game's normal snapshot, field, overlay and card code.
const Main=preload("res://view/main.gd")
const Field=Main.Field
const Geo=Field.Geo
const TestOrder:=[15,4,14,2,11,10,1,9,8,13,12,3,5,16,17,0,6,7]
var ui:Main
const Capture=preload("res://tests/capture.gd")
var errors:=0
var graphical:=false
var capture:=false

func _init():
	call_deferred("run")

func check(ok:bool,msg:String):
	if ok: return
	errors+=1
	printerr("FAIL ",msg)

func picture(name:String):
	if not graphical: return
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	if capture:
		check(Capture.save(root,"miniatures",name),name)

func wait_for_surface():
	for k in 200:
		if not ui.field.levels.is_processing(): return
		await process_frame

func deploy(session:Main.Session,id:int,point:Vector2,yaw:float,team:=0):
	var b:=session._battle
	var g:=b.groups[team]
	g.size+=1
	g.roster.append(id)
	g.org=1.
	var p:=ui.field.world(point)
	var u:=b.spawn(g,id,p)
	u.seen=999
	u.heading=yaw
	u.turn_from=yaw
	u.turn_before=yaw
	u.face=yaw
	u.gun_yaw=yaw
	u.gun_from=yaw
	u.gun_before=yaw
	if u.people.foot:
		var people:=u.people
		for j in people.alive:
			var at:=point+Vector2((j%3-1)*49+(-6 if j<3 else 6),-32 if j<3 else 29)
			people.pos[j]=ui.field.world(at)
			people.prev[j]=people.pos[j]
			people.before[j]=people.pos[j]
			people.facing[j]=yaw
			people.old_face[j]=yaw
			people.last_face[j]=yaw
	return u

func run():
	graphical=DisplayServer.get_name()!="headless"
	var args:=OS.get_cmdline_user_args()
	capture=Capture.enabled()
	var winter:="--winter" in args
	if winter: Main.map_folder=Main.winter_folder(0)
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var scene:=Main.Session.new(ui.session.data)
	var b:=scene._battle
	b.pilot=[false,false]
	b.time=10
	var field:=ui.field
	field.center=field.project(Vector2(137,375) if not winter else Vector2(344,391))
	field.scale_factor=14.
	field.reframe()
	await wait_for_surface()
	var units:={}
	for i in TestOrder.size():
		var at:=Vector2(115+i%6*202,226+(i/6)*202)
		var id:int=TestOrder[i]
		var u=deploy(scene,id,at,-3.*PI/16)
		units[id]=u
		if id==2: u.gun_yaw=-.96
		if id==7: u.people.guard[0]=22
	ui.frame=scene._snapshot(false)
	ui.live=true
	ui.cursor=Vector2(-20,-20)
	ui.refresh()
	check(ui.frame.pos.size()==29,"15 vehicles plus 14 individual soldiers")
	check(ui.frame.actions.size()==ui.frame.pos.size(),"pose count")
	check(field.visible_count==ui.frame.pos.size(),"all deployed")
	check(ui.skin.PORTRAITS.get_size()==Vector2(864,984) and ui.skin.CHIPS.get_size()==Vector2(360,552),"two dedicated card sheets")
	check(Field.foot_kit(0,0)==0 and Field.foot_kit(6,2)==1 and Field.foot_kit(7,1)==2 and Field.foot_kit(7,56)==3 and Field.foot_kit(0,3)==4,"weapon-to-sprite mapping")
	if graphical:
		for i in ui.frame.pos.size():
			var data:=field.mesh.get_instance_custom_data(i)
			var tr:=field.mesh.get_instance_transform_2d(i)
			var soldier:bool=ui.frame.members[i]!=-1
			var span:=Field.HUMAN_SPAN if soldier else Field.HULL_SPAN
			check(is_equal_approx(tr.x.x/span,14.*Field.METRE),"common metre")
			check(int(data.g)%36==ui.frame.sprites[i]/32,"row %d"%i)
			check(field.person_at(tr.origin)==i,"picking %d"%i)
		var hull:=field.mesh.get_instance_transform_2d(0).origin
		var nose:=Field.axis(units[15].heading)*Field.METRE*field.scale_factor
		check(field.person_at(hull+nose*4.3)==0,"forward cab hover")
		check(field.person_at(hull-nose*4.3)==0,"rear carriage hover")
		check(field.person_at(hull+nose*6.2)!=0,"exclude barrel and shadow")
		var tank:=field.mesh.get_instance_custom_data(3)
		check(int(tank.g)/36!=int(tank.r)%32,"traverse independent of hull")
	await picture("winter" if winter else "lineup")
	ui.act("tab",1)
	ui.cursor=ui.Hud.tile(1).get_center()
	await picture("winter_card" if winter else "card")
	ui.act("tab",0)
	ui.cursor=ui.Hud.tile(0).get_center()
	if not winter: await picture("infantry_card")
	if capture and not winter:
		ui.cursor=Vector2(-20,-20)
		for z in [2.4,4.,7.5]:
			field.scale_factor=z
			field.reframe()
			ui.refresh()
			await wait_for_surface()
			await picture("distance"+str(z))
		field.scale_factor=14.
		field.reframe()
	var u=units[0]
	u.people.active[4]=3
	u.people.last_shot[4]=b.time
	u.people.hit(b,u,100,u.people.pos[3],3)
	var smaller:=scene._snapshot(false)
	check(smaller.pos.size()==28 and smaller.equipment.count(3)==1,"casualty and weapon switch")
	u.people.replace_one(b,u)
	check(u.people.last_shot[3]<0 and scene._snapshot(false).pos.size()==29,"fresh replacement")
	var heavy=units[15]
	var carriage=units[14]
	var home:Vector2=carriage.pos
	for i in 4:
		carriage.prev=carriage.pos
		carriage.pos+=Vector2(.26,-.26)
		carriage.orient(b.time+i)
		check(carriage.carriage.z==i+1,"travel depression %d"%i)
	field.present(scene._snapshot(false),1.)
	if graphical:
		check(int(field.mesh.get_instance_custom_data(2).r)/128==6,"transport gun row")
	carriage.prev=carriage.pos
	for i in 4:
		carriage.orient(b.time+i+4)
		check(carriage.carriage.z==3-i,"tube elevation %d"%i)
	carriage.pos=home
	carriage.prev=home
	carriage.before=home
	heavy.aim_mount(b.time,PI*.8)
	check(absf(angle_difference(heavy.gun_yaw,heavy.heading))<=PI/16+.001,"carriage limits")
	var gun=units[2]
	var target=deploy(scene,2,Vector2(1150,750),PI,1)
	gun.orient(b.time)
	b.weapons.shoot(b,gun,target,0)
	check(b.weapons.shots.is_empty(),"no sideways shot before the turret is laid")
	var ready:=false
	for step in 64:
		b.time+=1
		gun.orient(b.time)
		if gun.track(b.time,target.id,0,target.pos,gun.model.weapons[0]):
			ready=true
			break
	check(ready,"turret reached target")
	b.weapons.shoot(b,gun,target,0)
	if b.weapons.shots.is_empty():
		check(false,"no shot after traverse")
		quit(1)
		return
	var event:Array=b.weapons.shots.back()
	check(gun.last_shot==b.time and event.size()==11 and event[9].x==gun.model.id and event[10]==8*gun.id,"source geometry")
	var fired:=scene._snapshot(true)
	field.present(fired,1.)
	if graphical:
		var shot:=field.mesh.get_instance_custom_data(3)
		check(int(shot.r)/32==8,"first recoil phase")
		check(int(shot.g)/36==Field.facing_col(gun.gun_yaw),"aimed at fire tick")
	for q in fired.shots: ui.effects.add(q,.18)
	ui.effects.advance(.1)
	check(ui.effects.events[0].age<0,"muzzle follows snapshot clock")
	ui.effects.advance(10.)
	check(ui.effects.events.is_empty(),"effects released")
	target.seen=0
	check(scene._snapshot(false).pos.size()==29,"hidden enemy has no sprite")
	# Only one moving rifleman is firing. Verify his low carry switches to
	# a shouldered step, the burst freezes each muzzle, then returns to rest.
	var person=units[0]
	var subject:int=15
	var people=person.people
	people.prev[0]=people.pos[0]-Vector2(.72,-.72)
	people.last_shot[0]=b.time
	people.facing[0]=-PI*.25
	var run_frame:=scene._snapshot(false)
	field.present(run_frame,1.)
	var key:=8*int(person.id)+1
	check(field.weapon_positions.has(key),"visible moving muzzle")
	if graphical:
		var running:=field.mesh.get_instance_custom_data(subject)
		check(int(running.r)/32 in range(16,28),"aimed stride")
		var start:Vector2=people.pos[0]
		var end:=start+Vector2(30,-30)
		ui.frame=run_frame
		ui.effects.add([start,end,"rifle",0,true,[3,.08,.25],0,false,0.,Vector4(0,0,0,-PI*.25),key])
		var volley=ui.effects.events.back()
		await picture("burst_start")
		check(volley.origins[0]==start,"first muzzle anchored")
		people.prev[0]=start
		people.pos[0]=start+Vector2(.73,-.73)
		var next:=scene._snapshot(false)
		ui.frame=next
		field.present(next,1.)
		ui.effects.advance(.085)
		await picture("burst_next")
		check(volley.origins[1]!=start and volley.origins[1]==people.pos[0] and volley.origins[0]==start,"moving burst anchors")
		ui.effects.advance(10.)
	print("MINIATURES errors ",errors," graphics ",graphical," visible ",field.visible_count)
	quit(int(errors>0))
