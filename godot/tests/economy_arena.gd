extends SceneTree
# Run the production simulation, including ordinary deployments, combat,
# service, capture and the frozen air task policy. The only per-side
# substitution is the set of economic weights. Never share a Battle instance.
const Battle=preload("res://sim/battle.gd")
const Economy=Battle.Airspace.Director.Economy
const Era=Battle.Eras
var layouts:={}
var errors:=0

func layout(key:String,small:bool) -> Dictionary:
	var tag:=key+str(small)
	if layouts.has(tag): return layouts[tag].duplicate(true)
	var path:="res://assets/scenario.json" if key=="valley" else "res://assets/winter/"+key+"/map.json"
	var src:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	var data:={"battlefield":not small}
	for name in ["extent","grid","elevation","points","entries","amphib"]:
		if src.has(name): data[name]=src[name]
	if small and int(data.get("extent",1600))==1600:
		var tiles:=PackedByteArray()
		var heights:=PackedInt32Array()
		for y in 100:
			for x in 100:
				var i:=2*x+y*400
				tiles.append(data.grid[i])
				heights.append(data.elevation[i])
		data.extent=800
		data.grid=tiles
		data.elevation=heights
		for v in data.points:
			v[0]*=.5
			v[1]*=.5
		for row in data.entries:
			for v in row:
				v[0]*=.5
				v[1]*=.5
	layouts[tag]=data
	return data.duplicate(true)

func damaged_start(b:Battle,seed_id:int):
	# An inherited, equally damaged frontline. Missing vehicles and crew must
	# be paid for out of the initial cash. No further scenario intervention.
	for t in 2:
		var g:=b.groups[t]
		var sign_t:=1.-t*2
		var base:=b.points[seed_id%5]-Vector2(sign_t*94.,0.)
		var kit:=[0,2,1,3,8,6,2,19,5,7]
		for j in kit.size():
			var sku:=Era.sku(kit[j],(j+seed_id)%3)
			g.roster.append(sku)
			g.size+=1
			if j in [1,4]:
				g.vacancies.append(g.Slot.new(j,sku,true))
				continue
			var p:Vector2=(base+Vector2(-sign_t*(j*9),18.*(j%4-2))).clampf(5.,b.map.extent-5.)
			var u:=b.spawn(g,sku,p)
			if j in [0,5,6]:
				u.people.hit(b,u,u.model.hp*.44,u.pos)
				u.ammo=17.
				u.at_rounds=0
		g.center=base

func paid(b:Battle,t:int) -> float:
	var sum:float=b.deployment[t].spend[t]+b.air.stats[t].spent
	for g in b.groups:
		if g.team==t: sum+=g.spent
	return sum

func readiness(b:Battle,t:int) -> Vector4:
	var useful:=0.
	var engaged:=0.
	var backlog:=0.
	var losses:=0.
	for g in b.groups:
		if g.team!=t: continue
		losses+=g.lost_value
		if not g.alive: continue
		backlog+=b.cost(g.losses)
		for u in g.units:
			if u.hp<=0: continue
			backlog+=b.Rotation.quote(b,u)
			if u.state!=0 or g.retreat: continue
			var value:=u.people.effective(u)*sqrt(u.model.price/40.)
			if u.isolated: value*=.56
			useful+=value
			if u.engaged_until>=b.time or u.response>=b.time: engaged+=value
	for f in b.air.crews[t]:
		losses+=f.losses*f.aircraft[0].model.price*.5
	return Vector4(useful,engaged,backlog,losses)

# Cumulative payments at fixed game times. Read-only diagnostics, kept
# outside scoring and never fed to the policy or candidate selection.
func audit(b:Battle,t:int) -> Dictionary:
	var air:Dictionary=b.air.stats[t]
	var land:int=b.land_paid[t]
	var replacements:int=b.replacements_paid[t]
	var upkeep:float=paid(b,t)-land-air.spent-replacements
	var ready:=readiness(b,t)
	return {"vp":b.scores[t],"land":land,"replacements":replacements,
		"upkeep":snappedf(upkeep,.01),"air":air.spent,"planes":air.launched,
		"support":air.assist,"ready":snappedf(ready.x,.01),"due":snappedf(ready.z,.01),
		"loss":snappedf(ready.w,.01),"cash":snappedf(b.money[t],.01)}

func configure_policies(b:Battle,job:Dictionary) -> bool:
	for t in 2:
		var w:=PackedFloat32Array(job.blue if t==0 else job.red)
		if w.size()!=0 and w.size()!=Economy.SIZE: return false
		b.economy.policy[t]=w
	return true

func play(job:Dictionary) -> Dictionary:
	var b:=Battle.new(int(job.seed),layout(job.map,job.small))
	b.pilot=[true,true]
	b.income=job.income
	b.money=[float(job.cash),float(job.cash)]
	if job.damaged: damaged_start(b,int(job.seed))
	if not configure_policies(b,job):
		push_error("invalid policy")
		errors+=1
		return {}
	var strength:=[Vector4.ZERO,Vector4.ZERO]
	var under:=[0.,0.]
	var samples:=0
	var minted:=0.
	var initial:=float(job.cash)
	var min_cash:=initial
	var trace:bool=job.get("trace",false)
	var checkpoints:=[]
	for i in int(job.ticks):
		minted+=(180.+1080.*b.heat)*b.income/300.
		b.step()
		min_cash=minf(min_cash,minf(b.money[0],b.money[1]))
		if b.time%25==0 or b.winner>=0:
			samples+=1
			for t in 2:
				strength[t]+=readiness(b,t)
				under[t]+=maxf(0.,b.money[t]-550.)
		if trace and (b.time%1500==0 or b.winner>=0 or b.time==int(job.ticks)):
			checkpoints.append({"ticks":b.time,"sides":[audit(b,0),audit(b,1)]})
		if b.winner>=0: break
	var stats:=[]
	for t in 2:
		var air:Dictionary=b.air.stats[t]
		var cur:=readiness(b,t)
		var avg:Vector4=strength[t]/maxi(1,samples)
		var held:=0
		for i in b.points.size():
			if b.owner[i]==t and b.scoring_point(t,i): held+=1
		var landspent:float=b.deployment[t].spend[t]
		var service:float=paid(b,t)-landspent-air.spent
		var ledger:=absf(minted+initial-b.money[t]-paid(b,t))
		var cost_base:=maxf(750.,minted+initial)
		if ledger>.01 or min_cash<-.001 or not is_finite(ledger):
			errors+=1
			push_error("ledger mismatch "+str(ledger))
		# Mission outcomes dominate. Reward ready forces over the episode.
		# No bounty for ordering a pack, a sortie or a replacement.
		var reward:float=b.scores[t]*1.7+held*4.5+avg.x*.48+avg.y*.46+cur.x*.14
		reward+=minf(11.,air.support*.042+air.air_damage*.009)
		reward-=64.*cur.w/cost_base+15.*avg.z/cost_base+14.*under[t]/maxi(1,samples)/cost_base
		reward-=.45*b.discipline.cost[t]
		if b.winner==t: reward+=150.
		var eras:=[0,0,0]
		var aa:=0
		var helos:=0
		for g in b.groups:
			if g.team!=t: continue
			for id in g.roster:
				var model:Dictionary=b.data.units[id]
				eras[model.era]+=1
				if model.id in [19,20]: aa+=1
				if model.id==18: helos+=1
		stats.append({"tk":b.discipline.cost[t],"quality":snappedf(reward,.001),"vp":b.scores[t],"held":held,"cash":snappedf(b.money[t],.01),
			"land":landspent,"service":snappedf(service,.01),"air":air.spent,"loss":snappedf(cur.w,.01),
			"ready":snappedf(avg.x,.01),"due":snappedf(avg.z,.01),"calls":b.economy.calls[t],
			"wait":b.economy.waited[t],"fills":b.economy.fills[t],"eras":eras,"aa":aa,"helos":helos,
			"bought":air.bought,"launched":air.launched,"strikes":air.strikes,"lost":air.lost,
			"assist":air.assist,"sam":air.sam,"shots":air.air_shots,"support":snappedf(air.support,.01),
			"rotated":b.rotation.returned_by_team[t],"ledger":snappedf(ledger,.00001)})
	var result:={"tick":b.time,"minCash":snappedf(min_cash,.01),"seed":job.seed,"winner":b.winner,"stats":stats}
	if trace: result["checkpoints"]=checkpoints
	return result

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(2)
		return
	var jobs=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var rows:=[]
	for job in jobs: rows.append(play(job))
	var out:=FileAccess.open(args[1],FileAccess.WRITE)
	out.store_string(JSON.stringify(rows))
	out.close()
	print("ECONOMY episodes ",rows.size()," errors ",errors)
	quit(int(errors>0))
