extends RefCounted
## A short-lived contact picture, built only at an AI decision and never
## published to the other side. A passenger is not a second target.
var contacts:=PackedVector2Array()
var allies:=PackedVector2Array()
var aim_radius:float
var eligible:=PackedVector2Array()
var hostile:=PackedVector2Array()
var friendly:=PackedVector2Array()
var extent:float
var hazards:=PackedVector3Array()

func _init(b,team:int):
	extent=b.map.extent
	aim_radius=b.ranges.point
	for u in b.living:
		if u.hp<=0. or u.aerial or u.embarked(): continue
		if u.team==team: allies.append(u.pos)
		elif u.seen>=b.time and not u.staging: contacts.append(u.pos)
	for i in b.points.size():
		if not b.point_masks[i]: continue
		if b.owner[i]==team: friendly.append(b.points[i])
		else:
			eligible.append(b.points[i])
			if b.owner[i]==1-team: hostile.append(b.points[i])

func avoid(skill,radius:float,tick:int):
	if skill.due>=0 and (skill.impact<0 or skill.get("end")!=null and tick<skill.end):
		hazards.append(Vector3(skill.target.x,skill.target.y,radius))

func threatened(b,team:int,ai:=false) -> bool:
	if contacts.size()<5: return false
	for g in b.groups:
		if g.allied_ai!=ai or g.team!=team or not g.alive or g.units.is_empty(): continue
		if not (g.staged or not g.arrivals.is_empty() or (g.replenish and not g.vacancies.is_empty())): continue
		if g.last_loss>=0 and b.time-g.last_loss<=30: return true
		var count:=0
		for p in contacts:
			if p.distance_squared_to(g.center)<220.*220.:
				count+=1
				if count>=5: return true
	return false

# Score actual occupants, not the strength or secrecy of the owning group.
# The first criterion for a nuclear hit is a capturable enemy flag in the
# core. Within a class choose coverage, then a tight, stable centre.
func rate(p:Vector2,r:float,minimum:int,core:float,buckets:Dictionary={}) -> float:
	if p.x<0 or p.y<0 or p.x>=extent or p.y>=extent: return -INF
	# The nearest grid centre is at most r away on either axis. Its
	# 2r half-width bucket therefore contains everyone in the disk.
	# Keep insertion order so the same points get the same score.
	var nearby=contacts
	if not buckets.is_empty():
		nearby=buckets.get(Vector2i((p/(2.*r)).round()))
		if nearby==null or nearby.size()<minimum: return -INF
	for zone in hazards:
		if p.distance_squared_to(Vector2(zone.x,zone.y))<pow(.7*(r+zone.z),2): return -INF
	var flag:=false
	if core>0.:
		var in_circle:=false
		for a in eligible:
			if p.distance_squared_to(a)<=aim_radius*aim_radius:
				in_circle=true
				break
		if not in_circle: return -INF
		for a in friendly:
			if p.distance_squared_to(a)<=core*core: return -INF
		for a in hostile:
			if p.distance_squared_to(a)<=core*core:
				flag=true
				break
	var count:=0
	var cost:=0.
	var r2:=r*r
	for q:Vector2 in nearby:
		var d:=q.distance_squared_to(p)
		if d>=r2: continue
		count+=1
		cost+=d
	if count<minimum: return -INF
	var risk:=0
	for q in allies:
		var d:=q.distance_squared_to(p)
		if d>=r2: continue
		if core>0. and d<=core*core: return -INF
		risk+=1
		if risk*5>count: return -INF
	return (contacts.size()+1. if flag else 0.)+count-risk*2.-.9*cost/(count*r2)

func choose(r:float,minimum:int,core:=0.) -> Vector2:
	if contacts.size()<minimum: return Vector2.INF
	# One centroid per occupied half-radius cell, plus the intervening
	# grid corners. Four tank columns can share a single optimal aim point
	# even if there is no contact standing at that point.
	var cells:={}
	var corners:={}
	var windows:={}
	var buckets:={}
	var indexed:=contacts.size()>=80
	var step:=r*.5
	for p in contacts:
		var key:=Vector2i((p/step).floor())
		var entry:=Vector3(p.x,p.y,1.)
		cells[key]=cells.get(key,Vector3.ZERO)+entry
		# A loose ring can leave the optimal centre several empty cells
		# from every candidate. Each contact votes in four overlapping
		# windows on a diameter grid. At least one window contains the
		# whole ring even where it straddles a grid line.
		var broad:=Vector2i((p/(2.*r)).floor())
		for offset in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
			corners[key+offset]=true
			var window:Vector2i=broad+offset
			windows[window]=windows.get(window,Vector3.ZERO)+entry
			if indexed:
				if not buckets.has(window): buckets[window]=[]
				buckets[window].append(p)
	var candidates:=PackedVector2Array()
	if core>0.:
		# A cluster outside the flag may still fit inside a legal blast.
		# Include rim samples even if every enemy centroid is out of bounds.
		for a in eligible:
			candidates.append(a)
			for i in 12: candidates.append(a+Vector2.from_angle(TAU*i/12.)*(aim_radius-.02))
	for cell:Vector3 in cells.values(): candidates.append(Vector2(cell.x,cell.y)/cell.z)
	for key:Vector2i in corners: candidates.append(Vector2(key)*step)
	var best:=Vector2.INF
	var score:=-INF
	for p in candidates:
		var value:=rate(p,r,minimum,core,buckets)
		if value>score:
			score=value
			best=p
	# Add the interior seed only when it buys actual coverage. A change
	# in a window's distant contacts should not move an otherwise equal
	# aim point. The fractional score is reserved for centring.
	for sum:Vector3 in windows.values():
		if sum.z<minimum: continue
		var p:=Vector2(sum.x,sum.y)/sum.z
		var value:=rate(p,r,minimum,core,buckets)
		if value>score and ceilf(value)>ceilf(score):
			score=value
			best=p
	if not best.is_finite(): return best
	# Refine without wandering back and forth between similar columns.
	for i in 3:
		var center:=best
		var sum:=Vector2.ZERO
		var count:=0
		for p in contacts:
			if p.distance_squared_to(center)<r*r:
				sum+=p
				count+=1
		for j in 9:
			var q:=sum/count if j==8 else center+Vector2.RIGHT.rotated(j*TAU/8)*step
			var value:=rate(q,r,minimum,core,buckets)
			if value>score:
				score=value
				best=q
		step*=.5
	return best
