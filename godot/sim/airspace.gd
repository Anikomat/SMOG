extends RefCounted

const Squad=preload("res://sim/squad.gd")
const Group=preload("res://sim/battlegroup.gd")
const Catalog=preload("res://sim/air_catalog.gd")
const Jet=preload("res://sim/airframe.gd")
const Combat=preload("res://sim/air_combat.gd")
const Director=preload("res://sim/air_director.gd")
const Ingress=preload("res://sim/air_ingress.gd")
const LAUNCH_INTERVAL:=14
const REQUEST_INTERVAL:=4

class Flight:
	var id:int
	var era:int
	var number:int
	var team:int
	var kind:int
	var aircraft:Array[Jet]=[]
	var aim:=Vector2.INF
	var task:=0
	var since:=0
	var requested:=-1
	var manual:=false
	var departures:Array[Ingress.Leg]=[]
	var first_slot:=0.
	var launches:=0
	var losses:=0
	var sorties:=0
	var replace_at:=-1
	var replenish:=true
	var priority:=1
	var replaced:=0
	var refill_cost:=0


	func _init(no:int,side:int,type:int,period:int,nato:=false):
		era=period
		id=no
		team=side
		kind=type
		for i in Catalog.FORMATION: aircraft.append(Jet.new(id,team,kind,i,era,nato))

	func alive() -> int:
		var n:=0
		for p in aircraft:
			if p.state!=Jet.LOST: n+=1
		return n

	func prepared() -> bool:
		if not departures.is_empty(): return false
		var any:=false
		for p in aircraft:
			if p.state==Jet.LOST: continue
			if p.state!=Jet.READY: return false
			any=true
		return any

	func status() -> int:
		var mode:=Jet.LOST
		var flying:=false
		for p in aircraft:
			if p.active:
				if not flying or p.state!=Jet.RETURN: mode=p.state
				flying=true
			elif not flying and p.state!=Jet.LOST: mode=mini(mode,p.state)
		return mode

var extent:float
var flights:Array[Flight]=[]
var queue:=[[],[]]
var runway:=[0,0]
var crews:=[[],[]]
var air_control:=0.
var combat:=Combat.new()
var director:=Director.new()
var rng:=RandomNumberGenerator.new()
var enemies:=[[],[]]
var clashes:=[[],[]]
var active:=[[],[]]
var defences:=[[],[]]
var shoulders:=[[],[]]
var incidents:=[]
var other_incidents:=[]
# Downed aircraft leave the target and sensor lists at once. Each immutable
# fall record drives a short visual descent and exactly one terrain impact.
var falls:Array[Dictionary]=[]
var stats:=[]
var assigned:={}
var observed_at:=-1
var radar_scale:=1.
var air_units:=0
var auto_enabled:=true
var route_phase:=0.
var next_react:=[0,0]

func _init(size:int,seed_value:int):
	extent=float(size)
	rng.seed=seed_value^0x381a6
	# Sample distinct ingress and recovery corridors without consuming
	# the air combat RNG or re-rolling a heading on subsequent ticks.
	route_phase=fposmod(seed_value*.754877666,1.)
	for team in 2:
		stats.append({"bought":0,"launched":0,"returned":0,"lost":0,"kills":0,"interceptions":0,"strikes":0,"flak_strikes":0,
			"missiles":0,"bombs":0,"flares":0,"dodges":0,"diverted":0,
			"air_shots":0,"gun":0,"sam":0,"manpads":0,"refits":0,"refill_paid":0,"air_damage":0.,"support":0.,"time":0.,"supremacy":0.,"assist":0,"aborted":0,"spent":0})

func find_flight(team:int,id:int):
	if id<0 or id>=flights.size() or flights[id].team!=team: return null
	return flights[id]

func enter_deathmatch(b):
	# New flights are delivered READY on purchase. The runway queue and
	# staggered departures are sorties of existing hulls, not acquisitions.
	for team in 2:
		director.economy.plans[team]={}
		var refund:=0
		for f:Flight in crews[team]:
			f.replenish=false
			f.replace_at=-1
			for p in f.aircraft:
				var fee:=p.pending_cost
				if fee<=0 or p.state!=Jet.SERVICE: continue
				b.money[team]+=fee
				refund+=fee
				stats[team].spent-=fee
				stats[team].refits-=1
				stats[team].refill_paid-=fee
				f.replaced-=1
				f.refill_cost-=fee
				p.pending_cost=0
				p.service=0.
				p.hp=0.
				p.state=Jet.LOST
		if refund: event(b,team,"死斗   取消补机  +$%d"%refund)

func buy(b,team:int,kind:int,manual:=true,period:=1,nato:=false) -> int:
	if b.deathmatch: return -1
	if period<0 or period>2: return -1
	if team<0 or team>1 or kind<0 or kind>=Catalog.JETS.size(): return -1
	if not b.loadouts[team].is_empty() and not b.loadouts[team].has(b.Loadout.aircraft(kind,period,nato)):return -1
	var price:int=Catalog.jet(kind,period,nato).price
	if b.money[team]<price: return -1
	b.money[team]-=price
	var f:=Flight.new(flights.size(),team,kind,period,nato)
	f.manual=manual
	f.number=crews[team].size()+1
	f.since=b.time
	flights.append(f)
	crews[team].append(f)
	stats[team].bought+=1
	stats[team].spent+=price
	return f.id

func assign(b,team:int,id:int,task:int,manual:=true,point:=Vector2.INF) -> bool:
	var f:Flight=find_flight(team,id)
	if not f or (f.alive()==0 and task!=Catalog.NONE): return false
	if task!=Catalog.NONE and task not in Catalog.JETS[f.kind].tasks: return false
	if task==Catalog.CARPET:
		if not point.is_finite() or not Catalog.is_inside(point,extent) or not f.prepared(): return false
		f.aim=Catalog.footprint(point,extent).get_center()
	if f.task==task:
		f.manual=manual
		return true
	queue[team].erase(id)
	f.requested=-1
	f.manual=manual
	f.task=task
	f.since=b.time
	if task==Catalog.NONE:
		f.departures.clear()
		f.aim=Vector2.INF
	else:
		# The new task takes effect before a delayed wingman enters.
		for leg in f.departures:
			leg.aim=station(f)
			leg.sweep=false
	for p in f.aircraft:
		if not p.active or p.leaving(): continue
		if task==Catalog.NONE:
			p.recall()
		else:
			p.state=Jet.INBOUND
			p.sweeping=false
			p.stationed=false
			p.next_store=-1
			p.reset_lock()
	return true

func replace(b,team:int,id:int) -> bool:
	if b.deathmatch: return false
	var f:Flight=find_flight(team,id)
	if not f: return false
	var fee:=Catalog.spare(f.aircraft[0].model)
	for p in f.aircraft:
		if p.state==Jet.LOST and b.money[team]>=fee:
			b.money[team]-=fee
			stats[team].spent+=fee
			stats[team].refits+=1
			stats[team].refill_paid+=fee
			f.replaced+=1
			f.refill_cost+=fee
			f.replace_at=b.time+Catalog.REPLACE_DELAY
			p.turnaround(true)
			p.pending_cost=fee
			event(b,team,"%02d 机组补机 1 架  -$%d"%[f.number,fee])
			return true
	return false

# Independent of who assigns sorties. Human orders never require the
# ground autopilot. AI purchases still respect the shared land reserve.
func replenish(b):
	if b.deathmatch or not auto_enabled or b.time%5: return
	for team in 2:
		var chosen:Flight
		for f:Flight in crews[team]:
			if not f.replenish or f.alive()==Catalog.FORMATION or b.time<f.replace_at: continue
			if not chosen or f.priority>chosen.priority or (f.priority==chosen.priority and f.replace_at<chosen.replace_at):
				chosen=f
		if not chosen: continue
		var fee:=Catalog.spare(chosen.aircraft[0].model)
		var reserve:=0
		for g in b.groups:
			if g.account!=team or g.cut or g.priority<chosen.priority or not g.replenish or g.vacancies.is_empty(): continue
			if b.front.linked[team][b.front.cell(g.entry)]: reserve+=b.Reinforcements.price(b,g.vacancies[0].sku)
		if b.pilot[team]:
			var p:Dictionary=b.economy.current(b,team)
			reserve=maxi(reserve,int(p.get("floor",Director.LAND_FLOOR)))
			var resources:float=b.money[team]+stats[team].spent
			var land:=0
			for g in b.groups:
				if g.team!=team: continue
				resources+=b.cost(g.roster)+g.spent
				land+=g.units.size()+g.arrivals.size()
			var allowance:float=resources*p.get("air",Director.AIR_SHARE)-stats[team].spent
			if crews[team].size()==1 and chosen.kind!=Catalog.STRIKER and chosen.alive()>=2 and land>=24:
				# Keep the first support flight affordable in both the air
				# allowance and the shared treasury before replacing wingmen.
				var support:int=Catalog.jet(Catalog.STRIKER,0).price
				allowance-=support
				if b.heat>.08 or not clashes[team].is_empty(): reserve+=support
			if allowance<fee: continue
		if b.money[team]>=fee+reserve: replace(b,team,chosen.id)

func event(b,team:int,text:String):
	var log_entries:=incidents if team==0 else other_incidents
	log_entries.push_front([b.time,text])
	if log_entries.size()>3: log_entries.pop_back()

# A station guides the search leg without restricting air-to-air contacts.
func station(f:Flight) -> Vector2:
	if f.task==Catalog.CARPET: return f.aim
	if f.task==Catalog.CAS: return Vector2.ONE*extent*.5
	var lane:float=[.50,.28,.72,.39,.61][(f.number-1)%5]
	return Vector2(extent*.5,extent*lane)

func launch(b,f:Flight):
	if f.task==Catalog.NONE or not f.prepared(): return
	var anchor:=station(f)
	var track=intruder(f.team,anchor) if Catalog.air_to_air(f.task) else null
	if track: anchor=track.pos
	elif f.task==Catalog.CAS:
		var contact=ground_target(f.team,anchor,null)
		if contact: anchor=contact.pos
	f.departures=Ingress.plan(b,self,f,anchor,track)
	if f.departures.is_empty(): return
	runway[f.team]=maxi(b.time+LAUNCH_INTERVAL,f.departures[-1].tick+2)
	Ingress.depart(b,self,f)
	f.requested=-1
	f.launches+=1
	event(b,f.team,"%s  %s进场"%[Catalog.TASKS[f.task],f.aircraft[0].model.name])

func requested(f:Flight) -> bool:
	if not f.task or not f.prepared(): return false
	match f.task:
		Catalog.CAP,Catalog.CARPET: return true
		Catalog.INTERCEPT: return intruder(f.team,station(f))!=null
		Catalog.CAS: return ground_target(f.team,station(f),null)!=null
	return false

func advance_queue(b):
	for f in flights:
		if not f.departures.is_empty(): Ingress.depart(b,self,f)
		for p in f.aircraft:
			if p.state!=Jet.SERVICE: continue
			p.service-=b.DT
			if p.service<=0.: p.refill(not b.deathmatch)
		# An area order authorizes one pass. Never repeat it after service.
		if f.task==Catalog.CARPET and f.launches>0 and f.departures.is_empty() and not f.prepared():
			if not f.aircraft.any(func(p): return p.active):
				f.task=Catalog.NONE
				f.aim=Vector2.INF
		if f.requested<0 and requested(f):
			f.requested=b.time
			queue[f.team].append(f.id)
	for t in 2:
		if runway[t]>b.time: continue
		while not queue[t].is_empty():
			var f:Flight=flights[queue[t].pop_front()]
			f.requested=-1
			# The raid or support request may have ended while waiting.
			if not requested(f): continue
			launch(b,f)
			break

# A common, bounded intercept prediction is used by pilots and missiles.
# Work exclusively in the simulation's distance and time units.
static func lead(from:Vector2,at:Vector2,v:Vector2,speed:float,limit:float) -> Vector2:
	var o:=at-from
	var t:=flight_time(o.length_squared(),o.dot(v),v.length_squared(),speed,limit)
	return at+v*t

# The same intercept clock applies to both the map view and the slant
# distance of a gun aiming at an aircraft changing altitude.
static func flight_time(c:float,radial:float,velocity2:float,speed:float,limit:float) -> float:
	var a:=velocity2-speed*speed
	var b:=2.*radial
	var t:=sqrt(c)/maxf(.01,speed)
	var d:=b*b-4.*a*c
	if absf(a)<.0001:
		if b<0.: t=-c/b
	elif d>=0.:
		var t1:=(-b-sqrt(d))/(2.*a)
		var t2:=(-b+sqrt(d))/(2.*a)
		if t1>0.: t=t1
		if t2>0. and (t1<=0. or t2<t1): t=t2
	return clampf(t,0.,limit)

func collect(b):
	var now:int=b.time
	radar_scale=b.map.atomic_visibility
	var final_duel:bool=b.deathmatch
	observed_at=now
	assigned.clear()
	for team in 2:
		active[team].clear()
		enemies[team].clear()
		defences[team].clear()
		shoulders[team].clear()
		clashes[team].clear()
	for f in flights:
		for p in f.aircraft:
			if p.active and p.hp>0 and Catalog.is_inside(p.pos,extent):
				active[f.team].append(p)
	for u:Squad in b.living:
		if u.hp<=0 or u.embarked(): continue
		if u.aerial and u.altitude>3.:
			active[u.team].append(u)
			continue
		# A non-AA ground vehicle has no air watch or lock to refresh.
		if u.people.foot or u.defence:
			var group:Group=b.groups[u.group]
			var leaving:=group.retreat and not group.covering(u)
			if u.people.foot:
				if u.can_watch_air(leaving):
					shoulders[u.team].append(u)
				else:
					u.air_lock=0.
					u.man_hold=-1
			if u.defence and u.state==0 and not leaving:
				defences[u.team].append(u)
		# With no capturable objectives, a final visible ground unit might
		# never initiate a clash. It still needs to be spotted.
		if u.seen<now or u.aerial or u.staging: continue
		# Taking a shot does not establish an enemy firing position for
		# a sortie. Dispersed infantry must have returned fire themselves.
		var firing:bool=not u.people.foot or u.riding_car() or u.last_shot>=now-30
		var engaged:bool=u.defence or u.last_aa_fire>=now-30 or (firing and u.last_clash>=now-30 and u.state==0)
		if final_duel or engaged:
			clashes[1-u.team].append(u)
	for team in 2:
		for v in active[1-team]:
			if v.seen<now+1 and (v.fixed or (b.time+v.id)%3==0):
				# Early warning is strongest over friendly territory. Low
				# aircraft need actual local observers or radar coverage.
				var depth:float=v.pos.x if team==0 else extent-v.pos.x
				var contact:bool=v.altitude>1450. and depth<=extent*.53*b.map.atomic_visibility
				if not contact:
					for u:Squad in defences[team]:
						var reach:float=u.model.aa.sensor*b.map.atomic_visibility
						if u.moving: reach*=.58
						if v.altitude<180.: reach*=.67
						if v.pos.distance_squared_to(u.pos)>reach*reach: continue
						if v.altitude<260. and not b.map.air_clear(u.pos,3.,v.pos,v.altitude): continue
						contact=true
						break
				if not contact and v.altitude<=1570.:
					for u:Squad in shoulders[team]:
						var spec:Dictionary=u.model.manpads
						var reach:float=spec.sensor*b.map.visibility
						if v.altitude<=spec.ceiling and u.pos.distance_squared_to(v.pos)<=reach*reach and b.map.air_clear(u.pos,1.5,v.pos,v.altitude):
							contact=true
							break
				if not contact:
					for p in active[team]:
						var fighter:bool=p.fixed
						var radius:float=p.model.sensor*b.map.atomic_visibility if fighter else p.model.sight*b.map.visibility
						if v.altitude<160.: radius*=.61
						if p.pos.distance_squared_to(v.pos)>radius*radius: continue
						if not fighter and v.altitude>1250.: continue
						if minf(v.altitude,p.altitude)<130. and not b.map.air_clear(p.pos,p.altitude,v.pos,v.altitude): continue
						contact=true
						break
				if contact: v.seen=now+5
			if v.seen>=now: enemies[team].append(v)

# CAP and alert fighters use the same detected tracks on the whole map.
# A lost contact cannot be recovered by looking into the opposing roster.
func intruder(team:int,origin:Vector2,current:=Jet.NO_TARGET,p:Jet=null):
	var result=null
	var best:=-INF
	for v in enemies[team]:
		if v.hp<=0 or v.altitude<3. or (v.fixed and not v.active) or not Catalog.is_inside(v.pos,extent): continue
		if p and p.attacks()>0 and not p.can_follow(v.pos): continue
		var value:float=2.-origin.distance_to(v.pos)/extent
		if v.id==current: value+=.46
		if v.fixed and v.kind in [Catalog.STRIKER,Catalog.BOMBER]: value+=.36
		if not v.fixed: value-=.75
		value-=.77*int(assigned.get(v.id,0))
		if value>best:
			best=value
			result=v
	return result

# Score only contacts supplied by collect(). Use the observed weapon type,
# height, geometry and launches. Hidden ammo and readiness never enter here.
func threat_rank(u,p:Jet,origin:Vector2,b=null) -> float:
	if not u.defence and not u.people.foot: return 0.
	var spec:Dictionary=u.model.aa if u.defence else u.model.manpads
	if u.garrison>=0 or spec.ceiling<Catalog.STRIKE_RUN: return 0.
	var d:=origin.distance_to(u.pos)
	var height:float=p.altitude if p else Catalog.STRIKE_RUN
	var slant:=Vector2(d,height/Catalog.Pace.METRES).length()
	var covered:bool=slant>=spec.min and slant<=spec.range and height<=spec.ceiling
	if covered and b: covered=b.map.air_clear(u.pos,1.5,origin,height)
	var feasible:bool=spec.range>Catalog.STRIKE_RUN/Catalog.Pace.METRES and spec.min<spec.range
	if not feasible: return 0.
	if not u.defence:
		# Known infantry can carry a launcher. A reported firing position
		# deserves more attention than an ordinary small-arms contact.
		return (4.8 if covered else 2.1) if u.last_aa_fire>=observed_at-30 else (.55 if covered else .18)
	var value:=4.25 if u.model.id==Catalog.SAM else 3.95
	if covered: value+=2.3
	if u.last_aa_fire>=observed_at-30: value+=.9
	return value

func ground_target(team:int,origin:Vector2,p:Jet,b=null):
	var result=null
	var best:=-INF
	for u in clashes[team]:
		if u.hp<=0. or u.seen<observed_at or u.embarked() or not Catalog.is_inside(u.pos,extent): continue
		if p and p.attacks()>0 and not p.can_follow(u.pos): continue
		var distance:=origin.distance_to(u.pos)
		var score:float=1.+.003*minf(u.model.price,130)-distance/extent
		var threat:=threat_rank(u,p,origin,b)
		score+=threat
		if p:
			var facing:=Vector2.from_angle(p.heading).dot(origin.direction_to(u.pos))
			# Do not throw away a whole pass trying to double back onto
			# an already missed point. Another aircraft may still have a shot.
			if distance<Combat.RELEASE_MIN or (distance<75. and facing<.35): continue
			if p.next_store>=0 and (distance>p.model.reach or facing<.80): continue
			if facing<.25 and distance<p.radius()*1.2: score-=7.
			if p.target==u.id: score+=.48
			if p.last_target==u.id and p.next_store<0: score-=1.2
			score+=.41*facing
			var safe:float=(Combat.BOMB.blast+Combat.PAIR_OFFSET+5.) if p.use_bombs(u) else (Combat.STRIKE.blast+5.)
			if b and distance<p.model.reach*1.5 and b.traffic.friendly_at(b,team,u.pos,safe): score-=9.
		score-=.94*int(assigned.get(u.id,0))
		# A weapon already in flight lowers the value of another pass on
		# that battery. Keep the shot if no better safe target is in sight.
		for r in combat.rounds:
			if r.team==team and r.kind==Combat.ROCKET and r.mark==u.id:
				score-=2.2 if threat>3. else 1.25
		if score>best or (is_equal_approx(score,best) and result and u.id<result.id):
			best=score
			result=u
	return result

# A sortie consists of an inbound leg, one sweep or an attack pass, then
# a banked departure. Only service can make the crew available again.
func return_leg(b,p:Jet,forecast:=false):
	var outward:=p.outward
	# The exit gate is fixed only after this aircraft's bank develops.
	var centerline:=p.pos
	var dir:=Vector2.from_angle(p.heading)
	if p.state==Jet.EXTEND and dir.dot(outward)>.54: p.recall()
	# Commit to a gate only after the turn has developed. The exit
	# follows the current velocity and can differ from the launch point.
	if p.state==Jet.RETURN and not p.exit_gate.is_finite():
		var rear:=.1 if p.team==0 else extent-.1
		if outward.x!=0.:
			var room:=minf(absf(centerline.x-rear),extent*.72)
			var outbound:=centerline.y+dir.y*minf(room*.34,p.radius())
			var y:=lerpf(clampf(p.home.y,extent*.21,extent*.79),outbound,.53)+p.exit_bias*room
			p.exit_gate=Vector2(rear,clampf(y,.06*extent,.94*extent))
		else:
			var edge:=.1 if outward.y<0 else extent-.1
			var x:=extent*(.22+p.exit_bias+.08*dir.x)
			p.exit_gate=Vector2(x if p.team==0 else extent-x,edge)
	var aim:Vector2
	var speed:float=p.model.speed
	if p.state==Jet.EXTEND:
		aim=p.pos+Vector2.from_angle(p.heading+p.exit_side*1.32)*p.radius()
		speed*=Jet.BREAK_SPEED
	else: aim=p.exit_gate+outward*(p.radius()+225.)
	if p.evade_until>b.time:
		aim=p.pos+Vector2.from_angle(p.heading+p.break_side*1.21)*p.radius()
		speed=p.model.dash*.88
	p.steer(aim,speed,maxf(p.altitude,p.model.alt*.9),b.DT)
	# A full radius turn can exceed a compact map. Transfer the flight
	# to off-map service on the actual crossing, never draw a second pass.
	if not Catalog.is_inside(p.pos,extent):
		var edge:=p.pos.clampf(0.,extent)
		if not p.exit_gate.is_finite(): p.exit_gate=edge
		# Keep the planned gate for the debrief and record the actual
		# boundary normal, including an overshoot onto the next side.
		p.outward=(p.pos-edge).normalized()
		p.turnaround()
		if forecast: return
		stats[p.team].returned+=1
		event(b,p.team,"%s 已返航"%p.model.name)

# Reuse the real turn limits and egress without touching the world clock,
# fuel, statistics, sightings or the combat random stream of a live unit.
func patrol_track(b,f:Flight,leg:Ingress.Leg) -> PackedVector2Array:
	var shadow:=Jet.new(f.id,f.team,f.kind,leg.plane.index,f.era,leg.plane.model.nato)
	var clock:={"time":0,"DT":b.DT}
	Ingress.begin(shadow,leg,0,extent,b.DT)
	var path:=PackedVector2Array([shadow.pos])
	for i in 380:
		clock.time+=1
		fly(clock,f,shadow,true)
		if not shadow.active: break
		path.append(shadow.pos)
	return path

func fly(b,f:Flight,p:Jet,forecast:=false):
	if p.hp<=0.: return
	if p.fuel<=0.:
		if forecast: p.active=false
		else: lose(b,p,false)
		return
	var config:=p.model
	# Old damage survives a deathmatch turnaround. Break off only for
	# fresh damage to this sortie, so surviving aircraft can still fight.
	var damaged:=p.hp<p.launch_hp
	if f.task!=Catalog.CAP or p.evade_until>b.time or damaged: p.sweeping=false
	if not f.task or p.fuel<=p.reserve(): p.recall()
	if not p.can_attack(b.time) or damaged or (p.attacks()>0 and p.evade_until>b.time):
		p.break_off(extent)
	if p.leaving():
		return_leg(b,p,forecast)
		return
	if f.task==Catalog.CARPET:
		combat.carpet(b,self,p,f.aim,forecast)
		return
	var cur:=station(f)
	var strike:=f.task==Catalog.CAS
	var forward:=1. if p.team==0 else -1.
	var depth:=p.pos.x if p.team==0 else extent-p.pos.x
	# Briefly resume the planned approach if a strike contact drops.
	var aim:=(p.sweep_goal if strike else cur)+p.wing_offset
	var speed:float=config.speed
	var alt:float=config.alt
	if p.evade_until>b.time:
		p.reset_lock()
		aim=p.pos+Vector2.from_angle(p.heading+p.break_side*1.21)*220.
		speed=config.dash*.88
		alt=maxf(Catalog.STRIKE_RUN if strike else config.alt*.54,p.altitude-600.)
	else:
		if not strike and depth>=extent*.40: p.stationed=true
		p.state=Jet.PATROL if p.stationed else Jet.INBOUND
		var target=null
		if not forecast: target=ground_target(p.team,p.pos,p,b) if strike else intruder(p.team,p.pos,p.target,p)
		if target:
			p.sweeping=false
			p.contact_until=b.time+ceili(1.4/b.DT)
			if p.target!=target.id:
				p.reset_lock()
				p.target=target.id
			assigned[target.id]=int(assigned.get(target.id,0))+1
			if strike:
				p.state=Jet.ATTACK
				aim=target.pos
				speed=config.speed*.88
				# Begin descent in time even on the shortest approaches.
				var descent:float=(config.alt-Catalog.RELEASE_LIMIT)/Jet.DESCENT_RATE
				var approach:float=config.reach+speed*descent/Catalog.Pace.METRES
				if p.pos.distance_to(aim)<approach: alt=Catalog.STRIKE_RUN
				combat.attack_ground(b,self,p,target)
			else:
				p.state=Jet.PURSUE
				var d:=p.pos.distance_to(target.pos)
				speed=config.dash if d>config.reach*1.12 else config.speed*.88
				aim=lead(p.pos,target.pos,target.velocity,speed*Catalog.Pace.MAP_PER_MPS,10./Catalog.FLIGHT_RATE)
				alt=clampf(target.altitude+1280.,config.alt*.5,config.alt+840.)
				combat.attack_air(b,self,p,target)
		else:
			p.reset_lock()
			if p.attacks()>0 or (f.task in [Catalog.CAS,Catalog.INTERCEPT] and b.time>=p.contact_until):
				p.break_off(extent)
			elif not strike:
				# Sweep once. Each approach has its own patrol direction.
				if p.sweeping: aim=p.sweep_goal
				else: aim.x+=forward*extent*.32
				# On compact maps roll in early enough to stay inside the far
				# boundary even when the outbound leg points across the wing.
				var turn_at:=clampf(extent-1.37*p.radius(config.speed),extent*.50,extent*.64)
				if depth>=turn_at: p.break_off(extent)
	# A missed approach or a track at the map edge must not keep the
	# formation circling. Leave room for a turn out of the combat area.
	var ahead:=p.pos+Vector2.from_angle(p.heading)*minf(minf(190.,extent*.19),p.radius()*.94)
	if not Catalog.is_inside(ahead,extent): p.break_off(extent)
	if p.leaving():
		return_leg(b,p,forecast)
		return
	# Apply formation separation through steering only.
	for mate in f.aircraft:
		if forecast: break
		if mate==p or not mate.active or mate.leaving() or (p.sweeping and mate.sweeping): continue
		var apart:=p.pos-mate.pos
		if apart.length_squared()<24.*24.:
			aim+=apart.normalized()*(24.-apart.length())*.82
	p.steer(aim,speed,alt,b.DT)

func fall(b,v,model:int,era:int):
	var duration:=clampi(ceili((.53+v.altitude*.00031)/b.DT),3,8)
	var at:Vector2=v.pos
	var drift:Vector2=v.velocity*(duration*b.DT)*.81
	var heading:float=v.heading
	var bank:float=v.bank if v.fixed else 0.
	var twist:=1. if (bank>=0. if absf(bank)>.12 else (v.id&1)==0) else -1.
	falls.append({"start":b.time,"end":b.time+duration,"pos":at,"prev":v.prev,"before":v.before,
		"dest":at+drift,"alt":v.altitude,"yaw":heading,"bank":bank,"roll":twist,
		"fixed":v.fixed,"model":model,"nato":v.model.nato,"era":era,"team":v.team,"spotted":v.seen>=b.time,"shown":v.team==0 or v.seen>=b.time})

func advance_falls(b):
	for i in range(falls.size()-1,-1,-1):
		var d:=falls[i]
		if b.time==d.end:
			b.environment.wreck(d.dest,d.model,d.team,d.yaw,d.yaw,1.56 if d.fixed else 1.24,d.era,d.nato)
			if Catalog.is_inside(d.dest,extent):
				combat.flash(b,Vector3(d.dest.x,d.dest.y,0.),2.35,true,-1 if d.spotted else d.team)
		elif b.time>d.end+1: falls.remove_at(i)

func lose(b,p:Jet,enemy:=true):
	if not p.active: return
	fall(b,p,21+p.kind,flights[p.flight].era)
	p.hp=0.
	p.state=Jet.LOST
	p.active=false
	p.seen=-1
	var f:Flight=flights[p.flight]
	f.losses+=1
	stats[p.team].lost+=1
	if enemy: stats[1-p.team].kills+=1
	if not b.deathmatch and f.replace_at<b.time: f.replace_at=b.time+Catalog.REPLACE_DELAY
	# Preserve the mission and number across a total loss. No aircraft
	# can launch until a replacement has physically completed service.
	event(b,p.team,"%s 损失一架"%p.model.name)

# A helicopter uses ground orders and the same service queues. Its flight
# path never asks A* for a bridge. Slow down into a hover or a landing.
func helicopter(b,g,u):
	u.last_alt=u.old_alt
	u.old_alt=u.altitude
	var on_pad:bool=u.state==b.Rotation.WAITING or u.state==b.Rotation.WORKING
	if on_pad:
		u.velocity=Vector2.ZERO
		u.altitude=move_toward(u.altitude,0.,46.*b.DT)
		return
	var front:bool=u.state==b.Rotation.FRONT and (not g.retreat or g.covering(u))
	var fighting:bool=front and u.contact_until>=b.time
	var speed:float=u.model.speed/u.crew_delay()
	var avoiding:bool=front and u.avoid_until>b.time
	var stop:bool=fighting and not u.resume_order and g.mode==b.ADVANCE and u.pos.distance_to(u.contact)<u.model.directRange*.65
	var dt:float=b.DT/Catalog.SUBSTEPS
	# Coupled heading / forward speed. Braking distance and a tight turn
	# lower the requested speed before changing course. Hover may yaw in place.
	var acceleration:=8.1
	var brake:=12.8
	var yaw:float=u.heading
	var pace:float=u.velocity.length()
	for k in Catalog.SUBSTEPS:
		var desired:=0.
		var bearing:=yaw
		var ordered:bool=u.leg<u.goals.size() and not stop
		if avoiding or ordered:
			var point:Vector2=u.avoid if avoiding else u.goals[u.leg]
			var gap:Vector2=point-u.pos
			var next:bool=not avoiding and u.leg+1<u.goals.size()
			var left:=gap.length()
			if left<(maxf(3.,pace*dt*1.6) if next else 1.1):
				if not avoiding: u.leg+=1
			else:
				bearing=gap.angle()
				var carry:=0.
				if next:
					var alignment:=gap.normalized().dot(point.direction_to(u.goals[u.leg+1]))
					carry=speed*smoothstep(.55,1.,alignment)
				var limit:=maxf(0.,sqrt(carry*carry+2.*brake*maxf(0.,left-.5))-.5*brake*dt)
				bearing+=Vector2.from_angle(yaw).cross(u.steering_force)*.18*smoothstep(9.,36.,left)
				var alignment:=maxf(0.,cos(angle_difference(yaw,bearing)))
				desired=minf(speed,limit)*alignment*alignment
		elif fighting and pace<3.:
			bearing=(u.contact-u.pos).angle()
		var turn:=lerpf(.91,.33,clampf(pace/speed,0.,1.))*dt
		var next_yaw:=rotate_toward(yaw,bearing,turn)
		var new_pace:=move_toward(pace,desired,(acceleration if pace<desired else brake)*dt)
		var delta:=Vector2.from_angle(lerp_angle(yaw,next_yaw,.5))*(pace+new_pace)*.5*dt
		var dest:Vector2=u.pos+delta
		if dest!=dest.clampf(1.,extent-1.): new_pace=0.
		else: u.pos=dest
		yaw=next_yaw
		pace=new_pace
	u.drive_yaw=yaw
	u.face=yaw
	u.velocity=Vector2.from_angle(yaw)*pace
	u.moving=pace>.12
	var altitude:float=94.+minf(52.,u.velocity.length()*1.06)
	if fighting: altitude=160.
	if avoiding and u.concealment: altitude=22.
	if u.state==b.Rotation.OUTBOUND and not u.goals.is_empty() and u.pos.distance_to(u.goals[-1])<48.:
		altitude=28.
	u.altitude=move_toward(u.altitude,altitude,28.*b.DT)

# Only armed fighters still on mission contribute to air superiority.
func on_watch(v) -> bool:
	return v.fixed and v.active and not v.leaving() and v.rounds>0 and Catalog.is_inside(v.pos,extent) and Catalog.air_to_air(flights[v.flight].task)

func covered(team:int,point:Vector2) -> bool:
	for v in active[team]:
		if not on_watch(v): continue
		var reach:float=v.model.sensor*radar_scale
		if v.pos.distance_squared_to(point)<=reach*reach: return true
	return false

func control(b):
	var balance:=0
	for t in 2:
		for v in active[t]:
			if not v.fixed or not v.active or not Catalog.is_inside(v.pos,extent): continue
			stats[t].time+=b.DT
			if on_watch(v): balance+=1 if t==0 else -1
	air_control=move_toward(air_control,signf(balance),b.DT*(.089 if balance else .048))
	if balance and signf(balance)==signf(air_control):
		stats[0 if balance>0 else 1].supremacy+=absf(air_control)*b.DT

func ground_sight(b,p:Jet) -> float:
	return roundf(p.model.ground_sight*b.map.visibility)

# The ground observer bins are still available after movement and air defence.
# Publish survivors' sightings now for the HUD and the next fire decision.
func scout(b):
	for f in flights:
		for p in f.aircraft:
			if not p.active or p.hp<=0. or not Catalog.is_inside(p.pos,extent): continue
			b.weapons.observe(b,p.team,p.pos,p.altitude,ground_sight(b,p))

func step(b):
	if not falls.is_empty(): advance_falls(b)
	var decide:bool=auto_enabled and extent>=600. and (b.pilot[0] or b.pilot[1]) and b.time%REQUEST_INTERVAL==1
	if not decide and flights.is_empty() and air_units==0 and combat.rounds.is_empty() and combat.effects.is_empty() and combat.flak.is_empty(): return
	collect(b)
	replenish(b)
	if decide:
		for t in 2:
			if not b.pilot[t] or b.time<next_react[t]: continue
			director.decide(b,self,t)
			next_react[t]=b.time+20
	advance_queue(b)
	for f in flights:
		for p in f.aircraft:
			if p.active and p.first_tick<b.time: fly(b,f,p)
	combat.step(b,self)
	scout(b)
	control(b)
	while not other_incidents.is_empty() and other_incidents[-1][0]<b.time-30: other_incidents.pop_back()
	while not incidents.is_empty() and incidents[-1][0]<b.time-30: incidents.pop_back()

func snapshot(b,viewer:=0) -> Dictionary:
	var roster:=[]
	var planes:=[]
	var echoes:=[]
	for f in flights:
		var elements:=[]
		for p in f.aircraft:
			if f.team==viewer:
				var delay:=0
				var gate:=Vector2.INF
				var approach:=Vector2.ZERO
				for leg in f.departures:
					if leg.plane!=p: continue
					delay=maxi(0,leg.tick-b.time)
					gate=leg.gate
					approach=gate.direction_to(leg.aim)
				elements.append({"id":p.id,"delay":delay,"gate":gate,"approach":approach,"state":p.state,"health":p.hp/p.model.hp,"fuel":p.fuel/p.model.fuel,
					"rounds":p.rounds,"missiles":p.missiles,"bombs":p.bombs,"flares":p.flares,"evading":p.evade_until>b.time,
					"service":p.service,"altitude":p.altitude,"speed":p.speed})
			if not p.active: continue
			if p.team!=viewer and p.seen<b.time:
				# Let the last visible silhouette fade without reporting another
				# position, heading or hit point after radar contact has ended.
				if p.visible_until>=b.time and not p.last_report.is_empty() and b.time-p.last_report.tick<=6:
					var old:=p.last_report.duplicate()
					old.prev=old.pos
					old.before=old.pos
					old.from=old.heading
					old.old=old.heading
					old.old_bank=old.bank
					old.last_bank=old.bank
					old.old_alt=old.alt
					old.last_alt=old.alt
					old.lingering=true
					echoes.append(old)
				continue
			if not Catalog.is_inside(p.pos,extent): continue
			planes.append({"id":p.id,"team":p.team^viewer,"flight":f.id,"kind":f.kind,"nato":f.aircraft[0].model.nato,"era":f.era,"state":p.state,
				"pos":p.pos,"prev":p.prev,"before":p.before,"heading":p.heading,"from":p.turn_from,"old":p.turn_before,
				"sight":ground_sight(b,p) if f.team==viewer else 0.,"bank":p.bank,"old_bank":p.old_bank,"last_bank":p.last_bank,"last_alt":p.last_alt,"alt":p.altitude,"old_alt":p.old_alt,"hp":p.hp/p.model.hp})
			if p.team==viewer and p.state==Jet.ATTACK and f.task==Catalog.CAS:
				# Disclose only a current visible contact, never a durable enemy
				# reference. A lost track drops from the overlay this very tick.
				for u in clashes[viewer]:
					if u.id!=p.target or u.hp<=0. or u.seen<b.time or u.embarked() or not Catalog.is_inside(u.pos,extent): continue
					planes[-1].strike=u.pos
					planes[-1].flak=u.defence or u.last_aa_fire>=b.time-30
					break
			if p.team!=viewer:
				p.last_report=planes[-1].duplicate()
				p.last_report.tick=b.time
		if f.team!=viewer: continue
		var pos:int=queue[viewer].find(f.id)
		roster.append({"id":f.id,"number":f.number,"kind":f.kind,"nato":f.aircraft[0].model.nato,"era":f.era,"task":f.task,"aim":f.aim,"ready":f.prepared(),
			"auto":f.replenish,"priority":f.priority,"spare":Catalog.spare(f.aircraft[0].model),"due":maxi(0,f.replace_at-b.time),"filled":f.replaced,"cost":f.refill_cost,
			"waiting":f.departures.size(),"state":f.status(),"queue":pos+1,"manual":f.manual,"alive":f.alive(),"aircraft":elements,"sorties":f.sorties,"losses":f.losses})
	var paths:=[]
	for r in combat.rounds:
		if (r.team!=viewer and not r.spotted) or r.kind==Combat.BURST: continue
		paths.append([r.kind,r.team^viewer,r.trail.duplicate(),r.prev,r.pos,r.before,r.age,r.origin,-1,r.bomb])
	for r in combat.terminal:
		if r[0]<b.time-1 or (r[2]!=viewer and not r[10]): continue
		paths.append([r[1],r[2]^viewer,r[3].duplicate(),r[4],r[5],r[6],r[7],r[8],r[0],r[9]])
	var descending:=[]
	for d in falls:
		if d.team==viewer or d.spotted:
			descending.append(d.duplicate())
			descending[-1].team^=viewer
	var flashes:=[]
	for effect in combat.effects:
		if effect[4] in [-1,viewer]: flashes.append(effect.slice(0,4))
	var notices:=[]
	for item in (incidents if viewer==0 else other_incidents): notices.append(item[1])
	return {"crews":roster,"planes":planes,"echoes":echoes,"falls":descending,"rounds":paths,"flak":visible_effects(combat.flak,viewer),"effects":flashes,"events":notices,
		"decoys":visible_effects(combat.decoys,viewer),"stats":stats[viewer].duplicate(),"cooldown":maxi(0,runway[viewer]-b.time)}

func visible_effects(events:Array,viewer:int) -> Array:
	var result:=[]
	for e in events:
		if e.team==viewer or e.spotted: result.append(e.duplicate(true))
	return result
