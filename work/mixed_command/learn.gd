extends "res://tests/strategy_arena.gd"
## Paired, one-process exercises. Only the first group offered the action
## is treated. All other decisions use the same frozen policy in both arms.
const Model=preload("res://sim/infantry_policy.gd")
const FIELDS:=["freight","moscow","crossing","plains","basin","west","lake","four_lakes"]

class Trial extends Model:
	var head:String
	var choice:int
	var focus:=-1
	var first:=PackedFloat32Array()
	var decisions:=0
	func record(gid:int,x:PackedFloat32Array) -> bool:
		if focus<0:
			focus=gid
			first=x
		if gid!=focus: return false
		decisions+=1
		return true
	func stay(gid:int,x:PackedFloat32Array) -> bool:
		if head=="order" and record(gid,x) and choice>=0: return choice==1
		return super.stay(gid,x)
	func post(gid:int,x:PackedFloat32Array) -> float:
		if head=="post" and record(gid,x) and choice>=0: return 0. if choice else -1.
		return super.post(gid,x)

class Events:
	var side:int
	var fired:={}
	var hits:={}
	var windows:={}
	func shot(_b,u,_v,_slot,seat,_held,_chance,hit):
		if u.team!=side or seat<0 or u.model.id==7: return
		fired[u.id]=true
		if hit: hits[u.id]=true
		if u.garrison>=0: windows[u.id]=true

var inputs:=PackedFloat64Array()
var buildings:=[]
var rows_file:FileAccess
var snapshot:={}
var scale:=0.
var contact_start:=false

# Terminal value learned only from the earlier checkpoint of an unfinished
# match. No enemy location, future state or map identifier is an input.
func residual(b,g,u) -> float:
	if inputs.is_empty() or u.staging or u.state or g.retreat or g.disbanding: return 0.
	var road:bool=u.embarked() or u.riding_car()
	var room:bool=u.garrison>=0 or u.house_goal>=0
	var collecting:bool=not road and (u.boarding or u.collecting_car())
	var arrived:bool=not road and not room and not collecting and u.leg>=u.goals.size()
	var walk:bool=not arrived and not road and not room and not collecting and u.moving and not u.prone and not u.concealment
	var x:=[1.,minf(1.,u.pos.distance_to(g.line[-1])/450.) if g.line.size() else 0.,
		minf(1.,u.pos.distance_to(g.center)/175.),
		minf(1.,u.pos.distance_to(u.goals[u.leg])/300.) if u.leg<u.goals.size() else 0.,
		float(road),float(room),float(walk),float(collecting),minf(1.,u.people.alive/6.),float(u.model.id==6),
		minf(1.,(b.time-g.issued_at)/600.),float(arrived)]
	var y:=0.
	for i in x.size(): y+=x[i]*inputs[i]
	return 1./(1.+exp(-y))

func prepare_field(mid:String):
	var changed:=mid!=map_id
	if not load_field(mid): return false
	if not changed: return true
	buildings.clear()
	var b:=Battle.new(24031,source)
	scale=b.map.extent
	for i in b.points.size():
		var goal:Vector2=b.points[i]
		for h:int in b.map.structures.nearby(goal,210.):
			if not b.quarters.suitable(b,h): continue
			var p:Vector2=b.environment.props.pos[h]
			if p.distance_to(goal)<26. or p.distance_to(goal)>190.: continue
			if not b.map.clear(p,goal,true,h,-1,3.25,1.48): continue
			buildings.append([h,i])
	return true

func compose(b:Battle,s:int,kits:Array,at:Vector2,axis:Vector2,spacing:=12.) -> Battle.Group:
	var g:=b.groups[s] if not b.groups[s].size else b.create(s,"Exercise",1)
	g.replenish=false
	g.feed=false
	g.roster=kits.duplicate()
	g.size=kits.size()
	g.center=Vector2.ZERO
	for j in kits.size():
		var sign_j:=1. if j%2 else -1.
		var here:=at+axis.orthogonal()*sign_j*ceilf(j*.5)*spacing-axis*j*3.
		if not spawn_at(b,g,kits[j],here,axis.angle()): return null
		g.center+=g.units[-1].pos
	g.center/=kits.size()
	b.Reinforcements.track_body(g,0)
	return g

func lift(b,g):
	var foot=g.units[0]
	var car=g.units[1]
	foot.ride=weakref(car)
	car.rider=weakref(foot)
	b.transport.sync(foot,car)
	foot.ride_origin=car.pos
	foot.ride_check=b.time+85

# Initial mission is in progress when a second group becomes available.
# Restrict the exercise to two real objectives. Other formations, flags
# and contacts are evaluated normally by the game commander thereafter.
func missions(b:Battle,s:int,r:RandomNumberGenerator) -> bool:
	var i:=r.randi_range(0,b.points.size()-1)
	var j:=-1
	var best:=INF
	var a:Vector2=b.points[i]
	for n in b.points.size():
		var d:=a.distance_to(b.points[n])
		if n!=i and d<best:
			j=n
			best=d
	for n in b.points.size():
		if n!=i and n!=j: b.point_masks[n]=0
	b.owner[i]=[s,-1,1-s,-1][r.randi_range(0,3)]
	b.owner[j]=s if contact_start else -1
	var axis:=Vector2.from_angle(r.randf_range(0.,TAU))
	var side:=axis.orthogonal()
	var depth:=r.randf_range(55.,415.)
	var entry:=a-axis*depth
	var g:=compose(b,s,[0,1,6,3],entry,axis)
	if not g: return false
	if r.randf()<.55: lift(b,g)
	var screen:=r.randf()<(.82 if contact_start else .4)
	var target:=a-axis*130.+side*58. if screen else a
	b.issue(g,b.ADVANCE,PackedVector2Array([target-side*26.,target+side*26.]))
	g.objective=i
	g.plan_type=0
	g.plan_screen=target if screen else Vector2.INF
	g.plan_order=g.order_id
	g.plan_due=0
	g.issued_at=-r.randi_range(185,mini(610,roundi(depth)+320) if contact_start else 346)
	var support:=compose(b,s,[1,2,3],a-axis*r.randf_range(2.,180.)+side*36.,axis)
	if not support: return false
	b.issue(support,b.ADVANCE,PackedVector2Array([a-side*25.,a+side*25.]))
	support.objective=i
	support.plan_type=0
	support.plan_order=support.order_id
	support.plan_due=r.randi_range(55,300)
	if contact_start:
		var flank:=side*r.randf_range(45.,96.)
		return compose(b,1-s,[0,6,3],a+flank-axis*r.randf_range(0.,36.),-axis)!=null
	var foe:Vector2=b.points[j] if r.randf()<.42 else a
	return compose(b,1-s,[0,6,3] if r.randf()<.6 else [1,0],foe-axis*r.randf_range(-35.,72.),-axis)!=null

func street(b:Battle,s:int,r:RandomNumberGenerator) -> Dictionary:
	var pair:Array=buildings[r.randi_range(0,buildings.size()-1)]
	var p:Vector2=b.environment.props.pos[pair[0]]
	var objective:Vector2=b.points[pair[1]]
	var axis:=p.direction_to(objective).rotated(r.randf_range(-.75,.75))
	var start:=p-axis*r.randf_range(10.,28.)
	for i in b.points.size():
		if i!=pair[1]: b.point_masks[i]=0
	b.owner[pair[1]]=-1
	var kit:=[0 if r.randf()<.7 else 6,1,0]
	if r.randf()<.5: kit.append(3)
	var g:=compose(b,s,kit,start,axis)
	if not g: return {}
	if r.randf()<.52: lift(b,g)
	return {"time":r.randi_range(62,165) if not contact_start and r.randf()<.6 else 0,
		"at":p.move_toward(objective,r.randf_range(70.,150.)),"axis":-axis,
		"kit":[0,6] if r.randf()<.74 else [1,0]}

func lane(b:Battle,s:int,r:RandomNumberGenerator,lane_id:int,policy:Trial) -> bool:
	var entrances:Array=b.data.entries[s]
	var key:=r.randi_range(0,entrances.size()-1)
	var entry:=Vector2(entrances[lane_id][0],entrances[lane_id][1])
	var axis:=Vector2.RIGHT if s==0 else Vector2.LEFT
	var known:=Vector2(entrances[key][0],entrances[key][1])+axis*r.randf_range(115.,405.)
	var enemy:=compose(b,1-s,[0,6] if r.randf()<.55 else [1,0],known,-axis)
	if not enemy: return false
	# Include a pre-existing report in some exercises. Others are
	# unreported. Attackers still have to resolve the target to shoot.
	var reports:=[]
	if r.randf()<.60:
		for v in enemy.units:
			if absf(v.pos.y-entry.y)<b.map.extent*.22: reports.append(v.pos)
	policy.first=Battle.Deployment.departure(b,s,entry,reports)
	policy.decisions=1
	var g:=compose(b,s,[0,1,6,0],entry+axis*16.,axis)
	if not g: return false
	g.entry=entry
	if r.randf()<.55: lift(b,g)
	return true

func rollout(mid:String,kind:String,seed_id:int,s:int,choice:int,steps:int) -> Dictionary:
	var b:=Battle.new(seed_id,source)
	# Reproduce the paired course before collecting full-field returns.
	b.field_policy.weights={}
	b.configure_versus(false)
	b.air.auto_enabled=false
	b.money.fill(0.)
	b.income=0.
	b.pilot[s]=true
	b.support.next_review[s]=steps+1
	var policy:=Trial.new()
	policy.choice=choice
	policy.head=kind
	policy.weights=snapshot
	b.infantry=policy
	var r:=RandomNumberGenerator.new()
	r.seed=seed_id
	placed.clear()
	occupied.clear()
	var delayed:={}
	if kind=="order":
		if not missions(b,s,r): return {}
	elif kind=="post":
		delayed=street(b,s,r)
		if delayed.is_empty(): return {}
	else:
		if not lane(b,s,r,choice,policy): return {}
	var events:=Events.new()
	events.side=s
	b.weapons.recorder=events
	var origin:={}
	var initial:=[]
	var total:=0
	for g in b.groups:
		if g.team!=s: continue
		for u in g.units:
			initial.append(u)
			origin[u.id]=u.pos
			if u.people.foot and u.model.id!=7: total+=1
	var previous:={}
	var previous_t:={}
	var changes:=0
	var quick:=0
	var presence:=0
	var owner:=0
	var moved:=0.
	for t in steps:
		# Some exercises start in contact. Let the regular observation and
		# fire systems populate the reports before the first AI review.
		if contact_start: b.pilot[s]=t>=20
		if not delayed.is_empty() and delayed.time==t:
			if not compose(b,1-s,delayed.kit,delayed.at,delayed.axis): return {}
		b.step()
		for g in b.groups:
			if g.team!=s or g.plan_order!=g.order_id or g.objective<0 or not g.mode in [b.ADVANCE,b.COLUMN]: continue
			var objective:int=g.objective
			var state:=[objective,g.plan_screen.is_finite()]
			if previous.has(g.id) and state!=previous[g.id]:
				changes+=1
				if b.time-previous_t[g.id]<=150: quick+=1
			if not previous.has(g.id) or state!=previous[g.id]: previous_t[g.id]=g.issued_at
			previous[g.id]=state
		var near:=false
		var held:=false
		for i in b.points.size():
			if not b.point_masks[i]: continue
			near=near or bool(b.presence[i]&(s+1))
			held=held or (b.owner[i]==s and b.scoring_point(s,i))
		presence+=int(near)
		owner+=int(held)
		if b.winner>=0: break
	if policy.first.is_empty(): return {}
	var alive:=0.
	var later:=0.
	var no_shot:=0.
	for u in initial:
		if u.hp>0.:
			alive+=minf(1.,u.hp/u.model.hp)
			moved+=minf(1.,u.pos.distance_to(origin[u.id])/120.)
			if u.people.foot and u.model.id!=7 and not events.fired.has(u.id):
				later+=residual(b,b.groups[u.group],u)
		elif u.people.foot and u.model.id!=7 and not events.fired.has(u.id):
			no_shot+=1.
	return {"head":kind,"map":mid,"seed":seed_id,"team":s,"choice":choice,"x":Array(policy.first),
		"group":policy.focus,"calls":policy.decisions,"switches":changes,"quick":quick,
		"fire":float(events.fired.size())/total,"hit":float(events.hits.size())/total,"room":float(events.windows.size())/total,
		"alive":alive/initial.size(),"lost":no_shot/total,"move":moved/initial.size(),"value":later/total,
		"present":float(presence)/b.time,"held":float(owner)/b.time}

var collection_lease:=preload("lease.gd").new()

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()<5: quit(2);return
	contact_start="--contact" in args
	var cap:=0
	for arg in args:
		if arg.begins_with("--groups="): cap=int(arg.trim_prefix("--groups="))
	var folder:=args[0]
	var start:=int(args[1])
	var rounds:=int(args[2])
	var steps:=int(args[3])
	var value=JSON.parse_string(FileAccess.get_file_as_string(folder+"/value.json"))
	if value.enabled: inputs=PackedFloat64Array(value.weights)
	var t0:=Time.get_ticks_msec()
	if args.size()>5 and args[5].ends_with(".json"):
		snapshot=Model.validate(JSON.parse_string(FileAccess.get_file_as_string(args[5])))
		if snapshot.is_empty(): quit(2);return
	rows_file=FileAccess.open(folder+"/"+args[4]+".jsonl",FileAccess.WRITE)
	if not rows_file: quit(2);return
	var done:=0
	for m in FIELDS.size():
		var mid:String=FIELDS[m]
		if not prepare_field(mid): quit(2);return
		# The large maps have many more structures. Reuse the immutable
		# index and sample a smaller set of their much slower exercises.
		var count:=ceili(rounds/4.) if scale>3500. else rounds
		for j in count:
			for k in (2 if contact_start else 3):
				var head:String=["order","post","entry"][k]
				if head=="post" and buildings.is_empty(): continue
				var pair:=[]
				var runs:=3 if head=="entry" else 2
				var key:=start+j*1009+m*17+k
				for action in runs:
					if not collection_lease.active():
						rows_file.close()
						quit(1)
						return
					var row:=rollout(mid,head,key,(j+m+k)%2,action,steps)
					if row.is_empty(): break
					pair.append(row)
				if pair.size()==runs:
					if head!="entry" and (pair[0].x!=pair[1].x or pair[0].group!=pair[1].group):
						printerr("unpaired choice ",key);quit(1);return
					rows_file.store_line(JSON.stringify(pair,"",true,true))
					done+=1
					if cap>0 and done>=cap:
						rows_file.close()
						print("Collected ",done," groups at ",mid," round ",j+1)
						quit()
						return
			rows_file.flush()
			print("BATCH ",j," ",mid," pairs ",done," ms ",Time.get_ticks_msec()-t0)
	rows_file.close()
	quit(0 if done else 1)
