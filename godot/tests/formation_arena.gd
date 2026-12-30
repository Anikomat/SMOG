extends SceneTree
# File-based headless worker for formation training. No gameplay process
# can enable exploration or write samples, and both sides share the same rules.
const B=preload("res://sim/battle.gd")
const F=B.Deployment.Formation
const Arena=preload("res://tests/arenas.gd")

func scenario(job:Dictionary) -> Dictionary:
	if job.map!="arena":
		var path:=B.Maps.folder(job.map)
		if path.is_empty() and job.map!="plains":
			path=ProjectSettings.globalize_path("res://custom/"+str(job.map))
			if not FileAccess.file_exists(path+"/map.json"): return {"error":"unknown map"}
		return B.Maps.load_map(path,true,false)
	var a:=Arena.arena(int(job.seed),int(job.seed)%8)
	var objects:=[]
	for k in a.grid.size():
		if a.grid[k]==3 and (k+int(job.seed))%5==0:
			objects.append({"at":[4+8*(k%48),4+8*(k/48)],"kind":"house","variant":(k+int(job.seed))%26})
		elif a.grid[k]==2 and k%4==0:
			objects.append({"at":[4+8*(k%48),4+8*(k/48)],"kind":"tree","variant":k%26})
	a.environment={"objects":objects,"spread":false}
	return a

func game(job:Dictionary) -> Dictionary:
	var layout:=scenario(job)
	if layout.has("error"): return layout
	var b:=B.new(int(job.seed),layout)
	b.pilot=[true,true]
	b.set_starting_cash(int(job.cash))
	b.income=job.rate
	var planner=b.deployment[0]
	var choice=planner.formation
	choice.record=true
	for s in 2:
		choice.modes[s]=int(job.modes[s])
		choice.random[s].seed=int(job.seed)*661+s*19
		choice.deck[s]=job.deck[s].duplicate()
	if job.get("policy","")!="" and not choice.load_policy(job.policy): return {"error":"bad weights"}
	if choice.modes.has(F.NETWORK) and choice.weights.is_empty(): return {"error":"network requested but absent"}
	var first:=-1
	var occupation:=[0,0]
	var owned:=[0,0]
	var rides:=[0,0]
	var walks:=[0,0]
	var foot_time:=[0,0]
	var exposure:=[0,0]
	var early:=[0,0]
	var paid:=[0.,0.]
	var power:=[0.,0.]
	var casualties:=[0.,0.]
	var people:=[0,0]
	var seats:=[0,0]
	var shortage:=[0,0]
	var active:=[0,0]
	var repairs:=[0.,0.]
	var start:=Time.get_ticks_msec()
	for tick in int(job.horizon):
		if b.winner!=-1: break
		b.step()
		if first<0 and b.weapons.fired: first=b.time
		if b.time%10: continue
		for s in 2:
			occupation[s]+=b.owner.count(s)
			if b.time<=int(job.horizon)*.5: early[s]+=b.owner.count(s)
		for u in b.living:
			var t:=u.team
			if u.isolated: exposure[t]+=1
			if not u.people.foot or u.state or u.staging: continue
			foot_time[t]+=1
			if u.embarked(): rides[t]+=1
			elif u.moving and u.leg<u.goals.size() and u.pos.distance_to(u.goals[-1])>78.: walks[t]+=1
	for g in b.groups:
		var team:=g.team
		var lift:=F.capacity(b.data,g.roster)
		people[team]+=lift.x
		seats[team]+=lift.y
		shortage[team]+=maxi(0,lift.x-lift.y)
		casualties[team]+=g.lost_value
		repairs[team]+=g.spent
		for u in g.units:
			if u.state==0 and u.hp>0. and not u.staging:
				active[team]+=1
				power[team]+=u.people.effective(u)*u.model.price
	for s in 2:
		owned[s]=b.owner.count(s)
		paid[s]=b.land_paid[s]+b.air.stats[s].spent+repairs[s]
		if b.money[s]<-.001 or (choice.modes[s]!=F.LEGACY and shortage[s]): return {"error":"invalid purchase"}
	return {"seed":job.seed,"cash":job.cash,"rate":job.rate,"map":job.map,"modes":job.modes,
		"side":job.side,"ticks":b.time,"winner":b.winner,"ms":Time.get_ticks_msec()-start,"first":first,
		"scores":b.scores,"occupation":occupation,"early":early,"points":owned,"fired":b.weapons.fired,
		"people":people,"seats":seats,"short":shortage,"picked":b.transport.pickups,"dropped":b.transport.drops,
		"rides":rides,"walks":walks,"foot_time":foot_time,"isolated":exposure,"active":active,"power":power,
		"paid":paid,"loss":casualties,"tk":b.discipline.cost,"tk_people":b.discipline.people,"replaced":b.replacements_paid,
		"causes":b.discipline.causes,"gate_tk":b.discipline.entry,"cover":b.defilade.kinds,"falls":b.air.stats[0].lost+b.air.stats[1].lost,
		"air_ops":b.air.stats,"cash_left":b.money,"air":[b.air.stats[0].refits,b.air.stats[1].refits],"samples":choice.samples,"kits":choice.picks}

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()<2:
		printerr("Expected a job file and an output file.")
		quit(1)
		return
	var jobs=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var sink:=FileAccess.open(args[1],FileAccess.WRITE)
	if sink==null or not jobs is Array: quit(1); return
	for job in jobs:
		var row:=game(job)
		if row.has("error"):
			printerr(row)
			sink.close()
			quit(1)
			return
		sink.store_line(JSON.stringify(row,"",false,true))
		sink.flush()
	sink.close()
	print("FORMATION games ",jobs.size())
	quit()
