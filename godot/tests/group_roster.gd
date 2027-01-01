extends SceneTree
const Capture=preload("res://tests/capture.gd")
const Main=preload("res://view/main.gd")
const Drill=preload("res://tests/fixtures/approach.gd")
const Era=Main.Era
const Signals=preload("res://view/group_signals.gd")
var ui:Main
var checks:=0
var failures:=0
var save:=false

func _init():
	call_deferred("run")

func check(condition:bool,what:String):
	checks+=1
	if not condition:
		failures+=1
		printerr("FAIL ",what)

func frame(name:=""):
	ui.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	if save and name!="":
		check(Capture.save(root,"group_roster",name),"capture "+name)

func position(sim,ids:Array):
	ui.frame=sim._snapshot(false)
	ui.selected=ids
	ui.refresh()

func pointer(p:Vector2,button:MouseButton):
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=p
		e.button_index=button
		e.pressed=pressed
		ui._input(e)

func button(event:String,value:int) -> Rect2:
	for hit in ui.buttons:
		if hit[1]==event and hit[2]==value: return hit[0]
	check(false,"button "+event)
	return Rect2()

func row(sku:int) -> Dictionary:
	for r in ui.group_roster.rows:
		if r.sku==sku: return r
	return {}

func counters():
	var table=ui.group_roster
	var front:=0
	var pending:=0
	var planned:=0
	var people:=0
	for g in ui.frame.groups:
		if g.team or g.id not in ui.selected: continue
		front+=g.front
		pending+=g.incoming
		planned+=g.size
		people+=g.people
	for r in table.rows:
		check(r.front+r.pending+r.missing==r.target and r.missing>=0,"row conservation "+str(r.sku))
	check(table.totals.front==front and table.totals.pending==pending,"totals across statuses")
	check(table.totals.people==people and table.totals.target==planned,"headcount and establishment")

func run():
	save=Capture.enabled()
	ui=Main.new()
	root.add_child(ui)
	ui.set_process_input(false)
	await frame()
	var table:=ui.group_roster
	check(table.rows.is_empty() and table.area.has_area() and table.group_count==1,"selected empty group")
	check(table.folded and table.area.size.y==table.HEAD,"starts collapsed")
	pointer(table.area.get_center(),MOUSE_BUTTON_LEFT)
	await frame()
	check(not table.folded,"open by title")
	ui.act("buy",2)
	for i in 180:
		await process_frame
		if not ui.session.busy and ui.pending.is_empty(): break
	await frame()
	check(ui.paused and table.totals.pending==1 and table.totals.front==0 and table.totals.missing==0,"purchase while paused refreshes same tick")
	counters()
	ui.set_process(false)
	var sim:=Main.Session.new()
	var b=sim._battle
	# Take the casualty snapshot between the one-second admission passes.
	# The only two rotating squads have explicit service orders below.
	b.time=1
	var g=b.groups[0]
	g.label="装甲先遣群"
	var old:=Era.sku(2,0)
	var next:=Era.sku(2,2)
	g.roster=[0,0,0,0,1,2,2,old,next,5,18,20]
	g.size=g.roster.size()
	for i in g.size:
		var u=b.spawn(g,g.roster[i],g.entry+Vector2(62,i*12-72))
		if i==0:
			u.people.health[0]=0
			u.people.alive-=1
		if i in [1,5]: b.rotation.request(b,g,u,Main.Battle.Rotation.GATE)
		if i==2: u.hp=0.
		if i==5:
			u.pos=u.goals[0]
			b.rotation.send_back(b,g,u)
		if i==6:
			u.people.health[1]=0
			u.people.alive-=1
	b.recover()
	check(g.units[1].state==Main.Battle.Rotation.OUTBOUND and g.units[4].state==Main.Battle.Rotation.RETURNING,"outbound and return routes")
	check(b.buy(g,[0,2]),"mixed groups purchase")
	var g2=b.create(0,"机步群",1)
	check(b.buy(g2,[0,0,7]),"second queue")
	var enemy=b.spawn(b.groups[1],4,b.groups[1].entry)
	enemy.seen=10
	position(sim,[0])
	await frame("roster-mixed")
	check(table.rows.size()==8 and table.pages==1,"eight distinct models")
	check(row(old).target==1 and row(next).target==1 and row(2).target==3,"three generations separated")
	print("Roster sample ",row(0))
	check(row(0).front==3 and row(0).pending==1 and row(0).missing==1 and row(0).target==5,"infantry counts")
	check(row(0).people==3*ui.session.data.units[0].seats-1,"one casualty does not erase a squad")
	check(row(2).people==2*ui.session.data.units[2].seats-1 and row(2).pending==1 and row(2).front==2,"vehicle crews counted once")
	check(row(18).target==1 and row(20).target==1,"helicopter and air defence in ground roster")
	check(row(4).is_empty(),"visible enemy not in book")
	counters()
	ui.act("tab",1)
	await frame()
	check(row(next).target==1 and row(old).target==1 and row(2).target==3,"market pages do not filter roster")
	ui.act("service")
	await frame("roster-service")
	check(not button("feed",0).intersects(table.area),"service separate from list")
	ui.act("service")
	var location:Vector2=table.area.position+Vector2(45,55)
	var zoom:=ui.field.scale_factor
	var center:=ui.field.center
	for key in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_WHEEL_DOWN]:
		pointer(location,key)
	check(ui.drag<0 and ui.pending.is_empty() and ui.selected==[0] and ui.field.center==center and ui.field.scale_factor==zoom,"no click through to map")
	await frame("roster-hover")
	var fold:=button("group_roster",0)
	pointer(fold.get_center(),MOUSE_BUTTON_LEFT)
	await frame()
	check(table.folded and table.area.size.y==table.HEAD,"fold")
	pointer(button("group_roster",0).get_center(),MOUSE_BUTTON_LEFT)
	await frame()
	check(not table.folded and table.area.size.y>170,"unfold")
	# A paid replacement moves from missing to pending, with a fixed target.
	g.fund(0)
	position(sim,[0])
	await frame()
	check(row(0).missing==0 and row(0).pending==2 and row(0).target==5,"paid replacement")
	for n in 9: b.create(0,"预备群",1)
	ui.selected=[0,g2.id]
	ui.cursor=Vector2.ZERO
	await frame("roster-aggregate")
	check(table.group_count==2 and table.totals.target==17 and row(0).pending==4,"multi-select aggregate")
	check(table.pages==2 and table.page==0,"paging")
	counters()
	var rail:=Rect2(Vector2.ZERO,ui.field.SIZE)
	for hit in ui.buttons:
		if hit[1] in ["prev","next","create"] or (hit[1]=="select" and hit[0].position.y==ui.STRIP_Y):
			check(rail.encloses(hit[0]) and not table.area.intersects(hit[0]),"group rail unobstructed")
	var stationary:=table.area
	pointer(location,MOUSE_BUTTON_WHEEL_DOWN)
	await frame("roster-page")
	check(table.page==1 and ui.field.scale_factor==zoom and table.area==stationary,"last page stays anchored")
	pointer(button("group_roster",-1).get_center(),MOUSE_BUTTON_LEFT)
	await frame()
	check(table.page==0,"previous button")
	pointer(button("group_roster",1).get_center(),MOUSE_BUTTON_LEFT)
	await frame()
	check(table.page==1,"next button")
	pointer(ui.group_boxes[g2.id].get_center(),MOUSE_BUTTON_LEFT)
	await frame()
	check(ui.selected==[g2.id] and table.page==0 and table.totals.pending==3 and table.rows.size()==2,"select from bottom card")
	ui.big_map=true
	await frame()
	check(not table.area.has_area(),"full map hides roster")
	ui.big_map=false
	ui.air_mode=true
	await frame()
	check(not table.area.has_area(),"air commands hide roster")
	ui.air_mode=false
	ui.popup="help"
	await frame()
	check(not table.area.has_area(),"modal hides roster")
	ui.popup=""
	ui.selected=[0,1]
	await frame()
	check(table.group_count==1 and row(4).is_empty(),"reject enemy snapshot even with invalid selection")
	g2.alive=false
	position(sim,[g2.id])
	await frame()
	check(ui.selected.is_empty() and not table.area.has_area() and table.rows.is_empty(),"losing a group does not select another")
	# Purchase every ground SKU at once and let the actual gate release
	# the first two vehicles/squads. Distinct seat/slot rows stay stable.
	var broad:=Main.Session.new()
	var bb=broad._battle
	bb.pilot=[false,false]
	bb.money[0]=100000.
	var all:=range(bb.data.units.size())
	var selected_groups:=[]
	for start in range(0,all.size(),Main.Battle.Group.LIMIT):
		var group=bb.groups[0] if start==0 else bb.create(0,"",1)
		check(bb.buy(group,all.slice(start,start+Main.Battle.Group.LIMIT)),"queue catalogue section")
		selected_groups.append(group.id)
	position(broad,[0])
	await frame()
	ui.act("buy",0)
	table.adjust(ui,0,1)
	check(ui.pending.is_empty() and ui.free_slots(ui.player())==0,"single and roster purchases blocked at capacity")
	ui.act("formations")
	ui.act("kit_add")
	check(ui.popup=="formations" and not ui.group_panel.notice.is_empty() and ui.pending.is_empty(),"oversized kit stays in browser")
	ui.popup=""
	position(broad,selected_groups)
	await frame()
	check(table.totals.front==0 and table.totals.pending==all.size() and table.pages==ceili(float(all.size())/table.PAGE),"all generations")
	var order:Array=table.rows.map(func(r):return r.sku)
	var seen:={}
	for index in table.pages:
		check(table.page==index and table.area==stationary,"stay on page")
		for i in range(index*table.PAGE,mini(table.rows.size(),(index+1)*table.PAGE)):
			var r:Dictionary=table.rows[i]
			seen[r.sku]=true
			var m:Dictionary=bb.data.units[r.sku]
			check(ui.font.get_string_size(m.name,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=62,"model fits "+m.name)
		pointer(location,MOUSE_BUTTON_WHEEL_DOWN)
		await frame()
	check(seen.size()==all.size() and table.page==table.pages-1,"last wheel stop, no hidden models")
	for step in 5: bb.step()
	position(broad,selected_groups)
	await frame()
	check(table.totals.front==0 and table.totals.pending==all.size(),"assembly is not repair")
	check(ui.group(0).queued==Main.Battle.Group.LIMIT-2 and ui.group(0).assembling==2,"purchased vs assembled")
	counters()
	Main.Battle.Reinforcements.release(bb,bb.groups[0],true)
	bb.step()
	position(broad,selected_groups)
	await frame()
	check(table.totals.front==2 and table.totals.pending==all.size()-2 and table.totals.target==all.size(),"live edge deployment")
	check(row(0).front==1 and row(1).front==1 and row(0).pending==0 and row(1).pending==0,"pending to front")
	check(table.page==table.pages-1 and order==table.rows.map(func(r):return r.sku),"updates do not shuffle models")
	counters()
	ui.cursor=Vector2(-50,-50)
	var encounter:=Main.Session.new()
	Drill.setup(encounter._battle,134)
	position(encounter,[0])
	ui.live=true
	ui.era=Era.MID
	ui.message=""
	ui.interp=1.
	ui.field.scale_factor=8.
	ui.field.center=ui.field.project(Vector2(696,633))
	ui.field.reframe()
	ui.refresh()
	for i in 100:
		await process_frame
		if not ui.field.levels.is_processing() and i>=5: break
	await frame("group-roster")
	counters()
	# The number of combat casualties changes with tuning and the AI policy.
	var platoon=encounter._battle.groups[0]
	check(table.totals.target==10 and table.totals.missing==10-platoon.units.size(),"live casualties")
	var prior:int=table.totals.missing
	var live:int=table.totals.people
	for u in platoon.units:
		if u.ride!=null or u.rider!=null: continue
		u.hp=0.
		break
	encounter._battle.recover()
	position(encounter,[0])
	await frame()
	counters()
	check(table.totals.missing==prior+1 and table.totals.people<live,"subsequent losses reduce the available roster")
	await marching()
	badge_timing()
	print("GROUP ROSTER checks ",checks," failures ",failures)
	ui.queue_free()
	await process_frame
	quit(int(failures>0))

# Two friendly road columns far from the end of their orders. The second
# has an eight-vehicle tail separated by a gap, all already on the map.
func marching():
	var sim:=Main.Session.new()
	var b=sim._battle
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var groups:=[b.groups[0],b.create(0,"机步群",1)]
	groups[0].label="装甲群"
	for i in 2:
		var g=groups[i]
		var y:=566.+i*106.
		var kit:=[]
		for j in 20: kit.append(Era.sku(2 if j%3==0 else 1,Era.MID))
		g.expand(kit)
		for j in 20:
			var p:=Vector2(782.-(j/2)*19.-(92. if i==1 and j>=12 else 0.),y+(j%2)*11.+10.*sin(j*.4))
			b.spawn(g,kit[j],p,g.arrivals[0])
		b.issue(g,b.MOVE,PackedVector2Array([Vector2(1200,y)]))
	for tick in 8: b.step()
	ui.field.scale_factor=3.25
	ui.field.center=ui.field.project(Vector2(684,632))
	ui.field.reframe()
	position(sim,[0,groups[1].id])
	ui.ghosts.clear()
	for i in 100:
		await process_frame
		if not ui.field.levels.is_processing() and i>=5: break
	await frame("marching")
	counters()
	check(groups[0].joined_ratio()==1. and is_equal_approx(groups[1].joined_ratio(),.6),"20 joined, 12 joined and 8 detached")
	check(ui.group_roster.totals.front==32 and ui.group_roster.totals.pending==8,"marching strength on HUD")

func badge_timing():
	var f:=ui.frame.duplicate(false)
	var group:Dictionary=ui.player().duplicate()
	var peer:Dictionary=group.duplicate()
	peer.id=99
	f.groups=[group,peer,{"team":1}]
	f.tick=0
	var badges:=ui.signals
	badges.update(f)
	check(badges.displayed(group)==Signals.MARCH,"initial badge without delay")
	group.gathering=true
	peer.cut=true
	f.tick=1
	badges.update(f)
	for draw in 20: badges.update(f)
	check(badges.displayed(group)==Signals.MARCH,"paused refresh does not advance badge")
	f.tick=10
	badges.update(f)
	check(badges.displayed(group)==Signals.MARCH,"brief assembly ignored")
	group.gathering=false
	group.evading=group.front
	f.tick=11
	badges.update(f)
	check(badges.displayed(peer)==Signals.CUT and badges.displayed(group)==Signals.MARCH,"per-group delay and candidate restart")
	f.tick=21
	badges.update(f)
	check(badges.displayed(group)==Signals.COVER,"stable cover after two seconds")
	group.cut=true
	group.gathering=true
	group.engaged=1
	badges.update(f)
	check(badges.displayed(group)==Signals.FIRE,"combat immediately wins over supply, gathering and cover")
	group.engaged=0
	f.tick=22
	badges.update(f)
	f.tick=31
	badges.update(f)
	check(badges.displayed(group)==Signals.FIRE,"combat exit must stabilize")
	group.engaged=1
	badges.update(f)
	group.engaged=0
	f.tick=32
	badges.update(f)
	f.tick=41
	badges.update(f)
	check(badges.displayed(group)==Signals.FIRE,"renewed fire cancels pending exit")
	f.tick=42
	badges.update(f)
	check(badges.displayed(group)==Signals.CUT,"stable combat exit")
	f.groups=[]
	badges.update(f)
	group.cut=false
	group.gathering=false
	group.evading=0
	f.groups=[group]
	badges.update(f)
	check(badges.displayed(group)==Signals.MARCH,"removed group forgets status")
	f.tick=1
	group.cut=true
	badges.update(f)
	check(badges.displayed(group)==Signals.CUT,"rewind clears history")
