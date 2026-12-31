extends RefCounted
## Residual policy for frontline squads. The two middle actions preserve
## the existing tactical decisions. No sampling during ordinary matches.
const Squad=preload("res://sim/squad.gd")
const PATH:="res://assets/intent_policy.json"
const SHAPE:=[32,16,12,6]
var enabled:=true
var ready:=false
var side:=-1
var recording:=false
var rng:=RandomNumberGenerator.new()
var samples:=[]
var calls:=[0,0]
var layers:=[]
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var out:=PackedFloat32Array()

func _init():
	h.resize(SHAPE[1])
	z.resize(SHAPE[2])
	out.resize(SHAPE[3])
	if not FileAccess.file_exists(PATH): return
	var model=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not model is Dictionary or not install(model):
		push_warning("Invalid squad intent model, using base tactics")

func install(model:Dictionary) -> bool:
	if model.get("schema")!="intent-1": return false
	var shape=model.get("shape")
	var data=model.get("layers")
	if not shape is Array or shape.size()!=SHAPE.size() or not data is Array or data.size()!=3: return false
	for i in SHAPE.size():
		if shape[i]!=SHAPE[i]: return false
	var parsed:=[]
	for i in 3:
		if not data[i] is Dictionary: return false
		for key in ["w","b"]:
			var row=data[i].get(key)
			if not row is Array or row.size()!=SHAPE[i+1]*(SHAPE[i] if key=="w" else 1): return false
			for x in row:
				if not (x is float or x is int) or not is_finite(x) or absf(x)>100.: return false
			parsed.append(PackedFloat32Array(row))
	layers=parsed
	ready=true
	return true

static func reset(u:Squad):
	u.intent_pace=1
	u.intent_shape=1
	u.intent_lead=0.

static func refresh(g,now:int):
	for u:Squad in g.units:
		reset(u)
		u.next_plan=mini(u.next_plan,now+1)

# 0..19 share the base policy's visible features. 20..25 are independent
# one-hot orders. Only living, on-line members of this group enter 26..30.
func observe(b,g,u:Squad,x:PackedFloat32Array) -> PackedFloat32Array:
	var obs:=x.duplicate()
	obs.resize(SHAPE[0])
	obs[20+g.tempo]=1.
	obs[23+g.density]=1.
	var nearest:=INF
	var mean:=Vector2.ZERO
	var count:=0
	var nearby:=0
	for v:Squad in g.units:
		if v==u or v.hp<=0 or v.state!=0 or v.staging or v.ride or v.role>=4 or v.aerial or v.defence or v.garrison>=0: continue
		count+=1
		mean+=v.pos
		var d:=u.pos.distance_squared_to(v.pos)
		nearest=minf(nearest,d)
		if d<=1600.:
			nearby+=1
			if v.engaged_until>=b.time or v.response>=b.time or v.contact_until>=b.time: obs[30]=1.
	var axis:Vector2=g.entry.direction_to(g.line[-1]) if not g.line.is_empty() else Vector2.ZERO
	if g.mode==b.ADVANCE and g.line.size()>1:
		axis=g.entry.direction_to(g.line[0].lerp(g.line[-1],.5))
	elif u.leg<u.goals.size():
		axis=u.pos.direction_to(u.goals[u.leg])
	if count>0:
		obs[26]=clampf((u.pos-mean/count).dot(axis)/50.,-1.,1.)
		obs[28]=float(nearby)/count
	obs[27]=minf(1.,sqrt(nearest)/40.)
	if u.leg<u.goals.size(): obs[29]=minf(1.,absf((u.goals[u.leg]-u.pos).cross(axis))/40.)
	obs[31]=float(u.sight_tick>=b.time-1 or (u.people.foot and u.contact_until>=b.time and not u.hold_fire))
	return obs

func plan(brain,b,g,u:Squad,x:PackedFloat32Array):
	reset(u)
	if not enabled or (side>=0 and u.team!=side) or (not ready and not recording): return
	if g.mode not in [b.ADVANCE,b.COLUMN] or g.retreat or u.leg>=u.goals.size(): return
	if u.role>=4 or u.defence or u.aerial or u.staging or u.ride or u.garrison>=0 or u.state!=0: return
	var obs:=observe(b,g,u,x)
	if ready and not recording and brain.native and brain.packed_policy:
		var actions:PackedInt32Array=brain.policy(obs,layers,2,2)
		u.intent_pace=actions[0]
		u.intent_shape=actions[1]
		u.intent_lead=obs[26]
		calls[u.team]+=1
		return
	if ready: out=brain.evaluate(obs,layers,h,z,out)
	else: out.fill(0.)
	calls[u.team]+=1
	var logprob:=0.
	for lo in [0,3]:
		var best:int=lo+1
		if out[lo]>out[best]: best=lo
		if out[lo+2]>out[best]: best=lo+2
		if recording:
			var top:=out[best]
			var mass:=0.
			for j in range(lo,lo+3): mass+=exp(out[j]-top)
			var r:=rng.randf()*mass
			for j in range(lo,lo+3):
				r-=exp(out[j]-top)
				if r<=0.:
					best=j
					break
			logprob+=out[best]-top-log(mass)
		if lo==0: u.intent_pace=best
		else: u.intent_shape=best-3
	u.intent_lead=obs[26]
	if recording: samples.append([b.time,u.id,Array(obs),[u.intent_pace,u.intent_shape],logprob])
