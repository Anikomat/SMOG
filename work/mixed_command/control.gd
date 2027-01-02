extends "study.gd"
## Equal people, equipment, initial positions and per-unit random draws.
## Compare actual one-line orders with two explicitly drawn support lines.
const Internal=preload("internal.gd")
const SETUPS:=["single","wings","roles","parallel","screen","wave","layers","stagger","delay","shuttle","adaptive","adaptive_sight"]
const SCENES:=["clear","field","grove","blocks","armor","city_armor","wood_armor","field_foot"]

func partition(b,g,bodies:Array,by_role:bool):
	var second=b.create(g.team,"2",1)
	second.feed=false
	second.replenish=false
	g.units.clear()
	g.roster=[]
	g.size=0
	for i in bodies.size():
		var u=bodies[i]
		var back:bool=u.people.foot if by_role else i>=6
		var wing=second if back else g
		u.group=wing.id
		u.slot=wing.units.size()
		u.roster_slot=u.slot
		wing.roster.append(u.model.sku)
		wing.units.append(u)
		wing.size+=1
	for wing in [g,second]:
		wing.center=Vector2.ZERO
		for u in wing.units: wing.center+=u.pos
		wing.center/=wing.size
		wing.body_changed=true
	if by_role:
		assert(g.units.all(func(u):return not u.people.foot))
		assert(second.units.all(func(u):return u.people.foot))
	else:
		assert(g.size==6 and second.size==6)
		assert(g.units.any(func(u):return u.people.foot) and second.units.any(func(u):return u.people.foot))
	b.issue(second,b.HOLD,PackedVector2Array([second.center]))
	return second

func order(b,side:int,ids:Array,center:Vector2):
	Commands.apply(b,["order",ids,b.ADVANCE,PackedVector2Array([center+Vector2(0,-84),center+Vector2(0,84)])],side)

func trial(layout:int,side:int,seed_id:int,plan:int,pack:int,seconds:int):
	var land:int=[0,1,2,3,4,3,2,1][layout]
	var b=B.new(seed_id,arena(land,side))
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	var rng=RandomNumberGenerator.new()
	rng.seed=seed_id
	var g=b.groups[side]
	var enemy=b.groups[1-side]
	var dest:=mirror(PIN,side)
	var ids=F.pack(b.data,pack,1)
	add(b,g,ids,HOME,side,true,rng)
	var guard:Array=[[],[1,2,1],[7,1,0,7],[0,1,7,0],[2,1,12,2,1]][[0,1,2,3,4,4,4,3][layout]]
	if guard.size(): add(b,enemy,guard,PIN,side,false,rng)
	var bodies:Array=g.units.duplicate()
	var walkers=bodies.filter(func(u):return u.people.foot)
	var armour=bodies.filter(func(u):return not u.people.foot and u.role<4)
	var heads:=0
	var value:=0.
	for u in walkers: heads+=u.people.alive
	for u in armour: value+=u.model.price
	var count=Count.new()
	count.side=side
	if plan==11: b.weapons=Profile.new(LENGTH)
	b.weapons.recorder=count
	var deciding:=OS.get_cmdline_user_args().has("--adaptive")
	# Both arms share one ordinary three-tick observation cycle on hold
	# before the player draws a single line. No knowledge from later ticks.
	if deciding:
		for _j in 3:
			b.step()
			count.observe(b.time,walkers)
	var second
	var split:=plan>=1 and plan<=5
	if split:
		second=partition(b,g,bodies,plan in [2,3,4])
		assert(g.size+second.size==ids.size() and b.cost(g.roster)+b.cost(second.roster)==b.cost(ids))
		assert(bodies.all(func(u):return b.groups[u.group].units[u.slot]==u and b.groups[u.group].roster[u.slot]==u.model.sku))
	match plan:
		0,10,11: order(b,side,[g.id],dest)
		1,2: order(b,side,[g.id,second.id],dest)
		3:
			order(b,side,[g.id],dest)
			order(b,side,[second.id],dest)
		4:
			# 160 m before the objective. Only the infantry line aims inside.
			order(b,side,[g.id],mirror(PIN-Vector2(80,0),side))
			order(b,side,[second.id],dest)
		5: order(b,side,[g.id],dest)
		6,7,8,9:
			order(b,side,[g.id],dest)
			Internal.install(b,g,plan)
	var order_id:int=g.order_id
	var visited:={}
	var aboard:={}
	var cars:={}
	var capture:=-1
	var entry:=-1
	var foot:=-1
	var joint:=0
	var separated:=0
	var occupied:=0
	var last:=0
	var choice:=0
	if plan>=10:
		choice=Internal.choose(b,g)
		if choice: Internal.install(b,g,choice)
	for i in range(b.time,seconds*5):
		if i==60 and plan==5: order(b,side,[second.id],dest)
		b.step()
		count.observe(b.time,walkers)
		for u in walkers:
			if u.embarked(): aboard[u.id]=true
			if u.riding_car(): cars[u.id]=true
		if b.time%5: continue
		var t:int=b.time/5
		var present:bool=(b.presence[0]&(1<<side))!=0
		if present and entry<0: entry=t
		if b.owner[0]==side and capture<0: capture=t
		last=0
		for u in walkers:
			if u.hp<=0. or u.embarked() or u.riding_car(): continue
			if b.sectors.contains(0,u.badge_position()-dest):
				visited[u.id]=true
				if foot<0: foot=t
				last+=1
		if present:
			occupied+=1
			if last: joint+=1
			else: separated+=1
	assert(b.time==seconds*5 and g.order_id==order_id)
	var alive:=0
	var left:=0.
	var silent:=0
	for u in walkers:
		alive+=u.people.alive
		if u.hp<=0 and not count.targets.has(u.id): silent+=1
	for u in armour: left+=u.model.price*maxf(0.,u.hp)/u.model.hp
	var row={"layout":SCENES[layout],"side":side,"seed":seed_id,"pack":pack,"mode":SETUPS[plan],
		"price":b.cost(ids),"groups":2 if split else 1,"orders":2 if plan in [3,4,5] else 1,"t":b.time/5,
		"first":entry,"foot":foot,"capture":capture,"own":int(b.owner[0]==side),"allies":heads,"alive":alive,"inf":walkers.size(),
		"veh":snappedf(left/value,.0001),"foes":enemy.units.size(),"visited":visited.size(),"silent_loss":silent,
		"last":last,"rescues":b.transport.rescues[side],"rode":aboard.size(),"cars":cars.size(),
		"presence":occupied,"together":joint,"solo":separated,"hits":count.hits.size(),
		"rifles":walkers.filter(func(u):return u.model.id!=7 and count.targets.has(u.id)).size(),
		"rifle_hits":walkers.filter(func(u):return u.model.id!=7 and count.hits.has(u.id)).size(),
		"at_teams":walkers.filter(func(u):return u.model.id==7 and count.targets.has(u.id)).size()}
	if deciding: row.choice=SETUPS[choice]
	print("DATA ",JSON.stringify(row))

func run_job(a:PackedStringArray):
	for seed_id in range(int(a[1]),int(a[1])+int(a[2])):
		for layout in a[4]:
			for side in a[5]:
				for variant in a[6]:
					if not collection_lease.active(): return
					var plan:int=[0,10,11][int(variant)] if a.has("--adaptive") else int(variant)
					trial(int(layout),int(side),seed_id,plan,int(a[0]),int(a[3]))
