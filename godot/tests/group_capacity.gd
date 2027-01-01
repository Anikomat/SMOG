extends SceneTree
const B=preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const F=B.Deployment.Formation
var checks:=0
var failures:=0

func check(ok:bool,note:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",note)

func test_squads():
	var b:=B.new()
	b.money[0]=100000.
	var g:=b.groups[0]
	var squads:=[]
	squads.resize(24)
	squads.fill(0)
	check(b.buy(g,squads.slice(0,23)) and b.buy(g,[0]),"24 infantry squads fit")
	var cash:float=b.money[0]
	var paid:int=b.land_paid[0]
	var label:=g.label
	Commands.apply(b,Commands.buy(g.id,[0],"overflow"))
	Commands.apply(b,["roster",g.id,0,1])
	check(g.size==24 and g.arrivals.size()==24 and g.label==label,"no 25th squad or relabel")
	check(b.money[0]==cash and b.land_paid[0]==paid,"refusals cost nothing")
	check(Commands.allowed(Commands.buy(g.id,squads),b.map.extent),"24 slots allowed over LAN")
	check(not Commands.allowed(Commands.buy(g.id,squads+[0]),b.map.extent),"oversized LAN purchase rejected")
	var before:=b.groups.size()
	Commands.apply(b,["fresh",squads+[0],0,"overflow"])
	check(b.groups.size()==before and not b.valid_pack(squads+[0]),"oversized new group rejected before creation")
	b.adjust_roster(g,0,-1)
	check(g.size==23 and not b.buy(g,[0,0]) and g.size==23,"no partial purchases")
	b.adjust_roster(g,0,1)
	check(g.size==24 and b.money[0]==cash,"reduced slot can be repurchased")
	for wave in 12: b.reinforcements.admit_wave(b,g)
	var people:=0
	for u in g.units: people+=u.people.alive
	check(g.units.size()==24 and people==24*b.data.units[0].seats and people>24,"people counted separately from squads")
	if g.units.size()!=24: return
	g.units[0].hp=0.
	b.recover()
	check(g.size==24 and g.vacancies.size()==1 and not b.buy(g,[0]),"a lost squad keeps its slot")
	b.reinforcements.purchase(b)
	check(g.size==24 and g.arrivals.size()==1 and g.arrivals[0].replacement,"refill at the cap")
	b.reinforcements.admit_wave(b,g)
	check(g.units.size()==24 and g.strength_slots().size()==24,"replacement reuses the vacancy")

func test_ai(mode:int,initial:=12):
	var b:=B.new()
	var d=b.deployment[0]
	d.formation.modes[0]=mode
	b.money[0]=100000.
	# Isolate one lane so a follow-up has a ready group at its chosen gate.
	var g:=b.groups[0]
	b.front.linked[0].fill(0)
	b.front.linked[0][b.front.cell(g.entry)]=1
	for i in 2:
		var half:=g if i==0 else b.create(0,"",1)
		half.entry=g.entry
		check(b.buy(half,F.pack(b.data,i,B.Eras.MID).slice(0,initial)),"initial half")
		for wave in 6: b.reinforcements.admit_wave(b,half)
	for attempt in 4:
		d.decide(b,0,null)
		if d.purchases[0]>0: break
	check(d.expanded[0]==1 and (g.size==initial+F.SIZE or b.groups.back().size==initial+F.SIZE),"AI expansion mode %d"%mode)
	for group in b.groups: check(group.size<=24,"AI respects cap")

func _init():
	check(B.Group.LIMIT==24 and F.SIZE==12,"default capacity and pack")
	test_squads()
	for mode in [F.NETWORK,F.RULES,F.LEGACY]: test_ai(mode)
	test_ai(F.NETWORK,10)
	print("GROUP CAPACITY checks ",checks," failures ",failures)
	quit(int(failures>0))
