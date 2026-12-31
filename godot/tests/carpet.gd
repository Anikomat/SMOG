extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const C=Battle.Catalog
var failures:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func field() -> Battle:
	var grid:=PackedByteArray()
	grid.resize(10000)
	var h:=PackedInt32Array()
	h.resize(grid.size())
	var b:=Battle.new(7,{"extent":800,"grid":grid,"elevation":h,"entries":[[[0,30],[0,60],[0,750]],[[800,30],[800,60],[800,750]]],"points":[[400,750,-1]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.money=[5000.,5000.]
	return b

func run(side:int,aim:Vector2,era:int,intercept:=false):
	var b:=field()
	var air=b.air
	var area:=C.footprint(aim,air.extent)
	var victims:=[]
	if not intercept and era==1:
		for i in 2:
			var g=b.groups[i]
			g.size=1
			g.roster.append(5)
			g.replenish=false
			g.feed=false
			victims.append(b.spawn(g,5,C.drop_point(area,i,2+i*3)))
	Commands.apply(b,["air_buy",C.BOMBER,era],side)
	var f=air.flights[0]
	check(f.kind==C.BOMBER and f.era==era and f.prepared(),"purchase")
	Commands.apply(b,["air_bomb",0,aim],1-side)
	Commands.apply(b,["air_bomb",0,Vector2(-1,30)],side)
	Commands.apply(b,["air_bomb",0,Vector2.INF],side)
	check(f.task==C.NONE,"foreign or invalid target")
	Commands.apply(b,["air_bomb",0,aim],side)
	check(f.task==C.CARPET and f.aim==area.get_center(),"order")
	check(air.snapshot(b,1-side).crews.is_empty(),"target private")
	var releases:={}
	var cells:={}
	for i in 600:
		b.step()
		if i==0 and intercept: air.lose(b,f.aircraft[0])
		for r in air.combat.rounds:
			if r.first!=b.time or not r.bomb: continue
			releases[b.time]=true
			var point:=Vector2(r.dest.x,r.dest.y)
			check(r.target==null and area.has_point(point),"unguided area impact")
			cells[Vector2i((point-area.position)/32.)]=true
	var expected:=(3 if intercept else 4)*C.RACK
	print("run ",side," era ",era," bombs ",air.stats[side].bombs," cells ",cells.size()," release ticks ",releases.size()," returned ",air.stats[side].returned)
	check(air.stats[side].bombs==expected and cells.size()==expected and releases.size()>6,"staggered lanes")
	check(f.launches==1 and f.task==C.NONE and f.prepared() and air.stats[side].returned==(3 if intercept else 4),"service without auto repeat")
	for t in victims: check(t.hp<t.model.hp,"damage both teams")
	check(air.combat.rounds.is_empty(),"all stores landed")

func recall():
	var b:=field()
	Commands.apply(b,["air_buy",C.BOMBER,1])
	Commands.apply(b,["air_bomb",0,Vector2(650,450)])
	b.step()
	Commands.apply(b,Commands.assignment(0,C.NONE))
	for i in 90: b.step()
	check(b.air.stats[0].bombs==0 and b.air.stats[0].launched==1,"recall cancels pending aircraft and stores")

func _init():
	run(0,Vector2(443,376),1)
	run(1,Vector2(800,0),0)
	run(0,Vector2(800,800),2,true)
	recall()
	print("CARPET ",checks," checks ",failures," failures")
	quit(int(failures>0))
