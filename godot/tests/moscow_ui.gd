extends SceneTree
const Session=preload("res://sim/session.gd")
const Field=preload("res://view/field.gd")
const Maps=Session.Battle.Maps
const Capture=preload("res://tests/capture.gd")
var f:=Field.new()
var game:Session
var failures:=0
var checks:=0
var spatial:=true
var state:Dictionary

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",why)

func _init():
	call_deferred("run")

func show_at(at:Vector2,zoom:float,tag:String):
	f.center=f.project(at)
	f.scale_factor=zoom
	f.reframe()
	f.reveal(state)
	f.eyes.fill(Color.WHITE)
	f.fog.fill(Color.WHITE)
	f.fog_texture.update(f.fog)
	f.present(state,1.)
	for i in 130:
		await process_frame
		await RenderingServer.frame_post_draw
		if i>=4 and f.levels.jobs.is_empty() and f.levels.pending.is_empty(): break
	if Capture.enabled(): check(Capture.save(root,"moscow",tag),"record "+tag)

func set_field_viewport():
	# This fixture draws the field directly, without the game's purchase bar.
	# Keep a 1:1 grid in both renderers, including development captures.
	root.content_scale_size=Vector2i(Field.SIZE)
	root.size=Vector2i(Field.SIZE)

func run():
	set_field_viewport()
	spatial=not "--world2d" in OS.get_cmdline_user_args()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,spatial))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,spatial)
	check((f.volume!=null)==spatial,"selected renderer")
	var b:=game._battle
	var env:=b.environment
	var p:=env.props
	state=game._snapshot(false)
	await show_at(Vector2(2500,2500),.124,"region")
	await show_at(Vector2(2500,2500),.42,"city")
	await show_at(Vector2(2500,2500),1.06,"square")
	await show_at(Vector2(2900,2900),2.2,"stadium")
	await show_at(Vector2(3700,2500),1.18,"embankment")
	await show_at(Vector2(1512,1760)*b.map.world_scale,.83,"orbital")
	await show_at(Vector2(1341,1823)*b.map.world_scale,2.7,"garden")
	await show_at(Vector2(2625,1320)*b.map.world_scale,3.4,"rows")
	await show_at(Vector2(1341,1823)*b.map.world_scale,6.4,"angled")
	# Probe the ends of a diagonal apartment as well as its centre. An
	# unrotated picking prism covers the centre but misses the end flats.
	var oblique:=-1
	var anchor:=Vector2(1341.,1823.)*b.map.world_scale
	var nearest:=INF
	for i in p.pos.size():
		if p.kind[i]!=1 or p.sizes[i].x<p.sizes[i].y*3. or absf(sin(p.yaw[i]))<.28: continue
		var dist:=anchor.distance_squared_to(p.pos[i])
		if dist<nearest:
			nearest=dist
			oblique=i
	check(oblique>=0,"diagonal city apartment")
	if oblique>=0:
		var at:=p.pos[oblique]
		var tangent:=Vector2.from_angle(p.yaw[oblique])*p.sizes[oblique].x
		await show_at(at,5.45,"diagonal")
		for cut:float in [-.39,0.,.39]:
			var pos:=f.screen(at+tangent*cut)-Vector2.DOWN*p.sizes[oblique].z*f.scale_factor*.77
			check(f.landscape.pick(pos)==oblique,"diagonal apartment pick %s at %s"%[oblique,cut])
	var tower:=-1
	var best:=INF
	for i in p.pos.size():
		if p.kind[i]!=1 or p.style[i] not in [9,10] or p.sizes[i].z<35.: continue
		var d:=p.pos[i].distance_squared_to(Vector2(2500,2500))
		if d<best:
			best=d
			tower=i
	check(tower>=0,"tower near civic square")
	if tower>=0:
		var at:=p.pos[tower]
		var friend:=b.spawn(b.groups[0],2,at-Vector2.ONE*(p.sizes[tower].x*.5+4.))
		var glass:=f.landscape.veil
		state=game._snapshot(true)
		for stage in 4:
			if stage:
				b.time+=5
				env.damage(tower,p.full[tower]*[0.,.25,.40,.40][stage],false)
				env.flush(b)
				state=game._snapshot(true)
			await show_at(at,4.2,"tower"+str(stage))
			check(f.landscape.known[tower]==stage,"building damage "+str(stage))
			if stage==0:
				var row:int=state.squads.find(friend.id)
				var i:=f.hover_ids.find(row)
				check(i>=0 and i<f.hover_count,"ally projected behind tower")
				if i>=0:
					var screen:=f.hover_pixel(i)
					glass.present(f.landscape,state,[],Vector2.ZERO,true)
					check(not glass.visible,"unselected ally hidden")
					glass.present(f.landscape,state,[],screen,true)
					check(glass.marks.size()==1,"hovered ally outlined")
					var opponent:=state.duplicate()
					opponent.groups=state.groups.duplicate(true)
					for g in opponent.groups: g.team=1
					glass.present(f.landscape,opponent,[friend.group],screen,true)
					check(not glass.visible,"enemy stays behind wall")
					glass.present(f.landscape,state,[friend.group],Vector2.ZERO,true)
					check(glass.marks.size()==1,"selected ally outlined")
					await show_at(at,4.2,"covered")
					glass.present(f.landscape,state,[],Vector2.ZERO,false)
					check(not glass.visible,"disabled when leaving ground view")
			elif stage==3:
				glass.present(f.landscape,state,[friend.group],Vector2.ZERO,true)
				check(not glass.visible,"no cutout through ruined tower")
			if spatial:
				var key:String=f.volume.districts.current.get(tower,"")
				var code:int=f.volume.districts.sites[tower]
				if code:
					check(key==f.volume.districts.Sites.ensure(code,stage,true,f.volume.districts.transforms[tower].basis.get_scale()/f.METRE),"instanced civic tower")
				else:
					check(key.begins_with("court_"),"instanced city apartment")
				if stage==0:
					var pos:=f.screen(at)-Vector2.DOWN*p.sizes[tower].z*f.scale_factor*.91
					check(f.volume.pick(pos)==tower,"visible high floor is selectable")
	print("MOSCOW HUD checks ",checks," failures ",failures)
	quit(int(failures>0))
