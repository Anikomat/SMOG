extends RefCounted
# Each life ends exactly once, when that member's health crosses zero.
# Immutable records can outlive the squad, its seat and the current frame.
# The renderer owns joint simulation. No battle RNG, orders or targets here.
const Crater=preload("res://sim/crater.gd")
const LIMIT:=2048
var serial:=0
var active:={}
var generation:=0
var _snapshot:={"serial":0,"generation":0,"rows":[]}

func erase_area(center:Vector2,radius:float):
	for id in active.keys():
		if center.distance_squared_to(active[id].p)<=radius*radius: active.erase(id)
	# Serial numbers are never recycled or renumbered. A new generation
	# invalidates display bins even if no one died this tick.
	generation+=1

func record(b,u,j:int,impact:Vector2,blast:bool):
	if u.garrison>=0 or u.embarked(): return
	var team:int=u.team
	var people=u.people
	var p:Vector2=people.pos[j]
	if not p.is_finite() or p.x<0. or p.y<0. or p.x>=b.map.extent or p.y>=b.map.extent: return
	if b.map.tiles[b.map.index(p)]==5: return
	if not b.map.craters.is_empty() and Crater.swept(p,b.map.craters,b.time): return
	var slot:int=people.active[j]
	var kind:String=u.model.weapons[slot].kind
	var kit:=1 if kind=="mg" else (3 if u.model.id==7 else 2) if kind in ["rocket","missile"] else (4 if slot>0 else 0)
	serial+=1
	if serial>LIMIT: active.erase(serial-LIMIT)
	var seed:int=(u.id*2654435761+j*96557+b.time*524287)&0xffff
	var source:Vector2=p.direction_to(impact) if impact.is_finite() else Vector2.ZERO
	var direction:Vector2=-source if not source.is_zero_approx() else Vector2.from_angle(people.facing[j]+PI)
	active[serial]={"id":serial,"p":p,"tick":b.time,"team":team,"witnessed":team==0 or u.seen>=b.time-1,"kit":kit,"seed":seed,
		"yaw":people.facing[j],"travel":p-people.prev[j],"direction":direction,"blast":blast,
		"pose_key":u.id*8+j+1,"stride":people.walked[j]+(u.id+j)*.73,
		"planted":people.planted(j,b.time),"last_shot":people.last_shot[j],"alert":u.contact_until>=b.time}

func snapshot() -> Dictionary:
	if _snapshot.serial!=serial or _snapshot.generation!=generation:
		_snapshot={"serial":serial,"generation":generation,"rows":active.values()}
	return _snapshot
