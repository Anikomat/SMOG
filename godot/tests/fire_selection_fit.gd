extends SceneTree
## Cross-entropy training against the former fire selector. Real combat
## ticks, fixed firing line, varied spacing, approach angle and late contacts.
## Pure evaluation by default. --fit writes the best validation candidate to
## work/gunnery, never over the in-game weights.
const Battle=preload("res://sim/battle.gd")
const Selector=preload("res://sim/fire_selection.gd")
const PACKS:=[
	[[2,1,3],[5,1,11,2]],
	[[1,2,11],[16,2,1,5]],
	[[9,3,2],[1,1,2,1]],
	[[7,2,1],[3,11,2,16]],
	[[0,1,2],[2,5,7,1]],
	[[11,11,2],[2,11,1,5]],
	[[2,10,3],[2,2,1,5]],
	[[2,2,1],[1,7,3,11]]]
const TICKS:=55
var b:Battle
var learner:=RandomNumberGenerator.new()
var trials:=0

func arena():
	var tiles:=PackedByteArray()
	tiles.resize(80*80)
	var height:=PackedInt32Array()
	height.resize(tiles.size())
	b=Battle.new(923,{"extent":640,"grid":tiles,"elevation":height,
		"entries":[[[0,64],[0,320],[0,576]],[[640,64],[640,320],[640,576]]],"points":[[320,320,-1]]})
	b.pilot=[false,false]
	b.weapons.selection.enabled[1]=false

func episode(key:int,side:int) -> PackedFloat64Array:
	trials+=1
	b.groups.clear()
	b.living.clear()
	b.seq=0
	b.time=0
	b.traffic.stamp=-1
	b.rng.seed=key
	b.map.atomic_visibility=[1.,1.,.83,.61,.97][key%5]
	b.map.visibility=b.map.atomic_visibility
	var pack:Array=PACKS[key%PACKS.size()]
	var gap:=b.rng.randf_range(56.,438.)
	var lane:=b.rng.randf_range(16.,64.)
	var skew:=b.rng.randf_range(-.93,.93)
	var late:=key%3==1
	var starting:={}
	var incoming:Battle.Squad
	for team in 2:
		var g:=b.create(team,"range",1)
		g.roster=pack[team].duplicate()
		g.size=g.roster.size()
		for i in g.size:
			var x:=400.+(team-.5)*gap+b.rng.randf_range(-10.,10.)
			var y:=400.+(i-(g.size-1)*.5)*lane+b.rng.randf_range(-6.,6.)
			var u:=b.spawn(g,g.roster[i],Vector2(x,y))
			u.gun_yaw=u.heading+(skew if team==0 else -skew)+b.rng.randf_range(-.23,.23)
			u.cooldown.fill(b.rng.randf_range(0.,1.75))
			u.seen=1000
			u.cover_probe=1000
			if not u.people.foot and b.rng.randf()<.37: u.hp*=b.rng.randf_range(.21,.86)
			starting[u.id]=u.hp
			if team==1 and late and u.role==2: incoming=u
	if incoming:
		b.living.erase(incoming)
	var switches:=0
	var score:=0.
	var dealt:=0.
	var received:=0.
	var destroyed:=0
	var lost:=0
	var last:={}
	for tick in range(1,TICKS+1):
		b.time=tick
		if tick==9 and incoming: b.living.append(incoming)
		for u in b.living:
			if u.hp>0: u.orient(tick)
		b.weapons.resolve(b)
		for u in b.living:
			if u.team==side and u.sight_tick==tick:
				if last.get(u.id,u.sight_id)!=u.sight_id: switches+=1
				last[u.id]=u.sight_id
			var price:float=u.model.price
			var sign_value:=1. if u.team!=side else -1.
			var loss:float=(starting[u.id]-u.hp)/u.model.hp
			var value:=price*(loss+(.45 if u.hp<=0 else 0.))
			score+=sign_value*value*((.74 if tick==TICKS else 0.)+.26/TICKS)
			if tick==TICKS:
				if u.team!=side:
					dealt+=price*loss
					destroyed+=int(u.hp<=0)
				else:
					received+=price*loss
					lost+=int(u.hp<=0)
	return PackedFloat64Array([score-.32*switches,dealt,received,destroyed,lost,switches])

func evaluate(start:int,count:int,weights:PackedFloat32Array,swap:=false) -> Dictionary:
	if not weights.is_empty(): b.weapons.selection.weights=weights
	var totals:=PackedFloat64Array([0.,0.,0.,0.,0.,0.])
	var by_side:=[0.,0.]
	var counts:=[0,0]
	for i in count:
		var side:=(i%2 if swap else (i/8)%2)
		b.weapons.selection.enabled[side]=not weights.is_empty()
		b.weapons.selection.enabled[1-side]=false
		var result:=episode(start+(i/2 if swap else i),side)
		for j in result.size(): totals[j]+=result[j]
		by_side[side]+=result[0]
		counts[side]+=1
	var summary:={"seed":start,"episodes":count}
	for side in 2: by_side[side]=snappedf(by_side[side]/maxi(counts[side],1),.0001)
	summary.objective_by_side=by_side
	var names:=["objective","dealt","received","destroyed","lost","switches"]
	for i in names.size(): summary[names[i]]=snappedf(totals[i]/count,.0001)
	return summary

func fit() -> PackedFloat32Array:
	learner.seed=60331
	# Do not warm-start from a previously promoted checkpoint.
	var best:=PackedFloat32Array([1.65,.81,.61,.18,.45])
	var center:=best.duplicate()
	var best_value:=-INF
	for generation in 4:
		var pool:=[]
		for j in 12:
			var w:=center.duplicate()
			if j>0:
				for k in w.size():
					var spread:float=(Selector.UPPER[k]-Selector.LOWER[k])*.36*pow(.63,generation)
					w[k]=clampf(learner.randfn(center[k],spread),Selector.LOWER[k],Selector.UPPER[k])
					w[k]=snappedf(w[k],.001)
			var score:=evaluate(4000+generation*128,32,w)
			pool.append({"w":w,"score":score.objective})
		pool.sort_custom(func(a,c):return a.score>c.score)
		for k in center.size():
			center[k]=(pool[0].w[k]+pool[1].w[k]+pool[2].w[k])/3.
		for candidate in [pool[0].w,center]:
			var validation:=evaluate(8100,56,candidate)
			if validation.objective>best_value:
				best_value=validation.objective
				best=candidate.duplicate()
		print("GEN ",generation," validation ",best_value," winner ",best," trials ",trials)
	return best

func _init():
	arena()
	var args:=OS.get_cmdline_user_args()
	var start:=Time.get_ticks_msec()
	var training:="--fit" in args
	var original:PackedFloat32Array=b.weapons.selection.weights.duplicate()
	var w:PackedFloat32Array=fit() if training else b.weapons.selection.weights.duplicate()
	var count:=16 if "--quick" in args else 320
	var baseline:=evaluate(19720,count,PackedFloat32Array(),true)
	var incumbent:=evaluate(19720,count,original,true) if training else {}
	var selected:=evaluate(19720,count,w,true)
	print("FIRE BASELINE ",baseline)
	if training: print("FIRE CURRENT ",incumbent)
	print("FIRE SELECTOR ",selected)
	print("FIRE FIT ",w," trials ",trials," ms ",Time.get_ticks_msec()-start)
	if training:
		var index:=args.find("--output-dir")
		var dir:=args[index+1] if index>=0 and index+1<args.size() else ProjectSettings.globalize_path("res://../work/gunnery")
		DirAccess.make_dir_recursive_absolute(dir)
		var output:=FileAccess.open(dir.path_join("fire-selection-fit.json"),FileAccess.WRITE)
		output.store_string(JSON.stringify({"weights":Array(w),"baseline":baseline,"incumbent":incumbent,"original":Array(original),"selected":selected,"trials":trials},"  "))
		output.close()
	quit(int(count>16 and selected.objective<=baseline.objective))
