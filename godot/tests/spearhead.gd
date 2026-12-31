extends SceneTree
const Session=preload("res://sim/session.gd")
const Arena=preload("res://tests/arenas.gd")
var errors:=0
var checks:=0

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		errors+=1
		printerr("FAIL ",why)

func _init():
	var s:=Session.new(Arena.arena(156,0))
	var b=s._battle
	b.pilot=[false,false]
	b.map.tiles.fill(0)
	b.air.auto_enabled=false
	var ids:=[]
	for i in 9:
		var g=b.groups[0] if not i else b.create(0,"Wing",1)
		g.center=Vector2(56,70+i*30)
		ids.push_front(g.id)
		g.roster=[5,2,1,2] if i==4 else [5,1,1,1]
		g.size=g.roster.size()
		g.feed=false # Exercise formation goals without replacing them with freight runs.
		for j in g.size: b.spawn(g,g.roster[j],g.center+Vector2(5*j,3*j))
	var route:=PackedVector2Array([Vector2(110,190),Vector2(210,190),Vector2(230,208),Vector2(230,288),Vector2(193,305),Vector2(115,305)])
	s._apply(["order",ids,b.COLUMN,route])
	var spear=b.groups[0].spear
	var tip=b.groups[spear.leader]
	check(tip.id==5,"armoured lead regardless of selection order")
	check(tip.units[1].spear_depth==0 and tip.units[0].spear_depth>tip.units[2].spear_depth,"armour before supply")
	var sides:={}
	for id in ids:
		var g=b.groups[id]
		check(g.spear==spear and g.line==route,"one centreline")
		sides[signi(int(spear.stations[id].x))]=true
		for u in g.units:
			check(u.goals.size()==route.size(),"preserve bends")
			for dest in u.goals: check(dest==dest.clampf(0,384),"bounded individual goals")
	check(sides.has(-1) and sides.has(1),"both wings")
	check(s._snapshot(false).groups[0].spear==spear.serial,"UI shares order ID")
	b.withdraw(tip,tip.entry)
	s._apply(["order",[tip.id],b.COLUMN,route])
	check(tip.spear==null,"withdrawal takes precedence")
	b.resume(tip)
	check(tip.spear!=null,"pending attack survives")
	b.undo(tip)
	check(tip.spear==spear,"undo restores formation")
	var target:=Vector2(325,185)
	s._apply(["order",ids,b.COLUMN,PackedVector2Array([target])])
	check(tip.units[1].goals[-1].distance_to(target)<10,"tap goes to point")
	for tick in 600: b.step()
	var arrived:=0
	for u in b.living:
		if u.pos.distance_to(u.goals[-1])<20: arrived+=1
	check(arrived>=30,"wedge advances in open terrain")
	print("SPEARHEAD ",checks," failures ",errors," arrived ",arrived," / ",b.living.size())
	quit(int(errors>0))
