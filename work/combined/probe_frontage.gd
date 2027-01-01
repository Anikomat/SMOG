extends "deploy.gd"
## Replay a saved paired job with read-only order, reservation and badge
## tracing. Compare against its original result before using the trace.

class TraceBattle extends "res://sim/battle.gd":
	var team:=-1
	var trace:=[]
	var in_planner:=-1
	var in_strategy:=-1

	static func point(p:Vector2) -> Array:
		if not p.is_finite(): return []
		return [snappedf(p.x,.01),snappedf(p.y,.01)]

	func snapshot(g:Group) -> Dictionary:
		var pos:=g.capture_position()
		var flag:=-1
		for k in points.size():
			if point_masks[k] and pos.distance_to(points[k])<=ranges.point:
				flag=k
				break
		var bearer:=g.badge_unit()
		var line_points:=[]
		for mark in g.line: line_points.append(point(mark))
		var aiming:=[]
		var tagged:=[]
		var active:=0
		var contact:=0
		var moving:=0
		var occupied:=0
		var actual:=[]
		for u:Squad in g.units:
			if u.hp<=0 or u.role>=4 or u.defence or u.aerial or u.staging or u.ride or u.state!=0: continue
			active+=1
			moving+=int(u.moving)
			contact+=int(u.engaged_until>=time)
			if flag>=0 and u.pos.distance_to(points[flag])<=ranges.point: occupied+=1
			if flag>=0 and not u.goals.is_empty() and u.goals[-1].distance_to(points[flag])<=ranges.point:
				aiming.append(u.id)
			if u==bearer:
				for p in u.goals: tagged.append(point(p))
				actual=[u.id,point(u.pos),u.leg,u.joined,u.engaged_until,u.moving]
		return {"group":g.id,"objective":g.objective,"order":g.order_id,"mode":g.mode,"due":g.plan_due,
			"order_plan":g.plan_order,"type":g.plan_type,"screen":point(g.plan_screen),"issued":g.issued_at,
			"line":line_points,"pin":point(pos),"flag":flag,"center":point(g.center),"retreat":g.retreat,
			"active":active,"arrivals":g.arrivals.size(),"moving":moving,"contact":contact,
			"bearer":actual,"goals":tagged,"inside":occupied,"aim_inside":aiming}

	func strategy(s:int,ai:=false):
		in_strategy=s
		super.strategy(s,ai)
		in_strategy=-1

	func command(id:int,mode:int,line:PackedVector2Array):
		trace.append({"tick":time,"event":"input","id":id,"mode":mode})
		super.command(id,mode,line)

	func buy(g:Group,ids:Array) -> bool:
		var ok:=super.buy(g,ids)
		if g and g.team==team:
			trace.append({"tick":time,"event":"buy","ok":ok,"strategy":in_strategy,"g":snapshot(g)})
		return ok

	func activate(g:Group,mode:int,line:PackedVector2Array,plan:Spearhead=null,via:=Vector2.INF):
		super.activate(g,mode,line,plan,via)
		if g.team==team:
			trace.append({"tick":time,"event":"activate","planner":in_planner,"strategy":in_strategy,"g":snapshot(g)})

class TraceCommander extends "res://sim/command_policy.gd":
	func command(brain,b,g,reserved:Dictionary,pressure:PackedFloat32Array,board:Board=null):
		var before:Dictionary=b.snapshot(g)
		var old:=int(calls[g.team])
		var features:={}
		if board:
			features={"required":Array(board.required),"committed":Array(board.committed),"claims":Array(board.claims),
				"holders":Array(board.holder),"power":Array(board.power),"pressure":Array(board.pressure)}
		b.in_planner=g.id
		super.command(brain,b,g,reserved,pressure,board)
		b.in_planner=-1
		b.trace.append({"tick":b.time,"event":"command","before":before,"g":b.snapshot(g),"board":features,
			"rescored":old!=calls[g.team],"claim":board.claims[g.id] if board else -2})

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size() not in [3,4]:
		printerr("Expected paired job folder, side, output filename")
		quit(2)
		return
	var source:=args[0]
	var team:=int(args[1])
	var cfg:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source.path_join("policy.json")))
	var jobs:Array=JSON.parse_string(FileAccess.get_file_as_string(source.path_join("jobs.json")))
	var original:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source.path_join("out.json")))
	var job:Dictionary=jobs[team]
	var expected:Dictionary=original.rows[team]
	var b:=TraceBattle.new(int(job.seed),field(job))
	b.pilot=[true,true]
	b.income=job.rate
	b.set_starting_cash(int(job.cash))
	b.team=team
	if not prepare(b,job,cfg):
		quit(2)
		return
	var commander:=TraceCommander.new()
	commander.weights=b.tactics.commanders[team].weights
	if not commander.load_layers(cfg.mission):
		quit(2)
		return
	b.tactics.commanders[team]=commander
	var meter:=Frontage.new()
	var frames:=[]
	for k in int(job.ticks):
		b.step()
		if b.time%5==0:
			meter.sample(b)
			var sample:=[]
			for g in b.groups:
				if g.team==team and g.alive and g.size:
					var snap:=b.snapshot(g)
					snap.fee=meter.credit.get(g.id,0.)
					sample.append(snap)
			frames.append({"tick":b.time,"owner":Array(b.owner),"presence":Array(b.presence),"groups":sample})
		if b.winner>=0: break
	var summary:=meter.results()
	var exact:bool=expected.time==b.time and expected.shots==b.weapons.fired
	for t in 2:
		var ref:Dictionary=expected.sides[t]
		exact=exact and ref.scores==b.scores[t] and absf(ref.fee-meter.charges[t])<.00001
		exact=exact and absf(ref.cash-b.money[t])<.00001 and ref.orders==b.deployment[t].purchases[t]
		exact=exact and ref.front.peak_badges==summary[t].peak_badges
		exact=exact and absf(ref.front.excess_seconds-summary[t].excess_seconds)<.00001
	var points:=[]
	for p in b.points: points.append(TraceBattle.point(p))
	var result:={"seed":job.seed,"team":team,"points":points,"radius":b.ranges.point,"map":job.map,"scores":b.scores,
		"match":exact,"shots":b.weapons.fired,"summary":summary,"events":b.trace,"frames":frames}
	var file:=FileAccess.open(args[2],FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"",false,true))
	file.close()
	print("FRONTAGE PROBE ",int(job.seed)," candidate ",team," matched ",exact," ",summary[team])
	quit(int(not exact and not (args.size()==4 and args[3]=="compare")))
