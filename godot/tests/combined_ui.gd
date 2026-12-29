extends SceneTree
const Main=preload("res://view/main.gd")
var ui:Main
var errors:=0
var checks:=0

func _init():
	call_deferred("run")

func expect(ok:bool,note:String):
	checks+=1
	if not ok:
		printerr("FAIL ",note)
		errors+=1

func frame(name:=""):
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	if name!="" and "--save" in OS.get_cmdline_user_args():
		var dir:=ProjectSettings.globalize_path("res://../work/combined")
		DirAccess.make_dir_recursive_absolute(dir)
		expect(root.get_texture().get_image().save_png(dir+"/"+name+".png")==OK,"capture "+name)

func click(p:Vector2,button:=MOUSE_BUTTON_LEFT):
	for press in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=p
		e.button_index=button
		e.pressed=press
		ui._input(e)

func done():
	for n in 160:
		await process_frame
		if ui.pending.is_empty() and not ui.session.busy: return
	expect(false,"session worker timeout")

func run():
	ui=Main.new()
	root.add_child(ui)
	ui.set_process_input(false)
	await frame()
	await frame("opening")
	for glyph in "初始资金乘车驻楼楼体减伤驻扎反坦克弹枪线碰撞碾压误杀":
		expect(ui.font.has_char(glyph.unicode_at(0)),"missing HUD glyph "+glyph)
	expect(ui.group_roster.folded,"roster folded")
	expect(ui.frame.opening==2160 and ui.income==1.,"default funds and income")
	for button in ui.buttons: expect(button[1] not in ["expand","fit","plus","minus"],"no map toolbar")
	click(Vector2(1365,257))
	await done()
	expect(ui.frame.opening==3600 and ui.frame.money==3600.,"funding slider")
	click(Vector2(1335,227))
	await done()
	expect(ui.income==2. and ui.frame.opening==3600,"independent income")
	await frame("budget")
	click(Vector2(1412,208))
	await done()
	expect(ui.frame.opening==2160 and ui.income==1.,"default reset")
	click(Vector2(584,361))
	await frame()
	expect(ui.selected.is_empty() and not ui.group_roster.area.has_area(),"empty click cancels selected group")
	await frame("cleared")
	ui.set_process(false)
	var sim:=Main.Session.new()
	var b=sim._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var props=b.environment.props
	var home:=-1
	for id in props.kind.size():
		if props.kind[id]!=props.HOUSE: continue
		var p:Vector2=props.pos[id]
		if p.distance_to(Vector2(b.map.extent,b.map.extent)*.5)<345.:
			home=id
			break
	expect(home>=0,"authored residential location")
	if home<0:
		quit(1)
		return
	var at:Vector2=props.pos[home]
	var group=b.groups[0]
	group.roster=[7,0,1,2,8,5]
	group.size=group.roster.size()
	for i in group.size:
		b.spawn(group,group.roster[i],at+[Vector2(-6,0),Vector2(-44,-15),Vector2(-46,-10),Vector2(-12,20),Vector2(29,5),Vector2(-35,9)][i])
	for tick in 60: b.step()
	ui.frame=sim._snapshot(false)
	ui.selected=[0]
	ui.live=true
	ui.interp=1.
	ui.field.center=ui.field.project(at)
	ui.field.reframe()
	ui.field.zoom_at(Vector2(630,450),3.2)
	ui.refresh()
	await frame()
	await frame("village")
	var record:Dictionary=ui.frame.groups[0]
	expect(record.housed>0 and not ui.frame.indoor.is_empty(),"in-building soldiers")
	expect(record.anchor_row>=0 and ui.badge_point(record)==ui.row_screen(record.anchor_row),"badge follows closest body")
	click(ui.group_roster.area.get_center())
	await frame("roster")
	expect(not ui.group_roster.folded and ui.group_roster.totals.people==record.people,"headcounts in expanded roster")
	ui.cursor=Vector2(1409,188)
	await frame("account")
	var room=ui.frame.indoor.values()[0]
	ui.field.scale_factor=9.
	ui.field.center=ui.field.project(room.pos)
	ui.field.reframe()
	ui.refresh()
	ui.cursor=ui.roof_point(room)+Vector2(2,3)
	ui.conditions.inspect=true
	for n in 9: await frame()
	await frame("house")
	expect(ui.field.landscape.pick(ui.cursor)==room.house,"pick occupied roof")
	expect(ui.field.world(ui.cursor).distance_to(room.pos)>1.,"roof differs from terrain ray")
	ui.pending.clear()
	click(ui.cursor,MOUSE_BUTTON_RIGHT)
	expect(ui.pending.size()==1 and ui.pending[0][0]=="order" and ui.pending[0][3][0]==room.pos,"right click roof targets correct building")
	ui.pending.clear()
	ui.conditions.inspect=false
	ui.selected.clear()
	var edge:=ui.roof_point(room)+Vector2(-23,0)
	expect(ui.field.landscape.pick(edge)==room.house,"off-centre roof sample")
	click(edge)
	expect(ui.selected==[room.group],"click the roof outside its glyph to select the garrison")
	await frame("house-crew")
	var key:=InputEventKey.new()
	key.keycode=KEY_C
	key.pressed=true
	ui._input(key)
	expect(ui.inspection_key.x==ui.frame.squads[room.row],"inspect a living member from the roof")
	ui.cursor+=Vector2(294,142)
	await frame("house-fire")
	key.pressed=false
	ui._input(key)
	ui.popup="help"
	await frame("orders_help")
	ui.popup=""
	ui.cursor=Vector2(845,594)
	ui.air_mode=true
	await frame("air-desk")
	# Camera memory fades over simulation ticks. A display afterimage
	# must never authorize a new terrain observation behind the fog.
	var p:=Vector2(41.,56.)
	var hex:=Main.Field.Hex.at(p)
	var s:int=b.time+1
	var fog:Dictionary={"tick":s,"zones":ui.frame.zones,"pos":[p],"sprites":[0],"sight":[32],"squads":[0]}
	ui.field.reveal(fog)
	expect(ui.field.landscape.visible_here(p),"current sight")
	fog.pos.clear()
	var prior:=1.
	for i in range(1,8):
		fog.tick=s+i
		ui.field.reveal(fog)
		var level:float=ui.field.fog.get_pixelv(hex).r
		expect(level<prior and not ui.field.landscape.visible_here(p),"fade without observation "+str(i))
		prior=level
	expect(absf(prior-.38)<.005,"fades to explored")
	fog.tick=0
	ui.field.reveal(fog)
	expect(ui.field.fog.get_pixelv(hex).r==0.,"new game clears sensor trail")
	print("UI checks ",checks," failures ",errors)
	ui.queue_free()
	await process_frame
	quit(int(errors>0))
