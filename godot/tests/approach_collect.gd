extends SceneTree
# Branch at the first legal approach decision. All branches reconstruct the
# same patch, initial units, scanner phase and RNG. No forced spotting.
const Battle=preload("res://sim/battle.gd")
const KITS:=[[0,0,6,7],[1,8,9],[2,10,11],[3,12,13],[4,14,15],[5,16,17]]
const WINDOW:=24
var errors:=0

class Branch:
	var actor
	var pick:=0
	var inputs:=[]
	var origin:=Vector2.ZERO
	var target:=Vector2.ZERO
	var tick:=-1
	var uncovered:=0
	var exposed:=0
	var observed:=0
	var protected_time:=0
	var loss:=0.
	var gain:=0.
	var spotting:=0
	var shots:=0
	var supplies:=0.
	var travelled:=0.
	func wants(u) -> bool: return actor==u and tick<0
	func sample(b,u,end,_options,x) -> int:
		tick=b.time
		inputs=x
		origin=u.pos
		target=end
		return pick
	func contact(u,_v,_tick):
		if u==actor and tick>=0: spotting+=1
	func fire(u,_cost):
		if u==actor and tick>=0: shots+=1
	func damage(v,u,amount:float,_alive,_tick):
		if tick<0: return
		if actor==v: loss+=amount/v.model.hp
		if actor==u: gain+=amount/v.model.hp if v.team!=u.team else -preload("res://sim/discipline.gd").penalty(v,amount,_alive)
	func service(u,supply,repair):
		if u==actor and tick>=0: supplies+=supply+repair
	func record(b):
		var u=actor
		if u.hp<=0: return
		var sheltered:bool=b.map.tiles[b.map.index(u.pos)] in [2,3]
		protected_time+=int(sheltered)
		if u.seen>=b.time:
			observed+=1
			uncovered+=int(not sheltered)
			exposed+=int(not sheltered and u.engaged_until<b.time)
		travelled+=u.pos.distance_to(u.prev)
	func result() -> Array:
		var delta:float=origin.distance_to(target)-actor.pos.distance_to(target)
		var progress:float=clampf(delta/(WINDOW*Battle.DT*actor.model.speed),-.5,1.5)
		return [float(exposed)/WINDOW,float(uncovered)/WINDOW,float(observed)/WINDOW,
			float(protected_time)/WINDOW,loss,float(actor.hp<=0),progress,gain,shots,spotting,supplies,travelled]

func patch(src:Dictionary,seed_id:int) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	const WIDTH:=40
	var dim:=int(src.get("extent",1600))/8
	var left:=rng.randi_range(0,dim-WIDTH)
	var top:=rng.randi_range(0,dim-WIDTH)
	var grid:=PackedByteArray()
	var elevation:=PackedInt32Array()
	grid.resize(WIDTH*WIDTH)
	elevation.resize(grid.size())
	for y in WIDTH:
		for x in WIDTH:
			var src_id:=(top+y)*dim+x+left
			grid[y*WIDTH+x]=src.grid[src_id]
			elevation[y*WIDTH+x]=src.elevation[src_id]
	return {"extent":320,"battlefield":true,"grid":grid,"elevation":elevation,
		"points":[[160,160,-1]],"entries":[[[0,72],[0,160],[0,245]],[[320,72],[320,160],[320,245]]]}

func field(seed_id:int,k:int,config:Dictionary,pick:int) -> Branch:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id+17
	var b:=Battle.new(seed_id,config)
	b.pilot=[false,false]
	b.tactics.approach.configure("relay")
	b.income=0.
	var t:=int(rng.randi()%2)
	var g:=b.groups[t]
	var opposing:=b.groups[1-t]
	g.replenish=false
	opposing.replenish=false
	var sign_t:=1-2*t
	var advance:=Vector2(sign_t,0).rotated(rng.randf_range(-.58,.58))
	var side:=advance.orthogonal()
	var start:Vector2=b.map.dry(Vector2(200.-sign_t*rng.randf_range(40.,95.),rng.randf_range(128.,272.)))
	var dst:Vector2=b.map.dry((start+advance*167.).clampf(24.,376.))
	var mode:=Battle.COLUMN if seed_id%5==0 else Battle.ADVANCE
	g.size=1
	g.columns=1
	var type_id:int=KITS[k][rng.randi()%KITS[k].size()]
	var u:=b.spawn(g,b.Eras.sku(type_id,rng.randi()%3),start)
	u.ammo=rng.randf_range(18.,100.)
	if k==5: u.cargo*=rng.randf_range(.12,1.)
	if seed_id%7 in [1,2]:
		u.people.hit(b,u,rng.randf_range(.06,.36)*u.model.hp,u.pos)
	# Use the normal flood fill on a pre-owned rear strip to include
	# isolated units. No synthetic perception or hidden enemy positions.
	if seed_id%9==2:
		for i in b.front.zones.size():
			var p:Vector2=b.front.point(i)
			if (p.x if t==0 else b.map.extent-p.x)<46: b.front.zones[i]=2-t
	if u.at_rounds>0 and seed_id%3==0: u.at_rounds=0
	b.issue(g,mode,PackedVector2Array([dst]) if mode==Battle.COLUMN else PackedVector2Array([dst-side*18,dst+side*18]))
	if seed_id%4:
		g.size+=1
		var support:=b.spawn(g,b.Eras.sku([0,7,8,10,6,12][seed_id%6],rng.randi()%3),start+side*rng.randf_range(-32,32)+advance*rng.randf_range(-19.,27.))
		support.goals.clear()
		support.route.clear()
		if k==5: support.ammo=2.
	var axis:Vector2=start+advance*rng.randf_range(31.,158.)+side*rng.randf_range(-51.,51.)
	var spot_group:=b.create(t,"Scout",1)
	spot_group.size=1
	var eye:=b.spawn(spot_group,b.Eras.sku(3,rng.randi()%3),axis-side*rng.randf_range(24.,58.))
	eye.ammo=0.
	eye.at_rounds=0
	opposing.size=1+int(seed_id%3!=0)
	for i in opposing.size:
		var id:int=[0,0,1,2,3,6,8,12,13][rng.randi()%9]
		var offset:Vector2=Vector2.ZERO if not i else side*rng.randf_range(22,66)-advance*14
		b.spawn(opposing,b.Eras.sku(id,rng.randi()%3),axis+offset)
	if seed_id%3==1:
		b.issue(opposing,Battle.ADVANCE,PackedVector2Array([start-side*30.,start+side*30.]))
	var trace:=Branch.new()
	trace.actor=u
	trace.pick=pick
	u.next_plan=4
	b.monitor=trace
	var policy=b.tactics.approach
	policy.enabled=[t==0,t==1]
	policy.relay=[true,true]
	policy.observer=trace
	for j in 8+WINDOW:
		b.step()
		if trace.tick>=0:
			trace.record(b)
			if b.time-trace.tick>=WINDOW-1: break
		elif b.time>=8: break
		if u.hp<=0: break
	b.monitor=null
	policy.observer=null
	return trace

func _init():
	var args:=OS.get_cmdline_user_args()
	var job:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var path:String="res://assets/scenario.json" if job.map=="valley" else "res://assets/winter/"+job.map+"/map.json"
	var src:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	var rows:=[]
	for i in int(job.n):
		var index:=int(job.start)+i
		var seed_id:=int(job.seed)+index*1009
		var k:=int((index*5+index/6+int(job.index))%6)
		var config:=patch(src,seed_id)
		var trace:=field(seed_id,k,config,0)
		if trace.tick<0: continue
		var outcomes:=[trace.result()]
		for j in range(1,trace.inputs.size()):
			var other:=field(seed_id,k,config,j)
			if other.tick!=trace.tick or other.origin!=trace.origin or other.inputs!=trace.inputs:
				errors+=1
				push_error("branch history mismatch")
			outcomes.append(other.result())
		rows.append([seed_id,k,trace.inputs,outcomes])
	var output:=FileAccess.open(args[1],FileAccess.WRITE)
	output.store_string(JSON.stringify({"rows":rows,"tried":job.n,"errors":errors}))
	output.close()
	quit(int(errors>0))
