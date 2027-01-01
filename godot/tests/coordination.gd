extends SceneTree
const Main=preload("res://tests/fixtures/field_view.gd")
const Drill=preload("res://tests/fixtures/approach.gd")
const Overlay=preload("res://view/coordination.gd")
const Junction=preload("res://tests/junction.gd")
const Probe=preload("res://view/sight_probe.gd")
var checks:=0
var errors:=0

func check(ok:bool,what:String):
	checks+=1
	if ok: return
	errors+=1
	printerr("FAIL ",what)

func key(ui:Main,code:Key,press:=true):
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=press
	ui._input(event)

func _init():
	call_deferred("run")

func probe(ui:Main):
	var f:Dictionary=ui.frame
	key(ui,KEY_C,false)
	# Street sight lines can eliminate the original scout before this tick.
	# Lock an actual surviving friendly and keep its exact seat throughout.
	var chosen:=-1
	var picked:=false
	for i in ui.field.hover_count:
		var j:int=ui.field.hover_ids[i]
		if not f.ammunition.has(f.squads[j]) or f.states[j]!=0 or f.members[j]<0: continue
		ui.cursor=ui.field.hover_points[i]
		if not Probe.FIELD.has_point(ui.cursor): continue
		key(ui,KEY_C)
		if ui.inspection_key==Vector2i(f.squads[j],f.members[j]):
			chosen=f.squads[j]
			picked=true
			break
		key(ui,KEY_C,false)
	check(picked,"C over a selected friendly locks to its actual squad and seat")
	var j:=Probe.find_row(f,ui.inspection_key,ui.selected)
	check(j>=0 and f.squads[j]==chosen,"resolve seat from latest snapshot")
	check(Probe.anchor(ui.field,j)==ui.cursor,"trace starts at the picked sprite")
	var roster:=Rect2(Overlay.roster_origin(ui,j,ui.cursor,164.),Vector2(292,164))
	var obscured:=false
	for i in ui.field.hover_count:
		if f.squads[ui.field.hover_ids[i]]==f.squads[j] and roster.grow(21).has_point(ui.field.hover_points[i]): obscured=true
	check(not obscured and Probe.FIELD.encloses(roster),"roster avoids inspected squad")
	check(Probe.anchor(ui.field,-1)==Vector2.INF,"hide trace for culled units")
	var ghost={"hover_count":1,"hover_ids":[j],"hover_points":[Vector2(301,214)]}
	check(Probe.anchor(ghost,j)==Vector2(301,214),"use interpolated image even between simulation steps")
	check(Probe.find_row(f,ui.inspection_key,[])==-1,"ignore unselected")
	check(Probe.find_row(f,Vector2i(chosen,99),ui.selected)==-1,"missing seat has no sight")
	check(Probe.find_row(f,Vector2i(12,0),ui.selected)==-1,"no enemy selection")
	var cursor:=InputEventMouseMotion.new()
	cursor.position=Vector2(1040,477)
	ui._input(cursor)
	check(ui.cursor==cursor.position and ui.inspection_key.x==chosen,"cursor free while held")
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		if "--save" in OS.get_cmdline_user_args():
			var path:=ProjectSettings.globalize_path("res://../work/approach/probe.png")
			check(root.get_texture().get_image().save_png(path)==OK,"inspection image")
			await show_limits(ui,j)
	key(ui,KEY_C,false)
	check(ui.inspection_key==Probe.NONE,"no lock after release")
	ui.cursor=Vector2(-60,-60)
	key(ui,KEY_C)
	check(ui.inspection_key==Probe.NONE,"empty terrain shows group coordination")
	var tiles:=PackedByteArray()
	tiles.resize(900)
	var map:=Main.Battle.Terrain.new({"extent":240,"grid":tiles,"elevation":[]})
	var gun:={"range":138.,"min":25.,"indirect":false}
	var a:=Vector2(80,120)
	var p:=Vector2(175,120)
	var r:=Probe.measure(map,a,a,p,90.,gun)
	var samples:=Probe.sample_lane(map,a,a,p,90.,gun,r.channels)
	check(samples.size()==24 and samples[0].y==Probe.Lane.CLOSE and samples[-1].y==Probe.Lane.OPEN,"minimum distance in ruler")
	check(samples[0].x==Probe.Lane.OPEN and samples[-1].x==Probe.Lane.FAR,"sight can run out before the gun")
	check(r.distance==190 and r.eye=="视距外" and r.shot=="射界通畅","range and sight independent")
	for y in 30: map.tiles[15+y*30]=4
	r=Probe.measure(map,a,a,p,120.,gun)
	check(r.eye=="地形遮挡" and r.shot=="地形遮挡","ridge blocks both")
	samples=Probe.sample_lane(map,a,a,p,120.,gun,r.channels)
	check(samples[7].y==Probe.Lane.OPEN and samples[19].y==Probe.Lane.BLOCKED,"near side of hill remains valid")
	for y in 30:
		for x in range(15,18): map.tiles[x+y*30]=2
	var short_gun:={"min":0.,"range":77.,"indirect":false}
	r=Probe.measure(map,a,a,p,120.,short_gun)
	samples=Probe.sample_lane(map,a,a,p,120.,short_gun,r.channels)
	check(samples[7].y==Probe.Lane.OPEN and samples[17].y==Probe.Lane.BLOCKED and samples[-1].y==Probe.Lane.FAR,"tree line then maximum range")
	check(samples[-1].x==Probe.Lane.BLOCKED,"seeing through the same woods remains blocked")
	for n in 24:
		var at:=a.lerp(p,(n+1)/24.)
		check(samples[n]==Probe.measure(map,a,a,at,120.,short_gun).channels,"ruler agrees with ground sample")
	for y in 30:
		for x in range(15,18): map.tiles[x+y*30]=0
		map.tiles[15+y*30]=4
	r=Probe.measure(map,a,Vector2(132,120),p,120.,gun)
	check(r.eye=="地形遮挡" and r.shot=="射界通畅","soldier muzzle independent from group sensor")
	gun.indirect=true
	check(Probe.measure(map,a,a,p,120.,gun).shot=="间接火力","indirect gun")
	check(Probe.measure(map,a,a,a,120.,gun).shot=="距离过近","minimum range")
	check(Probe.measure(map,a,a,p,120.,{}).shot=="无武器","service vehicle")

func show_limits(ui:Main,j:int):
	# Find a ground sight line through trees on this live frame. Neither
	# enemy positions nor a custom terrain edit are used for the image.
	var f:Dictionary=ui.frame
	var data:Dictionary=ui.session.data.units[f.equipment[j]/8]
	var w:Dictionary=data.weapons[f.equipment[j]%8]
	var a:Vector2=f.pos[j]
	var eye:Vector2=f.observers.get(f.squads[j],a)
	var best:=-1
	var to:=Vector2.ZERO
	for y in range(100,322,14):
		for x in range(285,665,16):
			var cursor:=Vector2(x,y)
			var end:Vector2=ui.field.world(cursor)
			var r:=Probe.measure(ui.field.map,eye,a,end,data.sight,w)
			if r.channels.x!=Probe.Lane.BLOCKED or r.channels.y!=Probe.Lane.FAR: continue
			var row:=Probe.sample_lane(ui.field.map,eye,a,end,data.sight,w,r.channels)
			var blocked:=0
			var clear:=0
			for q in row:
				if q.y==Probe.Lane.BLOCKED: blocked+=1
				if q.y==Probe.Lane.OPEN: clear+=1
			var score:=mini(mini(blocked,clear),24-blocked-clear)
			if score>best:
				best=score
				to=cursor
	var panel:=Rect2(Vector2(Probe.panel_pos(to,Probe.anchor(ui.field,j))),Vector2(256,96))
	check(Probe.FIELD.encloses(panel) and not panel.intersects(Rect2(to,Probe.anchor(ui.field,j)-to).abs()),"keep the forest crossing visible")
	check(best>=1,"show open, terrain obstruction and range on a single live trace")
	if best<=0: return
	var e:=InputEventMouseMotion.new()
	e.position=to
	ui._input(e)
	await process_frame
	await RenderingServer.frame_post_draw
	var path:=ProjectSettings.globalize_path("res://../work/approach/probe-limits.png")
	check(root.get_texture().get_image().save_png(path)==OK,"lane image")

# The two groups can finish the open encounter without taking a bend.
# At freight E, the last column has to maneuver around the parked hulls.
func parking_turn() -> bool:
	var s:=Junction.arrival(Main.Battle.MOVE,true)
	var b:=s._battle
	for i in Junction.LAST:
		b.step()
		for u in b.living:
			if not u.parking_route or u.waypoint+1>=u.route.size() or u.prev.distance_squared_to(u.pos)<=.01: continue
			var f:=s._snapshot(true)
			var j:int=f.squads.find(u.id)
			if j<0: continue
			check(f.turns.get(u.id,Vector2.INF)==u.route[u.waypoint],"parking display uses committed turn")
			return Overlay.stance(f,j)==4
	return false

func run():
	var ui:=Main.new(Main.Layout.CONTACT)
	root.add_child(ui)
	ui.set_process(false)
	ui.set_process_input(false)
	var start:Dictionary=ui.frame
	check(ui.live and ui.paused and start.tick==Drill.START,"start paused after warmup")
	check(ui.selected==[0] and not start.pilot,"control stays at group level")
	check(start.groups[0].mode==Main.Battle.ADVANCE and start.groups[0].line.size()==2,"initial objective")
	var sim:=Main.Session.new()
	var b:=sim._battle
	Drill.setup(b)
	var a=b.tactics.approach
	check(a.enabled==[true,true] and a.escort==[true,true] and a.relay==[true,true] and a.secure==[true,true],"both teams use live policy")
	check(sim._snapshot(false).pos==start.pos,"repeatable deployment")
	key(ui,KEY_C)
	check(ui.inspect_actions,"press C")
	key(ui,KEY_C,false)
	check(not ui.inspect_actions,"release C")
	key(ui,KEY_C)
	ui._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not ui.inspect_actions,"focus loss")
	ui.big_map=true
	key(ui,KEY_C)
	check(not ui.inspect_actions,"no overlay over full map")
	ui.big_map=false
	ui.popup="help"
	key(ui,KEY_C)
	check(not ui.inspect_actions,"no overlay over menus")
	ui.popup=""
	ui.air_mode=true
	key(ui,KEY_C)
	check(not ui.inspect_actions,"no overlay over air orders")
	ui.air_mode=false
	check(ui.pending.is_empty() and ui.frame.tick==Drill.START and ui.paused,"C issues no orders or time advance")
	key(ui,KEY_SPACE)
	check(not ui.paused,"unpause")
	key(ui,KEY_SPACE)
	ui.message=""
	key(ui,KEY_C)
	var privacy:=true
	var dual:=0
	var saw_bend:=false
	var saw_guard:=false
	var saw_support:=false
	var correct:=true
	# Follow the same 245 ticks as the encounter test. The foot teams
	# now reach contact well after the lead vehicles.
	for tick in range(Drill.START+1,246):
		b.step()
		var snapshot:=sim._snapshot(true)
		var blue:={}
		for g in snapshot.groups:
			if g.team==1:
				if g.line.size(): privacy=false
				continue
			var counts:=[0,0,0,0,0,0]
			var actual_shots:=0
			for j in range(g.first,g.end):
				blue[snapshot.squads[j]]=true
				var stance:=Overlay.tally(counts,snapshot,j)
				if stance==2: saw_guard=true
				if stance==4: saw_bend=true
				if stance==5: saw_support=true
				if snapshot.states[j]==0 and snapshot.tick-snapshot.actions[j].w<=2:
					actual_shots+=1
					if stance in [1,2,4,5]: dual+=1
			if counts[3]!=actual_shots: correct=false
		for id in snapshot.screening:
			if not blue.has(id) or not blue.has(snapshot.screening[id]): privacy=false
		for id in snapshot.turns:
			if not blue.has(id): privacy=false
		for id in snapshot.approach:
			if not blue.has(id): privacy=false
		for id in snapshot.observers:
			if not blue.has(id): privacy=false
		if tick not in [91,104,134,154]: continue
		ui.frame=snapshot
		ui.interp=1.
		for zoom in [5.15,.5]:
			ui.field.scale_factor=zoom
			ui.field.reframe()
			ui.refresh()
			await process_frame
			if DisplayServer.get_name()!="headless": await RenderingServer.frame_post_draw
			check((ui.field.hover_count>0)==(zoom>=2.6),"scale and marker filter")
			if tick==104 and zoom>2.6:
				await probe(ui)
			for i in ui.field.hover_count:
				if not blue.has(snapshot.squads[ui.field.hover_ids[i]]): privacy=false
	check(privacy,"friendly intent only")
	check(saw_guard,"visible cover")
	check(saw_support,"visible support")
	check(saw_bend or parking_turn(),"visible detour")
	check(dual>0 and correct,"shots are counted exactly once even while covering or moving")
	key(ui,KEY_C,false)
	check(ui.selected==[0] and ui.pending.is_empty() and not ui.session.busy,"no impact on selection, controls or worker")
	print("COORDINATION checks ",checks," failures ",errors," overlapping shots ",dual)
	ui.queue_free()
	await process_frame
	quit(int(errors>0))
