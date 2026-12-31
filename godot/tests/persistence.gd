extends SceneTree
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const Arenas=preload("res://tests/arenas.gd")
const R=Battle.Reinforcements
const S=Battle.Rotation

var checks:=0
var fails:=0
func check(v:bool,key:String):
	checks+=1
	if not v:
		fails+=1
		printerr("PERSISTENCE failure ",key)

func prepare():
	var s:=Session.new(Arenas.arena(451,0))
	var b:=s._battle
	b.pilot=[false,false]
	b.map.tiles.fill(0)
	b.front.linked[0].fill(1)
	b.money=[2000.,2000.]
	b.income=0
	return s

func orders():
	var s=prepare()
	var b=s._battle
	var g=b.groups[0]
	g.feed=false # Keep the truck on the formation order throughout undo.
	g.roster=[2,2,4,5]
	g.size=4
	for i in g.roster.size(): b.spawn(g,g.roster[i],Vector2(50,80+20*i))
	var request:=PackedVector2Array([Vector2(300,96),Vector2(300,288)])
	s._apply(["order",[0],b.ADVANCE,request])
	var marks:=[]
	for u in g.units: marks.append(u.goals[-1])
	check(marks[0].y<170 and marks[1].y>214 and marks[2].x<marks[0].x-64,"separate front and support ranks")
	var killed=g.units[0]
	killed.hp=0
	b.recover()
	b.time=25
	b.advance()
	check(g.units.size()==4 and g.units[-1].slot==0 and g.units[-1].goals[-1]==marks[0] and g.units[0].goals[-1]==marks[1],"same SKU gets its vacant slot")
	b.recover()
	check(not g.retreat,"casualties do not cancel a live order")
	b.withdraw(g,g.entry)
	var serial=g.order_id
	var fallback=g.line.duplicate()
	for kind in ["halt","back","undo","order"]:
		s._apply([kind,[0,1,88,-1],b.ADVANCE,request])
		check(g.retreat and g.order_id==serial and fallback==g.line and b.groups[1].order_id==0,"withdrawal protected "+kind)
	s._apply(["order",[0],b.COLUMN,PackedVector2Array([Vector2(120,120),Vector2(220,200)])])
	check(g.pending[0]==b.COLUMN and g.pending[1].size()==2,"newest command replaces the old one")
	g.center=g.entry
	b.time+=10
	b.recover()
	check(not g.retreat and g.mode==b.COLUMN and g.order_id==serial+1 and g.pending.is_empty(),"withdrawal runs the buffered command once")
	s._apply(["undo",[0]])
	check(g.mode==b.ADVANCE and g.line==request,"undo skips fallback")
	for u in g.units: check(u.goals.size()==1,"undo resets every member")
	s._apply(["columns",[0],0])
	s._apply(["gate",0,91])
	s._apply(["buy",1,[1]])
	s._apply(["buy",0,[10001]])
	s._apply(["fresh",[],-1,"x"])
	check(g.columns==1 and b.groups[1].size==0 and g.size==4 and b.groups.size()==2,"validate stale commands and owners")
	s._apply(["order",[0],b.COLUMN,PackedVector2Array([Vector2(120,120),Vector2(220,200)])])
	var lead=g.units[0]
	lead.leg=1
	lead.route=PackedVector2Array([lead.goals[1]])
	check(b.buy(g,[1]) and lead.leg==1 and lead.route.size()==1,"new purchase preserves column leg")
	s._apply(["columns",[0],3])
	check(lead.leg==1 and g.columns==3,"changing files keeps current leg")

func waves():
	var s=prepare()
	var b=s._battle
	var g=b.groups[0]
	var line:=PackedVector2Array([Vector2(300,96),Vector2(300,288)])
	b.issue(g,b.ADVANCE,line)
	var kit:=[2,2,2,8,0,4,3,1,5,0]
	check(b.buy(g,kit),"buy whole pack")
	for i in 24: b.step()
	check(g.units.size()==8 and g.staged==8 and g.waves==0 and g.queue.size()==2,"first wave waits for last slots")
	for u in g.units: check(u.staging and not u.moving and not u.ride,"no charge or preboarding")
	b.step()
	check(g.units.size()==9 and g.parked.size()==1 and g.parked[0].role==5 and g.staged==0 and g.wave_size==10 and g.waves==1 and g.units[0].leg==0,"whole wave released, idle truck returned to depot")
	var h=b.create(0,"delay",0)
	s._apply(["tempo",[h.id],2])
	b.issue(h,b.ADVANCE,line)
	b.buy(h,kit)
	for i in 5: b.step()
	check(h.staged==0 and h.units.size()==2 and h.queue.size()==8 and h.units[0].pos!=h.units[0].before,"pressure keeps feeding the battle")
	s._apply(["tempo",[h.id],0])
	for i in 5: b.step()
	check(h.staged==2,"next wave in careful mode")
	s._apply(["release",[h.id]])
	check(h.staged==0 and h.wave_size==2,"release on demand")
	for u in h.units: u.hp=0
	h.replenish=false
	h.cut=true
	b.recover()
	check(h.alive and h.units.is_empty() and h.queue.size()==6 and h.losses.size()==4 and not h.cut,"edge queue and losses survive a wipe")
	var id=h.id
	b.money[0]=0.
	for i in 25: b.step()
	check(h.id==id and h.units.size()==5 and h.parked.size()==1 and h.losses.size()==4,"paid troops retained with replacements disabled")
	for u in h.units: u.hp=0
	b.recover()
	check(h.alive and h.units.is_empty() and h.losses.size()==9 and not h.losses.has(5) and h.parked.size()==1 and h.roster==kit and h.size==10,"field wipe preserves group and stored truck")
	h.replenish=true
	b.money[0]=R.price(b,h.losses[0])
	b.time=100
	b.advance()
	check(h.staged==1 and h.units.size()==1,"single reinforcement awaits other losses")
	b.time+=R.DEADLINES[h.tempo]
	b.advance()
	check(h.staged==0 and h.units.size()==1,"release deadline avoids indefinite wait")

func second_window():
	var s=prepare()
	var b=s._battle
	var g=b.groups[0]
	g.size=4
	g.roster=[2,2,2,2]
	for i in 3: b.spawn(g,2,Vector2(220,120+i*10))
	b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(310,80),Vector2(310,260)]))
	b.time=25
	g.units[0].last_clash=24
	var first=b.spawn(g,2,Vector2(17,128))
	R.stage(b,g,first)
	b.time=35
	b.reinforcements.assemble(b,g)
	check(first.staging,"one refill waits while the group fights")
	g.units[2].hp=0
	b.recover()
	b.time=50
	b.advance()
	check(g.units.size()==4 and not first.staging and g.wave_size==2,"two purchase windows share departure")
	g.units[0].last_clash=50
	R.stage(b,g,first)
	first.response=52
	b.reinforcements.assemble(b,g)
	check(not first.staging,"unit under immediate fire never waits")
	first.response=-1
	b.time=140
	R.stage(b,g,first)
	b.time=150
	b.reinforcements.assemble(b,g)
	check(not first.staging,"quiet sector does not add a combat hold")

func priority():
	var s=prepare()
	var b=s._battle
	var a=b.groups[0]
	var h=b.create(0,"reserve",1)
	var cost:=R.price(b,0)
	for g in [a,h]:
		g.vacancies.append(g.Slot.new(0,0,true))
		g.roster=[0]
		g.size=1
	s._apply(["priority",[a.id],0])
	s._apply(["priority",[h.id,1],2])
	check(b.groups[1].priority==1 and h.priority==2,"ownership and high priority")
	b.money[0]=cost
	b.time=25
	b.front.linked[0].fill(0)
	b.advance()
	check(b.money[0]==cost and h.units.is_empty(),"disconnected entry never charges")
	b.front.linked[0].fill(1)
	b.advance()
	check(h.units.size()==1 and a.units.is_empty() and b.money[0]==0 and b.replacements_paid[0]==cost and h.spent==cost,"priority first, correct ledger")
	check(cost==16 and cost<b.cost([0]) and not b.buy(h,[0]),"discount only for existing vacancies")
	b.money[0]=cost
	b.time+=25
	b.advance()
	check(a.units.size()==1 and a.spent==cost,"normal service resumes")
	var low=a.units[0]
	var high=h.units[0]
	b.rules.gate_slots=1
	b.money[0]=low.model.wage
	for u in [low,high]:
		u.people.health[0]=0
		u.people.alive-=1
		u.state=S.WAITING
		u.started=b.time
		u.progress=1
		u.arrival=u.id
		u.pos=a.entry
	b.rotation.step(b)
	check(low.state==S.WAITING and high.people.health[0]>0. and low.people.health[0]==0 and b.money[0]==0,"priority wins the last shared service bay")
	# Isolation alone never removes survivors or paid reserves.
	high.pos=h.entry+Vector2(180,0)
	h.center=high.pos
	h.cut=true
	high.isolated=true
	high.state=S.FRONT
	h.expand([2])
	b.recover()
	b.recover()
	check(h.alive and h.queue==[2] and h.losses.is_empty() and h.units==[high],"pocket survives")
	h.cut=false
	b.money[0]=200.
	b.time+=25
	b.advance()
	check(h.units.size()==2 and h.units[1].model.id==2 and h.arrivals.is_empty() and h.id==2,"reformed on original slots")

func strength():
	var s=prepare()
	var b:Battle=s._battle
	var g:=b.groups[0]
	var post:=Vector2(300,190)
	g.entry=Vector2(6,190)
	g.center=post
	g.roster=[2,2,2]
	g.size=3
	b.issue(g,b.HOLD,PackedVector2Array([post]))
	for i in 3: b.spawn(g,2,post+Vector2(0,i*8))
	g.units[1].hp=0
	g.units[2].hp=0
	b.recover()
	g.replenish=false
	b.time=25
	b.advance()
	var initial:Dictionary=s._snapshot(false).groups[0]
	check(initial.strength==PackedByteArray([2,0,0]) and initial.losses==2,"unfunded losses stay empty")
	check(not initial.has("org") and not initial.has("maximum"),"no legacy meters")
	# Fund only the last slot despite the identical SKU and open frontage.
	var last:int=0 if g.vacancies[0].index==2 else 1
	g.fund(last)
	check(g.strength_slots()==PackedByteArray([2,0,1]),"paid ticket is hollow in its own slot")
	b.reinforcements.admit_wave(b,g)
	var u:=g.units[-1]
	check(u.staging and u.slot==1 and u.roster_slot==2 and g.strength_slots()==PackedByteArray([2,0,1]),"stage without duplication")
	R.release(b,g,true)
	b.advance()
	var enroute:Dictionary=s._snapshot(false).groups[0]
	check(not u.staging and not u.joined and g.center.distance_to(post)<10,"release does not move the line")
	check(enroute.front==1 and enroute.incoming==1 and enroute.losses==1 and enroute.queued==0,"en route distinct from gate queue")
	check(is_equal_approx(g.joined_ratio(),1./3.),"policy uses joined strength")
	b.issue(g,b.HOLD,PackedVector2Array([g.center]))
	check(not u.goals.is_empty() and u.goals[-1].distance_to(post)<30,"halt preserves reinforcement route")
	var journey:=0
	while not u.joined and journey<900:
		b.step()
		journey+=1
	check(journey>20 and u.joined and u.pos.distance_to(post)<=R.LINK+.1,"material arrival after travel")
	check(g.strength_slots()==PackedByteArray([2,0,2]) and is_equal_approx(g.joined_ratio(),2./3.),"arrival fills original slot")
	check(enroute.strength==PackedByteArray([2,0,1]) and initial.strength==PackedByteArray([2,0,0]),"old frames immutable")
	u.hp=0
	b.recover()
	check(g.strength_slots()==PackedByteArray([2,0,0]),"loss reopens same slot")
	print("STRENGTH journey ticks ",journey," post ",post," arrival ",u.pos)

func main_body():
	var s=prepare()
	var b:Battle=s._battle
	var g:=b.groups[0]
	g.entry=Vector2(5,320)
	g.expand([2,2,2,2,2,2,2,2])
	# A winding column, far from both the assigned post and its own centroid.
	b.issue(g,b.MOVE,PackedVector2Array([Vector2(371,374)]))
	for p in [Vector2(28,30),Vector2(84,30),Vector2(140,30),Vector2(140,86),Vector2(196,86),Vector2(252,86)]:
		b.spawn(g,2,p,g.arrivals[0])
	var tail:=b.spawn(g,2,Vector2(10,305),g.arrivals[0])
	var other:=b.spawn(g,2,Vector2(20,305),g.arrivals[0])
	tail.engaged_until=50
	other.goals=PackedVector2Array([other.pos])
	R.track_body(g,0)
	check(g.strength_slots()==PackedByteArray([2,2,2,2,2,2,1,1]),"continuous moving column counts before objective, detached pair does not")
	check(g.units[0].pos.distance_to(g.center)>R.LINK,"column exceeds one radius")
	var veteran:=g.units[0]
	veteran.pos=Vector2(16,325)
	R.track_body(g,1)
	check(veteran.joined and not veteran.in_body and not tail.joined,"old straggler keeps green without crediting the gate")
	check(g.center.y<100 and s._snapshot(false).groups[0].center.y<100,"group and badge track the body")
	tail.pos=Vector2(287,86)
	other.pos=Vector2(338,86)
	R.track_body(g,2)
	check(g.joined_ratio()==1.,"tail joins through nearest neighbour")
	tail.pos=g.entry
	other.pos=g.entry
	R.track_body(g,5)
	check(not tail.in_body and g.joined_ratio()==1.,"separation never undoes joining")
	for phase in [S.OUTBOUND,S.WAITING,S.WORKING,S.RETURNING,S.FRONT]:
		tail.state=phase
		tail.staging=phase==S.RETURNING
		R.track_body(g,10)
		check(g.strength_slots()[tail.roster_slot]==Battle.Group.Strength.FIELD,"service never resets a joined survivor")
	var slot:=tail.roster_slot
	tail.hp=0
	b.recover()
	check(g.strength_slots()[slot]==Battle.Group.Strength.EMPTY,"loss clears the credit")
	g.fund(0)
	var replacement:=b.spawn(g,2,g.entry,g.arrivals[0])
	R.track_body(g,15)
	check(replacement.roster_slot==slot and not replacement.joined and g.strength_slots()[slot]==Battle.Group.Strength.INBOUND,"credit belongs to the life, never the replacement")

func _init():
	main_body()
	strength()
	orders()
	waves()
	second_window()
	priority()
	print("PERSISTENCE checks ",checks," failures ",fails)
	quit(int(fails>0))
