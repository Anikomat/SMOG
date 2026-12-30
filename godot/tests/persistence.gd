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
	g.org=.19
	b.recover()
	check(not g.retreat,"brief organization dip does not cancel a live order")
	# Exercise the protected command buffer independently of the location
	# and severity checks that now decide whether to fall back at all.
	b.withdraw(g,g.entry)
	var serial=g.order_id
	var fallback=g.line.duplicate()
	for kind in ["halt","back","undo","order"]:
		s._apply([kind,[0,1,88,-1],b.ADVANCE,request])
		check(g.retreat and g.order_id==serial and fallback==g.line and b.groups[1].order_id==0,"withdrawal protected "+kind)
	s._apply(["order",[0],b.COLUMN,PackedVector2Array([Vector2(120,120),Vector2(220,200)])])
	check(g.pending[0]==b.COLUMN and g.pending[1].size()==2,"newest command replaces the old one")
	g.org=.60
	b.recover()
	check(not g.retreat and g.mode==b.COLUMN and g.order_id==serial+1 and g.pending.is_empty(),"reorganization runs the buffered command once")
	s._apply(["undo",[0]])
	check(g.mode==b.ADVANCE and g.line==request,"undo skips automatic fallback")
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
	check(g.units.size()==10 and g.staged==0 and g.wave_size==10 and g.waves==1 and g.units[0].leg==0,"whole wave released")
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
	check(h.id==id and h.units.size()==6 and h.losses.size()==4,"paid troops retained with replacements disabled")
	for u in h.units: u.hp=0
	b.recover()
	check(h.alive and h.losses.size()==10 and h.roster==kit and h.size==10,"empty group and name retained")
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
	# Surrender does not remove a vehicle already paid for at the gate.
	high.pos=h.entry+Vector2(180,0)
	h.center=high.pos
	h.org=.17
	h.cut=true
	high.isolated=true
	high.state=S.FRONT
	h.expand([2])
	b.recover()
	b.recover()
	check(h.alive and h.queue==[2] and h.losses==[0] and h.units.size()==0,"rebuild after pocket")
	b.money[0]=200.
	b.time+=25
	b.advance()
	check(h.units.size()==2 and h.units[0].model.id==2 and h.arrivals.is_empty() and h.id==2,"reformed on original slots")

func _init():
	orders()
	waves()
	second_window()
	priority()
	print("PERSISTENCE checks ",checks," failures ",fails)
	quit(int(fails>0))
