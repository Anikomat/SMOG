extends SceneTree
## The only policy substitution is the mission scorer. Battle.step owns
## strategy cadence, reservations, visible pressure, procurement and routing.
const Battle=preload("res://sim/battle.gd")
const Command=Battle.Tactics.Commander
const Arenas=preload("res://tests/arenas.gd")
const Frontage=preload("res://tests/frontage_score.gd")
const ACTIVE:="res://assets/validated_ai.json"
const KITS:=[[0,0,1,2,3,5],[0,6,8,10,4,16],[0,0,9,11,12,17],[6,7,1,2,13,14]]
var rows:=[]
var samples:=[]
var baseline:Dictionary
var candidate:Dictionary

class MeasuredBattle extends "res://sim/battle.gd":
	var planning:=-1
	var bypass:=0
	var fallback_orders:=0
	func activate(g:Group,mode:int,line:PackedVector2Array,plan:Spearhead=null,via:=Vector2.INF):
		if planning!=g.id:
			if g.retreat or mode==HOLD: fallback_orders+=1
			else: bypass+=1
		super.activate(g,mode,line,plan,via)

class Tracked extends "res://sim/command_policy.gd":
	var reviews:=0
	var boards:=0
	var routing:=0
	var orders:=0
	var columns:=0
	var reinforcements:=0
	var opportunities:=0
	var relief:={}
	var destinations:={}
	var tick_seen:=-1
	var shared:Board

	func choose(brain,tick:int,team:int,id:int,features:Array,bias:=PackedFloat32Array()) -> int:
		if bias.size()!=features.size(): push_error("missing objective bias")
		var action:=super.choose(brain,tick,team,id,features,bias)
		if training: samples.back().append(Array(bias))
		return action

	func command(brain,b,g,reserved:Dictionary,pressure:PackedFloat32Array,board:Board=null):
		if board==null or b.time%20!=1 or board.side!=g.team or board.pressure!=pressure:
			push_error("mission outside production planning phase")
			return
		if tick_seen!=b.time:
			boards+=1
			shared=board
			tick_seen=b.time
		elif shared!=board:
			push_error("reservation board not shared")
		reviews+=1
		var badge:Vector2=g.capture_position()
		if badge.is_finite():
			for point in b.points.size():
				if b.owner[point]==g.team and board.required[point]>1. and badge.distance_to(b.points[point])>b.ranges.point:
					opportunities+=1
					break
		var old:int=g.order_id
		b.planning=g.id
		super.command(brain,b,g,reserved,pressure,board)
		b.planning=-1
		if g.order_id==old: return
		orders+=1
		if g.plan_via.is_finite(): routing+=1
		if g.mode==b.COLUMN:
			columns+=1
			destinations[g.id]=g.objective
		elif destinations.get(g.id,-1)!=g.objective:
			destinations.erase(g.id)
		if g.objective<0 or g.plan_screen.is_finite() or g.mode==b.HOLD:
			relief.erase(g.id)
			return
		var key:int=g.objective
		var pin:Vector2=g.capture_position()
		if b.owner[key]==g.team and board.required[key]>1. and pin.is_finite() and pin.distance_to(b.points[key])>b.ranges.point:
			if relief.get(g.id,-1)!=key: reinforcements+=1
			relief[g.id]=key
		else: relief.erase(g.id)

func make_field(seed_id:int,layout:int,kind:String) -> Dictionary:
	if kind=="maps": return Battle.Maps.load_map(Battle.Maps.folder(["plains","basin","west","lake"][layout%4]),true,false)
	var a:=Arenas.arena(seed_id,layout)
	if kind in ["transit","relief","support"]:
		a.points=[[102,192,0],[282,192,1]]
		# Keep crossing and contested approaches open at the actual flags.
		for x in [12,35]:
			for i in range(-4,5):
				for j in range(-4,5): a.grid[(24+i)*48+x+j]=0
	if kind=="deploy":
		var raster:=PackedByteArray()
		raster.resize(96*96)
		for i in raster.size(): raster[i]=a.grid[(i/192)*48+(i%96)/2]
		a.grid=raster
		a.elevation.resize(96*96)
		a.extent=768
		for ps in [a.points,a.entries[0],a.entries[1]]:
			for p in ps:
				p[0]*=2
				p[1]*=2
	return a

func place(b:Battle,seed_id:int,kind:String):
	var rand:=RandomNumberGenerator.new()
	rand.seed=seed_id*89
	var count:=2 if kind=="arena" else 3
	for i in range(1,count):
		for t in 2: b.create(t,"Wing",i)
	for g in b.groups:
		var wing:int=g.id/2
		var kit:Array=KITS[(seed_id/3+wing)%KITS.size()]
		var team:int=g.team
		var inward:=1-2*team
		var y:=99.+186.*wing if kind=="arena" else 166.+26.*wing
		var x:=42.
		if kind in ["relief","support"]:
			# An enemy advance element and a smaller friendly guard already
			# contest each flag. Other groups can relieve or continue forward.
			x=[83.,270.,27.][wing]
			if wing==0: kit=[0,1,3]
			if kind=="support":
				x=[92.,267.,34.][wing]
				if wing==1: kit=[2,1,2,1,6,8]
				if wing==2: kit=[2,2,1,1,8,10]
		g.roster=kit.duplicate()
		g.size=kit.size()
		g.entry=Vector2(384.*team,y)
		g.center=Vector2(384.*team+inward*x,y)
		for j in kit.size():
			var p:Vector2=g.center+Vector2(rand.randf_range(-8.,8.),j*8.-(kit.size()-1)*4.)
			b.spawn(g,kit[j],b.map.dry(p))

func play(seed_id:int,layout:int,team:int,kind:String,ticks:int):
	var b:=MeasuredBattle.new(seed_id,make_field(seed_id,layout,kind))
	var deployed:=kind=="deploy" or kind=="maps"
	b.pilot=[true,true]
	b.income=([.75,1.,1.5][(seed_id/3)%3] if deployed else .22)
	var cash:=b.set_starting_cash([1560,2160,3000,3960][seed_id%4] if deployed else 0)
	if not deployed: place(b,seed_id,kind)
	if kind=="support":
		# Start during an existing contest, rather than at first contact.
		# Both badges already occupy each point. Populate public presence
		# via the live resolver before planning. No hidden sight is granted.
		b.capture()
		if b.scores!=[0,0] or b.presence.count(3)!=2:
			push_error("invalid contested initial position")
			return
	var check:=Command.new()
	if not check.load_layers(baseline.mission) or b.tactics.commanders[0].layers!=check.layers:
		push_error("validated mission head was not active")
		return
	var agents:Array[Tracked]=[]
	for side in 2:
		var actor:=Tracked.new()
		var layers:Array=candidate.layers if team<0 or side==team else baseline.mission
		if not actor.load_layers(layers):
			push_error("invalid mission")
			return
		actor.training=team<0
		actor.rng.seed=seed_id+8175+side*1747
		agents.append(actor)
		b.tactics.commanders[side]=actor
	var meter:=Frontage.new()
	var previous:=b.owner.duplicate()
	var last_scores:=b.scores.duplicate()
	var defended:=[0,0]
	var attacks:=[0,0]
	var conceded:=[0,0]
	var captured:=[0,0]
	var arrivals:=[0,0]
	var converted:=[0,0]
	var relief:=[0,0]
	var transit:=[0,0]
	var stalled:=[0,0]
	var controlled:=[0,0]
	var lost:=[0.,0.]
	var charged:=[0.,0.]
	var old:={}
	var records:={}
	var threats:={}
	for tick in ticks:
		b.step()
		if b.time%5!=0 and b.winner<0: continue
		meter.sample(b)
		var gain:=[0.,0.]
		var captures:={}
		var saved:={}
		for i in b.points.size():
			if not b.point_masks[i]: continue
			var owner:int=b.owner[i]
			if previous[i]!=owner:
				if previous[i]>=0: conceded[previous[i]]+=1
				if owner>=0:
					captured[owner]+=1
					captures[i]=owner
					gain[owner]+=1.
				threats.erase(i)
			if owner<0: continue
			if b.scoring_point(owner,i):
				controlled[owner]+=1
				gain[owner]+=.028
			# A defence needs a real hostile badge in a previously owned
			# circle and three clear seconds without losing that point.
			if b.presence[i]&(2-owner):
				if not threats.has(i): attacks[owner]+=1
				threats[i]=b.time
			elif threats.has(i) and b.time-int(threats[i])>=15:
				threats.erase(i)
				defended[owner]+=1
				gain[owner]+=.55
				saved[i]=owner
		for t in 2: gain[t]+=.8*(b.scores[t]-last_scores[t])
		for g in b.groups:
			var id:int=g.id
			var t:int=g.team
			var ai:=agents[t]
			var goal:int=g.objective
			var pin:Vector2=g.capture_position()
			var active:bool=g.alive and not g.retreat and goal>=0 and pin.is_finite() and g.plan_order==g.order_id
			var near:bool=active and pin.distance_to(b.points[goal])<=b.ranges.point
			var distance:=INF
			if active: distance=pin.distance_to(g.plan_screen if g.plan_screen.is_finite() else b.points[goal])
			var prior:Array=old.get(id,[-1,INF,0.,0.,0.,0,-1])
			var fee:float=meter.credit.get(id,0.)
			var delta:float=fee-prior[4]
			charged[t]+=delta
			lost[t]+=g.lost_value-prior[2]
			var value:float=.46*(gain[t]-gain[1-t])-.005*(g.lost_value-prior[2])-.25*(g.tk_cost-prior[3])-.35*delta
			var crossing:=-1
			if active:
				if g.order_id==prior[0] and is_finite(prior[1]): value+=.009*clampf(prior[1]-distance,-15.,15.)
				if near:
					if ai.destinations.get(id,-1)==goal:
						arrivals[t]+=1
						ai.destinations.erase(id)
					if ai.relief.get(id,-1)==goal:
						if b.owner[goal]==t and (threats.has(goal) or saved.has(goal)):
							relief[t]+=1
							value+=.52
						ai.relief.erase(id)
					if captures.get(goal,-1)==t:
						converted[t]+=1
						value+=1.7
					if saved.get(goal,-1)==t: value+=.62
				if g.cut: value-=.06
				for i in b.points.size():
					if i!=goal and b.point_masks[i] and b.owner[i]==t and pin.distance_to(b.points[i])<=b.ranges.point:
						crossing=i
						break
			var duration:int=int(prior[5])+1 if crossing>=0 and prior[6]==crossing else int(crossing>=0)
			if duration>0: transit[t]+=1
			# A passing formation is legal. Only a prolonged stop without
			# opposition or progress incurs additional delay cost.
			if duration>4 and not (b.presence[crossing]&(2-t)) and prior[0]==g.order_id and distance>=prior[1]-.25:
				stalled[t]+=1
				value-=.045
			old[id]=[g.order_id,distance,g.lost_value,g.tk_cost,fee,duration,crossing]
			if not records.has(id): records[id]={}
			records[id][(b.time-1)/5]=value
		previous=b.owner.duplicate()
		last_scores=b.scores.duplicate()
		if b.winner>=0: break
	var score:=[0.,0.]
	for t in 2:
		if absf(charged[t]-meter.charges[t])>.00001 or b.bypass or agents[t].boards<=0:
			push_error("bad frontage credit or planning bypass")
			return
		score[t]=b.scores[t]+1.2*captured[t]+.025*controlled[t]+.4*defended[t]-.0018*lost[t]-.27*b.discipline.cost[t]-.20*charged[t]-.02*stalled[t]
		if team>=0: continue
		for s in agents[t].samples:
			if s[3].size()<2: continue
			var total:=0.
			var discount:=1.
			var track:Dictionary=records[s[1]]
			for j in range((s[0]-1)/5,meter.samples):
				total+=discount*float(track.get(j,0.))
				discount*=.947
			samples.append([s[2],s[3],s[4],s[5],total,s[6]])
	var a:=agents[0]
	var c:=agents[1]
	rows.append({"seed":seed_id,"map":layout,"kind":kind,"team":team,"cash":cash,"ticks":b.time,"scores":b.scores,
		"points":[b.owner.count(0),b.owner.count(1)],"quality":score,"captures":captured,"point_seconds":controlled,
		"columns":[a.columns,c.columns],"arrivals":arrivals,"converted":converted,"calls":[a.calls[0],c.calls[1]],
		"orders":[a.orders,c.orders],"reviews":[a.reviews,c.reviews],"boards":[a.boards,c.boards],"via":[a.routing,c.routing],
		"opportunities":[a.opportunities,c.opportunities],
		"reinforcements":[a.reinforcements,c.reinforcements],"aid":relief,"threatened":attacks,"defended":defended,
		"transit":transit,"stalled":stalled,"conceded":conceded,"tk":b.discipline.cost,"losses":lost,"charges":charged,
		"excess":meter.extra,"lingering":meter.lingering,"inside":meter.inside,"peak":meter.peak,"fee_check":meter.charges,
		"bypass":b.bypass,"fallback_orders":b.fallback_orders,"purchases":[b.deployment[0].purchases[0],b.deployment[1].purchases[1]]})

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()<5:
		quit(1)
		return
	baseline=JSON.parse_string(FileAccess.get_file_as_string(ACTIVE))
	candidate=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not candidate is Dictionary or candidate.get("schema")!="mission1":
		quit(1)
		return
	var kind:=args[5] if args.size()>5 else "arena"
	var ticks:=int(args[6]) if args.size()>6 else 300
	for i in int(args[3]):
		var seed_id:=int(args[2])+i
		var layout:=seed_id%8 if args[4]=="eval" else int([0,1,2,3,6,7][seed_id%6])
		if args[4]=="train": play(seed_id,layout,-1,kind,ticks)
		else:
			for t in 2: play(seed_id,layout,t,kind,ticks)
	var out:=FileAccess.open(args[1],FileAccess.WRITE)
	out.store_string(JSON.stringify({"rows":rows,"samples":samples},"",false,true))
	out.close()
	print("MISSION ",kind," games ",rows.size()," samples ",samples.size())
	quit()
