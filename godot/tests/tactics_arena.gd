extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Rewards=preload("res://tests/role_ledger.gd")
var brain:=Battle.Tactics.new()
var data:=[]
var rows:=[]

func terrain(seed_id:int,variant:int) -> Dictionary:
	var rand:=RandomNumberGenerator.new()
	rand.seed=seed_id
	var grid:=PackedByteArray()
	grid.resize(900)
	var h:=PackedInt32Array()
	h.resize(900)
	for i in 22:
		var x:=rand.randi_range(6,23)
		var y:=rand.randi_range(3,26)
		for dy in 2:
			for dx in 2:
				var tile:int=[0,2,3,0,2 if i%2 else 3,4 if i%4==0 else 2,0,0][variant]
				grid[x+dx+30*(y+dy)]=tile
	if variant in [3,4]:
		for y in 30: grid[14+30*y]=6 if y in [5,6,14,15,23,24] else 5
	if variant>=6:
		# Staggered woods and ridges leave the lower or upper flank open.
		for x in range(8,14):
			for y in range(7 if variant==6 else 13,18 if variant==6 else 24):
				grid[x+30*y]=4 if x==10 else 2
	var points:=[[121,46,-1],[123,120,-1],[126,192,-1]]
	if variant>=6: points=[[165,39,-1],[122,120,-1],[166,200,-1]]
	for p in points: p[0]+=rand.randi_range(0,15)
	return {"extent":240,"grid":grid,"elevation":h,"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],"points":points}

func play(seed_id:int,variant:int,policy:String):
	var b:=Battle.new(seed_id,terrain(seed_id,variant))
	if OS.get_environment("SMOG_RULE_FREIGHT")=="1": b.rotation.freight_policy=null
	var rand:=RandomNumberGenerator.new()
	rand.seed=seed_id*73
	b.pilot=[false,false]
	b.money=[30.,30.]
	b.income=.15
	b.tactics=brain
	var drill:=policy in ["drill","exercise"]
	brain.training=policy in ["train","drill"]
	brain.enabled=[policy!="fixed",drill]
	brain.samples.clear()
	brain.doctrine.lanes=0
	brain.rng.seed=seed_id+8312
	var g:=b.groups[0]
	var red:=b.groups[1]
	var meter:=Rewards.new()
	b.monitor=meter
	var pool:=[[0,6,7],[1,8,9],[2,10,11],[3,12,13],[4,14,15],[5,16,17]]
	for team in 2:
		var group:=b.groups[team]
		group.size=8
		group.center=Vector2(54 if team==0 else 186,rand.randf_range(74,166))
		if variant>=6: group.center.y=120
		for i in 8:
			var k:int=[0,1,2,3,4,5,0,1][i]
			var id:int=pool[k][rand.randi_range(0,2)] if i<6 else k
			var x:=rand.randf_range(44,80) if k<4 else 22.
			var p:=Vector2(x if team==0 else 240-x,32+i*24+rand.randf_range(-9,9))
			var u:=b.spawn(group,id,p)
			if team==0: meter.roles[u.id]=k
			u.ammo=rand.randf_range(50,100) if k!=5 else 100.
			if i==1: u.ammo=5
			if i==6: u.people.hit(b,u,20,p)
	var center:Vector2=b.points[1]
	var width:=Vector2(0,68)
	var enemy_goal:Vector2=b.points[rand.randi_range(0,2)]
	if rand.randf()<.3:
		b.issue(red,b.COLUMN,PackedVector2Array([red.center.lerp(enemy_goal,.55),enemy_goal]))
	else:
		b.issue(red,b.ADVANCE,PackedVector2Array([(enemy_goal-width).clampf(2,238),(enemy_goal+width).clampf(2,238)]))
	if policy=="fixed": b.issue(g,b.ADVANCE,PackedVector2Array([center-width,center+width]))
	if drill:
		if seed_id%3==0:
			b.issue(g,b.COLUMN,PackedVector2Array([g.center.lerp(center,.55)+Vector2(0,22),center]))
		else:
			b.issue(g,b.ADVANCE,PackedVector2Array([center-width,center+width]))
	var previous:=0.
	var orders:=[]
	for tick in 150:
		if tick%60==0 and policy!="fixed" and not drill:
			brain.command(b,g,{})
			orders.append([g.objective,g.plan_type])
		b.step()
		if tick%5!=4: continue
		var access:=[0.,0.,0.]
		for u in g.units:
			if u.state!=0: continue
			var row:=meter.get_row(u)
			if u.model.k<4:
				for i in 3:
					var value:=clampf(1.-u.pos.distance_to(b.points[i])/86.,0,1)
					access[i]=maxf(access[i],value)
					row[1]+=.075*value
			if u.people.foot:
				var covered:=0
				var crowded:=0
				for j in u.people.health.size():
					if u.people.health[j]<=0: continue
					if b.map.tiles[b.map.index(u.people.pos[j])] in [2,3]: covered+=1
					for l in j:
						if u.people.health[l]>0 and u.people.pos[j].distance_squared_to(u.people.pos[l])<16: crowded+=1
				row[1]+=.012*covered-.04*crowded
			if u.model.k>=4 and u.response>=b.time: row[1]-=.15
			if drill:
				if u.isolated: row[1]-=.12
				if not u.goals.is_empty():
					var d:float=u.pos.distance_to(u.goals[-1])
					row[1]+=.17*maxf(0,1.-d/90.)
				if u.model.k in [1,2]:
					var dist:=INF
					for buddy in g.units:
						if buddy.model.k==0 and buddy.state==0: dist=minf(dist,buddy.pos.distance_to(u.pos))
					if dist<45 and dist>9: row[1]+=.17 if u.model.k==1 else .08
					if u.engaged_until>=b.time and dist>68: row[1]-=.13
				if u.model.k==4:
					if u.engaged_until>=b.time or u.response>=b.time: row[1]-=.18
					if u.contact_until>=b.time and not u.moving: row[1]+=.06
				if u.model.k==3 and u.contact_until>=b.time and u.response<b.time: row[1]+=.1
		meter.measure(b,g)
		# Incremental effective damage, objective control and organization.
		var delta:float=g.damage_dealt-previous
		previous=g.damage_dealt
		meter.shared[-1]+=.008*delta+.38*b.owner.count(0)-.31*b.owner.count(1)-.1*(1-g.joined_ratio())+.14*(access[0]+access[1]+access[2])
	if brain.training:
		for s in brain.samples:
			var ret:=0.
			var decay:=1.
			for t in range(s[0],meter.shared.size()):
				var shared:float=meter.shared[t]
				if s[1]<0: ret+=decay*shared
				else: ret+=decay*(meter.tracks[s[1]].get(t,0.)+.24*shared)
				decay*=.95 if s[1]<0 else .85
			data.append([s[2],s[3],s[4],s[5],ret])
	rows.append({"seed":seed_id,"map":variant,"policy":policy,"score":meter.shared.reduce(func(a,v):return a+v,0.),
		"points":b.owner.count(0),"casualties":g.casualties,"damage":g.damage_dealt,"spent":g.spent,
		"shell":meter.shell_damage,"lanes":brain.doctrine.lanes,"roles":meter.totals,"orders":orders,"assists":meter.assisted,"supply":meter.delivered})

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=5 or not brain.load_model(args[0]):
		quit(1)
		return
	var opponent:=OS.get_environment("SMOG_FIXED_OPPONENT")
	if not opponent.is_empty():
		var frozen:=Battle.Tactics.new()
		if not frozen.load_model(opponent):
			quit(1)
			return
		brain.opponent_side=1
		brain.opponent_squad=frozen.networks[0]
	for i in int(args[3]):
		var s:=int(args[2])+i
		var variant:int=[0,1,2,3,6,7][s%6] if args[4] not in ["eval","exercise"] else s%8
		for policy in (["fixed","net"] if args[4]=="eval" else [args[4]]):
			play(s,variant,policy)
	var out:=FileAccess.open(args[1],FileAccess.WRITE)
	out.store_string(JSON.stringify({"rows":rows,"data":data},"",false,true))
	out.close()
	quit()
