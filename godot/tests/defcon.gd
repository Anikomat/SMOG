extends SceneTree
const Session=preload("res://sim/session.gd")
const Arena=preload("res://tests/arenas.gd")
const Rules=preload("res://sim/escalation.gd")
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		printerr("DEFCON FAILURE ",label)
		failures+=1

func sample():
	var raw:=Arena.arena(5115,0)
	raw.grid.fill(0)
	var s:=Session.new(raw)
	s._battle.pilot=[false,false]
	s._battle.air.auto_enabled=false
	return s

func add(b,side:int,sku:int,p:Vector2):
	var g=b.groups[side]
	g.size+=1
	g.roster.append(sku)
	g.feed=false
	g.replenish=false
	return b.spawn(g,sku,p)

func timeline():
	var s=sample()
	var b=s._battle
	var e=b.escalation
	for tick in 380: b.step()
	check(e.level==5 and e.progress()==0.,"quiet opening")
	s._apply(["nuclear",b.points[0]])
	check(b.strike.due<0,"reject early order")
	var a=add(b,0,2,Vector2(185,190))
	var v=add(b,1,2,Vector2(225,190))
	for tick in 100:
		b.step()
		if e.first_contact>=0: break
	check(e.level==4 and e.first_contact==b.time,"first exchange")
	check(not b.strike.request(b,v.pos),"level 4 lock")
	var low:=Rules.new()
	var high:=Rules.new()
	low.engage(b.time)
	high.engage(b.time)
	for i in 600:
		b.time+=1
		b.heat=0.
		low.step(b)
		b.heat=1.
		high.step(b)
	check(low.pressure<high.pressure and high.pressure>0.,"heat increases pace")
	var behind:=Rules.new()
	behind.engage(1)
	var ahead:=Rules.new()
	ahead.engage(1)
	b.scores=[0,0]
	behind.step(b)
	b.scores=[b.victory_target-1,0]
	ahead.step(b)
	check(behind.pressure<ahead.pressure,"score increases pace")
	var transitions:=[]
	var prior:=4
	var bar:=0.
	for i in 4700:
		b.time+=1
		e.step(b)
		if e.level!=prior:
			transitions.append(e.level)
			prior=e.level
			bar=0.
		if e.progress()<bar or e.progress()>1.: check(false,"monotone progress")
		bar=e.progress()
		if e.level>1 and b.strike.ready(b): check(false,"premature authorization")
	check(transitions==[3,2,1] and b.strike.ready(b),"all playable stages in order")
	check(not b.strike.request(b,Vector2.INF) and not b.strike.request(b,Vector2(-1,5)),"bad target")
	check(not b.strike.request(b,Vector2(b.map.extent,15)),"off-map edge")
	b.winner=0
	check(not b.strike.request(b,a.pos),"game over")

func damage():
	var s=sample()
	var b=s._battle
	var p:Vector2=b.points[1]
	var e=b.escalation
	e.level=1
	var friend=add(b,0,2,p)
	var enemy=add(b,1,2,p+Vector2(32,0))
	var foot=add(b,1,0,p+Vector2(-10,0))
	var wing=add(b,1,18,p+Vector2(22,20))
	var rim=add(b,0,2,p+Vector2(0,83))
	var fringe=add(b,0,2,p+Vector2(0,96))
	var far=add(b,1,2,p+Vector2(111,0))
	var ref:float=far.hp
	b.owner[1]=1
	b.occupation[1]=4
	b.groups[1].objective=1
	s._apply(["nuclear",p])
	var snap:Dictionary=s._snapshot(false)
	s._apply(["nuclear",p+Vector2.ONE])
	check(b.strike.target==p and b.strike.due==40 and not b.strike.ready(b),"authorize once")
	for tick in 39:
		b.time+=1
		b.strike.step(b)
	check(b.strike.impact<0 and enemy.hp==ref and b.owner[1]==1,"full warning")
	b.time+=1
	b.strike.step(b)
	check(b.strike.impact==40 and snap.defcon.impact<0,"immutable countdown")
	check(enemy.hp<=0 and friend.hp<=0,"both sides in core")
	check(wing.hp<=0,"helicopter")
	check(foot.people.alive==0 and foot.hp<=0,"individual members")
	check(rim.hp<=0,"excavation removes surviving vehicles inside the rim")
	check(fringe.hp>0 and fringe.hp<ref and far.hp==ref,"falloff and boundary")
	check(b.discipline.causes[0].get("nuclear",0)>0 and b.discipline.from_air[0]==0,"friendly fire")
	check(b.owner[1]<0 and b.point_masks[1]==0 and b.presence[1]==0 and b.occupation[1]==0,"erase point")
	check(b.groups[1].objective==-1,"invalidated mission")
	var saved:float=fringe.hp
	b.strike.step(b)
	check(fringe.hp==saved and not b.strike.request(b,p),"no duplicate or retry")
	b.recover()
	check(b.groups[1].losses.size()==3 and b.groups[0].losses.size()==2,"normal casualty path")
	for i in 15: b.capture()
	check(b.owner[1]<0 and not b.scoring_point(0,1) and not b.scoring_point(1,1),"permanent")
	print("DAMAGE tanks before ",ref," core ",friend.hp," fringe ",fringe.hp," outside ",far.hp," infantry survivors ",foot.people.alive)
	var reset=sample()._battle
	check(reset.escalation.level==5 and reset.strike.impact<0 and reset.strike.due<0,"fresh game")

func buildings():
	var maps=Session.Battle.Maps
	var s:=Session.new(maps.load_map(maps.folder("freight")))
	var b=s._battle
	var index:int=b.environment.props.kind.find(2)
	check(index>=0,"freight bridge")
	var p:Vector2=b.environment.props.pos[index]
	var e=b.escalation
	e.level=1
	b.points[0]=p
	check(b.strike.request(b,p),"bridge objective")
	b.time=b.strike.due
	b.strike.step(b)
	b.environment.flush(b)
	check(b.environment.props.stage[index]==3,"bridge at water")
	print("STRUCTURES lost ",b.environment.total_losses)
	var city:=Session.new(maps.load_map(maps.folder("freight")))._battle
	var props=city.environment.props
	var house:int=props.kind.find(1)
	var pos:Vector2=props.pos[house]
	city.escalation.level=1
	city.points[0]=pos
	check(city.strike.request(city,pos),"block objective")
	city.time=city.strike.due
	city.strike.step(city)
	city.environment.flush(city)
	check(props.stage[house]==3 and city.environment.total_losses>1,"industrial district")
	var outside:=0
	for i in props.pos.size():
		if props.distance(pos,i)>city.strike.EDGE+15 and props.stage[i]==0: outside+=1
	check(outside>0,"distant props preserved")
	print("CITY losses ",city.environment.total_losses," outside ",outside)
	var t=sample()._battle
	for i in t.points.size():
		if i!=1: t.disable_point(i)
	t.escalation.level=1
	t.strike.request(t,t.points[1])
	t.time=t.strike.due
	t.strike.step(t)
	check(t.deathmatch and t.winner<0,"last point opens deathmatch")
	t.step()
	check(t.winner==2,"simultaneous annihilation is a draw")

func _init():
	timeline()
	damage()
	buildings()
	print("DEFCON checks ",checks," failures ",failures)
	quit(int(failures>0))
