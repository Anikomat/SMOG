extends SceneTree
# Short paired air task episodes. Battle.step, the observers and the ground
# networks are identical to play. Only deployment and army orders are fixed.
const Battle=preload("res://sim/battle.gd")
const C=Battle.Catalog
const Director=Battle.Airspace.Director
const Jet=Battle.Airspace.Jet

func setup(b:Battle,seed_id:int):
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.income=.65
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id+72
	var lane:=seed_id%5
	var points:=[lane,(lane+2)%5]
	for t in 2:
		var sign_t:=1 if t==0 else -1
		for k in 2:
			var at:Vector2=b.points[points[k]]
			var g:=b.groups[t] if k==0 else b.create(t,"侧翼",2)
			g.feed=false
			g.replenish=false
			var kit:=[2,8,1,11,0,3] if k==0 else [1,2,0,8]
			if k==seed_id%2: kit.append(C.GUN)
			if k==(seed_id/3)%2 and seed_id%4!=0: kit.append(C.SAM)
			if k==1 and seed_id%3==1: kit.append(C.HIND)
			g.size=kit.size()
			for j in kit.size():
				var depth:=rng.randf_range(78.,144.) if kit[j]<C.GUN else 224.
				var pos:Vector2=(at+Vector2(-sign_t*depth,(j-3)*22.+rng.randf_range(-16.,16.))).clampf(12,b.map.extent-12.)
				var sku:=Battle.Eras.sku(kit[j],(seed_id+j+k)%3)
				g.roster.append(sku)
				b.spawn(g,sku,pos)
			var target:Vector2=at+Vector2(sign_t*24.,0)
			b.issue(g,Battle.ADVANCE,PackedVector2Array([target-Vector2(0,64),target+Vector2(0,64)]))
		for kind in [C.FIGHTER,C.STRIKER,C.INTERCEPTOR]:
			b.air.buy(b,t,kind,false,(seed_id/7+kind)%3)

func play(job:Dictionary) -> Dictionary:
	var seed_id:=int(job.seed)
	var terrain:Dictionary={}
	if job.map!="valley":
		terrain=JSON.parse_string(FileAccess.get_file_as_string("res://assets/winter/"+job.map+"/map.json"))
	if job.get("small",false):
		# Make training-only short maps from the same terrain family, with
		# independent 10 km holdouts retained untouched for validation.
		if terrain.is_empty(): terrain=JSON.parse_string(FileAccess.get_file_as_string("res://assets/scenario.json"))
		var grid:=PackedByteArray()
		var elevations:=PackedInt32Array()
		for j in 100:
			for i in 100:
				var idx:=2*i+400*j
				grid.append(terrain.grid[idx])
				elevations.append(terrain.elevation[idx])
		terrain.extent=800
		terrain.battlefield=false
		terrain.grid=grid
		terrain.elevation=elevations
		for p in terrain.points:
			p[0]*=.5
			p[1]*=.5
		for side in terrain.entries:
			for p in side:
				p[0]*=.5
				p[1]*=.5
	var b:=Battle.new(seed_id,terrain)
	setup(b,seed_id)
	var ai:=b.air.director
	for t in 2:
		ai.policy[t]=PackedFloat32Array(job.blue if t==0 else job.red)
		if ai.policy[t].size() not in [0,Director.SIZE]:
			push_error("Invalid weights in arena")
			return {}
	var cover:=[0.,0.]
	var losses:=[0.,0.]
	var available:=[0,0]
	for tick in int(job.ticks):
		b.step()
		for t in 2:
			if tick%20==0: ai.decide(b,b.air,t,false)
			for u in b.air.clashes[t]:
				var i:=b.air.region(u.pos)
				if b.air.coverage[t][i]>0.: cover[t]+=Battle.DT
				available[t]+=1
				break
	for f in b.air.flights:
		for p in f.aircraft:
			if p.state==Jet.LOST: losses[f.team]+=p.model.price*.5
	var quality:=[]
	for t in 2:
		var s:Dictionary=b.air.stats[t]
		# Reward coverage over real engagements, intercepts and confirmed
		# support. No reward for flying in circles far from the front.
		var reward:float=cover[t]*.32+minf(s.supremacy,75.)*.08+s.air_damage*.095+s.support*.24
		reward+=s.assist*2.+minf(s.interceptions,4)*.68+s.returned*.7-losses[t]*.068-s.air_shots*.24-s.strikes*.16
		reward-=b.discipline.from_air[t]
		quality.append(snappedf(reward,.001))
	return {"map":job.map,"seed":seed_id,"quality":quality,"cover":cover,"available":available,
		"losses":losses,"orders":ai.orders,"calls":ai.calls,"stats":b.air.stats,"tick":b.time}

func _init():
	var argv:=OS.get_cmdline_user_args()
	if argv.size()!=2:
		printerr("Expected episode list and output file")
		quit(2)
		return
	var jobs=JSON.parse_string(FileAccess.get_file_as_string(argv[0]))
	var rows:=[]
	for job in jobs: rows.append(play(job))
	var out:=FileAccess.open(argv[1],FileAccess.WRITE)
	out.store_string(JSON.stringify(rows))
	out.close()
	print("AIR EPISODES ",rows.size())
	quit()
