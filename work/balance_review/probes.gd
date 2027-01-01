extends SceneTree
const B=preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const Arenas=preload("res://tests/arenas.gd")
const F=preload("res://sim/formation_policy.gd")

func field():
	var cfg:=Arenas.arena(5115,0)
	cfg.grid.fill(0)
	var b:=B.new(5115,cfg)
	b.pilot=[false,false]
	b.income=0.
	return b

func withdrawal(direct:bool):
	var b=field()
	var g=b.groups[0]
	g.center=Vector2(245,192)
	g.roster=[2,2,2,2,2,2]
	g.size=6
	for i in 6: b.spawn(g,2,g.center+Vector2(0,i*10-25))
	b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(320,192)]))
	if direct: b.withdraw(g,g.center.move_toward(g.entry,200))
	else: Commands.apply(b,["back",[0]])
	print("withdraw direct=",direct," mode=",g.mode," target=",g.line," retreat=",g.retreat," guards=",g.guards.size())
	Commands.apply(b,["order",[0],b.MOVE,PackedVector2Array([Vector2(300,100)])])
	print("new order queued=",not g.pending.is_empty()," now=",g.line)

func throughput(count:int):
	var b=field()
	var kit=F.pack(b.data,4,1)
	for i in count:
		if i>0: Commands.apply(b,["new",1])
	for i in 2: Commands.apply(b,["buy",0 if i==0 or count==1 else 2,kit])
	var admitted:=[]
	var active:=[]
	for t in 50:
		b.step()
		if b.time%5: continue
		admitted.append(b.seq)
		active.append(b.living.filter(func(u):return not u.staging).size())
	print("groups=",count," paid=",b.land_paid[0]," admitted=",admitted," field_unstaged=",active)

func ledger():
	var b=field()
	var g=b.groups[0]
	var kit=F.pack(b.data,4,1)
	Commands.apply(b,["order",[0],b.ADVANCE,PackedVector2Array([Vector2(302,99),Vector2(302,284)])])
	Commands.apply(b,["buy",0,kit])
	for t in 200: b.step()
	print("before losses: field=",g.units.size()," parked=",g.parked.size()," parked types=",g.parked.map(func(u):return u.model.name))
	for u in g.units: u.hp=0.
	b.recover()
	print("vacancies=",g.vacancies.size()," parked=",g.parked.size())
	for t in 250: b.step()
	print("rebuilt=",g.units.size()," parked=",g.parked.size()," spent=",g.spent)

func _init():
	var b=field()
	for i in F.COUNT:
		var costs:=[]
		for era in 3: costs.append(b.cost(F.pack(b.data,i,era)))
		print(i," ",b.data.formations[i/2].name," ",costs," ",F.pack(b.data,i,1))
	withdrawal(false)
	withdrawal(true)
	throughput(1)
	throughput(2)
	ledger()
	quit()
