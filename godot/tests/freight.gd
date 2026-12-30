extends SceneTree
const Capture=preload("res://tests/capture.gd")
# Open through the same picker as the player. Validate both renderers, dry
# approaches to capture zones, and restoring the crossing after destruction.
const Main=preload("res://view/main.gd")
const Maps=Main.Maps
var ui:Main
var checks:=0
var errors:=0
var save:=false

func _init():
	save=Capture.enabled()
	call_deferred("run")

func check(ok:bool,description:String):
	checks+=1
	if not ok:
		printerr("FREIGHT failure ",description)
		errors+=1

func settle(tag:=""):
	for i in 300:
		await process_frame
		if i>6 and not ui.field.levels.is_processing() and not ui.session.busy and ui.pending.is_empty(): break
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	if not tag.is_empty() and save:
		check(Capture.save(root,"freight",tag),"capture "+tag)

func loaded():
	for i in 180:
		await process_frame
		if current_scene!=null and current_scene!=ui:
			ui=current_scene
			ui.cursor=Vector2(-100,-100)
			await settle()
			return
	check(false,"expected new scene")

func run():
	change_scene_to_file("res://main.tscn")
	await loaded()
	ui.act("newMap")
	var index:=-1
	for i in ui.picker.cards.size():
		if ui.picker.cards[i].folder==Maps.folder("freight"): index=i
	check(index>=0,"freight in catalogue")
	if index<0: quit(1);return
	ui.act("map_choice",index)
	var preview:Dictionary=ui.picker.cards[index]
	check(preview.title=="河湾货场" and preview.points.size()==9 and preview.km==10,"map information")
	check(preview.roofs.size()==49 and preview.decks.size()==1 and preview.tanks.size()==6,"preview footprints")
	await settle("picker")
	ui.act("map_start")
	await loaded()
	check(Main.map_folder==Maps.folder("freight") and ui.frame.points.size()==9,"load")
	check(ui.extent==1000 and ui.session.data.map_id=="freight","extent and identity")
	var b=ui.session._battle
	var env=b.environment
	var map=b.map
	for p in b.points:
		check(map.passable(p,p,false,map.Structures.HULL),"dry objective "+str(p))
	check(env.props.spans.size()==1,"one crossing")
	check(env.props.kind.count(1)>=40 and env.props.style.size()>=1000,"objects loaded")
	if DisplayServer.get_name()!="headless":
		ui.act("fit")
		ui.field.fog.fill(Color.WHITE)
		ui.field.fog_texture.update(ui.field.fog)
		await settle("overview")
		for mark in [["tanks",74,344,4.5],["crossing",576,420,4.2],["yards",670,324,4.1],["belt",354,352,3.25]]:
			ui.field.center=map.project(Vector2(mark[1],mark[2])*map.world_scale)
			ui.field.scale_factor=mark[3]
			ui.field.reframe()
			ui.refresh()
			ui.field.fog.fill(Color.WHITE)
			ui.field.fog_texture.update(ui.field.fog)
			await settle(mark[0])
			if ui.field.volume:
				check(not ui.field.levels.live.is_empty() and ui.field.volume.terrain.last_level>0,"3D pages")
			else: check(not ui.field.levels.active.is_empty(),"2D tiles")
	for id in env.props.spans:
		var deck=env.props.spans[id]
		check(deck.size()>=4,"lane width")
		var a:=Vector2(546,420)*float(map.world_scale)
		var z:=Vector2(608,420)*float(map.world_scale)
		check(map.passable(a,z,false),"cross bridge before")
		env.damage(id,9999.,false)
		env.flush(b)
		check(not map.passable(a,z,false),"cut deck")
		check(map.land.get_id_path(map.anchor(a,false),map.anchor(z,false)).size()>40,"alternate passage")
		for cell in deck: check(map.tiles[cell]==5,"underwater")
		env.restore(id)
		env.flush(b)
		check(map.passable(a,z,false),"restored bridge")
	print("FREIGHT checks ",checks," failures ",errors)
	quit(int(errors>0))
