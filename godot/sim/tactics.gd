extends RefCounted
# One inference per decision, several independent categorical actions.
const PATH:="res://assets/tactics.json"
const SHAPE:=[20,16,12,11]
const BRANCHES:=[[3,3,3,2],[3,4]]
const Group=preload("res://sim/battlegroup.gd")
const Squad=preload("res://sim/squad.gd")
const Commander=preload("res://sim/command_policy.gd")
const Doctrine=preload("res://sim/doctrine.gd")
const Intent=preload("res://sim/intent_policy.gd")
var intent:=Intent.new()
var doctrine:=Doctrine.new()
var positions:=preload("res://sim/fire_position.gd").new()
var fire_pace:=preload("res://sim/fire_pace.gd").new()
var approach:=preload("res://sim/approach.gd").new()
var siting:=preload("res://sim/siting.gd").new()
var commanders:=[null,null]
var networks:=[]
var opponent_squad:=[] # Paired regression tests only
var opponent_side:=-1
var hidden:=PackedFloat32Array()
var latent:=PackedFloat32Array()
var logits:=PackedFloat32Array()
var rng:=RandomNumberGenerator.new()
var training:=false
var samples:=[]
var calls:=[0,0]
var spread_plans:=false
var enabled:=[true,true]

# Keep the initial contact response intact. Spread the following review
# only when more than 160 units and over one fifth of the force are due.
# The trigger depends on game state alone, never on wall-clock time.
func begin_step(units:Array[Squad],tick:int):
	spread_plans=false
	var limit:=maxi(160,units.size()/5)
	if units.size()<=limit: return
	var due:=0
	for u:Squad in units:
		if u.next_plan>tick or u.state!=0 or u.ride or u.garrison>=0: continue
		due+=1
		if due>limit:
			spread_plans=true
			return

func load_model(path:=PATH) -> bool:
	if not FileAccess.file_exists(path): return false
	var cfg=JSON.parse_string(FileAccess.get_file_as_string(path))
	return load_config(cfg)

func load_config(cfg) -> bool:
	if not cfg is Dictionary or str(cfg.get("schema"))!="tactics1": return false
	var loaded:=[]
	for name in ["squad","command"]:
		var layers=cfg.get(name,[])
		if not layers is Array or layers.size()!=3: return false
		var net:=[]
		for i in 3:
			if not layers[i] is Dictionary: return false
			for key in ["w","b"]:
				var row=layers[i].get(key,[])
				if not row is Array or row.size()!=SHAPE[i+1]*(SHAPE[i] if key=="w" else 1): return false
				for n in row:
					if not (n is float or n is int) or not is_finite(n) or absf(n)>100: return false
				net.append(PackedFloat32Array(row))
		loaded.append(net)
	if not doctrine.load_model(): return false
	networks=loaded
	hidden.resize(16)
	latent.resize(12)
	logits.resize(11)
	return true

func dense(x:PackedFloat32Array,y:PackedFloat32Array,w:PackedFloat32Array,bias:PackedFloat32Array,linear:=false):
	var p:=0
	var n:=x.size()
	assert(n%4==0)
	for j in y.size():
		var value:=bias[j]
		# All three layers have a multiple of four inputs. Preserve sum order.
		for k in range(0,n,4):
			value=value+x[k]*w[p]+x[k+1]*w[p+1]+x[k+2]*w[p+2]+x[k+3]*w[p+3]
			p+=4
		y[j]=value if linear else tanh(value)

var native:=preload("res://sim/compute.gd").enabled
var packed_policy:=native and ClassDB.class_has_method(&"SmogKernel",&"tactical_policy")

func policy(x:PackedFloat32Array,net:Array,mode:int,branches:int) -> PackedInt32Array:
	return ClassDB.class_call_static(&"SmogKernel",&"tactical_policy",x,net[0],net[1],net[2],net[3],net[4],net[5],mode,branches)

func evaluate(x:PackedFloat32Array,layers:Array,h:PackedFloat32Array,z:PackedFloat32Array,output:PackedFloat32Array) -> PackedFloat32Array:
	if native:
		return ClassDB.class_call_static(&"SmogKernel",&"network",x,layers[0],layers[1],layers[2],layers[3],layers[4],layers[5])
	dense(x,h,layers[0],layers[1])
	dense(h,z,layers[2],layers[3])
	dense(z,output,layers[4],layers[5],true)
	return output

func decide(x:PackedFloat32Array,level:int,team:int,tick:int,id:int,role:int,branches:int) -> Array:
	var net:Array=opponent_squad if level==0 and team==opponent_side else networks[level]
	if native and packed_policy and not (training and team==0):
		calls[level]+=1
		return Array(policy(x,net,level,branches))
	logits=evaluate(x,net,hidden,latent,logits)
	calls[level]+=1
	var actions:=[]
	var logs:=0.0
	var lo:=0
	var sample:=training and team==0
	for j in branches:
		var hi:int=lo+BRANCHES[level][j]
		var pick:=lo
		for i in range(lo+1,hi):
			if logits[i]>logits[pick]: pick=i
		if sample:
			var top:=logits[pick]
			var total:=0.
			for i in range(lo,hi): total+=exp(logits[i]-top)
			var r:=rng.randf()*total
			for i in range(lo,hi):
				r-=exp(logits[i]-top)
				if r<=0:
					pick=i
					break
			logs+=logits[pick]-top-log(total)
		actions.append(pick-lo)
		lo=hi
	if sample: samples.append([(tick-1)/5,id,role,Array(x),actions,logs])
	return actions

func squad(b,g:Group,u:Squad):
	if u.fire_site:
		if not enabled[u.team]: u.fire_site=null
		else: positions.review(b,g,u)
	if g.retreat or u.state!=0 or b.time<u.next_plan: return
	if not enabled[g.team]:
		Intent.reset(u)
		if u.people.foot: u.people.deploy(b,u,g)
		u.next_plan=b.time+8
		return
	var k:int=u.model.k
	var contact:bool=u.contact_until>=b.time
	var focus:Vector2=u.contact
	var close:bool=u.response>=b.time or u.engaged_until>=b.time or contact
	var d:=minf(1.,u.pos.distance_to(u.goals[-1])/160.) if u.leg<u.goals.size() else 0.
	var x:=PackedFloat32Array([0,0,0,0,0,0,u.hp*u.health_scale()/u.model.hp,u.people.effective(u),
		u.cargo/u.model.cargo if k==5 else u.ammo_level()*.01,g.joined_ratio(),d,float(g.mode==b.COLUMN),
		float(g.mode==b.ADVANCE),float(u.response>=b.time),float(close),float(u.moving),
		float(b.map.tiles[b.map.index(u.pos)] in [2,3]),float(u.isolated),
		minf(1.,u.pos.distance_to(focus)/maxf(1,u.model.range)) if contact else 1.,b.heat])
	x[k]=1
	var a:=decide(x,0,u.team,b.time,u.id,k,4 if k!=5 and close else 2)
	u.pace=a[0]
	u.shape=a[1]
	u.aim=a[2] if a.size()>2 else 0
	u.hold_fire=a.size()>3 and a[3]==1
	if g.tempo==Group.Tempo.CAREFUL and close and g.mode in [b.ADVANCE,b.COLUMN] and u.role<4 and not u.aerial and not u.defence:
		u.hold_fire=false
	intent.plan(self,b,g,u,x)
	if u.intent_pace==0 and close:
		u.hold_fire=false
	elif u.intent_pace==2:
		u.pace=0
	if u.deploying(): u.hold_fire=false
	u.next_plan=b.time+(8 if close else 16)
	if close and spread_plans:
		# Vary phases across successive five-unit rows and across teams.
		u.next_plan+=(u.id+u.id/5+u.team*2)%5-2
	siting.begin_review(u.id)
	if not u.aerial and not u.defence: doctrine.plan(self,b,g,u,contact,focus)
	if u.people.foot: u.people.deploy(b,u,g)
	# A specialist may seek a nearby firing site while walking straight.
	# Keep a chosen detour, a firing halt and the subsequent bound intact.
	if positions.enabled[u.team] and (not u.deploying() or (u.people.foot and u.engagement.gunner<0 \
			and u.engagement.slot>=0 and u.engagement.marks.is_empty() and b.time>=u.bound_after)):
		positions.plan(b,g,u,contact,focus)
	siting.end_review()

func command(b,g,reserved:Dictionary,pressure=null,board=null):
	if commanders[g.team]:
		# Training can call an isolated decision without a batch.
		if pressure==null: pressure=PackedFloat32Array()
		commanders[g.team].command(self,b,g,reserved,pressure,board)
		return
	if g.retreat or b.points.is_empty(): return
	if b.time<g.plan_due and g.mode!=b.HOLD:
		reserved[g.objective]=true
		return
	# Three candidates in relative coordinates: nearby, central, deep.
	var choices:=[-1,-1,-1]
	var best:=[INF,INF,INF]
	var distances:=[0.,0.,0.]
	var mid:Vector2=Vector2.ONE*b.map.extent*.5
	for i in b.points.size():
		if not b.point_masks[i]: continue
		var p:Vector2=b.points[i]
		var d:float=g.center.distance_to(p)/b.map.extent
		var penalty:float=(2. if b.owner[i]==g.team else 0.)+(.55 if reserved.has(i) else 0.)
		var scores:=[d,p.distance_to(mid)/b.map.extent+.23*d,d*.55-g.entry.distance_to(p)/b.map.extent]
		for j in 3:
			if scores[j]+penalty<best[j]:
				best[j]=scores[j]+penalty
				distances[j]=d
				choices[j]=i
	var counts:=[0.,0.,0.,0.,0.,0.]
	var engaged:=0.
	for u in g.units:
		counts[u.model.k]+=1./maxi(1,g.units.size())
		if u.engaged_until>=b.time: engaged+=1./maxi(1,g.units.size())
	var x:=PackedFloat32Array(counts+[g.joined_ratio(),engaged,float(g.cut),0.,minf(1,g.size/30.),
		float(b.owner.count(g.team))/b.points.size(),0.,float(g.mode==b.ADVANCE)]+distances)
	for id in choices: x.append(float(b.owner[id]==1-g.team))
	# Compare approach terrain with samples on either side of the axis.
	var dest:Vector2=b.points[choices[0]]
	var normal:Vector2=g.center.direction_to(dest).orthogonal()*minf(45.,g.center.distance_to(dest)*.32)
	var left:=0.
	var right:=0.
	for n in range(1,7):
		var p:Vector2=g.center.lerp(dest,n/7.)
		if b.map.tiles[b.map.index(p)] in [2,3,4,5]: x[9]+=1./6.
		if b.map.tiles[b.map.index(p+normal)] in [2,3,4,5]: left+=1./6.
		if b.map.tiles[b.map.index(p-normal)] in [2,3,4,5]: right+=1./6.
	x[12]=left-right
	var a:=decide(x,1,g.team,b.time,-1,6,2)
	var goal:int=choices[a[0]]
	reserved[goal]=true
	g.plan_due=b.time+60
	if goal==g.objective and a[1]==g.plan_type and g.mode!=b.HOLD and g.order_id==g.plan_order: return
	g.objective=goal
	g.plan_type=a[1]
	var target:Vector2=b.points[goal]
	var dir:Vector2=g.center.direction_to(target)
	if dir==Vector2.ZERO: dir=Vector2.RIGHT.rotated(PI*g.team)
	var across:=dir.orthogonal()
	if a[1]<2 and g.units.size()>=2 and across.dot(g.units[-1].pos-g.units[0].pos)<0:
		across=-across
	var span:=clampf(g.size*5.,24.,120.)
	var path:=PackedVector2Array()
	var mode:int
	if a[1]<2:
		mode=b.ADVANCE
		span*=.9 if a[1]==0 else 1.7
		path.append(target-across*span)
		path.append(target+across*span)
	else:
		mode=b.COLUMN
		var flank:=minf(span*1.4,g.center.distance_to(target)*.32)
		path.append(g.center.lerp(target,.5)+across*flank*(1 if a[1]==2 else -1))
		path.append(target)
	for i in path.size(): path[i]=b.map.dry(path[i].clampf(2,b.map.extent-2))
	b.issue(g,mode,path)
	g.plan_order=g.order_id
