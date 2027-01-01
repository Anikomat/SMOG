extends "res://tests/economy_arena.gd"
## Training-only adapters. Deterministic evaluation uses the live classes.
const Frontage=preload("res://tests/frontage_score.gd")
const Arenas=preload("res://tests/arenas.gd")
const F=Battle.Deployment.Formation
const STEP:=20
const SIGMA:=.22
const TEMP:=.72

class Commander extends "res://sim/command_policy.gd":
	func choose(brain,tick:int,team:int,id:int,features:Array,bias:=PackedFloat32Array()) -> int:
		var act:=super.choose(brain,tick,team,id,features,bias)
		if training: samples.back().append(Array(bias))
		return act

class Procurement extends "res://sim/economy.gd":
	var rng:=RandomNumberGenerator.new()
	var records:=[]
	func decide(b,t:int):
		var clean:PackedFloat32Array=policy[t]
		var noisy:=clean.duplicate()
		var noise:=[]
		# Add exploration noise to each final preactivation. The live code
		# still applies tanh, spending caps, affordability and all rounding.
		for i in 8:
			var pos:=SIZE-1-9*(7-i)
			noisy[pos]+=rng.randfn(0.,SIGMA)
			noise.append(noisy[pos]-clean[pos])
		policy[t]=noisy
		super.decide(b,t)
		policy[t]=clean
		if not plans[t].is_empty():
			records.append([b.time,-1,t,Array(observations[t]),noise,Array(plans[t].outputs)])

class Packages extends "res://sim/formation_policy.gd":
	var rng:=RandomNumberGenerator.new()
	var records:=[]
	func select(b,s:int,budget:int,roles:Array,seen:Array,engaged:int,rough:float,gate:int) -> int:
		var saved:bool=save_until[s]>=0
		record=true
		var best:=super.select(b,s,budget,roles,seen,engaged,rough,gate)
		if best<0: return -1
		var info:Array=samples.pop_back()
		var x:=PackedFloat32Array(info[2])
		var legal:Array=info[3]
		var capacity:=supported_guns(b,s,roles) if battery_weight[s]>0. else 0
		var logits:=[]
		var prior_scores:=[]
		var top:=-INF
		var expected:=-1
		for i:int in legal:
			var value:=prior(i,x)
			if guns[i]>0 and guns[i]<=capacity:
				value+=battery_weight[s]*(1.+.14*x[15])*(1. if guns[i]>=2 else .72)
				if saved and budget>=gun_price: value+=1.
			var recent:float=REPEAT if info[5]>=0 and info[5]/2==i/2 else 0.
			prior_scores.append(value-recent)
			for j in N: value+=weights[i*N+j]*x[j]
			value-=recent
			logits.append(value/TEMP)
			if value/TEMP>top:
				top=value/TEMP
				expected=i
		if expected!=best: push_error("formation argmax mismatch")
		var total:=0.
		for z in logits: total+=exp(z-top)
		var r:=rng.randf()*total
		var ix:=legal.size()-1
		for j in legal.size():
			r-=exp(logits[j]-top)
			if r<=0.:
				ix=j
				break
		last[s]=legal[ix]
		picks[s].pop_back()
		records.append([b.time,-1,s,info[2],ix,logits[ix]-top-log(total),legal,prior_scores])
		return last[s]

func field(job:Dictionary) -> Dictionary:
	if job.map not in ["arena","central","twin"]:
		return Battle.Maps.load_map(Battle.Maps.folder(job.map),true,false)
	var seed_id:=int(job.seed)
	var a:=Arenas.arena(seed_id,seed_id%8)
	if job.map=="central": a.points=[[192,192,-1]]
	if job.map=="twin": a.points=[[99,192,0],[285,192,1]]
	# Expand the source raster as well as the geometry. A 384-source-unit
	# arena disables the production air/economy path (extent below 600).
	var tiles:=PackedByteArray()
	var h:=PackedInt32Array()
	tiles.resize(96*96)
	h.resize(96*96)
	for k in tiles.size():
		tiles[k]=a.grid[(k/192)*48+(k%96)/2]
	a.grid=tiles
	a.elevation=h
	a.extent=768
	for points in [a.points,a.entries[0],a.entries[1]]:
		for p in points:
			p[0]*=2
			p[1]*=2
	var houses:=[]
	for k in tiles.size():
		if tiles[k]==3 and (k+seed_id)%17==0:
			houses.append({"at":[4+8*(k%96),4+8*(k/96)],"kind":"house","variant":(k+seed_id)%26})
	a.environment={"objects":houses,"spread":false}
	return a

func prepare(b:Battle,job:Dictionary,cfg:Dictionary) -> bool:
	var train:bool=job.side<0
	if train:
		var eco:=Procurement.new()
		eco.rng.seed=int(job.seed)+77
		b.economy=eco
		b.air.director.economy=eco
		if not eco.install(cfg.economy): return false
	for t in 2:
		var planner:Battle.Deployment=b.deployment[t]
		var active:Dictionary=cfg if train or int(job.side)==t else cfg.get("reference",{})
		if not active.is_empty():
			planner=Battle.Deployment.new()
			var cmd:=Commander.new() if train else Battle.Tactics.Commander.new()
			if not cmd.load_layers(active.mission) or not planner.dispatch.load_layers(active.dispatch) or not planner.mix.load_layers(active.mix): return false
			if active.has("objective"):
				cmd.weights=Battle.Tactics.Commander.Board.validate(active.objective)
				if cmd.weights!=PackedFloat32Array(active.objective.weights): return false
			elif active.get("objective_base",false):
				cmd.weights=PackedFloat32Array(Battle.Tactics.Commander.Board.BASE)
			b.deployment[t]=planner
			b.tactics.commanders[t]=cmd
			if train:
				var packs:=Packages.new()
				packs.rng.seed=int(job.seed)+6701+211*t
				planner.formation=packs
				for i in 3:
					var actor=[planner.dispatch,planner.mix,cmd][i]
					actor.training=true
					actor.rng.seed=int(job.seed)+[1723,2971,17941][i]+1907*t
			else:
				b.economy.policy[t]=PackedFloat32Array(active.economy.weights)
			planner.formation.weights=PackedFloat32Array(active.formation.weights)
		planner.log_actions=true
		if job.legacy: planner.formation.modes[t]=F.LEGACY
	return true

func collect(b:Battle,track:Array,credit:Dictionary,all:Array):
	for t in 2:
		var a=b.deployment[t]
		var purchases:={}
		for e in a.events: purchases[e[0]]=e[8]
		var heads:=[a.dispatch.samples,a.mix.samples,b.tactics.commanders[t].samples,a.formation.records,b.economy.records]
		for h in heads.size():
			for item in heads[h]:
				if item[2]!=t or (h<3 and item[3].size()<2) or (h==3 and item[6].size()<2): continue
				var group:int=item[1] if h==2 else purchases.get(item[0],-1)
				var local:Dictionary=credit.get(group,{})
				var total:=0.
				var factor:=1.
				for j in range((item[0]-1)/STEP,track.size()):
					var gain:float=track[j]*(1. if t==0 else -1.)
					match h:
						0: gain+=.25*local.get(j,0.)
						1,3: gain=.45*gain+.85*local.get(j,0.)
						2: gain=.25*gain+local.get(j,0.)
					total+=gain*factor
					factor*=.96
				all[h].append([t,item[3],item[4],item[5],total]+item.slice(6))

func episode(job:Dictionary,cfg:Dictionary,all:Array) -> Dictionary:
	var terrain:=field(job)
	if job.has("decks") and job.map not in ["arena","central","twin"] and terrain.get("map_id","")!=job.map:
		push_error("unknown training map")
		return {}
	var b:=Battle.new(int(job.seed),terrain)
	if job.has("decks"):
		for team in 2:
			var sheet:Array=job.decks[team].map(func(card):return int(card))
			if not Battle.Loadout.valid(sheet) or sheet.count(-1)==sheet.size():
				push_error("invalid training deck")
				return {}
			b.loadouts[team]=sheet
	b.pilot=[true,true]
	b.income=job.rate
	var initial:=b.set_starting_cash(int(job.cash))
	if not prepare(b,job,cfg):
		push_error("invalid model")
		return {}
	var meter:=Frontage.new()
	var detailed:bool=job.get("capture_log",false)
	var owned:=b.owner.duplicate()
	var capture_log:=[]
	var held_seconds:=[0,0]
	if detailed and job.get("enforce_base",true) and Battle.Tactics.Commander.Board.defaults!=PackedFloat32Array(Battle.Tactics.Commander.Board.BASE):
		push_error("This comparison requires identical BASE objective parameters")
	var minted:=0.
	var low:=float(initial)
	var previous:=0.
	var per_group:={}
	var track:=[]
	var credit:={}
	var held:=[0,0]
	var fees:=[0.,0.]
	var left:=[0.,0.]
	var useful:=[0.,0.]
	var cash_idle:=[0.,0.]
	var total_value:=[0.,0.]
	var totals:=[0.,0.]
	for step in int(job.ticks):
		minted+=(180.+1080.*b.heat)*b.income/300.
		b.step()
		low=minf(low,minf(b.money[0],b.money[1]))
		if b.time%5==0: meter.sample(b)
		if detailed:
			for i in b.points.size():
				if owned[i]!=b.owner[i]:
					capture_log.append([b.time,i,owned[i],b.owner[i]])
					owned[i]=b.owner[i]
				if b.time%5==0 and owned[i]>=0 and b.scoring_point(owned[i],i):
					held_seconds[owned[i]]+=1
		if b.time%STEP and b.winner<0 and step+1<int(job.ticks): continue
		for g in b.groups:
			var key:int=g.id
			var pin:Vector2=g.capture_position()
			var goal:int=g.objective
			var d:=float(b.map.extent)
			if goal>=0 and pin.is_finite(): d=minf(d,pin.distance_to(b.points[goal]))
			var prior:Array=per_group.get(key,[-1,d,0.,0.,-1,0.,0.])
			var fee:float=meter.credit.get(key,0.)
			# Only new occupancy fees and realized outcomes enter returns.
			var local:float=.003*(g.damage_dealt-prior[2])-.005*(g.lost_value-prior[3])-.25*(g.tk_cost-prior[5])-.18*(fee-prior[6])
			var owner:int=b.owner[goal] if goal>=0 else -1
			if goal>=0 and g.alive:
				local-=.3*g.isolation
				if goal==prior[0]:
					local+=.018*clampf(prior[1]-d,-20.,20.)
					if d<=b.ranges.point and owner==g.team and prior[4]!=owner: local+=1.6
			per_group[key]=[goal,d,g.damage_dealt,g.lost_value,owner,g.tk_cost,fee]
			if not credit.has(key): credit[key]={}
			credit[key][track.size()]=local
		for t in 2:
			var ready:=readiness(b,t)
			var flags:=0
			for i in b.points.size():
				if b.owner[i]==t and b.scoring_point(t,i): flags+=1
			held[t]+=flags
			useful[t]+=ready.x
			left[t]=ready.z
			fees[t]=meter.charges[t]
			cash_idle[t]+=maxf(0.,b.money[t]-550.)
			var capital:=maxf(750.,initial+minted)
			total_value[t]=ready.w
			totals[t]=b.scores[t]+.15*held[t]+.65*flags+.07*ready.x+.045*ready.y+.017*useful[t] \
				-(22.*ready.w+4.*ready.z+.35*cash_idle[t])/capital-.42*b.discipline.cost[t]-.14*fees[t]
			if b.winner==t: totals[t]+=80.
		var margin:float=totals[0]-totals[1]
		track.append(margin-previous)
		previous=margin
		if b.winner>=0: break
	if job.has("decks"):
		for g in b.groups:
			if not Battle.Loadout.permits(b.loadouts[g.team],g.roster):
				push_error("off-deck ground procurement")
		for f in b.air.flights:
			if not b.loadouts[f.team].has(Battle.Loadout.aircraft(f.kind,f.era,f.aircraft[0].model.nato)):
				push_error("off-deck flight")
	if job.side<0: collect(b,track,credit,all)
	var stats:=[]
	var frontage:=meter.results()
	if detailed:
		for t in 2:
			var captures:=0
			var losses:=0
			var first:=int(job.ticks)+1
			for e in capture_log:
				if e[3]==t:
					captures+=1
					first=mini(first,e[0])
				if e[2]==t: losses+=1
			frontage[t].merge({"claims":captures,"conceded":losses,"first_tick":first,
				"point_seconds":held_seconds[t],"captures":capture_log})
	for t in 2:
		var a=b.deployment[t]
		var ledger:=absf(initial+minted-b.money[t]-paid(b,t))
		if ledger>.01 or low<-.001: push_error("ledger mismatch "+str([ledger,low]))
		stats.append({"scores":b.scores[t],"quality":totals[t],"held":held[t],"losses":total_value[t],"due":left[t],
			"ready":useful[t]/track.size(),"tk":b.discipline.cost[t],"cash":b.money[t],"ledger":ledger,"land":a.spend[t],
			"air":b.air.stats[t].spent,"service":paid(b,t)-a.spend[t]-b.air.stats[t].spent,"orders":a.purchases[t],
			"gates":a.gates[t],"events":a.events,"wait":b.economy.waited[t],"fills":b.economy.fills[t],"front":frontage[t],
			"fee":fees[t],"calls":[a.dispatch.calls[t],a.mix.calls[t],b.tactics.commanders[t].calls[t],a.formation.calls[t],b.economy.calls[t]]})
	return {"seed":job.seed,"team":job.side,"legacy":job.legacy,"map":job.map,"cash":initial,"rate":b.income,"time":b.time,
		"native":b.map.native,"shots":b.weapons.fired,"winner":b.winner,"sides":stats,"extent":b.map.extent}

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 and not (args.size()==4 and args[3]=="--sim-serial"):
		quit(2)
		return
	var cfg:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var jobs:Array=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var rows:=[]
	var samples:=[[],[],[],[],[]]
	for job in jobs: rows.append(episode(job,cfg,samples))
	var f:=FileAccess.open(args[2],FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows":rows,"samples":samples},"",false,true))
	f.close()
	print("DEPLOY ",rows.size()," episodes")
	quit()
