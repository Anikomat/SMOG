extends RefCounted
## Separate combat withdrawal from service rotations and player move orders.
## Only an explicit withdrawal starts a bound. Timers are in 5 Hz steps.
const Group=preload("res://sim/battlegroup.gd")
const Rotation=preload("res://sim/rotation.gd")
const Waves=preload("res://sim/reinforcements.gd")
const MAX_TIME:=150
const ARRIVAL_RADIUS:=48.

static func choose_guard(b,g:Group,swap:bool):
	var candidates:=[]
	var strength:=0
	var axis:=g.fallback_from.direction_to(g.line[-1])
	for u in g.units:
		if u.hp<=0 or u.state!=Rotation.FRONT or u.staging or u.embarked() or u.aerial or u.defence or u.role>=4: continue
		strength+=1
		if g.covering(u) or (u.ammo<u.model.min_cost and u.at_rounds<=0) or u.model.directRange<=0. or u.hp<.38*u.model.hp: continue
		var distance:float=(u.pos-g.fallback_from).dot(axis)
		if swap and distance<12.: continue
		var value:float=u.people.effective(u)+.35*float(u.role==2)+.45*b.map.cover_at(b.map.index(u.pos))
		value+=clampf(distance/110.,-.4,.5)*(1. if swap else -.4)
		candidates.append([value,u])
	if strength<2 or candidates.is_empty(): return
	candidates.sort_custom(func(a,c): return a[0]>c[0] if a[0]!=c[0] else a[1].id<c[1].id)
	for i in mini(candidates.size(),ceili(float(strength)/3.)):
		var u=candidates[i][1]
		g.guards[u.id]=true
		u.goals.clear()
		u.route.clear()
		u.leg=0
		u.hold_fire=false

static func start(b,g:Group):
	g.fallback_at=b.time
	g.fallback_from=g.center
	g.relieved=false
	g.guards.clear()
	Waves.release(b,g)
	choose_guard(b,g,false)

static func finish(g:Group):
	g.guards.clear()
	g.fallback_at=-1

static func update(b,g:Group):
	if not g.retreat: return
	var age:int=b.time-g.fallback_at
	if age>=MAX_TIME or (age>=10 and g.center.distance_to(g.line[-1])<=ARRIVAL_RADIUS):
		b.resume(g)
		return
	if not g.relieved and age>=45 and age%5==0:
		var old:=g.guards.duplicate()
		choose_guard(b,g,true)
		if g.guards.size()>old.size():
			g.relieved=true
			for i in g.units.size():
				var u=g.units[i]
				if old.has(u.id):
					g.guards.erase(u.id)
					b.assign(g,u,i)
