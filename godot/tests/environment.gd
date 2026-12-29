extends SceneTree
const Battle=preload("res://sim/battle.gd")
const EnvironmentSim=Battle.EnvironmentSim
const Climate=EnvironmentSim.Climate
var failures:=0
var checks:=0

func check(value:bool,message:String):
	checks+=1
	if not value:
		failures+=1
		printerr("FAIL ",message)

func fixture(extra:={},river:=false) -> Battle:
	var grid:=PackedByteArray()
	var height:=PackedInt32Array()
	grid.resize(1600)
	height.resize(1600)
	if river:
		for y in 40:
			for x in range(17,23): grid[x+40*y]=6 if y>=18 and y<=21 else 5
	else:
		for x in range(17,23): grid[x+40*10]=2
		grid[18+40*17]=3
		grid[18+40*27]=1
		grid[2+40*35]=5
	var data:={"objects":[],"spread":false,"weather":"clear"}
	if river:
		data.objects.append({"id":"span","kind":"bridge","at":[160,160],"size":[48,28,3]})
	else:
		for x in range(17,23):
			data.objects.append({"kind":"tree","id":"fir"+str(x),"at":[x*8+4,84],"tag":"grove","flammable":false})
		data.objects.append({"kind":"house","id":"mill","at":[148,140],"variant":24,"hp":100,"flammable":false,
			"on_destroy":[{"action":"destroy","target":"fence","after":1.}]})
		data.objects.append({"kind":"service","id":"fence","at":[164,140],"variant":4})
		data.objects.append({"kind":"house","id":"heritage","at":[188,140],"breakable":false})
		data.objects.append({"kind":"service","id":"tank","at":[244,140],"variant":0})
		data.objects.append({"kind":"tree","id":"oak","at":[248,141]})
	data.merge(extra,true)
	var b:=Battle.new(74,{"extent":320,"points":[[260,160,-1]],"grid":grid,"elevation":height,"environment":data,
		"entries":[[[0,40],[0,160],[0,275]],[[320,40],[320,160],[320,275]]]})
	b.pilot=[false,false]
	return b

func props_test():
	var b:=fixture()
	var e=b.environment
	var m=b.map
	var start:=Vector2(104,84)
	var end:=Vector2(210,84)
	var o=e.props
	var mill=o.lookup("mill")
	var k:int=m.index(o.pos[mill])
	var before=e.snapshot()
	check(not m.clear(start,end,true),"woods occlude")
	e.action({"action":"destroy","tag":"grove"})
	e.flush(b)
	check(m.clear(start,end,true),"destroyed canopy opens line of sight")
	check(m.tiles[m.index(Vector2(140,84))]==0,"canopy removal changes surface")
	check(m.cover_at(m.index(Vector2(140,84)))<.30,"fallen trees reduce protection")
	e.action({"action":"repair","tag":"grove"})
	e.flush(b)
	check(not m.clear(start,end,true),"canopy restored")
	e.damage(mill,25.)
	check(o.stage[mill]==1,"broken roof")
	e.damage(mill,40.)
	check(o.stage[mill]==2,"partial collapse")
	e.damage(mill,42.)
	e.flush(b)
	check(o.stage[mill]==3 and m.tiles[k]==0,"collapse")
	check(m.shelter[k]>.5 and m.shelter[k]<.8,"rubble retains partial shelter")
	check(e.mobility(k,false,false)<e.mobility(k,true,false),"rubble slows vehicles")
	check(before.stages[mill]==0 and before.changes.is_empty(),"frame arrays stay immutable")
	check(o.stage[o.lookup("fence")]==0,"delayed link does not trigger early")
	for j in 5: b.step()
	check(o.stage[o.lookup("fence")]==3,"scripted delayed destruction")
	e.damage(o.lookup("heritage"),1000.)
	check(o.stage[o.lookup("heritage")]==0,"protected structure")
	e.damage(o.lookup("tank"),1000.)
	e.flush(b)
	check(o.stage[o.lookup("oak")]==3 and not e.fires.is_empty(),"fuel sets off local chain reaction")
	check(e.impacts==1,"fuel charge resolves once")
	e.restore(mill)
	e.flush(b)
	check(o.stage[mill]==0 and m.tiles[k]==3 and m.debris[k]==0.,"reversible damage")

func bridge_test():
	var b:=fixture({},true)
	var m=b.map
	var e=b.environment
	var start:=Vector2(76,160)
	var end:=Vector2(262,160)
	var u=b.spawn(b.groups[0],2,Vector2(160,160))
	b.groups[0].size=1
	m.budget=12
	b.front.update(b)
	check(not m.route(start,end,false).is_empty() and b.front.linked[0][b.front.cell(end)]==1,"bridge carries traffic and supplies")
	e.damage(e.props.lookup("span"),10000.)
	e.flush(b)
	check(m.routing_epoch==1 and m.corridors.is_empty(),"invalidate stale paths")
	check(m.route(start,end,false).is_empty() and not m.traversable(start,end),"destroyed deck closes road")
	check(not m.route(start,end,true).is_empty(),"amphibious path remains")
	check(b.front.linked[0][b.front.cell(end)]==0,"supply flood fill refreshed")
	check(m.tiles[m.index(u.pos)]!=5,"vehicle on failed deck recovers to bank")
	e.action({"action":"repair","target":"span"})
	e.flush(b)
	check(not m.route(start,end,false).is_empty() and b.front.linked[0][b.front.cell(end)]==1,"repair restores graph and supply")
	check(m.routing_epoch==2,"one route invalidation per change")

func combat_test():
	var b:=fixture()
	var e=b.environment
	var u=b.spawn(b.groups[0],2,Vector2(148,220))
	b.groups[0].size=1
	var k:int=b.map.index(u.pos)
	u.hp=0.
	b.recover()
	e.flush(b)
	check(e.hulks.size()==1 and e.hulks.values()[0].model==2,"destroyed hull retains type")
	check(e.mobility(k,false,false)<.7 and b.map.shelter[k]>.34,"wreck roadblock and cover")
	check(not b.map.clear(Vector2(85,220),Vector2(218,220),true),"burning wreck blocks observation")
	var i=b.spawn(b.groups[0],0,Vector2(125,120))
	i.hp=0.
	b.recover()
	check(e.hulks.size()==1,"no vehicle wreck from infantry")
	var old=e.snapshot()
	for s in 230: b.step()
	check(e.fires.is_empty() and b.map.clear(Vector2(85,220),Vector2(218,220),true),"smoke clears")
	check(e.hulks.size()==1 and old.burning.size()==1 and e.snapshot().burning.is_empty(),"cold wreck persists, old frame unchanged")
	var w:Dictionary=b.data.units[15].weapons[0]
	b.weapons.impact(b,Vector2(148,140),1,w)
	e.flush(b)
	check(e.props.stage[e.props.lookup("mill")]==3,"shell damages scenery without a unit target")
	var n:int=e.scars.size()
	b.weapons.impact(b,Vector2(20,284),1,w)
	e.flush(b)
	check(e.scars.size()==n+1 and e.scars.values()[-1].type==e.MARK_WATER,"water splash without crater")
	check(b.map.debris[b.map.index(Vector2(20,284))]==0.,"water remains passable to swimmers")
	var rng_state:int=b.rng.state
	for j in 1200:
		var p:=Vector2((j%40)*8+4,(j/40)*8+4)
		e.strike(p,4.,18.)
		if j%3==0: e.wreck(p,2,0,0.,0.)
	e.flush(b)
	check(e.scars.size()<=e.MAX_SCARS and e.fires.size()<=e.MAX_FIRES and e.hulks.size()<=e.MAX_HULKS,"bounded state")
	check(rng_state==b.rng.state,"environment does not perturb combat RNG")
	e.strike(Vector2(9000,0),10.,50.)
	check(e.scars.size()<=e.MAX_SCARS,"off-map impacts ignored")

func weather_test():
	var b:=fixture({"timeline":[{"after":1.,"action":"weather","mode":"rain","seconds":2.}]})
	var c=b.environment.climate
	check(c.vision==1. and c.wet==0.,"clear start")
	for i in 9: b.step()
	check(c.rain>0. and c.rain<.64 and c.vision<1.,"weather front interpolates")
	for i in 398: b.step()
	check(c.wet>.85 and c.vision<.83,"accumulation and visibility")
	check(c.speed(0,false,false)<c.speed(0,false,true) and c.speed(0,false,true)<c.speed(1,false,false),"soft ground, tracks and roads")
	c.set_front("clear",0.)
	b.step()
	check(c.wet>.80 and c.vision==1.,"drying is delayed")
	var a:=Climate.new(581,"continental",{"weather":"squall"})
	var d:=Climate.new(581,"continental",{"weather":"squall"})
	for t in range(1,610):
		a.step(t)
		d.step(t)
	check(a.rain==0. and a.snow>.8 and a.pack==1.,"cold front produces snow")
	check(a.snapshot()==d.snapshot(),"repeatable climate")
	var hot:=Climate.new(46,"temperate",{"weather":"clear","snowpack":.5})
	hot.step(1)
	check(hot.pack<.5 and hot.wet>0.,"thaw")

func _init():
	props_test()
	combat_test()
	weather_test()
	bridge_test()
	print("ENVIRONMENT checks ",checks," failures ",failures)
	quit(int(failures>0))
