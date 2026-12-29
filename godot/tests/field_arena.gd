extends SceneTree
# Matched engagements. Identical purchases, commands, target IDs and clocks.
# The observer reads seen only after each tick, never as a policy input.
const Battle=preload("res://sim/battle.gd")
const KIT=[3,0,1,0,2,6,8,0,2,7,0,1,4,5]

# Hooks for controlled policy comparisons with identical spawns and orders.
func before_deploy(_battle,_job):
	pass

func after_step(_battle):
	pass

func report(_battle) -> Dictionary:
	return {}

func exercise(job:Dictionary) -> Dictionary:
	var terrain:Dictionary={}
	if job.map!="valley":
		terrain=JSON.parse_string(FileAccess.get_file_as_string("res://assets/winter/"+job.map+"/map.json"))
	var b:=Battle.new(int(job.seed),terrain)
	var collector=preload("res://tests/siting_trace.gd").new()
	var policy=b.tactics.siting
	var collect:bool=job.mode=="collect"
	if collect:
		collector.training=true
		collector.rng.seed=int(job.seed)+12891
		policy.observer=collector
		b.monitor=collector
		policy.strength=0.
		policy.landing_only=job.get("landing",false)
	elif job.get("model","")!="":
		if not policy.load_model(job.model): push_error("invalid candidate")
		policy.strength=job.get("gain",policy.strength)
	elif job.mode=="expanded": policy.enabled=[false,false]
	before_deploy(b,job)
	b.pilot=[false,false]
	b.income=0.
	b.money=[4600.,4600.]
	for team in 2:
		for gate in 3:
			var g:=b.groups[team] if gate==1 else b.create(team,"Field",gate)
			g.replenish=false
			var kit:=[]
			var drill:bool=collect and job.get("support",false)
			var layout:Array=[3,12,5,16,4,15,17,3,5,12,4,14,3,8] if drill else KIT
			for j in layout.size():
				kit.append(Battle.Eras.sku(layout[j],(int(job.seed)+j)%3))
			if collect and int(job.seed)%3!=0:
				g.entry=g.entry.lerp(b.points[gate*2],.24 if int(job.seed)%3==1 else .57)
			# A threatened service column, with a screen already in contact.
			var axis:=Vector2.RIGHT*(1.-2.*team)
			if drill:
				g.entry=b.map.dry((b.points[gate*2]-axis*(42.+int(job.seed)%53)).clampf(4.,b.map.extent-4.))
			if not b.buy(g,kit): push_error("failed to buy")
			var target:Vector2=b.points[gate*2]
			if drill: target=(target+axis*370.).clampf(4.,b.map.extent-4.)
			if int(job.seed)%2 and gate!=1:
				g.columns=3
				b.issue(g,b.COLUMN,PackedVector2Array([g.entry.lerp(target,.55),target]))
			else:
				var across:=g.entry.direction_to(target).orthogonal()*70.
				b.issue(g,b.ADVANCE,PackedVector2Array([target-across,target+across]))
	var first:=-1
	var sight:=-1
	var all:=0
	var paired:=0
	var gap:=0.
	var tight:=0
	var member_sum:=0.
	var members:=0
	var revealed:=0
	var exposed:=0
	var in_cover:=0
	var fighting:=0
	var sheltered:=0
	var reach:=0.
	var shots:=0
	var steps:=0
	for tick in int(job.ticks):
		var start:=Time.get_ticks_usec()
		b.step()
		steps+=Time.get_ticks_usec()-start
		if collect:
			collector.step(b)
			continue
		after_step(b)
		for shot in b.weapons.shots:
			if first<0: first=b.time
			if shot[2]!="shell":
				shots+=1
				reach+=shot[0].distance_to(shot[1])
		if b.time%5: continue
		for u in b.living:
			if u.hp<=0 or u.state!=0 or u.model.k>=4 or b.groups[u.group].retreat: continue
			if u.seen>=b.time and sight<0: sight=b.time
			if b.time<50: continue
			all+=1
			var cover:bool=b.map.tiles[b.map.index(u.pos)] in [2,3]
			if cover: in_cover+=1
			if u.seen>=b.time:
				revealed+=1
				if not cover and u.engaged_until<b.time: exposed+=1
			if u.contact_until>=b.time or u.response>=b.time:
				fighting+=1
				if cover: sheltered+=1
			var near:=INF
			for other in b.groups[u.group].units:
				if other==u or other.hp<=0 or other.state!=0 or other.model.k>=4: continue
				near=minf(near,u.pos.distance_squared_to(other.pos))
			if is_finite(near):
				paired+=1
				gap+=sqrt(near)
				if near<100.: tight+=1
			if not u.people.foot: continue
			var m=u.people
			for i in m.pos.size():
				if m.health[i]<=0: continue
				var d:=INF
				for j in m.pos.size():
					if i!=j and m.health[j]>0: d=minf(d,m.pos[i].distance_squared_to(m.pos[j]))
				if is_finite(d):
					member_sum+=sqrt(d)
					members+=1
	if collect: return {"seed":job.seed,"calls":policy.calls,"rows":collector.rows}
	var loss:=0.
	for g in b.groups: loss+=g.lost_value
	var metrics:Dictionary={"map":job.map,"seed":job.seed,"extent":b.map.extent,"ticks":b.time,"active":all,"calls":policy.calls,"changed":policy.changed,
		"gap":gap/maxi(1,paired),"tight":100.*tight/maxi(1,paired),"personal":member_sum/maxi(1,members),
		"cover":100.*in_cover/maxi(1,all),"cover_in_contact":100.*sheltered/maxi(1,fighting),
		"seen":100.*revealed/maxi(1,all),"exposed":100.*exposed/maxi(1,all),"shots":shots,
		"distance":reach/maxi(1,shots),"first":first*.2,"sight":sight*.2,"loss":loss,"us":float(steps)/b.time}
	metrics.merge(report(b))
	return metrics

func _init():
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var result:=exercise(job)
	var output:=FileAccess.open(args[1],FileAccess.WRITE)
	output.store_string(JSON.stringify(result))
	output.close()
	quit()