extends RefCounted
## After the final flag disappears only fielded forces fight. No score or
## time-limit tiebreak. Air sorties are support, not a permanent presence.
const Waves=preload("res://sim/reinforcements.gd")
const Group=preload("res://sim/battlegroup.gd")

static func begin(b):
	if b.deathmatch: return
	b.deathmatch=true
	b.deathmatch_at=b.time
	b.income=0.
	for g:Group in b.groups:
		if g.disbanding: b.demobilization.keep(b,g)
		g.replenish=false
		g.gathering=false
		g.plan_due=0
		# Entry is FIFO. Reverse cancellation removes never-delivered new
		# roster slots from the tail, preserving every surviving slot index.
		while not g.arrivals.is_empty():
			var ticket:Group.Slot=g.arrivals.pop_back()
			b.money[g.account]+=ticket.paid
			if ticket.replacement:
				b.replacements_paid[g.account]-=ticket.paid
				g.spent-=ticket.paid
				ticket.paid=0
				g.vacancies.append(ticket)
			else:
				b.land_paid[g.account]-=ticket.paid
				if ticket.index==g.roster.size()-1:
					g.roster.pop_back()
					g.size=g.roster.size()
		# Vehicles already physical at the gate are survivors too. There
		# cannot be a later wave for which they would need to wait.
		Waves.release(b,g)
		for u in g.units:
			u.regroup=false
			u.march_speed=INF
			u.wait_since=-1
	b.air.enter_deathmatch(b)

static func fighter(u) -> bool:
	return u.hp>0. and u.model.k!=5 and not u.model.weapons.is_empty()

# The sidebar and the victory rule read the same force. Only the local
# player's remaining numbers are published, even with both pilots on.
static func survivors(b,side:=0) -> Dictionary:
	var counts:=PackedInt32Array([0,0,0,0,0,0,0,0])
	var groups:=0
	var people:=0
	var fighting:=0
	for g:Group in b.groups:
		if g.team!=side or g.units.is_empty(): continue
		groups+=1
		for u in g.units:
			if u.hp<=0.: continue
			var row:int=u.model.k
			if u.aerial: row=6
			elif u.defence: row=7
			counts[row]+=1
			people+=u.people.alive
			if fighter(u): fighting+=1
	return {"counts":counts,"groups":groups,"people":people,"fighting":fighting}

static func settle(b):
	# Both missiles and both sides' normal casualty queues must settle first.
	# Never throw away a missile that was in flight as the last point fell.
	for n in b.support.nukes:
		if n.due>=0 and n.impact<0: return
	if b.ally_support:
		for n in b.ally_support.nukes:
			if n.due>=0 and n.impact<0: return
	var mask:=0
	for u in b.living:
		if fighter(u): mask|=1<<u.team
		if mask==3: return
	b.winner=2 if mask==0 else mask-1

# An AI without flags must still seek contact. Chase confirmed contacts only.
# When contact is lost, sweep through public map landmarks, then the opposing
# entries. Neither targeting nor routes gain access to unseen enemy positions.
static func hunt(b,side:int,ai:=false):
	var contacts:=PackedVector2Array()
	for u in b.living:
		if u.team!=side and u.seen>=b.time and not u.embarked() and fighter(u): contacts.append(u.pos)
	var middle:Vector2=Vector2.ONE*(b.map.extent*.5)
	var rendezvous:Vector2=middle
	var closest:=INF
	for p:Vector2 in b.points:
		var distance:=p.distance_squared_to(middle)
		if distance<closest:
			closest=distance
			rendezvous=p
	for g:Group in b.groups:
		if g.allied_ai!=ai or not g.alive or g.team!=side or g.retreat or g.units.is_empty() or b.time<g.plan_due: continue
		if not g.units.any(fighter): continue
		var goal:=Vector2.INF
		var best:=INF
		for p in contacts:
			var d:=p.distance_squared_to(g.center)
			if d<best:
				goal=p
				best=d
		if goal.is_finite():
			if best<40.*40.: continue
		else:
			if g.mode!=b.HOLD and g.units.any(func(u): return fighter(u) and u.leg<u.goals.size() and u.state==0): continue
			var entries:Array=b.data.entries[1-side]
			var count:int=b.points.size()+entries.size()
			goal=rendezvous
			for i in count+1:
				var step:int=g.sweep%(count+1)
				g.sweep+=1
				if step==0: goal=rendezvous
				elif step<=b.points.size(): goal=b.points[step-1]
				else:
					var gate:Array=entries[step-b.points.size()-1]
					goal=Vector2(gate[0],gate[1])
				if goal.distance_to(g.center)>38.: break
		if g.mode==b.ADVANCE and g.line.size()==2:
			var old:=g.line[0].lerp(g.line[1],.5)
			var shift:=old.distance_to(goal)
			if shift<18.: continue
			if best<INF and g.units.any(func(u): return u.people.foot and fighter(u)):
				var remaining:=old.distance_to(g.center)
				# Let foot teams finish a bound instead of rebuilding the
				# formation each time the nearest reported vehicle changes.
				var pursuing:bool=remaining>45. and b.time-g.issued_at<clampi(ceili(remaining*.75),135,500)
				if pursuing and (shift<100. or sqrt(best)>remaining*.55): continue
		var across:=g.center.direction_to(goal).orthogonal()*clampf(5.*g.units.size(),12.,50.)
		b.issue(g,b.ADVANCE,PackedVector2Array([goal-across,goal+across]),false)
		g.plan_due=b.time+50
