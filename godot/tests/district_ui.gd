extends "res://tests/moscow_ui.gd"
## Verify the actual city instances, including the same depth and picking
## path as the player. Captures are 1:1 crops of the game camera.
const Sites=preload("res://view/volume/city_sites.gd")
const Stage=preload("res://view/volume/stage.gd")
const TILE:=Vector2i(492,322)
const SHEET:=Vector2i(3016,1124)
const FONT=preload("res://assets/field.fnt")
const CATALOG:=[Sites.Kind.SCHOOL,Sites.Kind.CLINIC,Sites.Kind.CINEMA,Sites.Kind.OFFICE,
	Sites.Kind.SHOP,Sites.Kind.LIBRARY,Sites.Kind.POST,Sites.Kind.FRONTAGE,
	Sites.Kind.DEPOT,Sites.Kind.MILL,Sites.Kind.BOILER,Sites.Kind.MARKET,
	Sites.Kind.FREIGHT,Sites.Kind.PLANT,Sites.Kind.FIREHOUSE,Sites.Kind.SUPERSTORE,
	Sites.Kind.HISTORIC,Sites.Kind.COTTAGE]
var cards:={}

func pick_examples() -> Dictionary:
	var d:Stage.Districts=f.volume.districts
	var choice:={}
	var best:={}
	for j in d.sites.size():
		var kind:=d.sites[j]/1000
		if not kind: continue
		var t:=d.transforms[j]
		var front:=t.basis.z.normalized().dot(Stage.BASIS.z)/.8660254
		var quality:=1.-absf(.8-front)
		if d.entrances.has(j): quality+=.13
		# Avoid the neighbouring block's roof hiding the front doors.
		var center:=t.origin+t.basis.y*.42
		var cell:=Vector2i((Vector2(t.origin.dot(Stage.BASIS.x),-t.origin.dot(Stage.BASIS.y))/d.STEP).floor())
		for y in range(-1,3):
			for x in range(-1,2):
				for k:int in d.bins.get(cell+Vector2i(x,y),[]):
					if k==j: continue
					var other:=d.transforms[k]
					var dp:=other.origin+other.basis.y-center
					if dp.dot(Stage.BASIS.z)<=0.: continue
					var distance:=absf(dp.dot(Stage.BASIS.x))
					if distance>.4*(t.basis.x.length()+other.basis.x.length()): continue
					if dp.dot(Stage.BASIS.y)>-t.basis.y.length()*.56:
						quality-=.05 if d.data.kind[k]==d.Props.TREE else .45
		if quality>float(best.get(kind,-INF)):
			best[kind]=quality
			choice[kind]=j
	return choice

func close_zoom(house:int) -> float:
	var t:Transform3D=f.volume.districts.transforms[house]
	var x:=Stage.BASIS.x
	var y:=Stage.BASIS.y
	var w:=absf(x.dot(t.basis.x))+absf(x.dot(t.basis.z))
	var h:=absf(y.dot(t.basis.x))+absf(y.dot(t.basis.z))+absf(y.dot(t.basis.y))
	return minf(Field.MAX_ZOOM,minf((TILE.x-68.)/w,(TILE.y-46.)/h))

func frame(house:int,zoom:float,stage:int,tag:String):
	var d:Stage.Districts=f.volume.districts
	var p:=game._battle.environment.props
	f.center=f.project(p.pos[house])-Vector2.DOWN*p.sizes[house].z*.43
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
		if i>=5 and f.levels.jobs.is_empty() and f.levels.pending.is_empty(): break
	var key:String=d.current.get(house,"")
	var code:=d.sites[house]
	var near:=zoom>1.
	var name:=Sites.title(code)+" "+tag
	var expected:String=Sites.ensure(code,stage,near,d.transforms[house].basis.get_scale()/f.METRE)
	if not near and d.level<d.standard[house]:
		expected=d.Skyline.house(p.style[house],code,0,stage)
		check(d.geometry.batches[key].faces<=30,"overview budget "+name)
	check(key==expected,"mesh variant "+name+" got "+key)
	check(f.landscape.known[house]==stage,"state "+name)
	var hit:=false
	for at:float in [.5,.22,.72,.08]:
		var pixel:Vector2=f.volume.screen_of(d.transforms[house]*Vector3(0.,at,0.))
		if f.volume.pick(pixel)==house:
			hit=true
			break
	check(hit,"pick "+name)
	if not Capture.enabled() or not near: return
	var screen:=root.get_texture().get_image()
	var region:=Rect2i((screen.get_size()-TILE)/2,TILE)
	var shot:=screen.get_region(region)
	if not cards.has(tag): cards[tag]={}
	cards[tag][code/1000]=ImageTexture.create_from_image(shot)

func draw_sheet(canvas:Node2D,tag:String,examples:Dictionary):
	canvas.draw_rect(Rect2(Vector2.ZERO,Vector2(SHEET)),Color("071922"))
	for i in CATALOG.size():
		var kind:int=CATALOG[i]
		var origin:=Vector2(12+(TILE.x+8)*(i%6),12+(TILE.y+46)*(i/6))
		canvas.draw_texture(cards[tag][kind],origin)
		var line:=origin+Vector2(0,TILE.y)
		canvas.draw_rect(Rect2(line,Vector2(TILE.x,38)),Color("102832"))
		canvas.draw_rect(Rect2(line,Vector2(4,38)),Color("ffbd52"))
		canvas.draw_string(FONT,line+Vector2(15,27),"%02d"%[i+1],HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color("ffbd52"))
		canvas.draw_string(FONT,line+Vector2(63,27),Sites.LABELS[kind],HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color("e4f2f1"))
		var size:Vector3=game._battle.environment.props.sizes[examples[kind]]
		var legend:="%d x %d m   H %d m"%[roundi(maxf(size.x,size.y)*2.),roundi(minf(size.x,size.y)*2.),roundi(size.z*1.55)]
		canvas.draw_string(FONT,line+Vector2(TILE.x-203,24),legend,HORIZONTAL_ALIGNMENT_RIGHT,190,12,Color("a4c8cd"))

func record(examples:Dictionary):
	var folder:=ProjectSettings.globalize_path("res://../work/ingame/local/screens/3d/districts")
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"gallery directory")
	for tag:String in cards:
		if cards[tag].size()!=CATALOG.size():
			check(false,"incomplete sheet "+tag)
			continue
		var sheet:=SubViewport.new()
		sheet.size=SHEET
		sheet.disable_3d=true
		sheet.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(sheet)
		var canvas:=Node2D.new()
		canvas.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		canvas.draw.connect(draw_sheet.bind(canvas,tag,examples))
		sheet.add_child(canvas)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame_image:=sheet.get_texture().get_image()
		check(frame_image.save_png(folder.path_join(tag+".png"))==OK,"showcase "+tag)
		sheet.queue_free()

func run():
	set_field_viewport()
	var folder:=Maps.folder("moscow")
	game=Session.new(Maps.load_map(folder,true))
	root.add_child(f)
	f.setup(game.terrain,folder,game.scenery,true)
	if not f.volume:
		printerr("FAIL 3D renderer required for city sites")
		quit(1)
		return
	var d:Stage.Districts=f.volume.districts
	var examples:=pick_examples()
	var b:=game._battle
	var p:=b.environment.props
	check(examples.size()==CATALOG.size(),"each building type instanced")
	# Scenario time is editable only before the first simulated step.
	for hour:float in [14.,21.]:
		game._apply(["hour",hour])
		state=game._snapshot(false)
		check(state.environment.hour==hour,"time "+str(hour))
		for kind:int in CATALOG:
			if not examples.has(kind): continue
			var house:int=examples[kind]
			var code:=d.sites[house]
			var zoom:=close_zoom(house)
			if hour<18.:
				check(not d.apartments[house],"unique assignment "+Sites.title(code))
				print("SITE ",Sites.title(code)," id ",house," at ",p.pos[house]," zoom ",zoom," code ",code)
				await frame(house,.91,0,"district")
				await frame(house,zoom,0,"day")
			else:
				await frame(house,zoom,0,"night")
				check(d.last_power>0.,"lighting "+Sites.title(code))
	game._apply(["hour",14.])
	for kind:int in CATALOG:
		if not examples.has(kind): continue
		var house:int=examples[kind]
		var pose:=d.transforms[house]
		var zoom:=close_zoom(house)
		for level in range(1,4):
			b.time+=5
			b.environment.damage(house,p.full[house]*[0.,.25,.40,.40][level],false)
			b.environment.flush(b)
			state=game._snapshot(true)
			await frame(house,zoom,level,"damage-"+str(level))
			check(d.transforms[house]==pose,"stable pose "+str(house))
	if Capture.enabled(): await record(examples)
	print("DISTRICT VIEW checks ",checks," failures ",failures)
	quit(int(failures>0))
