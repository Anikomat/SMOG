extends SceneTree
## Pin the network wiring independently of the learned weights. Exercise the
## same command decoder, tactical review and fixed-tick simulation as a match.
const Battle=preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const Arenas=preload("res://tests/arenas.gd")
const PATH:="res://assets/intent_policy.json"
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

# Route the two one-hot inputs straight to their respective action heads.
# If either control is dropped, transposed or stale, the matrix will fail.
func probe() -> Dictionary:
	var shape:=[32,16,12,6]
	var layers:=[]
	for j in 3:
		var weights:=[]
		var bias:=[]
		weights.resize(shape[j]*shape[j+1])
		bias.resize(shape[j+1])
		weights.fill(0.)
		bias.fill(0.)
		for k in 6: weights[k*shape[j]+k+(20 if j==0 else 0)]=2.
		layers.append({"w":weights,"b":bias})
	return {"schema":"intent-1","shape":shape,"layers":layers}

func fixture(kit:Array,allies:=false) -> Battle:
	var b:=Battle.new(1472,Arenas.arena(1472,0))
	b.configure_versus(allies)
	b.map.tiles.fill(0)
	b.air.auto_enabled=false
	for side in 2:
		var g:=b.groups[side]
		g.center=Vector2(72+240*side,192)
		g.roster=kit.duplicate()
		g.size=kit.size()
		g.replenish=false
		g.feed=false
		for i in g.size: b.spawn(g,kit[i],g.center+Vector2(0,12*i-20))
		b.issue_many([side],b.ADVANCE,PackedVector2Array([Vector2(192,192)]),side)
	return b

func review(b:Battle,g:Battle.Group,u:Battle.Squad) -> Vector2i:
	u.next_plan=b.time
	b.tactics.squad(b,g,u)
	return Vector2i(u.intent_pace,u.intent_shape)

func matrix():
	var b:=fixture([0,1,2,3],true)
	var policy=b.tactics.intent
	check(policy.install(probe()) and policy.ready,"load identity probe")
	b.time=10
	var x:=PackedFloat32Array()
	for i in 20: x.append(i*.025)
	for side in 2:
		var g:=b.groups[side]
		var rival:=b.groups[1-side]
		var before:=Vector2i(rival.tempo,rival.density)
		var serial:=g.order_id
		for tempo in 3:
			Commands.apply(b,["tempo",[0,1,2,3],tempo],side)
			for density in 3:
				Commands.apply(b,["density",[0,1,2,3],density],side)
				var obs:PackedFloat32Array=policy.observe(b,g,g.units[0],x)
				var expected:=PackedFloat32Array([0.,0.,0.,0.,0.,0.])
				expected[tempo]=1.
				expected[3+density]=1.
				check(obs.size()==32 and obs.slice(0,20)==x and obs.slice(20,26)==expected,"command feature layout")
				for u in g.units:
					check(review(b,g,u)==Vector2i(tempo,density),"squad reads both axes %d/%d role %d"%[tempo,density,u.role])
				check(g.order_id==serial and Vector2i(rival.tempo,rival.density)==before,"own group only, preserve order")
		for ally in [b.groups[2],b.groups[3]]:
			check(ally.tempo==1 and ally.density==1,"no player can override allied AI")
	check(policy.calls[0]>0 and policy.calls[1]>0 and policy.samples.is_empty(),"both sides infer without training")

func neighbours():
	var b:=fixture([2,2,2,5],true)
	b.time=20
	var policy=b.tactics.intent
	var x:=PackedFloat32Array()
	x.resize(20)
	for side in 2:
		var g:=b.groups[side]
		var u:=g.units[0]
		var friend:=g.units[1]
		var detached:=g.units[2]
		var truck:=g.units[3]
		var forward:=Vector2.RIGHT if side==0 else Vector2.LEFT
		u.pos=g.center
		friend.pos=u.pos-forward*10.
		friend.engaged_until=b.time+2
		detached.pos=u.pos+forward
		detached.state=b.Rotation.OUTBOUND
		truck.pos=u.pos+forward
		var ally:=b.spawn(b.groups[side+2],2,u.pos+forward*2.)
		ally.engaged_until=b.time+2
		var obs:PackedFloat32Array=policy.observe(b,g,u,x)
		check(is_equal_approx(obs[26],.2) and is_equal_approx(obs[27],.25),"forward lead and nearest in squad-relative frame")
		check(obs[28]==1. and obs[30]==1.,"nearby group mate in contact")
		friend.pos=u.pos+forward*60.
		obs=policy.observe(b,g,u,x)
		check(obs[26]==-1. and obs[27]==1. and obs[28]==0. and obs[30]==0.,"exclude other groups, trucks and detached units")
		friend.staging=true
		obs=policy.observe(b,g,u,x)
		check(obs[26]==0. and obs[27]==1. and obs[28]==0. and obs[30]==0.,"isolated squad has no phantom support")

func changes():
	var b:=fixture([2,4,5,18,19,20])
	var g:=b.groups[0]
	var u:=g.units[0]
	var policy=b.tactics.intent
	check(policy.install(probe()),"change probe")
	b.time=10
	for k in ["tempo","density"]: Commands.apply(b,[k,[0],0])
	check(review(b,g,u)==Vector2i.ZERO,"active front unit")
	for k in ["tempo","density"]:
		u.next_plan=b.time+16
		Commands.apply(b,[k,[0],2])
		check(u.intent_pace==1 and u.intent_shape==1 and u.next_plan<=b.time+5,"drop stale actions and review soon on "+k)
		check(review(b,g,u)==Vector2i(g.tempo,g.density),"read revised "+k)
	var count:int=policy.calls[0]
	for v in g.units.slice(1):
		check(review(b,g,v)==Vector2i.ONE,"support, air and AA are unaffected")
	check(count==policy.calls[0],"no inference for support roles")
	b.issue_many([0],b.COLUMN,PackedVector2Array([Vector2(170,160),Vector2(250,175)]))
	check(u.intent_pace==1 and u.intent_shape==1,"clear previous intent on new route")
	check(review(b,g,u)==Vector2i(2,2),"column is eligible")
	u.leg=u.goals.size()
	check(review(b,g,u)==Vector2i.ONE,"completion clears residual action")
	for mode in [b.MOVE,b.HOLD]:
		b.issue(g,mode,PackedVector2Array([Vector2(180,140)]))
		check(review(b,g,u)==Vector2i.ONE,"no intent during move or hold")
	b.issue_many([0],b.ADVANCE,PackedVector2Array([Vector2(160,170)]))
	check(review(b,g,u)==Vector2i(2,2),"attack re-enabled")
	b.withdraw(g,g.entry)
	check(g.retreat and review(b,g,u)==Vector2i.ONE,"withdrawal takes priority")

func validation():
	var b:=fixture([2])
	var policy=b.tactics.intent
	if FileAccess.file_exists(PATH):
		check(policy.ready,"shipped checkpoint accepted by game")
	check(policy.install(probe()),"valid checkpoint before invalid reload")
	var bad:=probe()
	bad.layers[-1].w.pop_back()
	check(not policy.install(bad),"wrong final layer length")
	bad=probe()
	bad.layers[0].w[0]=NAN
	check(not policy.install(bad),"nonfinite weight")
	bad=probe()
	bad.shape[0]=20
	check(not policy.install(bad),"old input layout")
	check(not policy.install({}),"absent schema")
	var g:=b.groups[0]
	var u:=g.units[0]
	g.tempo=0
	g.density=0
	check(policy.ready and review(b,g,u)==Vector2i.ZERO,"bad reload leaves previous model intact")
	policy.enabled=false
	check(review(b,g,u)==Vector2i.ONE,"disabled fallback")
	policy.enabled=true
	policy.ready=false
	check(review(b,g,u)==Vector2i.ONE,"missing model fallback")

func replay(training:bool,seed_id:int) -> Array:
	var b:=fixture([0,2,3])
	var policy=b.tactics.intent
	check(policy.install(probe()),"replay probe")
	policy.recording=training
	policy.side=1 if training else -1
	policy.rng.seed=seed_id
	var trace:=[]
	for tick in 24:
		if tick==7:
			Commands.apply(b,["tempo",[0,1],2],1)
			Commands.apply(b,["density",[0,1],0],1)
		b.step()
		for u in b.living:
			trace.append([u.id,u.pos,u.hp,u.intent_pace,u.intent_shape])
	check(policy.calls[1]>0 and not trace.is_empty(),"live tick inference")
	if training:
		check(not policy.samples.is_empty(),"training produces samples")
		for row in policy.samples:
			check(row.size()==5 and row[1]>=3 and row[2].size()==32 and row[3].size()==2 and is_finite(row[4]),"record only the requested red side")
		return policy.samples
	check(policy.samples.is_empty(),"no replay data in regular play")
	return trace

# Hold the world state and the route constant. The learned model should
# respond to both controls, and should change its response as a leader
# loses support. Do not install the synthetic probe in this test.
func shipped_actions():
	var path:=PATH
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--candidate="): path=arg.trim_prefix("--candidate=")
	if not FileAccess.file_exists(path):
		check(false,"missing intent model "+path)
		return
	var b:=fixture([0,1,2,3])
	b.time=20
	var policy=b.tactics.intent
	if path!=PATH:
		var model=JSON.parse_string(FileAccess.get_file_as_string(path))
		if not model is Dictionary or not policy.install(model):
			check(false,"candidate rejected")
			return
	var pace:=[[0,0,0],[0,0,0],[0,0,0]]
	var spacing:=[[0,0,0],[0,0,0],[0,0,0]]
	var context_changes:=0
	for side in 2:
		var g:=b.groups[side]
		var axis:=Vector2.RIGHT if side==0 else Vector2.LEFT
		for u in g.units:
			var x:=PackedFloat32Array([0,0,0,0,0,0,.9,1.,.9,.93,.74,0.,1.,1.,1.,1.,0.,0.,.6,.2])
			x[u.role]=1.
			for tempo in 3:
				for density in 3:
					g.tempo=tempo
					g.density=density
					for v in g.units:
						v.pos=g.center+Vector2(0,12*(v.id-u.id))
						v.engaged_until=b.time+3
					u.contact_until=b.time+3
					u.sight_tick=b.time
					policy.plan(b.tactics,b,g,u,x)
					pace[tempo][u.intent_pace]+=1
					spacing[density][u.intent_shape]+=1
					var before:=Vector2i(u.intent_pace,u.intent_shape)
					u.pos+=55.*axis
					policy.plan(b.tactics,b,g,u,x)
					context_changes+=int(before!=Vector2i(u.intent_pace,u.intent_shape))
	print("INTENT controlled choices ",pace," ",spacing," changed when isolated ",context_changes)
	check(pace[0][0]>pace[1][0] and pace[2][2]>pace[1][2],"learned combat preference")
	check(spacing[0][0]>spacing[1][0] and spacing[2][2]>spacing[1][2],"learned spacing preference")
	check(context_changes>0,"context affects trained choices")

func _init():
	shipped_actions()
	validation()
	matrix()
	neighbours()
	changes()
	check(replay(false,77)==replay(false,154),"normal play independent of exploration seed")
	check(replay(true,99)==replay(true,99),"repeatable training samples")
	print("INTENT checks ",checks," failures ",failures)
	quit(int(failures>0))
