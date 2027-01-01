extends SceneTree
const Capture=preload("res://tests/capture.gd")
const Main=preload("res://view/main.gd")
const Exercise=preload("res://tests/fixtures/field_view.gd")
const B=Main.Battle
const R=B.Reinforcements
const C=B.Catalog
var ui:Main
var errors:=0
var checks:=0
var capture:=false

func _init():
	capture=Capture.enabled()
	call_deferred("run")

func check(value:bool,label:String):
	checks+=1
	if not value:
		printerr("HUD failed ",label)
		errors+=1

func frame():
	await process_frame
	await RenderingServer.frame_post_draw

func sync():
	for i in 180:
		await process_frame
		if ui.pending.is_empty() and not ui.session.busy: break
	check(ui.pending.is_empty() and not ui.session.busy,"session drain")
	await frame()

func photo(name:String):
	ui.cursor=Vector2(1170,656)
	ui.queue_redraw()
	await frame()
	if capture:
		check(Capture.save(root,"ingame_ui",name),"capture "+name)

func key(code:int):
	var e:=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	ui._input(e)

func button(action:String,value:=-1):
	for item in ui.reversed_buttons():
		if item[1]!=action or (value!=-1 and item[2]!=value): continue
		var e:=InputEventMouseButton.new()
		e.position=item[0].get_center()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=true
		ui._input(e)
		e.pressed=false
		ui._input(e)
		check(true,action)
		return
	check(false,"missing action "+action)

func mouse(at:Vector2,pressed:bool,button_index:=MOUSE_BUTTON_LEFT):
	var e:=InputEventMouseButton.new()
	e.position=at
	e.button_index=button_index
	e.pressed=pressed
	ui._input(e)

func orders():
	var p:=Vector2(612,390)
	var aim:Vector2=ui.field.world(p)
	key(KEY_A)
	mouse(p,true)
	mouse(p,false,MOUSE_BUTTON_WHEEL_UP)
	check(ui.drag==2,"a wheel release cannot finish an order")
	mouse(p,false)
	await sync()
	var order:PackedVector2Array=ui.player().line
	check(ui.player().mode==2 and order.size()==2,"single tap advance")
	if order.size()==2:
		check(order[0].lerp(order[1],.5).distance_to(aim)<1. and order[0].distance_to(order[1])>=70.,"tap centres frontage")
		var axis:Vector2=ui.player().center.direction_to(aim)
		check(absf(axis.dot(order[0].direction_to(order[1])))<.01,"line across the march")
	key(KEY_D)
	mouse(p,true,MOUSE_BUTTON_RIGHT)
	mouse(p+Vector2(.1,0),false,MOUSE_BUTTON_RIGHT)
	await sync()
	order=ui.player().line
	check(ui.player().mode==3 and order.size()==2 and order[-1].distance_to(aim)<1.,"tiny drag gives a final corridor")
	key(KEY_A)
	mouse(p,true)
	key(KEY_ESCAPE)
	mouse(p,false)
	await sync()
	check(ui.player().line==order and ui.mode==0,"escape cancels draft only")
	key(KEY_D)
	mouse(p,true)
	var move:=InputEventMouseMotion.new()
	move.position=p+Vector2(98,47)
	ui._input(move)
	mouse(p,false)
	await sync()
	order=ui.player().line
	check(order.size()==3 and order[0]==order[2],"returning to start preserves a painted loop")
	mouse(p,true,MOUSE_BUTTON_RIGHT)
	mouse(p,false,MOUSE_BUTTON_RIGHT)
	await sync()
	check(ui.player().mode==1 and ui.player().line.size()==1,"plain right click still moves")
	var edge:=Vector2(Main.Hud.FIELD.x-1,385)
	mouse(edge,true,MOUSE_BUTTON_RIGHT)
	mouse(edge,false,MOUSE_BUTTON_RIGHT)
	check(ui.pending.size()==1 and ui.pending[0][0]=="order","reclaimed strip issues map orders")
	await sync()
	edge.x+=1
	mouse(edge,true,MOUSE_BUTTON_RIGHT)
	mouse(edge,false,MOUSE_BUTTON_RIGHT)
	check(ui.pending.is_empty() and ui.drag<0,"first sidebar pixel cannot order the group")

func run():
	ui=Main.new()
	root.add_child(ui)
	await frame()
	await frame()
	key(KEY_N)
	await photo("maps")
	check(ui.popup=="newMap","map browser")
	key(KEY_ESCAPE)
	key(KEY_B)
	await frame()
	check(ui.popup=="formations","kit hotkey")
	button("kit_select",3)
	await photo("formations")
	var price:=ui.group_panel.cost(ui.session.data,B.Deployment.Formation.pack(ui.session.data,3,ui.era))
	button("kit_add")
	await sync()
	check(ui.popup.is_empty() and ui.player().size==Main.Battle.Deployment.Formation.SIZE and ui.frame.money==B.OPENING_DEFAULT-price,"purchase full first group")
	await orders()
	var trial:Dictionary=ui.player().duplicate()
	var flags=ui.signals
	check(flags.state(trial)==flags.DEPLOY,"a fresh group is deploying, never marked as a loss")
	trial.queued=0
	trial.fresh=0
	trial.losses=trial.size
	check(flags.state(trial)==flags.BUILD,"empty automatic roster requests paid refills")
	trial.replenish=false
	check(flags.state(trial)==flags.MISSING,"empty roster with purchases paused")
	check(ui.player().lift.x>0 and ui.player().lift.x<=ui.player().lift.y,"visible transport capacity")
	key(KEY_B)
	await frame()
	button("kit_select",1)
	await frame()
	button("kit_new")
	await sync()
	check(ui.player().id==2 and ui.player().size==Main.Battle.Deployment.Formation.SIZE and ui.group(0).size==Main.Battle.Deployment.Formation.SIZE,"new group post-select")
	check(ui.player().number==2 and ui.group(0).number==1,"friendly numbers independent of enemy IDs")
	ui.selected=[0,2]
	key(KEY_L)
	await frame()
	ui.pending.append(["feed",0,false])
	ui.pending.append(["replenish",2,false])
	await sync()
	check(ui.group_panel.common(ui,"feed")==null and ui.group_panel.common(ui,"replenish")==null,"mixed services")
	button("feed")
	button("replenish")
	await sync()
	check(ui.group_panel.common(ui,"feed")==true and ui.group_panel.common(ui,"replenish")==true,"multi enable")
	button("feed")
	button("replenish")
	await sync()
	check(ui.group_panel.common(ui,"feed")==false and ui.group_panel.common(ui,"replenish")==false,"multi disable")
	button("feed")
	button("replenish")
	button("car_lift")
	await sync()
	check(ui.group_panel.common(ui,"car_lift")==false,"pause organic rides")
	button("car_lift")
	button("priority",2)
	button("tempo",0)
	button("density",2)
	await sync()
	for id in ui.selected:
		check(ui.group(id).priority==2 and ui.group(id).tempo==0 and ui.group(id).density==2,"multiple group settings")
	button("release")
	await sync()
	await photo("service")
	key(KEY_L)
	key(KEY_Y)
	await frame()
	button("jet_buy",3+C.STRIKER)
	await sync()
	button("jet_priority")
	button("jet_auto")
	await sync()
	check(ui.frame.air.crews.size()==1 and ui.frame.air.crews[0].priority==2 and not ui.frame.air.crews[0].auto,"air priority and toggle")
	button("jet_auto")
	await sync()
	await photo("air")
	ui.queue_free()
	await frame()
	ui=Exercise.new(Exercise.Layout.CONTACT)
	root.add_child(ui)
	await frame()
	await frame()
	for i in 60:
		if not ui.frame.tracks.is_empty() and not ui.frame.intent.is_empty(): break
		ui.session.request([],true)
		await sync()
	ui.selected=[0]
	ui.interp=1.
	ui.field.present(ui.frame,ui.interp)
	ui.group_roster.folded=false
	ui.group_roster.dirty=true
	await photo("selection")
	print("selection brackets ",ui.signals.brackets," arrows ",ui.signals.arrows," links ",ui.signals.links," contacts ",ui.frame.tracks.size())
	check(ui.signals.brackets>=ui.player().count and ui.signals.arrows>0 and ui.signals.links>0,"selection and contact visualization")
	ui.field.scale_factor=1.75
	ui.field.reframe()
	ui.field.present(ui.frame,ui.interp)
	await photo("selection_far")
	check(ui.signals.brackets>0 and ui.signals.arrows>0,"zoomed out group orders")
	var hover:Rect2=Rect2(ui.group_boxes[0].position+Vector2(16,-20),Vector2(55,17))
	for box in ui.buttons:
		if box[0].position.y>=740 and box[0].position.y<ui.STRIP_Y and box[1]!="select":
			check(not hover.intersects(box[0]),"floating badge clear of "+box[1])
	ui.cursor=hover.get_center()
	ui.queue_redraw()
	await frame()
	check(ui.signals.tooltip.contains("补员") and ui.signals.tooltip.contains("01"),"status tooltip")
	key(KEY_L)
	await photo("logistics")
	check(ui.show_service and not ui.group_roster.area.intersects(ui.group_panel.rect),"service clears roster")
	ui.selected=[]
	ui.refresh()
	await frame()
	check(ui.signals.brackets==0 and ui.signals.links==0,"unselect removes marks")
	ui.queue_free()
	await frame()
	print("INGAME UI checks ",checks," failures ",errors)
	quit(int(errors>0))
