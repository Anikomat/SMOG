extends RefCounted
## Compare legal alternatives only. Context arrives from the existing
## commander, dispatch network and squad. Training overrides select() in
## an external script. Production has no rollout, RNG or exploration.
const PATH:="res://assets/infantry_field.json"
const WIDTHS:={"gate":18,"mission":20,"window":14}
const LIMIT:=2.
static var defaults:=load_policy()
var weights:Dictionary=defaults
var observing:=false
var report_tick:=[-1,-1]
var reports:=[[],[]]

static func validate(data:Variant) -> Dictionary:
	if not data is Dictionary or data.get("schema")!="infantry-field-1": return {}
	var result:={}
	for head in WIDTHS:
		var w=data.get(head)
		if not w is Array or w.size()!=WIDTHS[head]: return {}
		for n in w:
			if not (n is float or n is int) or not is_finite(n) or absf(n)>10.: return {}
		result[head]=PackedFloat32Array(w)
	return result

static func load_policy() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {}
	var json:=JSON.new()
	if json.parse(FileAccess.get_file_as_string(PATH))!=OK: return {}
	return validate(json.data)

func enabled() -> bool:
	return observing or not weights.is_empty()

# The first option is the existing decision. Bound the change in its
# margin against each alternative, including on unfamiliar player maps.
func select(_b,head:String,_group:int,_team:int,_ids:Array,rows:Array,prior:PackedFloat32Array) -> int:
	if weights.is_empty(): return 0
	var w:PackedFloat32Array=weights[head]
	var best:=0
	var score:=prior[0]
	var original:PackedFloat32Array=rows[0]
	for j in range(1,rows.size()):
		var x:PackedFloat32Array=rows[j]
		var delta:=0.
		for k in w.size(): delta+=(x[k]-original[k])*w[k]
		var value:=prior[j]+clampf(delta,-LIMIT,LIMIT)
		if value>score:
			score=value
			best=j
	return best

# Current reports only. The plan may use a seen unit's position and type,
# never an enemy formation centre or an intended route.
func contacts(b,s:int) -> Array:
	if report_tick[s]!=b.time:
		report_tick[s]=b.time
		reports[s]=[]
		for u in b.living:
			if u.team==s or u.seen<b.time or u.hp<=0. or u.aerial or u.embarked(): continue
			reports[s].append(u.pos)
	return reports[s]

static func proximity(known:Array,p:Vector2,reach:float) -> float:
	var gap:=reach*reach
	for q:Vector2 in known: gap=minf(gap,p.distance_squared_to(q))
	return 1.-sqrt(gap)/reach

# Do not convert a wait into a purchase or choose a different existing
# formation to enlarge. Only compare the entrances of a new formation.
func gate(b,s:int,empty,selected:int,options:Array,lanes:Array,terrain:Array,features:Array,scores:PackedFloat32Array) -> int:
	if not enabled() or options[selected][1]!=null or scores.size()!=features.size(): return selected
	var order:=[selected]
	for j in options.size():
		if j==selected or options[j][1]!=null or scores[j]+LIMIT<=scores[selected]: continue
		order.append(j)
	if order.size()<2: return selected
	var ids:=[]
	var rows:=[]
	var prior:=PackedFloat32Array()
	var known:=contacts(b,s)
	for j in order:
		var lane:int=options[j][0]
		var p:Vector2=lanes[lane]
		var x:PackedFloat32Array=terrain[lane].duplicate()
		var f:PackedFloat32Array=features[j]
		var gap:=1.
		var contest:=1.
		var urgent:=1.
		var reach:=1.
		for k in b.points.size():
			if not b.point_masks[k]: continue
			var d:float=p.distance_to(b.points[k])
			gap=minf(gap,d/b.map.extent)
			if b.owner[k]==1-s or b.presence[k]==3: contest=minf(contest,d/b.map.extent)
			if b.owner[k]!=s:
				reach=minf(reach,d/2300.)
				urgent=minf(urgent,d/b.map.extent+absf(p.y-b.points[k].y)/b.map.extent)
		var threat:Dictionary=b.reinforcements.danger[s].get(p,{})
		var danger:=maxf(0.,float(threat.get("until",0)-b.time)/b.Reinforcements.ENTRY_ALERT)
		x.append_array(PackedFloat32Array([f[8],f[9],f[10],f[11],f[12],f[17],gap,contest,urgent,reach,
			proximity(known,p,980.),danger]))
		rows.append(x)
		ids.append(lane)
		prior.append(scores[j])
	var group:int=empty.id if empty else b.groups.size()
	return order[select(b,"gate",group,s,ids,rows,prior)]

# Keep the original network's best line or flank for each destination.
# Evaluate the shortest approach, visible pressure, contested flags and
# available terrain together. A warning or an urgent vacancy bypasses this.
func mission(b,g,board,selected:int,options:Array,features:Array,scores:PackedFloat32Array) -> int:
	if not enabled() or scores.size()!=options.size(): return selected
	var current:int=options[selected][0]
	var other:={}
	for j in options.size():
		var i:int=options[j][0]
		if i==current or scores[j]+LIMIT<=scores[selected]: continue
		if not other.has(i) or scores[j]>scores[other[i]]: other[i]=j
	if other.is_empty(): return selected
	var order:=[selected]
	order.append_array(other.values())
	var ids:=[]
	var rows:=[]
	var prior:=PackedFloat32Array()
	var known:=contacts(b,g.team)
	var start:Vector2=board.origin(g)
	var active:bool=g.plan_order==g.order_id and g.objective>=0 and g.mode!=b.HOLD
	var bearing:Vector2=start.direction_to(b.points[g.objective]) if active else Vector2.ZERO
	for j in order:
		var i:int=options[j][0]
		var p:Vector2=b.points[i]
		var d:=start.distance_to(p)
		var axis:=start.direction_to(p)
		var f:PackedFloat32Array=features[j]
		var nearby:=proximity(known,p,380.)
		var en_route:=0.
		for q:Vector2 in known:
			var close:=Geometry2D.get_closest_point_to_segment(q,start,p)
			en_route=maxf(en_route,1.-q.distance_to(close)/260.)
		var road:=0.
		var shelter:=0.
		for t in range(1,9):
			var mark:=start.lerp(p,t*.125)
			if b.map.tiles[b.map.index(mark)]==1: road+=.125
			if b.map.sheltered(mark): shelter+=.125
		var windows:=0.
		for h:int in b.map.structures.nearby(p,175.):
			var room:Vector2=b.environment.props.pos[h]
			if room.distance_squared_to(p)>175.*175. or not b.quarters.suitable(b,h): continue
			if not b.map.clear(room,p,true,h,-1,3.25,1.48): continue
			windows+=.25
			if windows>=1.: break
		rows.append(PackedFloat32Array([f[0],f[1],f[2],f[3],f[4],f[5],f[6],f[7],f[9],
			minf(1.,d/2300.),minf(1.,d/490.),axis.dot(bearing),board.shelling[i],nearby,en_route,
			road,shelter,windows,float(b.presence[i]==3),nearby*windows]))
		ids.append(i)
		prior.append(scores[j])
	return order[select(b,"mission",g.id,g.team,ids,rows,prior)]

# Pass versus using this specific window. The paired policy supplies the
# prior. A better estimate may change that choice, never the firing checks.
func window(b,g,u,x:PackedFloat32Array,score:float) -> bool:
	var accept:=score>=0.
	if not enabled() or absf(score)>=LIMIT: return accept
	var skip:=PackedFloat32Array()
	skip.resize(x.size())
	var rows:=[x,skip] if accept else [skip,x]
	var ids:=[u.id,-1] if accept else [-1,u.id]
	var prior:=PackedFloat32Array([absf(score),0.])
	return ids[select(b,"window",g.id,g.team,ids,rows,prior)]>=0
