extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Relay=preload("res://sim/relay.gd")
var checks:=0
var errors:=0

func check(ok:bool,what:String):
	checks+=1
	if ok: return
	errors+=1
	printerr("FAIL ",what)

func empty():
	var grid:=PackedByteArray()
	var terrain:=PackedInt32Array()
	grid.resize(1600)
	terrain.resize(1600)
	var b:=Battle.new(301,{"extent":320,"grid":grid,"elevation":terrain,"points":[[149,157,-1]],
		"entries":[[[0,50],[0,160],[0,302]],[[320,50],[320,160],[320,302]]]})
	b.pilot=[false,false]
	b.time=60
	b.tactics.approach.configure("joint")
	return b

func spot(b,v):
	v.seen=b.time+3
	b.weapons.add_contact(v)

func relay():
	var b:Battle=empty()
	var g:=b.groups[0]
	g.size=1
	var u:=b.spawn(g,0,Vector2(107,160))
	var m=u.people
	var other:=b.spawn(b.groups[1],0,Vector2(136,160))
	var target:=PackedVector2Array([Vector2(232,120),Vector2(232,200)])
	b.issue(g,b.ADVANCE,target)
	u.contact=other.pos
	u.contact_until=b.time+8
	m.reload_at.fill(0)
	Relay.prepare(b,g,u)
	check(not m.watch,"unconfirmed report")
	spot(b,other)
	Relay.prepare(b,g,u)
	var first:int=m.watch
	check(first>0 and first<(1<<m.alive)-1,"moving and covering elements")
	var stationary:=0
	var watch:PackedVector2Array=m.pos.duplicate()
	u.pos+=Vector2(1,0)
	m.follow(b,u)
	for j in 6:
		if watch[j]==m.pos[j]: stationary+=1
	check(stationary>0 and stationary<6,"supporters stay planted")
	b.time+=5
	other.seen=b.time+3
	Relay.prepare(b,g,u)
	check(m.watch!=first,"release to ready replacement")
	m.reload_at.fill(300)
	Relay.prepare(b,g,u)
	check(not m.watch,"all reloads block")
	m.reload_at.fill(0)
	for y in 40: b.map.tiles[40*y+15]=4
	Relay.prepare(b,g,u)
	check(not m.watch,"hill blocks the firing team")
	b.map.tiles.fill(0)
	u.ammo=0.
	u.at_rounds=0
	Relay.prepare(b,g,u)
	check(not m.watch,"empty weapons")
	u.ammo=100.
	u.hold_fire=true
	u.next_plan=b.time+8
	Relay.prepare(b,g,u)
	check(not m.watch,"hold fire")
	u.hold_fire=false
	m.health[0]=0.
	m.alive-=1
	Relay.prepare(b,g,u)
	check(m.watch!=0 and not (m.watch&1),"no dead gunner")
	other.seen=b.time-1
	Relay.prepare(b,g,u)
	check(not m.watch,"lost contact")
	other.seen=b.time+1
	for mode in [b.MOVE,b.HOLD,b.COLUMN]:
		b.issue(g,mode,target)
		Relay.prepare(b,g,u)
		check(not m.watch and m.guard.count(0)==6,"do not override "+str(mode))
	b.issue(g,b.ADVANCE,target)
	g.retreat=true
	Relay.prepare(b,g,u)
	check(not m.watch,"do not hold withdrawal")
	g.retreat=false
	u.state=b.Rotation.OUTBOUND
	Relay.prepare(b,g,u)
	check(not m.watch,"yield to logistics")

func support():
	var b:Battle=empty()
	var a=b.tactics.approach
	var g:=b.groups[0]
	g.size=2
	var t:=b.spawn(g,2,Vector2(122,160))
	var f:=b.spawn(g,0,Vector2(105,150))
	var enemy:=b.spawn(b.groups[1],1,Vector2(208,160))
	var order:=PackedVector2Array([Vector2(240,120),Vector2(240,205)])
	b.issue(g,b.ADVANCE,order)
	t.moving=true
	f.moving=true
	t.contact=enemy.pos
	t.contact_until=b.time+8
	t.cooldown.fill(0.)
	a.screen(b,g,t)
	check(t.covering_ally==-1,"no hidden target")
	spot(b,enemy)
	t.cooldown.fill(2.)
	a.screen(b,g,t)
	check(t.covering_ally==-1,"no long wait for reload")
	t.cooldown.fill(0.)
	a.screen(b,g,t)
	check(t.covering_ally==f.id,"loaded tank covers friendly crossing")
	var prior:=t.pos
	b.move(t,g)
	check(t.pos==prior and not t.moving,"gun vehicle stops to shoot")
	enemy.seen=b.time-1
	a.screen(b,g,t)
	check(t.covering_ally==-1,"release tank on lost sight")
	b.issue(g,b.COLUMN,order)
	enemy.seen=b.time+4
	t.moving=true
	a.screen(b,g,t)
	check(t.covering_ally==-1,"no convoy interruption")
	b.issue(g,b.ADVANCE,order)
	f.moving=false
	a.screen(b,g,t)
	check(t.covering_ally==-1,"never wait for an idle team")
	f.moving=true
	a.screen(b,g,t)
	b.time+=5
	a.screen(b,g,t)
	check(t.covering_ally==-1,"hard bound on stop")
	t.cooldown.fill(0.)
	check(a.supports(b,t,[enemy.pos,0,Vector2.ZERO,[],enemy.protection]),"line of fire supports another squad")
	for y in 40: b.map.tiles[y*40+19]=4
	check(not a.supports(b,t,[enemy.pos,0,Vector2.ZERO,[],enemy.protection]),"no support through hill")

class ForceBranch:
	func wants(_u): return true
	func sample(_b,_u,_end,options,_inputs): return options.size()-1

func path():
	var b:Battle=empty()
	var a=b.tactics.approach
	var brain=b.tactics
	var g:=b.groups[0]
	g.size=1
	var u:=b.spawn(g,1,Vector2(68,160))
	var v:=b.spawn(b.groups[1],2,Vector2(186,160))
	var line:=PackedVector2Array([Vector2(242,142),Vector2(242,180)])
	b.issue(g,b.ADVANCE,line)
	var pending:=PackedVector2Array([Vector2(135,160),Vector2(180,180),u.goals[-1]])
	u.route=pending.duplicate()
	a.observer=ForceBranch.new()
	check(not a.plan(brain,b,g,u,[]),"no route answer out of fog")
	spot(b,v)
	brain.siting.begin_review(u.id)
	var intel:Array=brain.siting.contacts(b,u,true)
	check(intel.size()==1,"team observation")
	check(is_same(intel,brain.siting.contacts(b,u,true)),"share reports within a single review")
	check(not is_same(intel,brain.siting.contacts(b,v,true)),"other side cannot reuse reports")
	brain.siting.end_review()
	var mark:=v.pos
	v.pos+=Vector2(1.,0.)
	var current:Array=brain.siting.contacts(b,u,true)
	check(current.size()==1 and current[0][0]==v.pos and intel[0][0]==mark,"fresh report after movement in the same tick")
	v.pos=mark
	var ref:=Vector2(100,160)
	var x:PackedFloat32Array=a.features(b,g,u,ref,u.goals[-1],intel,[],PackedVector2Array())
	check(x.size()==32 and x[12]>.99 and x[13]>.99 and x[14]>.9,"time on exposed segment")
	u.seen=b.time+300
	v.ammo=0.
	v.cooldown.fill(200.)
	var same:PackedFloat32Array=a.features(b,g,u,ref,u.goals[-1],brain.siting.contacts(b,u,true),[],PackedVector2Array())
	check(same==x,"no own detection flag or enemy magazine")
	b.map.tiles[b.map.index(Vector2(84,160))]=2
	var wood:PackedFloat32Array=a.features(b,g,u,ref,u.goals[-1],intel,[],PackedVector2Array())
	check(wood[12]<x[12] and wood[13]<x[13] and wood[15]>0.,"intermediate shelter changes score inputs without endpoint change")
	var supported:PackedFloat32Array=a.features(b,g,u,ref,u.goals[-1],intel,[ref],PackedVector2Array([u.pos]))
	check(supported[19]>0. and supported[27]>0.,"support and spacing")
	b.map.tiles.fill(0)
	var dest:=u.goals[-1]
	check(a.plan(brain,b,g,u,[]),"test a legal branch")
	check(u.route.slice(1)==pending and u.goals[-1]==dest and g.line==line,"waypoints and requested landing preserved")
	check(b.map.traversable(u.pos,u.bend) and b.map.traversable(u.bend,pending[0]),"both legs legal")
	a.plan(brain,b,g,u,[])
	check(u.route.size()==4,"no nested bends")
	b.issue(g,b.COLUMN,line)
	check(not u.bend.is_finite() and u.recheck==0,"reassign clears pre-existing detour")
	var original:=u.goals.duplicate()
	var fwd:=u.pos.direction_to(u.goals[0])
	check(a.plan(brain,b,g,u,[]) and absf((u.bend-u.pos).cross(fwd))<=6.001 and u.goals==original,"column remains inside corridor")
	b.issue(g,b.ADVANCE,line)
	for y in 40: b.map.tiles[40*y+13]=5
	check(not a.plan(brain,b,g,u,[]) and u.route.is_empty(),"no shortcut over water")
	b.map.tiles.fill(0)
	b.issue(g,b.MOVE,line)
	check(not a.plan(brain,b,g,u,[]),"respect movement order")
	b.issue(g,b.ADVANCE,line)
	g.retreat=true
	check(not a.plan(brain,b,g,u,[]),"yield to fallback")

func secure():
	var b:Battle=empty()
	var g:=b.groups[0]
	var h:=b.map.hex
	var p:=h.point(h.cell(Vector2(140,150)))
	g.size=1
	var u:=b.spawn(g,1,p)
	var enemy:=b.spawn(b.groups[1],2,p+Vector2(98,0))
	b.issue(g,b.ADVANCE,PackedVector2Array([p-Vector2(0,30),p+Vector2(0,30)]))
	u.goals=PackedVector2Array([p])
	u.leg=1
	var spot1:=p+Vector2(6.9,0)
	if b.map.index(spot1)==b.map.index(p): spot1=p-Vector2(6.9,0)
	b.map.tiles[b.map.index(spot1)]=2
	spot(b,enemy)
	var a=b.tactics.approach
	a.edge(b.tactics,b,g,u,[])
	var arrival:=u.goals[-1]
	check(u.site_chosen and u.leg==0 and arrival!=p and h.cell(arrival)==h.cell(p),"walk to cover inside ordered hex")
	check(b.map.tiles[b.map.index(arrival)]==2 and arrival.distance_to(b.points[0])<=b.ranges.point,"preserve objective")
	u.leg=1
	u.pos=arrival
	a.edge(b.tactics,b,g,u,[])
	check(a.shifted==1,"one adjustment per order")

func fast_path():
	# Check the inexpensive gate against the actual model input on mixed
	# terrain, two contacts and varying distances, independently of the AI.
	var b:Battle=empty()
	var a=b.tactics.approach
	var g:=b.groups[0]
	var u:=b.spawn(g,0,Vector2(125.,122.))
	var rng:=RandomNumberGenerator.new()
	rng.seed=97133
	for i in b.map.tiles.size():
		b.map.tiles[i]=rng.randi()%7
	var exact:=true
	for i in 256:
		var p:=u.pos+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(15.,48.)
		var intel:=[]
		for j in 1+i%2:
			var t:=Vector2(rng.randf_range(25.,219.),rng.randf_range(40.,228.))
			intel.append([t,rng.randf_range(20.,105.),Vector2(12.,rng.randf_range(58.,185.)),[],0])
		var full:PackedFloat32Array=a.features(b,g,u,p,Vector2(180,110),intel,[],PackedVector2Array())
		var quick:PackedFloat32Array=a.exposure(b.map,u,p,intel)
		if quick!=PackedFloat32Array([full[12],full[14],full[15]]): exact=false
	check(exact,"exposure prefilter equals full network inputs at 256 positions")
	b.map.tiles.fill(0)
	var enemy:=b.spawn(b.groups[1],0,Vector2(127.98,130.))
	spot(b,enemy)
	var at:=Vector2(150.04,130.)
	enemy.pos.x+=.12
	check(Relay.visible(b,u,at)==enemy,"retained sight of a contact that crossed the previous bucket boundary")
	var red:=[]
	for i in 96:
		var p:=Vector2(rng.randf_range(63.,227.),rng.randf_range(63.,227.))
		var v:=b.spawn(b.groups[1],(i%4),p)
		spot(b,v)
		red.append(v)
		v.pos+=Vector2.from_angle(i*.37)*b.weapons.ground_step*.93
		if i%7==0: v.seen=b.time-1
	red.append(enemy)
	var same:=true
	for i in 192:
		var p:=Vector2(rng.randf_range(4.,296.),rng.randf_range(4.,296.))
		var radius:float=22. if i%2 else 64.
		var best=null
		var d2:=radius*radius
		for v in red:
			if v.seen<b.time or v.hp<=0 or v.aerial: continue
			var bin:=Vector2i(v.prev/b.weapons.CELL)-Vector2i(p/b.weapons.CELL)
			if absi(bin.x)>1 or absi(bin.y)>1: continue
			var d:float=p.distance_squared_to(v.pos)
			if d<d2:
				d2=d
				best=v
		if Relay.visible(b,u,p,radius)!=best: same=false
	check(same,"nearby contact matches the original search over 192 queries")

func model():
	var b:Battle=empty()
	var a=b.tactics.approach
	check(a.layers.size()==6 and a.gain>0.,"valid model")
	check(not a.load_model("res://assets/siting_trial.json"),"reject wrong model")
	var ref=JSON.parse_string(FileAccess.get_file_as_string("res://../work/approach/parity.json"))
	var worst:=0.
	for i in ref.x.size():
		var y:PackedFloat32Array=a.predict(b.tactics,PackedFloat32Array(ref.x[i]))
		for j in 4: worst=maxf(worst,absf(y[j]-ref.y[i][j]))
	check(worst<.00001,"same forecasts as training")
	print("forecast max error ",worst)

func _init():
	model()
	fast_path()
	relay()
	support()
	path()
	secure()
	print("APPROACH checks ",checks," failures ",errors)
	quit(int(errors>0))
