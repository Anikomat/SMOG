extends RefCounted
## Local approach to a firing point, not a replacement for map navigation.
## All distances are horizontal simulation units. A direct approach always
## competes with a short dogleg and a route along either edge of the lane.
const Squad=preload("res://sim/squad.gd")
const Group=preload("res://sim/battlegroup.gd")
const Geometry=preload("res://sim/fire_geometry.gd")
const WIDTHS:=[10.,22.,36.,52.]

static func reachable(b,u:Squad,a:Vector2,p:Vector2) -> bool:
	return p==p.clampf(1.,b.map.extent-1.) and b.map.passable(a,p,u.swim,u.clearance)

static func ray(b,u:Squad,v:Squad,w:Dictionary,p:Vector2) -> bool:
	if w.is_empty(): return false
	var d:=p.distance_to(v.pos)
	if d<w.min or d>w.range: return false
	var rise:float=b.map.altitude(v.pos)+Geometry.height(v)-b.map.altitude(p)-Geometry.height(u)
	return Geometry.within_arc(u,w,d,rise) and Geometry.visible(b,p,u,v)

# Measure protection along the approach. A wooded endpoint facing a solid
# wall is useful for transit, but cannot count as an open firing position.
static func protection(b,u:Squad,threat:Squad,p:Vector2) -> float:
	var k:int=b.map.index(p)
	var cover:float=b.map.cover_at(k)
	if b.map.tiles[k]==2 and b.map.obscurity[k]>=3: cover*=.25
	if not Geometry.visible(b,p,u,threat): return 1.
	return cover*.69

static func crowd(g:Group,u:Squad,p:Vector2) -> float:
	var penalty:=0.
	for ally:Squad in g.units:
		if ally==u or not ally.engagement or ally.engagement.marks.is_empty(): continue
		penalty+=maxf(0.,1.-ally.engagement.marks[-1].distance_to(p)/13.)
	return penalty

# Near the range boundary a shallow sidestep can reveal an opening
# much earlier than walking an entire leg. Preserve the approach side
# of the assigned mark and require a passable return to the corridor.
static func opening(b,g:Group,u:Squad,v:Squad,threat:Squad,task:Squad.Engagement,w:Dictionary,axis:Vector2,span:float) -> bool:
	if w.is_empty() or g.tempo==Group.Tempo.PRESSURE: return false
	var start:=u.pos
	var goal:=u.goals[u.leg]
	var distance:=start.distance_to(v.pos)
	if distance>w.range+38. or distance<w.min: return false
	var side:=axis.orthogonal()
	if u.slot%2: side=-side
	var best:=INF
	var chosen:=Vector2.INF
	var covered:=false
	for along in [7.,17.,32.,48.]:
		if along>span or along>best+11.: break
		var center:Vector2=start+axis*along
		var direct:bool=reachable(b,u,start,center)
		if direct and ray(b,u,v,w,center): break
		for offset in [6.,-6.,13.,-13.,21.,-21.,30.,-30.]:
			if absf(offset)>along*1.1: continue
			var p:Vector2=center+side*offset
			var length:=start.distance_to(p)
			if length-11.>=best or p.distance_to(goal)>start.distance_to(goal)-2.: continue
			if not reachable(b,u,start,p) or not ray(b,u,v,w,p): continue
			if not (direct and reachable(b,u,p,center)) and not reachable(b,u,p,goal): continue
			var cover:=protection(b,u,threat,p)
			var score:=length+absf(offset)*.35+6.*crowd(g,u,p)-11.*cover
			if score>=best: continue
			best=score
			covered=cover>=.20
			chosen=p
	if not chosen.is_finite(): return false
	task.marks=PackedVector2Array([chosen])
	task.covered=covered
	task.until=b.time+ceili(start.distance_to(chosen)*1.8/maxf(.01,u.model.speed*b.DT))
	u.route.clear()
	u.waypoint=0
	u.retry=0
	u.route_attempt=0
	return true

# Evaluate entire passable legs. A large improvement in concealment may
# justify extra travel, but not a loop, an unbounded chase or crossing a
# player's next mark. A detour never consumes a waypoint of the order.
static func choose(b,g:Group,u:Squad,v:Squad,threat:Squad,task:Squad.Engagement):
	var start:=u.pos
	var goal:=u.goals[u.leg]
	var available:=start.distance_to(goal)
	if available<13.: return
	var w:Dictionary=u.model.weapons[task.slot] if task.slot>=0 else {}
	var effective:float=.82*w.range if not w.is_empty() else 0.
	var gap:=start.distance_to(v.pos)-effective
	var axis:=start.direction_to(goal)
	var side:=axis.orthogonal()
	var span:=minf(available-4.,clampf(gap,18.,96.))
	# Do not skip a ford, an assigned entry or a mandatory bend.
	if u.waypoint<u.route.size():
		var next:=u.route[u.waypoint]
		if next.distance_squared_to(goal)>4. and not b.map.passable(start,goal,u.swim,u.clearance):
			span=minf(span,start.distance_to(next))
			axis=start.direction_to(next)
			side=axis.orthogonal()
	if span<9.: return
	if opening(b,g,u,v,threat,task,w,axis,minf(available-4.,span)): return
	var base:=start+axis*span
	var urgency:float=[1.22,1.,.62][g.tempo]
	var flank:=signf((v.pos-start).dot(side))
	if flank==0.: flank=1. if u.slot%2 else -1.
	var best:=-INF
	var best_cover:=0.
	var best_path:=PackedVector2Array()
	var direct:=false
	var known:=false
	var near_goal:=minf(available,span*.8)
	# Score the straight line first. Alternate sides without favouring map
	# north. The inner bend lets a squad follow a strip and emerge at its edge.
	for offset in 1+WIDTHS.size()*2:
		var width:float=0. if offset==0 else WIDTHS[(offset-1)/2]
		if width>minf(span*.84,near_goal)*urgency: continue
		var shift:=side*width*flank*(1. if offset%2 else -1.)
		var mid:=start+axis*span*.36+shift
		if not reachable(b,u,start,mid): continue
		var a:=protection(b,u,threat,mid)
		for end_shift in ([0.] if offset==0 else [1.,.25]):
			var p:Vector2=base+shift*end_shift
			if not reachable(b,u,mid,p): continue
			if p.distance_to(goal)>available-span*.48: continue
			var distance:=start.distance_to(mid)+mid.distance_to(p)
			if distance>span*(1.+.40*urgency)+3.: continue
			if p.distance_to(v.pos)>start.distance_to(v.pos)+2.: continue
			# Never walk around a barrier into a dead end. Require a clear
			# link to the original corridor for any sideways deviation.
			if offset and not reachable(b,u,p,base) and not reachable(b,u,p,goal): continue
			var lane:=ray(b,u,v,w,p)
			var shelter:=.32*a+.38*protection(b,u,threat,mid.lerp(p,.54))+.30*protection(b,u,threat,p)
			var cost:float=(distance-span)/span
			var reach:=clampf((start.distance_to(v.pos)-p.distance_to(v.pos))/span,-.5,1.)
			var score:=shelter*urgency-.90*cost+.32*reach+.75*float(lane)
			if offset:
				score-=.075+.15*crowd(g,u,p)
				# Never lose an already usable firing lane for a prettier tile.
				if direct and not lane: continue
				if shelter<.13 and (not lane or direct): continue
			else:
				direct=lane
				known=true
			if score<=best: continue
			best=score
			best_cover=shelter
			best_path=PackedVector2Array([mid,p]) if offset else PackedVector2Array()
	if not known and best_path.is_empty(): return
	task.covered=best_cover>=.20
	task.marks=best_path
	if not best_path.is_empty():
		u.route.clear()
		u.waypoint=0
		u.retry=0
		u.route_attempt=0
		# Re-evaluate if contact moves or the path is no longer passable.
		# Time includes the detour and ordinary woodland walking speed.
		task.until=b.time+ceili(span*1.85/maxf(.01,u.model.speed*b.DT))
