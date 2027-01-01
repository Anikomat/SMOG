extends RefCounted
## A short-lived contact picture, built only at an AI decision and never
## published to the other side. A passenger is not a second target.
const PATH:="res://assets/support_policy.json"
const DEFAULT:=[2.,.9]
static var policy:=load_policy()
var weights:Array=policy

static func validated(cfg:Variant) -> Array:
	if not cfg is Dictionary or cfg.get("schema")!="support-1": return DEFAULT
	var values=cfg.get("weights")
	if not values is Array or values.size()!=2: return DEFAULT
	for x in values:
		if not (x is int or x is float) or not is_finite(x): return DEFAULT
	if values[0]<1.2 or values[0]>3.5 or values[1]<.4 or values[1]>.99: return DEFAULT
	return values

static func load_policy(path:=PATH) -> Array:
	if not FileAccess.file_exists(path): return DEFAULT
	var json:=JSON.new()
	if json.parse(FileAccess.get_file_as_string(path))!=OK: return DEFAULT
	return validated(json.data)

var contacts:=PackedVector2Array()
var allies:=PackedVector2Array()
const Sectors=preload("res://sim/sectors.gd")
var sectors:Sectors
var sector_indices:=PackedInt32Array()
var eligible:=PackedVector2Array()
var hostile:=PackedVector2Array()
var friendly:=PackedVector2Array()
var friendly_indices:=PackedInt32Array()
var extent:float
var hazards:=PackedVector3Array()

func _init(b,team:int):
	extent=b.map.extent
	sectors=b.sectors
	for u in b.living:
		if u.hp<=0. or u.aerial or u.embarked(): continue
		if u.team==team: allies.append(u.pos)
		elif u.seen>=b.time and not u.staging: contacts.append(u.pos)
	for i in b.points.size():
		if not b.point_masks[i]: continue
		if b.owner[i]==team:
			friendly.append(b.points[i])
			friendly_indices.append(i)
		else:
			eligible.append(b.points[i])
			sector_indices.append(i)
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
# The first criterion for a nuclear hit is a hit inside an enemy sector.
# Within a class choose coverage, then a tight, stable centre.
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
		var in_sector:=false
		for j in eligible.size():
			if sectors.contains(sector_indices[j],p-eligible[j]):
				in_sector=true
				flag=hostile.has(eligible[j])
				break
		if not in_sector: return -INF
		for j in friendly.size():
			if sectors.contains(friendly_indices[j],p-friendly[j]): return -INF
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
	return (contacts.size()+1. if flag else 0.)+count-risk*weights[0]-weights[1]*cost/(count*r2)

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
		for j in eligible.size():
			var a:=eligible[j]
			candidates.append(a)
			var vertices:=sectors.outlines[sector_indices[j]]
			for k in vertices.size():
				candidates.append(a+vertices[k])
				candidates.append(a+vertices[k].lerp(vertices[k-1],.5))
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
