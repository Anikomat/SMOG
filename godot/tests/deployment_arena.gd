extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Arenas=preload("res://tests/arenas.gd")
var rows:=[]
var samples:=[[],[],[]]
var joint:=false
var opponent:=""
var command_path:=""
var squad_path:=""
var horizon:=0
var real_maps:=false

func play(path:String,seed_id:int,side:int,mode:String):
	var terrain:Dictionary={}
	if not real_maps:
		terrain=Arenas.arena(seed_id,seed_id%8)
		var houses:=[]
		for k in terrain.grid.size():
			if terrain.grid[k]!=3 or (seed_id+k)%5: continue
			houses.append({"kind":"house","at":[4+8*(k%48),4+8*(k/48)],"variant":(k+seed_id)%27})
		# Include defended streets on both approaches in a subset of layouts.
		# Keep objectives, bridges and approach lanes accessible.
		if (seed_id/8)%3!=0:
			for objective in terrain.points:
				var p:=Vector2(objective[0],objective[1])
				for offset in [Vector2(-11,7),Vector2(11,-7),Vector2(6,13),Vector2(-6,-13)]:
					var at:Vector2=p+offset
					var cell:=floori(at.x/8.)+48*floori(at.y/8.)
					if terrain.grid[cell] in [4,5,6]: continue
					var free:=true
					for house in houses:
						if at.distance_squared_to(Vector2(house.at[0],house.at[1]))<90.:
							free=false
							break
					if not free: continue
					terrain.grid[cell]=3
					houses.append({"kind":"house","at":[at.x,at.y],"variant":(cell+seed_id)%27})
		terrain.environment={"objects":houses,"spread":false}
	else:
		terrain=Battle.Maps.load_map(Battle.Maps.folder(["plains","basin","west","lake"][seed_id%4]),true,false)
	var b:=Battle.new(seed_id,terrain)
	var duty:=[0,0]
	if squad_path!="":
		if not b.tactics.load_model(squad_path): push_error("missing candidate tactics")
		if side>=0:
			var enemy:=Battle.Tactics.new()
			if not enemy.load_model(opponent+"/tactics.json"): push_error("missing baseline tactics")
			b.tactics.opponent_squad=enemy.networks[0]
			b.tactics.opponent_side=1-side
	var a:=Battle.Deployment.new()
	if not a.load_model(path):
		push_error("Invalid mobilisation checkpoint")
		return
	# Historical half-pack training remains reproducible on its original action space.
	a.formation.modes=[0,0]
	a.log_actions=true
	for head in [a.dispatch,a.mix]:
		head.training=side<0
	a.dispatch.rng.seed=seed_id+1723
	a.mix.rng.seed=seed_id+2971
	b.pilot=[true,true]
	b.deployment=[a,a]
	var cmd=b.tactics.commanders[0]
	if joint:
		if not cmd.load_model(command_path):
			push_error("missing command")
			return
		cmd.training=side<0
		cmd.rng.seed=seed_id+17941
		if side>=0:
			var original:=Battle.Tactics.Commander.new()
			if not original.load_model(opponent+"/original_command.json"): push_error("missing baseline")
			b.tactics.commanders[1-side]=original
	if side>=0:
		if mode=="paired":
			var original:=Battle.Deployment.new()
			if not original.load_model(opponent+"/initial.json"): push_error("missing baseline")
			original.formation.modes=[0,0]
			b.deployment[1-side]=original
		elif mode=="legacy":
			b.deployment[1-side]=null
		else:
			# Same legal choices, purchases and budget. Uniform baseline.
			var random:=Battle.Deployment.new()
			random.load_model(path)
			for head in [random.dispatch,random.mix]:
				head.layers[4].fill(0.)
				head.training=true
				head.rng.seed=seed_id+71+int(head==random.mix)
			random.formation.modes=[0,0]
			b.deployment[1-side]=random
	# Independent of the map and side. Each holdout pair gets identical funds.
	var cash:int=b.set_starting_cash([360,600,960,1260,1560,2160,3000,4320,6000][seed_id%9])
	b.income=[.65,1.,1.6,2.][(seed_id/5)%4]
	if real_maps:
		b.income=.75 if (seed_id/4)%2==0 else 1.
	var track:=[]
	var previous:=[0.,0.]
	var stats:=[]
	var group_track:={}
	var prior:={}
	var flank:={}
	var gains:=[0,0]
	var artillery:=[0,0]
	var orders:=[0,0]
	for tick in (horizon if horizon>0 else (480 if joint else 300)):
		if b.winner>=0: break
		b.step()
		if b.time%20: continue
		for t in 2: duty[t]+=b.owner.count(t)
		var score:=[0.,0.]
		var losses:=[0.,0.]
		var value:=[0.,0.]
		var exposure:=[0.,0.]
		for g in b.groups:
			losses[g.team]+=g.lost_value
			if joint and g.alive and g.objective>=0:
				var key:int=g.id
				var target:Vector2=b.points[g.objective]
				var d:=float(b.map.extent)
				var near:=false
				for v in g.units:
					if v.state or v.model.k>=4: continue
					d=minf(d,v.pos.distance_to(target))
					if d<=b.CAPTURE_RADIUS: near=true
				if not group_track.has(key): group_track[key]={}
				var last:Array=prior.get(key,[-1,d,0.,0.,-1,-1,0.])
				var captured:bool=b.owner[g.objective]==g.team and last[4]!=g.team and g.objective==last[0] and near
				if g.mode==b.COLUMN and g.order_id!=last[5]:
					flank[key]=g.objective
					orders[g.team]+=1
				var reward:float=.003*(g.damage_dealt-last[2])-.005*(g.lost_value-last[3])-.3*g.isolation-.25*(g.tk_cost-last[6])
				if g.objective==last[0]: reward+=.018*clampf(last[1]-d,-20.,20.)
				if near and b.presence[g.objective]==g.team+1: reward+=.18
				if captured:
					reward+=1.6
					if flank.get(key,-1)==g.objective:
						gains[g.team]+=1
						reward+=1.1
						flank.erase(key)
				if g.mode==b.COLUMN and d>=last[1] and not near: reward-=.18
				group_track[key][track.size()]=reward
				prior[key]=[g.objective,d,g.damage_dealt,g.lost_value,b.owner[g.objective],g.order_id,g.tk_cost]
			for u in g.units:
				if u.model.k==4: artillery[g.team]+=1
				value[g.team]+=u.people.effective(u)*u.model.price
				if u.isolated: exposure[g.team]+=1.
		for s in 2:
			# Actual VP, occupation, economic losses, ready combat power,
			# exposure and excessive idle capital. Reward changes, not totals.
			score[s]=b.scores[s]*.48+b.owner.count(s)*.32-.002*losses[s]+.001*value[s]-.06*exposure[s]-.0009*maxf(0,b.money[s]-245)-.20*b.discipline.cost[s]
		track.append((score[0]-previous[0])-(score[1]-previous[1]))
		previous=score
		stats=[losses,value]
	if side<0:
		# Dispatch and both half-rosters are decided in the same purchase.
		# Attribute the actual group's later contributions and TK to that
		# purchase. No assumption that the phase number is a group ID.
		var purchases:={}
		for event in a.events:
			purchases[2*event[0]+event[1]]=event[8]
		var heads:=[a.dispatch,a.mix]
		if joint: heads.append(cmd)
		for i in heads.size():
			for item in heads[i].samples:
				if item[3].size()<2: continue
				var total:=0.
				var gain:=1.
				var chosen:int=item[1] if i==2 else purchases.get(2*item[0]+item[2],-1)
				var credit:Dictionary=group_track.get(chosen,{})
				for t in range(item[0]/20,track.size()):
					var shared:float=track[t]*(1 if item[2]==0 else -1)
					if i==2: shared=.25*shared+credit.get(t,0.)
					elif i==1: shared=.45*shared+.85*credit.get(t,0.)
					elif chosen>=0: shared+=.25*credit.get(t,0.)
					total+=gain*shared
					gain*=.95
				samples[i].append([item[2],item[3],item[4],item[5],total])
	rows.append({"seed":seed_id,"team":side,"cash":cash,"tk":b.discipline.cost,"tk_kills":b.discipline.destroyed,
		"tk_people":b.discipline.people,"served":duty,"mounted":b.transport.pickups,"dropped":b.transport.drops,"housed":b.quarters.entries,
		"causes":b.discipline.causes,"entry_tk":b.discipline.entry,
		"withheld":b.discipline.withheld,"runs":b.discipline.run_over,"crashes":b.discipline.crashes,"income":b.income,"map":seed_id%(4 if real_maps else 8),"fired":b.weapons.fired,"time":b.time,"scores":b.scores,"points":[b.owner.count(0),b.owner.count(1)],
		"losses":stats[0],"value":stats[1],"money":b.money,"buys":a.purchases,"expansions":a.expanded,"waits":a.waited,"events":a.events,
		"calls":[a.dispatch.calls,a.mix.calls],"command":cmd.calls,"flanks":orders,"gains":gains,"gun_presence":artillery,"gun_calls":b.tactics.doctrine.concentrations})

func _init():
	var args:=OS.get_cmdline_user_args()
	joint=args.size()>5
	if joint:
		opponent=args[5]
		command_path=args[6]
	if args.size()>7:
		squad_path=args[7]
		horizon=int(args[8])
		real_maps=args[9]=="maps"
	for i in int(args[3]):
		var seed_id:=int(args[2])+i
		if args[4]=="train": play(args[0],seed_id,-1,args[4])
		else:
			for side in 2: play(args[0],seed_id,side,args[4])
	var out:=FileAccess.open(args[1],FileAccess.WRITE)
	out.store_string(JSON.stringify({"rows":rows,"samples":samples},"",false,true))
	out.close()
	quit()
