extends "res://tests/miniatures.gd"
# Use the same deployment fixture as the sprite test, but validate actual
# meshes, physical mount transforms and ground-contact shadows.
const Geometry=preload("res://view/volume/geometry.gd")

func active(prefix:String):
	var moving:Geometry=ui.field.volume.actors.moving
	for k:String in moving.batches:
		var batch:Geometry.Batch=moving.batches[k]
		if batch.count>0 and (k==prefix or k.begins_with(prefix+"_")): return batch
	return null

# Compare a turning gun in actual frame pixels. Its center does not move,
# so translation-only interpolation would leave the silhouette unchanged.
func turn_test(u,sim):
	var f:=ui.field
	var at:Vector2i=Vector2i(f.screen(u.pos))
	var initial:float=u.heading
	var first:float=u.gun_yaw
	for k in 2:
		u.turn_from=initial
		u.heading=initial if k==0 else initial+u.model.hull_step
		u.gun_from=first
		u.gun_yaw=first-u.model.ring_step if k==0 else first+u.model.hull_step
		ui.frame=sim._snapshot(false)
		f.frames.configure(f,true)
		ui.interp=.04
		f.present(ui.frame,ui.interp)
		await picture("turn_key"+str(k))
		var key:=root.get_texture().get_image()
		ui.interp=.52
		f.present(ui.frame,ui.interp)
		check(f.frames.intermediate,"turning key pair "+str(k))
		await picture("turn_fill"+str(k))
		var fill:=root.get_texture().get_image()
		f.frames.configure(f,false)
		f.present(ui.frame,ui.interp)
		await picture("turn_direct"+str(k))
		var reference:=root.get_texture().get_image()
		if root.size==Vector2i(1440,900):
			var original:=0
			var error:=0
			for y in range(at.y-60,at.y+22):
				for x in range(at.x-80,at.x+80):
					var c:=reference.get_pixel(x,y).get_luminance()
					if absf(key.get_pixel(x,y).get_luminance()-c)>.04: original+=1
					if absf(fill.get_pixel(x,y).get_luminance()-c)>.04: error+=1
			print("VOLUME turn ",k," changed ",original," mismatched ",error)
			check(original>30 and error<original*.35,"interpolated model matches ground truth "+str(k))
	u.turn_from=initial
	u.heading=initial
	u.gun_from=first
	u.gun_yaw=first

func motion_test(unit,sim):
	var f:=ui.field
	var v=f.volume
	var tank:int=3
	unit.gun_before=unit.gun_yaw
	unit.gun_from=unit.gun_yaw
	unit.prev=unit.pos-Vector2(1.6,-.49)
	unit.before=unit.prev-Vector2(1.2,-.3)
	ui.frame=sim._snapshot(false)
	var snap:Dictionary=ui.frame
	f.frames.configure(f,true)
	ui.interp=.14
	f.present(snap,ui.interp)
	await picture("moving_key")
	var a:=f.mesh.get_instance_transform_2d(tank).origin
	var key:=root.get_texture().get_image()
	ui.interp=.52
	f.present(snap,ui.interp)
	check(f.frames.intermediate and v.moving.get_shader_parameter("between"),"3D interpolation selected")
	check(f.person_at(f.hover_pixel(tank))==tank,"intermediate cursor")
	await picture("moving_fill")
	var fill:Image=root.get_texture().get_image()
	f.frames.configure(f,false)
	f.present(snap,ui.interp)
	check(not v.moving.get_shader_parameter("between"),"restore direct transforms")
	await picture("moving_direct")
	var direct:Image=root.get_texture().get_image()
	var end:=f.mesh.get_instance_transform_2d(tank).origin
	if root.size==Vector2i(1440,900):
		var moved:=0
		var error:=0
		for y in range(roundi(end.y)-55,roundi(end.y)+24):
			for x in range(roundi(end.x)-81,roundi(end.x)+81):
				var target:=direct.get_pixel(x,y).get_luminance()
				if absf(key.get_pixel(x,y).get_luminance()-target)>.06: moved+=1
				if absf(fill.get_pixel(x,y).get_luminance()-target)>.06: error+=1
		print("VOLUME motion ",a," -> ",end," changed ",moved," mismatched ",error)
		check(a.distance_to(end)>7. and moved>60 and error<moved*.40,"interpolated hull tracks the unit")
	f.frames.configure(f,true)
	ui.interp=-.98
	f.present(snap,ui.interp)
	check(not f.frames.intermediate,"interval boundary")
	await picture("history_key")
	ui.interp=-.62
	f.present(snap,ui.interp)
	check(f.frames.intermediate,"history pair")
	await picture("history_fill")
	f.present(sim._snapshot(false),-.35)
	check(not f.frames.intermediate,"reject a new snapshot")
	f.frames.configure(f,false)

func run():
	graphical=true
	capture="--capture" in OS.get_cmdline_user_args()
	out=ProjectSettings.globalize_path("res://../work/relief/models/")
	DirAccess.make_dir_recursive_absolute(out)
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var sim:=Main.Session.new(ui.session.data)
	var b:=sim._battle
	b.pilot=[false,false]
	b.time=10
	var f:=ui.field
	if not f.volume:
		push_error("Run with --world3d")
		quit(1)
		return
	f.center=f.project(Vector2(137,375))
	f.scale_factor=14.
	f.reframe()
	await wait_for_surface()
	var units:={}
	for i in TestOrder.size():
		var at:=Vector2(115+i%6*202,226+(i/6)*202)
		var id:int=TestOrder[i]
		var u=deploy(sim,id,at,-3.*PI/16)
		units[id]=u
		if id==2: u.gun_yaw=.67
		if id==7: u.people.guard[0]=22
	ui.frame=sim._snapshot(false)
	ui.live=true
	ui.interp=1.
	ui.cursor=Vector2(-30,-30)
	ui.refresh()
	await picture("roster")
	var v=f.volume
	check(f.batch==v.contact and f.batch.get_parent()==v.ink,"sole 2D unit batch belongs to the decal viewport")
	var people:=0
	var vehicles:=0
	for k:String in v.actors.moving.batches:
		var batch:Geometry.Batch=v.actors.moving.batches[k]
		if k.begins_with("man"): people+=batch.count
		if k.begins_with("body"): vehicles+=batch.count
		check(batch.table.mesh is ArrayMesh and batch.table.visible_instance_count==batch.count,"mesh "+k)
		for i in batch.count:
			var handle:=int(batch.table.get_instance_custom_data(i).a)
			check((handle<0)==k.begins_with("gun"),"hull/turret handle "+k)
			var slot:=absi(handle)-1
			check(slot>=0 and slot<f.visible_count,"actor index")
			if k.begins_with("gun"): continue
			var projected:Vector2=v.screen_of(batch.table.get_instance_transform(i).origin)
			var pos:Vector2=ui.frame.pos[slot]
			check(projected.distance_to(f.screen(pos))<1.1,"model anchor "+k)
			var anchor:=f.mesh.get_instance_transform_2d(slot).origin
			check(anchor.distance_to(projected)<1.1,"shadow centered on contact")
			check(is_zero_approx(f.mesh.get_instance_custom_data(slot).b),"no health data in decal")
	check(people==14 and vehicles==15 and f.visible_count==29,"all soldiers and vehicles present")
	var hull:Geometry.Batch=active("body2")
	var turret:Geometry.Batch=active("gun2")
	if hull and turret:
		var delta:float=hull.table.get_instance_transform(0).basis.x.angle_to(turret.table.get_instance_transform(0).basis.x)
		check(delta>1.1 and delta<1.4,"independent turret")
	else: check(false,"missing turret")
	var man=units[0]
	man.people.prev[0]=man.people.pos[0]-Vector2(.6,-.55)
	man.people.last_shot[0]=b.time
	f.present(sim._snapshot(false),1.)
	var walking:=false
	for j in range(16,28):
		if active("man0_"+str(j)): walking=true
	check(walking,"aimed gait")
	await turn_test(units[2],sim)
	await motion_test(units[2],sim)
	for i in range(4):
		units[2].travel=(i+.33)*Geo.AXLE_CYCLE[2]*.25*Field.METRE/1.41421356-units[2].id*.73
		f.present(sim._snapshot(false),1.)
		var id:="body2"+(("_"+str(i)) if i else "")
		check(v.actors.moving.batches.has(id) and v.actors.moving.batches[id].count==1,"tread phase "+id)
	var total:=0
	for key in Geometry.keys:
		var part:=Geometry.model(key)
		var bounds:=part.get_aabb()
		check(part.get_surface_count()==1 and bounds.position.is_finite() and bounds.size.is_finite() and bounds.get_volume()>0.,"valid mesh "+key)
		total+=int(Geometry.weights[key])
	print("VOLUME models ",Geometry.models.size()," validated ",total," triangles, ",people," foot ",vehicles," vehicles, failures ",errors)
	ui.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)
