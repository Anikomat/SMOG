extends SceneTree
## Controlled, reproducible match fixture. Real map, cameras, squad members,
## damage rolls, renderer and replacement paths. No player save is read/written.
const Main=preload("res://view/main.gd")
const Doll=preload("res://view/ragdoll.gd")
const POSITION:=Vector2(359.6,394.5)*1.25
# The original point was 445 map units away, inside the 470-unit
# infantry sight radius at 2 m per unit. Keep this witness outside it.
const FARAWAY:=Vector2(913,840)
const TARGETS:=[Vector2(-1.75,2.),Vector2(-3.34,-1.66),Vector2(2.6,1.61),Vector2(.38,-3.12),Vector2(-4.5,2.77),Vector2(3.07,-2.69),Vector2(3.95,.42),Vector2(4.86,2.37)]
var ui:Main
var errors:=0
var checks:=0
var args:=OS.get_cmdline_user_args()
var capture:="--capture" in args
var record:="--record" in args
var folder:=""
var sequence:=0

func _init(): call_deferred("run")
func verify(ok:bool,what:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",what)

func spawn(b,team:int,point:Vector2):
	var group=b.groups[team]
	group.roster.append(0)
	group.size+=1
	var u=b.spawn(group,0,point)
	var ppl=u.people
	for i in ppl.pos.size():
		var p:Vector2=point+TARGETS[i%TARGETS.size()]
		ppl.pos[i]=p
		ppl.prev[i]=p
		ppl.before[i]=p
		ppl.facing[i]=.6 if i%2 else -1.45
		ppl.old_face[i]=ppl.facing[i]
		ppl.last_face[i]=ppl.facing[i]
		ppl.guard[i]=100 if i==1 else 0
		ppl.walked[i]=.45*i
	return u

func hit(b,u,j:int,explosive:bool):
	var w:={"kind":"shell" if explosive else "rifle","damage":1000.,"vs":[1.,1.,1.,1.,1.,1.],"indirect":false}
	var target:Vector2=u.people.pos[j]
	var from:Vector2=target+Vector2.from_angle(-.6+1.72*j)*(1.3 if explosive else 36.)
	b.weapons.damage(b,u,w,null,from if explosive else target,1.,j,from)
	verify(u.people.health[j]==0.,"member hit "+str(j))

func snapshot(b,at:int):
	b.time=at
	b.environment.time=at
	ui.frame=ui.session._snapshot(true)
	ui.refresh(false)

func draw_view(tag:String="",wait:=false):
	if not (wait or record or tag!=""): return
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	if not capture and not record: return
	if tag!="" or record:
		var image:=root.get_texture().get_image()
		if capture and tag!="": verify(image.save_png(folder+tag+".png")==OK,"capture "+tag)
		if record:
			var dir:=folder+"take/"
			if sequence==0: DirAccess.make_dir_recursive_absolute(dir)
			verify(image.save_png(dir+"%04d.png"%sequence)==OK,"frame")
			sequence+=1

func frame(alpha:float,tag:="",wait:=false):
	ui.interp=alpha
	ui.field.present(ui.frame,alpha)
	await draw_view(tag,wait)

func run():
	var flat:="--world2d" in args
	folder=ProjectSettings.globalize_path("res://../work/architecture/local/losses/"+("2d/" if flat else "3d/"))
	if capture or record: DirAccess.make_dir_recursive_absolute(folder)
	Main.map_folder=Main.Maps.folder("freight")
	# Use the same exported world_3d flag as the real start scene. A standalone
	# build deliberately ships no classic sprites and ignores renderer cheats.
	var game:PackedScene=load("res://main.tscn")
	ui=game.instantiate()
	root.add_child(ui)
	ui.set_process_input(false)
	ui.set_process(false)
	ui.paused=true
	ui.cursor=Vector2(-120,-120)
	ui.live=true
	ui.selected.clear()
	var f:=ui.field
	var layer=f.landscape.aftermath
	var b=ui.session._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var u=spawn(b,0,POSITION)
	var away=spawn(b,1,FARAWAY)
	verify(u.people.pos.size()>=5,"squad size")
	verify(not ui.session.busy,"idle worker")
	verify((f.volume==null)==flat,"renderer")
	f.center=f.project(POSITION)-Vector2(0,1.66)
	f.reframe()
	# Compare the same survey footprint before and after the camera trip.
	f.zoom_at(f.SIZE*.5,24./f.scale_factor)
	verify(is_equal_approx(f.scale_factor,24.),"survey zoom reachable by input")
	f.center=f.project(POSITION)-Vector2(0,1.66)
	f.reframe()
	snapshot(b,6)
	await frame(1.,"",true)
	for i in 65:
		await process_frame
		if i>6 and not f.levels.is_processing(): break
	await frame(1.,"unhurt",true)
	var count:int=layer.bodies
	var cars:int=layer.wrecks
	verify(count>0 and cars>0,"civilian wrecks and clothed remains")
	var old=ui.frame.environment.remains
	var members:int=u.people.alive
	# First hidden event is far beyond allied observation.
	b.time=7
	hit(b,away,0,false)
	snapshot(b,7)
	await frame(1.,"hidden")
	verify(layer.events.has(1) and not layer.events[1].known,"no enemy leak")
	verify(layer.moves==0 and layer.bodies==count,"nothing drawn through fog")
	verify(old.rows.is_empty(),"previous frame immutable")
	for tick in range(8,27):
		b.time=tick
		if tick<15:
			var runner=u.people
			runner.before[2]=runner.prev[2]
			runner.prev[2]=runner.pos[2]
			runner.pos[2]+=Vector2(.295,-.245)
			runner.walked[2]+=.3835
			runner.facing[2]=-.69
			runner.old_face[2]=-.69
		if tick==10: hit(b,u,0,false)
		if tick==12: hit(b,u,1,true)
		if tick==14: hit(b,u,2,true)
		snapshot(b,tick)
		for sub in 6:
			var alpha:=sub/6.
			var tag:String={60:"hit",64:"lean",71:"knee",79:"roll",92:"final_drop",147:"rest"}.get(tick*6+sub,"")
			await frame(alpha,tag)
			if tick==10 and sub==0:
				verify(layer.active.size()==1 and layer.events[2].doll.step==0,"impact starts in live pose")
				verify(layer.events[2].joints[2].y>1.29,"upright rifleman")
				verify(not ui.frame.members.has(0),"casualty is not an active row")
			if tick==11 and sub==2:
				var frozen:PackedVector3Array=layer.events[2].joints.duplicate()
				var old_step:int=layer.events[2].doll.step
				f.present(ui.frame,alpha)
				f.present(ui.frame,alpha)
				verify(frozen==layer.events[2].joints and layer.events[2].doll.step==old_step,"paused rigid bodies")
			if tick==12 and sub==0:
				verify(layer.events[3].joints[2].y<1.31,"kneeling casualty")
			if tick==14 and sub==0:
				verify(layer.active.size()>=2,"overlapping independent falls")
	verify(layer.active.is_empty() and layer.bodies==count+3,"three settled bodies")
	verify(u.people.alive==members-3 and layer.moves==3,"exact casualties")
	var still:PackedVector3Array=layer.events[2].joints.duplicate()
	verify(still[2].y<.53 and still[15].y<.18,"helmet and dropped rifle on ground")
	verify(still[16].distance_to(still[15])>.6,"weapon retained")
	if not flat:
		verify(layer.movement.instances==0 and layer.stills.instances==count*10+33,"sleeping geometry only")
	u.people.replace_one(b,u)
	snapshot(b,27)
	await frame(1.,"replenished")
	verify(u.people.alive==members-2 and layer.bodies==count+3 and layer.events[2].joints==still,"replacement cannot revive corpse")
	b.time=28
	hit(b,u,0,false)
	snapshot(b,28)
	await frame(.65,"repeated")
	verify(layer.active.has(5) and not layer.active.has(2),"same seat later death")
	snapshot(b,43)
	await frame(1.,"after")
	verify(layer.bodies==count+4,"second death also remains")
	print("FOG before pan  distance ",u.pos.distance_to(layer.events[1].p)," radius ",u.model.sight*b.map.visibility," visible ",f.landscape.visible_here(layer.events[1].p))
	verify(not f.landscape.visible_here(layer.events[1].p),"target beyond observers before panning")
	f.center=f.project(FARAWAY)
	f.reframe()
	await frame(1.,"fog")
	verify(not layer.events[1].known and not layer.events[1].joints.size(),"camera is not reconnaissance")
	spawn(b,0,FARAWAY+Vector2(8.,1.))
	snapshot(b,44)
	await frame(1.,"found")
	verify(layer.events[1].known and not layer.active.has(1) and layer.moves==4,"old discovery does not replay")
	f.center=f.project(POSITION)-Vector2(0.,1.66)
	f.reframe()
	await frame(1.,"return")
	verify(layer.bodies==count+4 and layer.events[2].joints==still,"persistent after camera return")
	f.zoom_at(f.SIZE*.5,.016)
	await frame(1.,"strategic")
	verify(not layer.render_count and not layer.wrecks,"overview culling")
	f.zoom_at(f.SIZE*.5,24./f.scale_factor)
	f.center=f.project(POSITION)-Vector2(0.,1.66)
	f.reframe()
	snapshot(b,260)
	await frame(1.,"later")
	verify(layer.bodies==count+4 and layer.events[2].joints==still,"persistent after 43 seconds")
	# A restarted scenario can reuse serials and object IDs.
	b.environment.remains=preload("res://sim/fallen.gd").new()
	snapshot(b,0)
	await frame(1.)
	verify(layer.events.is_empty() and layer.active.is_empty() and layer.bodies==count,"no stale corpses")
	var total:=0
	b.time=2
	for group in 6:
		var group_spot:=POSITION+Vector2(group*3.-8.,(group%2)*5.-2.)
		var crowd=spawn(b,0,group_spot)
		for j in crowd.people.health.size():
			hit(b,crowd,j,j%2==0)
			total+=1
	b.recover()
	snapshot(b,2)
	await frame(.09)
	verify(layer.active.size()==total and total>layer.SOLVER_BUDGET,"all casualties animate in a single tick")
	var live:=0
	for item in layer.active.values():
		if item.doll.offset<0: live+=1
	verify(live==layer.SOLVER_BUDGET,"bounded simultaneous joint solves")
	var start:=Time.get_ticks_usec()
	for tick in range(3,16):
		snapshot(b,tick)
		for sub in 6: f.present(ui.frame,float(sub)/6.)
	print("SALVO ",total," falls, ",live," full solvers, ",(Time.get_ticks_usec()-start)/78000.," ms/frame including entire CPU presenter")
	verify(not layer.active.size() and layer.bodies>=count+total,"batch switches to static")
	print("WITNESS moves ",layer.moves," last batch ",layer.events.size()," civilian ",count," vehicles ",cars," clip ",sequence)
	# Synthetic ledger traffic tests eviction independently of weapon rolls.
	# Skip a batch of snapshots to model a long pause in close observation.
	var ledger=b.environment.remains
	var first:int=ledger.serial+1
	var limit:int=ledger.LIMIT
	var shadow:int=layer.contacts.visible_instance_count
	b.time=18
	for n in 2: ledger.record(b,u,0,Vector2.INF,false)
	for n in limit-2: ledger.record(b,away,1,Vector2.INF,true)
	snapshot(b,60)
	await frame(1.)
	verify(layer.events.size()==limit and layer.events.has(first) and not layer.events.has(first-1),"streamed past original batch")
	verify(layer.bodies==count+2 and layer.wrecks==cars,"only nearby remains in view")
	verify(layer.contacts.visible_instance_count==shadow-total+2,"no decals from evicted bodies")
	var survivor:PackedVector3Array=layer.events[first+1].joints
	ledger.record(b,away,1,Vector2.INF,false)
	snapshot(b,61)
	await frame(1.)
	verify(layer.events.size()==limit and not layer.events.has(first) and layer.events[first+1].joints==survivor,"one at a time and same settled pose")
	verify(layer.bodies==count+1 and layer.contacts.visible_instance_count==shadow-total+1,"eviction removes exactly one body and its shadow")
	var saved_frame:Dictionary=ui.frame.environment.remains
	# A gap longer than the entire buffer must also drop the old spatial bins.
	for n in limit+14: ledger.record(b,away,1,Vector2.INF,false)
	snapshot(b,90)
	await frame(1.)
	var indexed:=0
	for region in layer.bins.values(): indexed+=region.size()
	verify(indexed==limit+ui.session.scenery.street.size(),"no spatial bin leaks across wraparound")
	verify(not layer.events.has(first+1) and layer.events.has(ledger.serial),"skipped a full window")
	verify(saved_frame.rows[0].id==first+1 and saved_frame.rows.size()==limit,"snapshot retained during wraparound")
	verify(layer.bodies==count and layer.wrecks==cars and layer.contacts.visible_instance_count==shadow-total,"static population unaffected")
	if not flat: verify(layer.stills.instances==count*10 and layer.movement.instances==0,"retired all uniform and weapon parts")
	print("WRAP ",ledger.serial," recorded, ",layer.events.size()," retained, ",layer.bodies," civilians and ",layer.wrecks," vehicles in view")
	f.zoom_at(f.SIZE*.5,180.)
	await frame(1.,"close",true)
	verify(f.scale_factor==f.MAX_ZOOM and f.MAX_ZOOM>=48.,"close zoom reachable by input")
	ui.queue_free()
	await process_frame
	await process_frame
	print("FIELD LOSSES checks ",checks," failures ",errors)
	quit(int(errors>0))
