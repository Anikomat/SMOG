extends SceneTree
const Main=preload("res://view/main.gd")
const Battle=Main.Battle
const R=Battle.Rotation
var failures:=0
var checks:=0

func check(value:bool,title:String):
	checks+=1
	if not value:
		failures+=1
		printerr("FAIL ",title)

func _init():
	call_deferred("run")

func run():
	check_weapons()
	var session:=Main.Session.new()
	var b:=session._battle
	b.income=0
	b.pilot=[false,false]
	var g:=b.groups[0]
	g.size=1
	var origin:=Vector2(91,390)
	g.entry=Vector2(0,390)
	var u:=b.spawn(g,0,origin)
	var people:=u.people
	check(people.alive==6 and people.pos[0]!=people.pos[1],"distinct infantry")
	check(u.model.equipment+6*u.model.wage==20,"equipment and personnel")
	check(people.active[3]==2 and people.active[4]==1,"MG and RPG")
	check(session._snapshot(false).pos.size()==6,"individual sprites")
	var cash:float=b.money[0]
	var hit:Dictionary=u.model.weapons[0].duplicate()
	hit.damage=1000
	b.weapons.damage(b,u,hit,null,people.pos[3])
	check(people.alive==5 and people.health[3]==0 and absf(u.hp-166.667)<.01,"one fatality")
	check(R.quote(b,u)==2 and session._snapshot(false).pos.size()==5,"lost weapon and partial price")
	people.ready(u,50)
	check(u.cooldown[2]>0,"dead gunner cannot fire")
	for i in 5: b.step()
	check(u.state==R.OUTBOUND and b.money[0]==cash,"defer payment")
	var new_line:=PackedVector2Array([Vector2(116,380),Vector2(116,400)])
	b.issue(g,Battle.ADVANCE,new_line)
	check(u.goals[-1].x<10,"new order preserves service route")
	var states:={}
	# Allow an infantry round trip at map scale, including terrain and service.
	var distance:=origin.distance_to(g.entry)+g.entry.distance_to(new_line[0])
	for i in ceili(distance*1.8/(u.model.speed*Battle.DT))+125:
		b.step()
		states[u.state]=true
		if b.rotation.completed>0: break
	check(states.has(R.WORKING) and states.has(R.RETURNING) and u.state==R.FRONT,"back in action")
	check(people.alive==6 and absf(g.spent-2)<.01 and b.money[0]==cash-2,"exact replacement")
	check(g.restored>0 and u.pos.x>96 and g.line==new_line,"rejoin latest command")
	check(session._snapshot(false).pos.size()==6 and g.casualties==1,"revive one seat")
	check(b.rotation.net.calls>0,"live rotation inference")
	check(b.rotation.returned_by_team==[1,0],"only blue return counted")
	var truck:=b.spawn(g,5,Vector2(98,390))
	var tank:=b.spawn(g,2,Vector2(101,396))
	g.size=3
	tank.people.health[0]=0
	tank.people.alive-=1
	tank.hp-=16
	tank.ammo=25
	var bill:=R.quote(b,tank)
	var before:float=b.money[0]
	b.issue(g,Battle.HOLD,PackedVector2Array([g.center]))
	for i in 180:
		b.step()
		if b.rotation.completed>=2: break
	check(truck.cargo<truck.model.cargo and tank.ammo==100,"truck stock")
	check(tank.hp==tank.model.hp and tank.people.alive==3,"vehicle and crew")
	check(absf(before-b.money[0]-bill)<.01 and tank.state==0,"proportional bill")
	b.money[0]=0
	tank.hp-=40
	tank.people.alive-=1
	tank.people.health[0]=0
	for i in 100: b.step()
	check(tank.hp==tank.model.hp-40 and tank.people.alive==2 and b.money[0]==0,"no free repairs")
	b.money[0]=200
	b.front.linked[0].fill(0)
	g.cut=true
	b.rotation.step(b)
	check(tank.state==0,"cut prevents admission")
	b.front.linked[0].fill(1)
	g.cut=false
	g.feed=false
	for i in 10: b.step()
	check(tank.state==0,"rotation toggle")
	g.feed=true
	b.rules.truck_slots=1
	var second:=b.create(0,"queue",1)
	second.size=1
	var other:=b.spawn(second,0,truck.pos)
	other.ammo=20
	b.rotation.request(b,g,tank,truck.id)
	b.rotation.request(b,second,other,truck.id)
	b.rotation.step(b)
	check(tank.state==R.WORKING and other.state==R.WAITING,"capacity and FIFO")
	truck.hp=0
	b.recover()
	check(other.station==R.GATE,"failed truck reroutes")
	var third:=b.create(0,"loss",1)
	third.size=1
	var lost:=b.spawn(third,0,origin)
	for j in 6: b.weapons.damage(b,lost,hit,null,lost.people.pos[j])
	b.recover()
	check(third.losses.size()==1 and third.alive,"full replacement queued")
	for i in 32: b.step()
	check(third.spent==16 and third.units.size()==1 and third.units[0].id!=lost.id,"full equipment rebuy")
	check(people.health.size()==6,"fixed slots")
	if DisplayServer.get_name()!="headless": await preview()
	print("ROTATION checks ",checks," failures ",failures)
	quit(int(failures>0))

func check_weapons():
	var s:=Main.Session.new()
	var b:=s._battle
	b.pilot=[false,false]
	var p:=Vector2(72,740)
	while not b.map.clear(p,p+Vector2(35,0),true) and p.y<1470: p.y+=10
	var u:=b.spawn(b.groups[0],0,p)
	var v:=b.spawn(b.groups[1],0,p+Vector2(22,0))
	var tank:=b.spawn(b.groups[1],2,p+Vector2(27,0))
	v.seen=12
	tank.seen=12
	v.people.reload_at.fill(99)
	tank.cooldown.fill(10)
	u.people.reload_at.fill(0)
	u.people.reload_at[0]=23
	b.step()
	var starts:=[]
	for shot in b.weapons.shots:
		if shot[3]==0: starts.append(shot[0])
	check(starts.size()==5 and not starts.has(u.people.pos[0]),"one soldier reloading")
	check(starts.has(u.people.pos[3]) and starts.has(u.people.pos[4]),"independent muzzle positions")
	check(u.people.active[4]==1 and u.people.reload_at[8]>1,"rocket fired")
	tank.seen=-1
	v.seen=12
	b.step()
	check(u.people.active[4]==3 and u.people.reload_at[9]>2 and u.people.reload_at[8]>2,"secondary while tube reloads")
	var screen:=s._snapshot(false)
	check(screen.members[4]==4 and screen.equipment[4]==3 and screen.reloads[4]>0,"visible personal reload")

func preview():
	var ui:=Main.new()
	root.add_child(ui)
	ui.set_process(false)
	var s:=Main.Session.new()
	var b:=s._battle
	b.pilot=[false,false]
	var g:=b.groups[0]
	g.size=7
	var center:=Vector2(106,395)
	var offsets:=[Vector2(-21,-4),Vector2(5,-18),Vector2(-3,11),Vector2(13,13),Vector2(-27,18),Vector2(-36,6),Vector2(19,-7)]
	var ids:=[0,7,6,2,5,1,0]
	for j in ids.size():
		var u:=b.spawn(g,ids[j],center+offsets[j])
		if j==0:
			u.people.hit(b,u,8,u.people.pos[2])
			u.people.reload_at[6]=16
		if j==5: u.hp-=45
		if j==6:
			var w:Dictionary=u.model.weapons[0].duplicate()
			w.damage=100
			for k in 2: b.weapons.damage(b,u,w,null,u.people.pos[k])
	for i in 12: b.step()
	ui.frame=s._snapshot(false)
	ui.field.scale_factor=7.5
	ui.field.center=ui.field.project(center)
	ui.field.reframe()
	ui.show_service=true
	ui.cursor=ui.field.screen(g.units[0].people.pos[4])-Vector2(0,6)
	ui.refresh()
	for i in 120:
		await process_frame
		if not ui.field.levels.is_processing(): break
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/migration/rotation.png"))
	check(ui.field.visible_count==ui.frame.pos.size(),"visible individuals")
	var picked:=ui.field.person_at(ui.cursor)
	check(picked>=0 and ui.frame.members[picked]==4,"hover matches RPG soldier")
	ui.cursor=ui.field.screen(g.units[6].people.pos[3])-Vector2(0,7)
	ui.queue_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/migration/roster_losses.png"))
	ui.cursor=ui.field.screen(g.units[3].pos)-Vector2(0,7)
	ui.queue_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../work/migration/crew.png"))
