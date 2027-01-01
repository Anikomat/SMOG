extends SceneTree
## Large-force exercises on intact, authored battlefields. No miniature
## arena, forced spotting or artificial contact. Each job has a fresh battle.
const Battle=preload("res://sim/battle.gd")
const Score=preload("res://tests/corps_score.gd")
const Risk=preload("res://tests/frontage_score.gd")
const Intent=preload("res://sim/intent_policy.gd")
const KITS:=[
	[2,1,0,7,1,0,6,3,4,5],[11,9,2,10,1,8,2,3,19,16],
	[0,0,6,7,8,0,1,6,14,17],[9,10,1,7,6,0,3,8,4,5],
	[3,8,12,0,6,7,1,9,19,17],[2,2,1,0,6,1,7,3,14,16]]
var source:={}
var map_id:=""
var occupied:={}
var placed:=PackedVector2Array()
var mixed:=false
var support_stage:=0

# Reassign a balanced inventory independently on each side. Use a private
# RNG so changing the lineup does not change the terrain, lanes or depths.
func lineup(rng:RandomNumberGenerator,n:int,period:int,key:int) -> Array:
	var result:=[]
	for i in n:
		result.append((i+key)%period)
		var j:=rng.randi_range(0,i)
		var v:int=result[j]
		result[j]=result[i]
		result[i]=v
	return result

class Duel extends Intent:
	var opponent:=Intent.new()
	var challenger:=0
	func plan(brain,b,g,u:Squad,x:PackedFloat32Array):
		if recording or u.team==challenger: super.plan(brain,b,g,u,x)
		else: opponent.plan(brain,b,g,u,x)

func load_field(id:String) -> bool:
	if id==map_id and not source.is_empty(): return true
	var path:=Battle.Maps.folder(id)
	source=Battle.Maps.load_map(path,true,false)
	if source.has("error") or source.get("map_id","")!=id or not source.get("battlefield",false):
		printerr("Invalid battlefield ",id," ",source.get("error",""))
		return false
	map_id=id
	return true

# Keep one neutral objective per map out of the training rotation. The
# independent evaluation attacks this objective and its adjacent sectors.
func sectors(b:Battle,key:int) -> Array:
	var pool:=[]
	for j in b.points.size():
		if b.owner[j]==-1 and b.point_masks[j]==3: pool.append(j)
	var held:int=pool.pop_back()
	if key>=2000: pool.push_front(held)
	elif key>=1000: pool.reverse()
	else:
		for i in key%pool.size(): pool.push_back(pool.pop_front())
	return pool.slice(0,3)

func vacant(p:Vector2) -> bool:
	var bin_id:=Vector2i(p/8.)
	for x in range(-1,2):
		for y in range(-1,2):
			var key:=bin_id+Vector2i(x,y)
			if not occupied.has(key): continue
			for q:Vector2 in occupied[key]:
				if p.distance_squared_to(q)<6.*6.: return false
	return true

func spawn_at(b:Battle,g:Battle.Group,sku:int,raw:Vector2,heading:float) -> bool:
	var pad:=Battle.Terrain.Structures.FOOT if b.data.units[sku].k==0 else Battle.Terrain.Structures.HULL
	var p:=raw
	for attempt in 480:
		p=raw+Vector2.from_angle(attempt*2.399963+heading)*sqrt(attempt)*(4.5 if attempt<240 else 6.5)
		if p!=p.clampf(6.,b.map.extent-6.) or not vacant(p) or not b.map.passable(p,p,false,pad): continue
		var u:=b.spawn(g,sku,p)
		u.heading=heading
		u.turn_from=heading
		u.turn_before=heading
		u.gun_yaw=heading
		u.gun_from=heading
		u.face=heading
		placed.append(u.pos)
		var cell:=Vector2i(u.pos/8.)
		if not occupied.has(cell): occupied[cell]=[]
		occupied[cell].append(u.pos)
		return true
	return false

func deploy(b:Battle,key:int,n:int,sites:Array,rows:Array,scorers:Array,goals:Array) -> bool:
	var setup:=RandomNumberGenerator.new()
	setup.seed=117+key*1231+map_id.hash()
	var kits:=[]
	var orders:=[]
	if mixed:
		var selection:=RandomNumberGenerator.new()
		selection.seed=setup.seed+37
		for side in 2:
			kits.append(lineup(selection,n,KITS.size(),key))
			orders.append(lineup(selection,n,9,key))
	occupied.clear()
	placed.clear()
	for i in n:
		var front:=i%sites.size()
		var zone:=int(sites[front])
		var target:=b.points[zone]
		var lane:=i/sites.size()
		var lateral:float=[0.,49.,-49.][lane%3]
		var axis:=Vector2.RIGHT.rotated(setup.randf_range(-.45,.45))
		var flank:=axis.orthogonal()
		var kit_id:=(i+key+front*2)%KITS.size()
		var depth:=setup.randf_range(62.,106.)+float(lane/3)*42.
		var order:=(i+key*5)%9
		var style:=Battle.COLUMN if (i+key)%4==1 else Battle.ADVANCE
		var goal:=b.map.dry(target+flank*lateral*.50)
		for z in 2:
			var team:=(z+i+key)%2
			if mixed:
				kit_id=kits[team][i]
				order=orders[team][i]
			var dir:=axis if team==0 else -axis
			var g:=b.groups[team] if i==0 else b.create(team,"Corps "+str(i),1)
			var gate:=0
			for j in 3:
				if absf(b.data.entries[team][j][1]-target.y)<absf(b.data.entries[team][gate][1]-target.y): gate=j
			g.entry=Vector2(b.data.entries[team][gate][0],b.data.entries[team][gate][1])
			g.tempo=order/3
			g.density=order%3
			g.replenish=false
			g.feed=false
			g.roster=KITS[kit_id].duplicate()
			g.size=g.roster.size()
			var origin:=target-dir*depth+flank*lateral
			g.center=Vector2.ZERO
			for slot in g.size:
				var mark:=origin+flank*(slot%5-2)*9.-dir*(slot/5)*15.
				if slot>=8: mark-=dir*18.
				if not spawn_at(b,g,g.roster[slot],mark,dir.angle()): return false
				g.center+=g.units[-1].pos
			g.center/=g.size
			rows.resize(b.groups.size())
			goals.resize(b.groups.size())
			scorers.resize(b.groups.size())
			goals[g.id]=[goal,style,zone]
			rows[g.id]=[team,i,g.tempo,g.density,[],[]]
			scorers[g.id]=Score.new()
	for g in b.groups:
		var order:Array=goals[g.id]
		b.issue_many([g.id],order[1],PackedVector2Array([order[0]]),g.team)
		scorers[g.id].setup(b,g,order[0])
	return true

func trial(job:Array,model:Dictionary,baseline:Dictionary) -> Array:
	var start:=Time.get_ticks_msec()
	if not load_field(job[1]): return []
	var key:=int(job[2])
	var mode:=int(job[3])
	var seed_id:=int(job[4])
	var n:=int(job[5])
	var steps:=int(job[6])
	var b:=Battle.new(int(source.seed)+key*173,source)
	b.configure_versus(false)
	b.air.auto_enabled=false
	var intent:=Duel.new()
	intent.challenger=mode
	intent.recording=mode==2
	intent.rng.seed=seed_id
	if not intent.install(model) or not intent.opponent.install(baseline): return []
	b.tactics.intent=intent
	var sites:=sectors(b,key)
	var rows:=[]
	var scorers:=[]
	var goals:=[]
	if not deploy(b,key,n,sites,rows,scorers,goals): return []
	var risk:=Risk.new()
	# Use real support permissions, warning time, effects and damage.
	# Scenario progression is independent of the policy sampling seed.
	if support_stage>0:
		for side in 2:
			b.support.batteries[side].available=0
			if support_stage>=2: b.readiness(side).level=1
	var init_ms:=Time.get_ticks_msec()-start
	var group_by_id:={}
	for u in b.living: group_by_id[u.id]=u.group
	var initial:=b.living.size()
	var denial:="not_scheduled"
	var impacts:=[0,0]
	var blast_loss:=[0,0]
	for tick in steps:
		if support_stage>0 and tick%25==5:
			for side in 2: b.support.decide(b,side)
		# One of the advanced exercises starts with a scripted denial
		# order. It uses a public flag, never reads hidden unit positions.
		if support_stage==3 and tick==30:
			var side:=key%2
			if b.support.nukes[side].launches:
				denial="already_launched"
			else:
				denial="accepted" if b.support.request(b,side,"nuclear",b.points[sites[key%sites.size()]]) else "rejected"
		b.step()
		for strike in b.support.nukes:
			if strike.impact!=b.time: continue
			impacts[strike.team]+=1
			for t in 2: blast_loss[t]+=strike.impact_losses[t]
		if b.time%5==0:
			risk.sample(b)
			for g in b.groups: scorers[g.id].sample(b,g)
		if b.winner>=0: break
	for row in intent.samples:
		rows[group_by_id[row[1]]][5].append(row)
	var kills:=0.
	var losses:=[0,0]
	for g in b.groups:
		rows[g.id][4]=scorers[g.id].result(b,g)
		rows[g.id][4].append(risk.group_penalty(g.id))
		kills+=g.damage_dealt
		losses[g.team]+=g.size-g.units.size()
	var meta:={"map_id":map_id,"key":key,"mode":mode,"seed":seed_id,"points":sites,
		"initial":initial,"living":b.living.size(),"groups":n,"steps":b.time,"spawned":hash(placed),
		"risk":risk.results(),"support_stage":support_stage,
		"denial":denial,"impacts":impacts,"blast_loss":blast_loss,
		"nuclear":[b.support.nukes[0].launches,b.support.nukes[1].launches],
		"shells":[b.support.batteries[0].landed,b.support.batteries[1].landed],
		"extent":b.map.extent,"props":source.landscape.objects.size(),"scores":b.scores,"losses":losses,
		"damage":kills,"calls":intent.calls if mode==2 else [intent.calls[mode],intent.opponent.calls[1-mode]],
		"init_ms":init_ms,"time_ms":Time.get_ticks_msec()-start}
	return [job[0],meta,rows]

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass a corps job file")
		quit(1)
		return
	var packet=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	mixed=packet.get("mixed",false)
	support_stage=int(packet.get("support_stage",0))
	for job in packet.jobs:
		var result:=trial(job,packet.model,packet.baseline)
		if result.is_empty():
			printerr("Failed corps exercise ",job)
			quit(1)
			return
		print("RESULT ",JSON.stringify(result))
	quit()
