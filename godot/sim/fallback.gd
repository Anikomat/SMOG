extends RefCounted
## Separate combat withdrawal from service rotations and player move orders.
## Timers are in 5 Hz steps. A broken group can still defend its own gate.
const Group=preload("res://sim/battlegroup.gd")
const Rotation=preload("res://sim/rotation.gd")
const Waves=preload("res://sim/reinforcements.gd")
const BREAK_AT:=[.18,.13,.065]
const DELAY:=[6,12,19]
const GATE_DEPTH:=120.
const MAX_TIME:=150

static func near_home(g:Group) -> bool:
	# Adjacent deployment lanes share a back edge. Withdrawing sideways
	# along that edge offers no protection even if the gate is far away.
	return absf(g.center.x-g.entry.x)<GATE_DEPTH

static func anchor(b,g:Group) -> Vector2:
	var axis:=g.center.direction_to(g.entry)
	var depth:=minf(112.,g.center.distance_to(g.entry)-46.)
	var best:=-INF
	var result:=Vector2.INF
	for along:float in [1.,.69]:
		for side:float in [0.,-.40,.40]:
			var point:=g.center+(axis*along+axis.orthogonal()*side)*depth
			point=point.clampf(3.,b.map.extent-3.)
			if b.map.tiles[b.map.index(point)]==5: continue
			var cell:int=b.front.cell(point)
			if not b.front.linked[g.team][cell] or b.front.zones[cell]==2-g.team: continue
			var value:float=.4*along-.5*absf(side)+b.map.cover_at(b.map.index(point))
			var blocked:=false
			for contact in b.living:
				if contact.hp<=0 or contact.aerial or contact.embarked(): continue
				if contact.team==g.team:
					if contact.group!=g.id and contact.state==0 and contact.role<4 and contact.pos.distance_squared_to(point)<4900.:
						value+=.24
				elif contact.seen>=b.time and contact.model.directRange>0.:
					var dist:=point.distance_to(contact.pos)
					if dist<70. or dist+24.<g.center.distance_to(contact.pos):
						blocked=true
						break
					value+=.001*clampf(dist-g.center.distance_to(contact.pos),-24.,120.)
			if not blocked and value>best:
				best=value
				result=point
	return result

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
	g.low_since=-1
	g.rally=false
	g.fallback_at=b.time
	g.fallback_from=g.center
	g.relieved=false
	g.guards.clear()
	Waves.release(b,g)
	choose_guard(b,g,false)

static func finish(b,g:Group):
	g.guards.clear()
	g.fallback_at=-1
	g.low_since=-1
	g.rally=g.org<.50 and g.pending.is_empty()
	g.rearm_at=b.time+150

static func update(b,g:Group):
	var now:int=b.time
	var resilience:=.22 if g.cut else clampf(1.-(g.lost-g.restored)/maxi(1,g.size),.3,1.)
	var sheltered:=g.rally or g.retreat
	var recovery:=.0006
	if sheltered: recovery=.0042 if now-g.last_loss>=15 else .0018
	elif g.rearm_at>=0 and g.org<.52: recovery=.0024
	g.org=minf(1.,g.org+recovery*resilience)
	# Stand fast cancels combat breaks only. The service scheduler and
	# direct movement orders continue to operate.
	if b.support.holding(g.team,now):
		g.low_since=-1
		g.besieged_since=-1
		return
	# A disputed entry cell can blink out for a single front update.
	# Give home defenders a chance to fight their way back into supply.
	if not g.cut or not near_home(g) or g.org>.2: g.besieged_since=-1
	elif g.besieged_since<0: g.besieged_since=now
	if g.cut and g.org<=.2 and (g.besieged_since<0 or now-g.besieged_since>=150):
		g.besieged_since=-1
		# The pocket contains only isolated elements. Never erase paid reserves.
		for u in g.units:
			if u.isolated and not (u.aerial or u.staging) and u.state==Rotation.FRONT: u.hp=0
		g.cut=false
		if g.retreat: b.resume(g)
		return
	if g.retreat:
		var age:=now-g.fallback_at
		if g.org>=.60 or age>=MAX_TIME or (near_home(g) and age>=10):
			b.resume(g)
			return
		# Fresh arrivals at the rear take over while the first guard breaks
		# contact. Hold one stable position per bound, never chase stragglers.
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
		return
	if g.rally and g.org>=.50: g.rally=false
	if g.rearm_at>=0:
		if now<g.rearm_at or g.org<.45: return
		g.rearm_at=-1
	if g.org>BREAK_AT[g.tempo]:
		g.low_since=-1
		return
	if g.low_since<0: g.low_since=now
	if now-g.low_since<DELAY[g.tempo]: return
	var destination:=Vector2.INF if near_home(g) else anchor(b,g)
	if destination.is_finite():
		b.withdraw(g,destination)
	else:
		# No depth or no safe route: release paid reinforcements and defend
		# in place with normal weapons, control, garrisons and player input.
		finish(b,g)
		if g.mode!=b.HOLD:
			g.remember(g.mode,g.line)
			b.activate(g,b.HOLD,PackedVector2Array([g.center]))
			for u in g.units:
				if u.staging: Waves.join_line(b,g,u)
		Waves.release(b,g)
