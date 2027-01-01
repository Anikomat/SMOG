extends "res://tests/miniatures.gd"
## Project all 3 eras through the running battle, including mixed-generation
## subparts, pitch/recoil, passenger visibility and overview simplification.
const West=preload("res://view/volume/expedition.gd")
const Geometry=preload("res://view/volume/geometry.gd")
const Era=Main.Battle.Eras
const Car=Main.Battle.SquadCar
const OUT:="res://../outputs/SMOG-NATO/"
const ORDER:=[2,11,10,13,1,9,12,3,8,4,14,15,19,20,5,16,17,0,6,7]
var checks:=0
var near:=0
var far:=0

func verify(ok:bool,label:String):
	checks+=1
	check(ok,label)

func count(g:Geometry,k:String) -> int:
	return g.batches[k].count if g.batches.has(k) else 0

func save_frame(tag:String):
	ui.queue_redraw()
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	if "--shots" in OS.get_cmdline_user_args():
		var path:=ProjectSettings.globalize_path(OUT)
		DirAccess.make_dir_recursive_absolute(path)
		verify(root.get_texture().get_image().save_png(path.path_join(tag+".png"))==OK,tag)

func validate_gear():
	for era in 3:
		for id in West.HULLS:
			var key:="west%d_%d"%[id,era]
			var model:=Geometry.model(key)
			var arrays:=model.surface_get_arrays(0)
			var uv:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
			var speed:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV2]
			var paint:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
			var positions:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var hubs:={}
			var valid:bool=uv.size()==positions.size() and speed.size()==uv.size()
			var sample:=0
			for i in uv.size():
				var active:=roundi(paint[i].a*255.)>=88
				if active!=(speed[i].x>0.): valid=false
				if not active: continue
				var r:=1./speed[i].x
				var p:=Vector2(positions[i].x,positions[i].y)-uv[i]
				if p.length()>r*1.135 or not uv[i].is_finite(): valid=false
				if sample%97==0:
					var rotated:=p.rotated(-.615*speed[i].x)
					if rotated.rotated(.615*speed[i].x).distance_to(p)>.00001: valid=false
				hubs[uv[i]]=true
				sample+=1
			verify(valid and hubs.size()>=2,"axis and reverse "+key)
			var small:=Geometry.model("small_"+key)
			verify(model.get_aabb().size.x/small.get_aabb().size.x<1.19 and model.get_aabb().size.z/small.get_aabb().size.z<1.29,"far silhouette "+key)
			verify(Geometry.weights["small_"+key]<Geometry.weights[key]*.14,"overview triangle budget "+key)
			if id in West.TRUCKS: continue
			var m:=West.deployed_tip(id,era)
			verify(m.is_finite() and m.x>0 and m.y>0 and m.x<10,"muzzle "+key)
			var p:=West.pivot(id,era)
			verify(p.y>=1.2 and p.y<2.5 and absf(p.z)<.8,"ring "+key)
			if West.artillery(id,era): verify(m.y>West.tip(id,era).y+.4,"elevation "+key)
			if id>=19: continue
			var muzzle:Vector2=ui.field.shot_offset(Vector4(id,0,-PI*.25,-PI*.25),"auto",Era.sku(id,era,true))
			var metres:float=ui.field.METRE*ui.field.scale_factor
			var expected:=Vector2(p.x+m.x,(p.z+m.z)*.5-(p.y+m.y)*.8660254)*metres
			verify(expected.distance_to(muzzle)<.01,"muzzle projection "+key)
	for id in [18,21,22,23,24]:
		var seen:={}
		for era in 3:
			var a:=Geometry.model("wing%d_%d"%[id,era]).surface_get_arrays(0)
			var colors:PackedColorArray=a[Mesh.ARRAY_COLOR]
			var flags:={}
			for c in colors: flags[roundi(c.a*255.)/8]=true
			verify((flags.has(2) and flags.has(3))==(id==18),"rotor bands "+str([id,era]))
			seen[hash(a[Mesh.ARRAY_VERTEX])]=true
		verify(seen.size()==3,"air variants "+str(id))

func trial(era:int):
	var scene:=Main.Session.new(ui.session.data)
	var b:=scene._battle
	b.pilot=[false,false]
	b.time=33
	var f:=ui.field
	f.frames.configure(f,false)
	f.scale_factor=18.
	f.reframe()
	var units:={}
	for i in ORDER.size():
		var id:int=ORDER[i]
		var at:=Vector2(248+i%5*202,161+i/5*155)
		var u=deploy(scene,Era.sku(id,era,true),at,-.489)
		units[id]=u
		if id==2: u.gun_yaw=-.339
		if u.people.foot:
			var car=u.car
			car.pos=f.world(at+Vector2(-82,3))
			car.prev=car.pos
			car.before=car.pos
			car.yaw=-.272
			for j in u.people.alive:
				u.people.pos[j]=f.world(at+Vector2((j%3)*34-14,(-25 if j<3 else 25)))
				u.people.prev[j]=u.people.pos[j]
				u.people.before[j]=u.people.pos[j]
	ui.frame=scene._snapshot(false)
	ui.live=true
	ui.nato_market=true
	ui.page=1
	ui.selected.clear()
	ui.interp=1.
	ui.cursor=Vector2(-30,-30)
	ui.refresh()
	await save_frame("column_%d"%era)
	var actors=f.volume.actors
	var stream:Geometry=actors.moving
	for id in West.HULLS:
		verify(count(stream,"west%d_%d"%[id,era])==1,"indexed hull "+str([id,era]))
		if id in West.TRUCKS: continue
		var key:="mount%d_%d"%[id,era]
		verify(count(stream,key)==1,"indexed turret "+key)
		if stream.batches.has(key):
			var mount:Geometry.Batch=stream.batches[key]
			var t:Transform3D=stream.batches["west%d_%d"%[id,era]].table.get_instance_transform(0)
			var ring:Transform3D=mount.table.get_instance_transform(0)
			verify((t*West.pivot(id,era)).distance_to(ring.origin)<.001,"pivot "+key)
			if West.artillery(id,era): verify(absf(mount.table.get_instance_custom_data(0).b-West.ELEVATION)<.001,"deployed "+key)
	var foot_count:=0
	for key:String in stream.batches:
		if key.begins_with("rifleman%d_"%era): foot_count+=count(stream,key)
	verify(foot_count==14,"foot poses "+str(era))
	verify(count(actors.escorts,"atv1")==3 and count(actors.escorts,"passenger")==0,"empty vehicle")
	near+=stream.triangles+actors.escorts.triangles
	var squad=units[0]
	for n in [2,6,0]:
		squad.car.mode=Car.RETURN if n==2 else (Car.MOUNTED if n==6 else Car.ESCORT)
		squad.car.cargo=2 if n==2 else 0
		ui.frame=scene._snapshot(false)
		f.present(ui.frame,1.)
		verify(count(actors.escorts,"passenger")==n,"onboard "+str([era,n]))
		verify(f.visible_count==31-(6 if n==6 else 0),"riders hidden exactly once")
	units[4].carriage=Vector3(4,4,4)
	units[2].last_shot=b.time
	ui.frame=scene._snapshot(false)
	f.present(ui.frame,1.)
	verify(is_zero_approx(stream.batches["mount4_%d"%era].table.get_instance_custom_data(0).b),"stowed")
	verify(stream.batches["mount2_%d"%era].table.get_instance_custom_data(0).g>.1,"recoil")
	f.scale_factor=2.
	f.reframe()
	f.present(ui.frame,1.)
	await process_frame
	for id in West.HULLS:
		verify(count(stream,"small_west%d_%d"%[id,era])==1,"far hull "+str([id,era]))
		if id not in West.TRUCKS: verify(count(stream,"small_mount%d_%d"%[id,era])==1,"far turret")
	verify(count(actors.escorts,"small_atv1")==3,"far cars")
	far+=stream.triangles+actors.escorts.triangles
	f.scale_factor=18.
	f.reframe()
	var gun=units[2]
	var target=deploy(scene,2,Vector2(970,750),PI,1)
	for step in 64:
		b.time+=1
		gun.orient(b.time)
		if gun.track(b.time,target.id,0,target.pos,gun.model.weapons[0]): break
	b.weapons.shoot(b,gun,target,0)
	ui.frame=scene._snapshot(true)
	verify(ui.frame.shots.size()==1,"shot after traverse")
	if ui.frame.shots.size()==1:
		var q:Array=ui.frame.shots[0]
		verify(q.size()==12 and q[11]==gun.model.sku,"faction geometry on shot")
		ui.effects.add(q)
		verify(ui.effects.events[-1].sku==gun.model.sku,"fired model reaches particle renderer")
		ui.refresh()
		await save_frame("shot_%d"%era)
		ui.effects.advance(10.)

func run():
	ui=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var f=ui.field
	if not f.volume:
		push_error("3D renderer required")
		quit(1)
		return
	f.center=f.project(Vector2(137,375))+Vector2(7,-16)
	f.scale_factor=18.
	f.reframe()
	await wait_for_surface()
	validate_gear()
	for era in 3: await trial(era)
	verify(far>0 and far<near*.1,"mixed column overview reduction")
	print("NATO MODELS checks ",checks," failures ",errors," triangles close ",near," far ",far)
	ui.queue_free()
	await process_frame
	await process_frame
	quit(int(errors>0))
