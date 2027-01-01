extends SceneTree
const Risk=preload("res://tests/frontage_score.gd")
const Battle=preload("res://sim/battle.gd")
const Arena=preload("res://tests/arenas.gd")
var failures:=0

func check(ok:bool,msg:String):
	if ok: return
	failures+=1
	printerr("FAIL ",msg)

func squad(b:Battle,side:int,at:Vector2,n:int) -> Battle.Group:
	var g:=b.create(side,"test",1)
	g.size=n
	g.center=at
	for i in n:
		g.roster.append(2)
		b.spawn(g,2,at+Vector2(0.,i*6.-(n-1)*3.))
	b.Reinforcements.track_body(g,b.time)
	return g

func observation_and_clocks():
	var b:=Battle.new(253,Arena.arena(253,0))
	b.map.tiles.fill(0)
	b.point_masks.fill(0)
	b.point_masks[1]=3
	b.time=5
	var p:=b.points[1]
	squad(b,0,p+Vector2(-8.,0.),4)
	var second:=squad(b,0,p+Vector2(8.,0.),4)
	var enemy:=squad(b,1,p+Vector2(73.,0.),6)
	enemy.units[0].seen=b.time
	for offset in [73.,123.]:
		for i in range(1,enemy.units.size()): enemy.units[i].pos.x=p.x+offset
		b.capture()
		var log:=Risk.new()
		for i in 10: log.sample(b)
		check(b.presence[1]==1 and log.lingering[0]==0. and log.results()[0].penalty==0.,"moving hidden wing cannot change need for support")
	enemy.units[0].seen=-1
	var support:=b.groups[1]
	support.size=1
	support.roster.append(Battle.Catalog.SAM)
	var sam:=b.spawn(support,Battle.Catalog.SAM,p+Vector2(18.,0.))
	sam.seen=b.time
	var defence:=Risk.new()
	for i in 8: defence.sample(b)
	check(defence.results()[0].penalty>0.,"air-only launchers cannot justify a second ground group")
	for u in second.units: u.pos.x=p.x+80.
	var relief:=Risk.new()
	for i in 8: relief.sample(b)
	for u in second.units: u.pos.x=p.x+26.
	for i in 3: relief.sample(b)
	check(relief.lingering[0]==0. and relief.extra[0]==3.,"entry from outer screen has full grace")
	relief.sample(b)
	check(relief.lingering[0]==1.,"flag clock resumes after grace")
	b.support.batteries[1].available=0
	check(b.support.request(b,1,"artillery",p),"late barrage accepted")
	for i in 3: relief.sample(b)
	check(relief.barrage[0]==0.,"barrage starts a fresh clock")
	for i in 4: relief.sample(b)
	check(relief.barrage[0]>0.,"barrage counts sustained clustering")
	var old:Dictionary=relief.results()[0]
	b.deathmatch=true
	for i in 17: relief.sample(b)
	var later:Dictionary=relief.results()[0]
	check(later.samples==old.samples+17 and later.penalty==old.penalty and later.scoring_seconds==old.scoring_seconds,"no discount after flag scoring ends")
	b.deathmatch=false
	second.objective=1
	second.plan_order=second.order_id
	b.issue(second,b.COLUMN,PackedVector2Array([p+Vector2(170.,0.)]))
	for u in second.units: u.moving=true
	var manual:=Risk.new()
	for i in 9: manual.sample(b)
	check(manual.results()[0].penalty==0.,"superseded AI objective does not charge a manual transit")

func _init():
	observation_and_clocks()
	var b:=Battle.new(253,Arena.arena(253,0))
	b.map.tiles.fill(0)
	b.time=5
	var p:=b.points[1]
	var first:=squad(b,0,p+Vector2(-8,0),6)
	var safe:=Risk.new()
	for i in 10: safe.sample(b)
	check(safe.results()[0].penalty==0.,"one holder has no cost")
	var second:=squad(b,0,p+Vector2(8,0),6)
	for i in 3: safe.sample(b)
	check(safe.results()[0].excess_seconds>0. and safe.results()[0].penalty==0.,"handover cannot bill the existing holder")
	second.mode=b.COLUMN
	for u in second.units: u.moving=true
	for i in 10: safe.sample(b)
	check(safe.results()[0].penalty==0.,"column transiting another flag")
	second.mode=b.HOLD
	for u in second.units: u.moving=false
	var usual:=Risk.new()
	for i in 3: usual.sample(b)
	check(usual.results()[0].penalty==0.,"brief handover")
	for i in 7: usual.sample(b)
	var ordinary:Dictionary=usual.results()[0]
	check(ordinary.penalty>0. and ordinary.nuclear_seconds==0.,"unnecessary overlap is penalized in opening")
	check(ordinary.lingering_seconds==7. and ordinary.excess_seconds==10.,"separate grace and occupancy telemetry")
	b.escalation.level=1
	var hazard:=Risk.new()
	for i in 10: hazard.sample(b)
	var high:Dictionary=hazard.results()[0]
	check(high.penalty>ordinary.penalty and high.peak_badges==2,"nuclear exposure increases cost")
	check(hazard.group_penalty(first.id)>0. and hazard.group_penalty(second.id)>0.,"individual trajectories charged")
	var enemy:=squad(b,1,p+Vector2(24,0),6)
	for u in enemy.units: u.seen=b.time
	var contest:=Risk.new()
	for i in 10: contest.sample(b)
	check(contest.results()[0].penalty==0.,"visible defenders justify reserves")
	for u in enemy.units: u.seen=b.time-1
	enemy.units[0].seen=b.time
	var partial:=Risk.new()
	for i in 10: partial.sample(b)
	check(partial.results()[0].penalty==0.,"one visible defender can justify one relief order")
	enemy.units[0].seen=b.time-1
	var hidden:=Risk.new()
	for i in 10: hidden.sample(b)
	check(hidden.results()[0].penalty==high.penalty,"no hidden contact bonus")
	for g in [first,second]:
		for u in g.units: u.hp=u.model.hp*.23
	var weak:=Risk.new()
	for i in 10: weak.sample(b)
	check(weak.results()[0].penalty==0.,"remnants can share a point")
	b.point_masks.fill(0)
	b.support.batteries[1].available=0
	check(b.support.request(b,1,"artillery",p),"valid barrage away from a flag")
	for g in [first,second]:
		for u in g.units: u.hp=u.model.hp
	var shell:=Risk.new()
	for i in 10: shell.sample(b)
	check(shell.results()[0].barrage_seconds>0. and shell.results()[0].penalty>0.,"parked groups share one shell footprint")
	first.mode=b.COLUMN
	for u in first.units: u.moving=true
	var crossing:=Risk.new()
	for i in 10: crossing.sample(b)
	check(crossing.results()[0].penalty==0.,"no off-point charge for a travelling column")
	for u in first.units: u.moving=false
	for i in 8: crossing.sample(b)
	check(crossing.results()[0].penalty>0.,"stopped column in a barrage is exposed")
	print("FRONTAGE one 0 opening ",ordinary.penalty," nuclear ",high.penalty," defended ",contest.results()[0].penalty," failures ",failures)
	quit(int(failures>0))
