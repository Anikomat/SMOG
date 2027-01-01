extends SceneTree
const Capture=preload("res://tests/capture.gd")
const Main=preload("res://view/main.gd")
const Session=Main.Session
const C=Main.Battle.Catalog
const Era=Main.Era
var ui:Main
var failures:=0
var checks:=0
var capture:=false

func _init():
	call_deferred("test")

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func frame():
	await process_frame
	await RenderingServer.frame_post_draw

func flush():
	for i in 120:
		await process_frame
		if ui.pending.is_empty() and not ui.session.busy: break
	check(ui.pending.is_empty() and not ui.session.busy,"thread sync")
	await frame()

func photo(name:String):
	if not capture: return
	ui.queue_redraw()
	await frame()
	check(Capture.save(root,"air_ui",name),"capture "+name)

func click(at:Vector2,key:=MOUSE_BUTTON_LEFT):
	for press in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=at
		e.pressed=press
		e.button_index=key
		ui._input(e)

func keypress(key:int):
	var e:=InputEventKey.new()
	e.keycode=key
	e.pressed=true
	ui._input(e)

func button(id:String,val:=0):
	for item in ui.buttons:
		if item[1]==id and item[2]==val:
			click(item[0].get_center())
			return
	check(false,"missing button %s %s"%[id,val])

func hover(v:Vector2):
	var e:=InputEventMouseMotion.new()
	e.position=v
	ui._input(e)

func read_reticle(at:Vector2,tint:Color) -> int:
	var image:=root.get_texture().get_image()
	var pixels:=Vector2(image.get_size())/Main.Hud.WINDOW
	var found:=0
	for x in [-8,8]:
		for y in [-8,8]:
			var color:=image.get_pixelv(Vector2i((at+Vector2(x,y))*pixels))
			if absf(color.r-tint.r)+absf(color.g-tint.g)+absf(color.b-tint.b)<.16:
				found+=1
	return found

func check_reticle():
	# Exercise the actual draw path with a temporary local contact. Neither
	# the pilot nor the simulation receives these display-only coordinates.
	var plane:Dictionary=ui.frame.air.planes[0]
	var point:=ui.field.world(Vector2(508,403))
	var at:=ui.field.screen(point)
	check(plane.flight==ui.air_panel.selected,"checking selected aircraft")
	plane.strike=point
	for aa in [true,false]:
		plane.flak=aa
		ui.queue_redraw()
		await frame()
		check(read_reticle(at,ui.GOLD if aa else ui.RED)==4,"all strike brackets, AA=%s"%aa)
	plane.erase("strike")
	plane.erase("flak")
	ui.queue_redraw()
	await frame()
	check(read_reticle(at,ui.RED)<2 and read_reticle(at,ui.GOLD)<2,"reticle clears with lost contact")

func check_expendables():
	# Exercise the two render paths on a paused snapshot only.
	var view:=ui.field
	var center:=view.world(Vector2(492,529))
	var air:Dictionary=ui.frame.air
	var origin:=Vector3(center.x,center.y,C.STRIKE_RUN/C.Pace.METRES)
	var before:int=view.volume.particles.streaks.count if view.volume else 0
	air.decoys.append({"tick":ui.frame.tick-4,"origin":origin,"velocity":Vector2(89,0),"heading":0.})
	ui.queue_redraw()
	await frame()
	check(not view.volume or view.volume.particles.streaks.count>=before+18,"six decoys with luminous heads and trails")
	air.decoys.pop_back()
	ui.queue_redraw()
	await frame()
	check(not view.volume or view.volume.particles.streaks.count==before,"expired decoys clear their geometry")

func test():
	capture=Capture.enabled()
	ui=Main.new()
	root.add_child(ui)
	await frame()
	await frame()
	check(ui.frame.air.crews.is_empty() and ui.frame.pos.is_empty(),"empty start")
	check(ui.session._battle.air.director.available,"deployed policy loaded")
	await photo("land")
	button("tab",1)
	await frame()
	hover(ui.Hud.tile(2).get_center())
	await photo("armour")
	button("card",Era.sku(2,2))
	await flush()
	button("tab",2)
	await frame()
	hover(ui.Hud.tile(2).get_center())
	await photo("flak")
	button("card",Era.sku(20,0))
	await flush()
	button("card",19)
	await flush()
	button("tab",3)
	await frame()
	check(ui.air_mode and ui.page==3,"new air category")
	button("card",18)
	await flush()
	button("tab",2)
	await frame()
	check(not ui.air_mode and ui.page==2,"ground tab dismisses air overlay")
	var g:=ui.player()
	check(g.pending[Era.sku(2,2)]==1 and g.pending[Era.sku(20,0)]==1 and g.pending[18]==1 and g.pending[19]==1,"mixed land queue")
	keypress(KEY_Y)
	await frame()
	check(ui.air_mode and ui.mode==0,"air tab")
	hover(ui.Hud.tile(1).get_center())
	await photo("purchase")
	button("jet_buy",3)
	await flush()
	var first:int=ui.air_panel.selected
	check(first>=0 and ui.frame.air.crews.size()==1 and not ui.air_panel.armed,"select purchased flight")
	button("jet_task",C.CAP)
	await flush()
	var f:Dictionary=ui.frame.air.crews[0]
	check(f.task==C.CAP and not ui.air_panel.armed,"CAP with no map click")
	await photo("global")
	var mixed:=f.duplicate(true)
	for state in [Main.AirPanel.Jet.RETURN,Main.AirPanel.Jet.SERVICE]:
		mixed.aircraft[1].state=state
		check(ui.air_panel.status(mixed)==Main.AirPanel.Jet.STATUS[state],"no ready label while wingman unavailable")
	button("jet_buy",1)
	await flush()
	check(ui.frame.air.crews[1].era==0 and ui.air_panel.task==C.INTERCEPT,"early interceptor")
	button("jet_task",C.INTERCEPT)
	await flush()
	check(ui.frame.air.crews[1].task==C.INTERCEPT,"interception without a sector")
	button("jet_buy",8)
	await flush()
	check(ui.air_panel.task==C.CAS and not ui.air_panel.armed,"selecting strike aircraft does not arm map input")
	hover(Vector2(619,462))
	var slot:Dictionary=ui.frame.air.crews[2].aircraft[0]
	check(slot.missiles==2 and slot.bombs==2 and slot.flares>0,"strike panel reports both weapon types and decoys")
	click(ui.field.screen(Vector2.ONE*ui.extent*.625))
	await flush()
	check(ui.frame.air.crews[2].task==C.NONE,"map click does not issue a mission")
	button("jet_task",C.CAS)
	await flush()
	check(ui.frame.air.crews[2].task==C.CAS and not ui.air_panel.armed,"one click enables global support")
	await photo("orders")
	click(ui.radar.position+ui.radar.size*Vector2(.875,.125))
	await flush()
	check(ui.frame.air.crews[2].task==C.CAS and ui.pending.is_empty(),"radar navigation keeps support active")
	button("jet_select",first)
	await frame()
	button("jet_task",C.INTERCEPT)
	await frame()
	click(ui.radar.position+ui.radar.size*Vector2(.125,.875))
	await flush()
	check(ui.frame.air.crews[0].task==C.INTERCEPT,"radar pans without retasking global flight")
	button("jet_recall")
	await flush()
	check(ui.frame.air.crews[0].task==0 and ui.frame.air.crews[1].task==C.INTERCEPT,"recall single flight")
	button("jet_task",C.CAP)
	await frame()
	click(ui.radar.position+Vector2(79,83))
	await flush()
	keypress(KEY_A)
	check(ui.mode==0,"no land order in air view")
	keypress(KEY_TAB)
	await frame()
	check(ui.big_map,"expanded radar")
	await photo("radar")
	keypress(KEY_ESCAPE)
	await frame()
	check(ui.air_mode and not ui.big_map,"escape big map")
	ui.session.request([],true)
	await flush()
	check(ui.frame.air.crews[0].waiting==C.FORMATION-1 and ui.frame.air.planes.size()==1,"only one plane on the field while the rest have gates")
	for j in range(1,C.FORMATION):
		var seat:Dictionary=ui.frame.air.crews[0].aircraft[j]
		check(seat.delay>0 and seat.gate.is_finite() and seat.approach.length()>.99,"planned gate and heading")
	ui.act("fit")
	await frame()
	await photo("ingress")
	await check_reticle()
	await check_expendables()
	click(Vector2(501,302),MOUSE_BUTTON_RIGHT)
	check(not ui.air_mode,"right button exits air planner")
	ui.act("run")
	for i in 240:
		if ui.frame.tick>=15: break
		ui.credit=.2
		await process_frame
	ui.act("run")
	await flush()
	check(ui.frame.air.planes.size()>=2 and ui.frame.air.crews[0].sorties==C.FORMATION,"unpaused queue launches")
	check(ui.player().deployed[18]==1,"helicopter in battle group")
	ui.field.center=ui.field.project(Vector2(40,789))
	ui.field.scale_factor=3.28
	ui.field.reframe()
	ui.refresh()
	await photo("entry")
	keypress(KEY_Y)
	await frame()
	await photo("airfield")
	var ledger:Dictionary=ui.frame.ledger
	check(ledger.land>0 and ledger.air>0 and not ledger.policy,"player spend breakdown")
	if ui.session._battle.economy.available:
		keypress(KEY_P)
		await flush()
		ui.act("run")
		for i in 360:
			if ui.frame.ledger.policy: break
			ui.credit=.2
			await process_frame
		ui.act("run")
		await flush()
		hover(ui.Hud.BALANCE.get_center())
		check(ui.frame.pilot and ui.frame.ledger.policy and ui.frame.ledger.reserve>0,"AI budget tooltip")
		await photo("treasury")
		keypress(KEY_P)
		await flush()
		check(not ui.frame.ledger.policy,"release AI budget immediately")
	print("AIR HUD checks ",checks," failures ",failures)
	quit(int(failures>0))
