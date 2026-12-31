extends RefCounted
# Score each valid (objective, approach) pair with the same network.
const PATH:="res://assets/command.json"
const WIDTHS:=[20,16,12,1]
var layers:=[]
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var output:=PackedFloat32Array([0.])
var training:=false
var rng:=RandomNumberGenerator.new()
var samples:=[]
var calls:=[0,0]

func load_model(path:=PATH) -> bool:
	if not FileAccess.file_exists(path): return false
	var model=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not model is Dictionary or str(model.get("schema"))!="mission1": return false
	return load_layers(model.get("layers"))

func load_layers(stack) -> bool:
	if not stack is Array or stack.size()!=3: return false
	var params:=[]
	for i in 3:
		if not stack[i] is Dictionary: return false
		for key in ["w","b"]:
			var row=stack[i].get(key)
			if not row is Array or row.size()!=WIDTHS[i+1]*(WIDTHS[i] if key=="w" else 1): return false
			for n in row:
				if not (n is float or n is int) or not is_finite(n) or absf(n)>100: return false
			params.append(PackedFloat32Array(row))
	layers=params
	h.resize(16)
	z.resize(12)
	return true

func pick(brain,b,g,features:Array) -> int:
	brain.calls[1]+=1
	return choose(brain,b.time,g.team,g.id,features)

func choose(brain,tick:int,team:int,id:int,features:Array) -> int:
	var scores:=PackedFloat32Array()
	var best:=0
	for x in features:
		output=brain.evaluate(x,layers,h,z,output)
		scores.append(output[0])
		if output[0]>scores[best]: best=scores.size()-1
	calls[team]+=1
	if not training: return best
	var top:=scores[best]
	var total:=0.
	for score in scores: total+=exp(score-top)
	var r:=rng.randf()*total
	for i in scores.size():
		r-=exp(scores[i]-top)
		if r<=0:
			best=i
			break
	samples.append([tick,id,team,features,best,scores[best]-top-log(total)])
	return best

func exposure(b,team:int,start:Vector2,end:Vector2) -> float:
	var total:=0.
	for i in range(1,9):
		var p:=start.lerp(end,i/9.)
		var tile:int=b.map.tiles[b.map.index(p)]
		if tile==5: total+=1.
		elif tile==4: total+=.8
		elif tile in [2,3]: total+=.42
		if b.front.zones[b.front.cell(p)]==2-team: total+=.65
	return total/8.

# One pass per side, scoped to Battle.strategy. Four qualifying contacts
# saturate a point. Never persist this observation between planning rounds.
static func point_pressure(b,s:int,pressure:PackedFloat32Array):
	var now:int=b.time
	var points:PackedVector2Array=b.points
	pressure.resize(points.size())
	pressure.fill(0.)
	for u in b.living:
		if u.team==s or u.seen<now or u.hp<=0. or u.model.k>=4: continue
		var p:Vector2=u.pos
		for i in points.size():
			if pressure[i]<1. and points[i].distance_squared_to(p)<105*105: pressure[i]+=.25

func command(brain,b,g,reserved:Dictionary,pressure:PackedFloat32Array):
	if g.retreat or b.points.is_empty(): return
	var s:int=g.team
	var active:bool=g.objective>=0 and g.plan_order==g.order_id and g.mode!=b.HOLD
	var secured:bool=active and b.owner[g.objective]==s
	var deploy:bool=active and g.mode==b.COLUMN and (secured or g.center.distance_to(b.points[g.objective])<55.)
	if active and b.time<g.plan_due and not deploy:
		reserved[g.objective]=true
		return
	var actions:=[]
	var features:=[]
	var mobile:=0.
	var engaged:=0.
	var combat:=0
	for u in g.units:
		if u.model.k>=4 or u.state!=0: continue
		combat+=1
		if u.model.k>0: mobile+=1
		if u.engaged_until>=b.time: engaged+=1
	# Finish an uncontested capture before choosing a new AI objective.
	# Do not tie a second group to a point already covered by an ally.
	var finish:=-1
	if not g.cut and combat>0 and not deploy:
		for i in b.points.size():
			if not b.point_masks[i]: continue
			if b.owner[i]==s or reserved.has(i) or b.presence[i]&(2-s): continue
			if g.center.distance_to(b.points[i])>b.ranges.point and (not active or i!=g.objective): continue
			for u in g.units:
				if u.state==0 and u.model.k<4 and u.hp>0 and u.pos.distance_to(b.points[i])<=b.ranges.point:
					finish=i
					break
			if finish>=0: break
	if pressure.is_empty(): point_pressure(b,s,pressure)
	for i in b.points.size():
		if not b.point_masks[i]: continue
		if (deploy and i!=g.objective) or (finish>=0 and i!=finish): continue
		var p:Vector2=b.points[i]
		var d:float=g.center.distance_to(p)
		var risk:=exposure(b,s,g.center,p)
		var owned:bool=b.owner[i]==s
		var rival:bool=b.owner[i]==1-s
		var contested:=pressure[i]
		var same:bool=active and g.objective==i
		var paying:bool=b.scoring_point(s,i)
		var priority:bool=b.scoring_point(1-s,i)
		var lateral:Vector2=g.center.direction_to(p).orthogonal()*clampf(d*.27,24,100)
		for style in 4:
			var flank:=style>=2
			var waypoint:=p
			var detour:=0.
			var gain:=0.
			if flank:
				# No free-floating flank. A column must bypass pressure or
				# difficult terrain to take a live scoring/denial objective.
				if owned or d<82 or deploy or finish>=0 or g.isolation>=.5 or not (paying or rival and priority): continue
				var side:=1 if style==2 else -1
				waypoint=b.map.dry((g.center.lerp(p,.54)+lateral*side).clampf(2,b.map.extent-2))
				if (waypoint-g.center).dot(lateral.normalized())*side<14: continue
				var via:=.5*(exposure(b,s,g.center,waypoint)+exposure(b,s,waypoint,p))
				gain=risk-via
				detour=(g.center.distance_to(waypoint)+waypoint.distance_to(p)-d)/d
				if detour>.35 or (gain<.095 and not (rival and contested>0 and gain>=0)): continue
				if same and g.mode==b.COLUMN and g.plan_type!=style: continue
			var obs:=PackedFloat32Array([minf(1,d/b.map.extent),float(owned),float(rival),float(paying),float(priority),
				float(reserved.has(i)),float(same),contested,float(d<=b.ranges.point)+maxf(0.,b.occupation[i]*(1-2*s)/float(b.CAPTURE_SECONDS)),minf(1.,risk),g.org,g.isolation,
				mobile/maxi(1,combat),engaged/maxi(1,combat),minf(1.,combat/12.),float(style==1),
				float(flank),gain,detour,float(same and style==g.plan_type)])
			features.append(obs)
			actions.append([i,style,waypoint])
	var chosen:Array=actions[pick(brain,b,g,features)]
	var goal:int=chosen[0]
	var style:int=chosen[1]
	reserved[goal]=true
	g.plan_due=b.time+60
	if active and goal==g.objective and style==g.plan_type: return
	g.objective=goal
	g.plan_type=style
	var target:Vector2=b.points[goal]
	var line:=PackedVector2Array()
	if style>=2:
		line.append(chosen[2])
		line.append(target)
	else:
		var dir:Vector2=g.center.direction_to(target)
		if dir==Vector2.ZERO: dir=Vector2.RIGHT.rotated(PI*s)
		var normal:=dir.orthogonal()
		if g.units.size()>1 and normal.dot(g.units[-1].pos-g.units[0].pos)<0: normal=-normal
		var span:=clampf(g.size*7.,30.,80.) if style==0 else clampf(g.size*10.,54.,140.)
		line.append(b.map.dry((target-normal*span).clampf(2,b.map.extent-2)))
		line.append(b.map.dry((target+normal*span).clampf(2,b.map.extent-2)))
	b.issue(g,b.COLUMN if style>=2 else b.ADVANCE,line)
	g.plan_order=g.order_id
