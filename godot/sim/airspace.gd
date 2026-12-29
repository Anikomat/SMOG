extends RefCounted

const Catalog=preload("res://sim/air_catalog.gd")
const Jet=preload("res://sim/airframe.gd")
const Combat=preload("res://sim/air_combat.gd")
const Director=preload("res://sim/air_director.gd")
const LAUNCH_INTERVAL:=14
const REQUEST_INTERVAL:=4

class Flight:
	var id:int
	var era:int
	var number:int
	var team:int
	var kind:int
	var aircraft:Array[Jet]=[]
	var sector:=-1
	var task:=0
	var since:=0
	var requested:=-1
	var manual:=false
	var sweep_slope:=0.
	var first_slot:=0.
	var launches:=0
	var losses:=0
	var sorties:=0

	func _init(no:int,side:int,type:int,period:int):
		era=period
		id=no
		team=side
		kind=type
		for i in Catalog.FORMATION: aircraft.append(Jet.new(id,team,kind,i,era))

	func alive() -> int:
		var n:=0
		for p in aircraft:
			if p.state!=Jet.LOST: n+=1
		return n

	func prepared() -> bool:
		var any:=false
		for p in aircraft:
			if p.state==Jet.LOST: continue
			if p.state!=Jet.READY: return false
			any=true
		return any

	func status() -> int:
		var mode:=Jet.LOST
		for p in aircraft:
			if p.active:
				if mode>=Jet.SERVICE: mode=p.state
				elif p.state!=Jet.RETURN: mode=p.state
			elif mode>=Jet.SERVICE and p.state!=Jet.LOST: mode=p.state
		return mode

var extent:float
var side:int
var width:float
var flights:Array[Flight]=[]
var queue:=[[],[]]
var runway:=[0,0]
var crews:=[[],[]]
var coverage:=[PackedFloat32Array(),PackedFloat32Array()]
var air_control:=PackedFloat32Array()
var combat:=Combat.new()
var director:=Director.new()
var rng:=RandomNumberGenerator.new()
var enemies:=[[],[]]
var clashes:=[[],[]]
var active:=[[],[]]
var defences:=[[],[]]
var incidents:=[]
# Downed aircraft leave the target and sensor lists at once. Each immutable
# fall record drives a short visual descent and exactly one terrain impact.
var falls:Array[Dictionary]=[]
var stats:=[]
var assigned:={}
var air_units:=0
var auto_enabled:=true
var route_phase:=0.
var next_react:=[0,0]

func _init(size:int,seed_value:int):
	extent=float(size)
	side=Catalog.sector_count(size)
	width=extent/side
	rng.seed=seed_value^0x381a6
	# Sample distinct ingress and recovery corridors without consuming
	# the air combat RNG or re-rolling a heading on subsequent ticks.
	route_phase=fposmod(seed_value*.754877666,1.)
	air_control.resize(side*side)
	for team in 2:
		coverage[team].resize(side*side)
		stats.append({"bought":0,"launched":0,"returned":0,"lost":0,"kills":0,"interceptions":0,"strikes":0,
			"air_shots":0,"gun":0,"sam":0,"air_damage":0.,"support":0.,"time":0.,"supremacy":0.,"assist":0,"aborted":0,"spent":0})

func region(p:Vector2) -> int:
	return clampi(floori(p.x/width),0,side-1)+side*clampi(floori(p.y/width),0,side-1)

func center(idx:int) -> Vector2:
	return Vector2(idx%side+.5,idx/side+.5)*width

func within(p:Vector2,idx:int,margin:=0.) -> bool:
	if idx<0 or not Catalog.is_inside(p,extent): return false
	if margin==0.: return region(p)==idx
	var d:Vector2=(p-center(idx)).abs()
	return maxf(d.x,d.y)<=width*.5+margin

func find_flight(team:int,id:int):
	if id<0 or id>=flights.size() or flights[id].team!=team: return null
	return flights[id]

func buy(b,team:int,kind:int,manual:=true,period:=1) -> int:
	if period<0 or period>2: return -1
	if team<0 or team>1 or kind<0 or kind>=Catalog.JETS.size(): return -1
	var price:int=Catalog.jet(kind,period).price
	if b.money[team]<price: return -1
	b.money[team]-=price
	var f:=Flight.new(flights.size(),team,kind,period)
	f.manual=manual
	f.number=crews[team].size()+1
	f.since=b.time
	flights.append(f)
	crews[team].append(f)
	stats[team].bought+=1
	stats[team].spent+=price
	return f.id

func assign(b,team:int,id:int,task:int,idx:int,manual:=true) -> bool:
	var f:Flight=find_flight(team,id)
	if not f or f.alive()==0: return false
	if task!=Catalog.NONE:
		if task not in Catalog.JETS[f.kind].tasks: return false
		# Accept old in-range addresses, but never bind air-to-air orders to them.
		if idx>=side*side or idx<(-1 if Catalog.global_task(task) else 0): return false
	if task!=Catalog.CAS: idx=-1
	if f.task==task and f.sector==idx and f.manual==manual: return true
	queue[team].erase(id)
	f.requested=-1
	f.manual=manual
	f.sector=idx
	f.task=task
	f.since=b.time
	for p in f.aircraft:
		if not p.active or p.leaving(): continue
		if task==Catalog.NONE:
			p.recall()
		else:
			p.state=Jet.INBOUND
			p.stationed=false
			p.reset_lock()
	return true

func replace(b,team:int,id:int) -> bool:
	var f:Flight=find_flight(team,id)
	if not f: return false
	var fee:int=f.aircraft[0].model.price/Catalog.FORMATION
	for p in f.aircraft:
		if p.state==Jet.LOST and b.money[team]>=fee:
			b.money[team]-=fee
			stats[team].spent+=fee
			p.turnaround(true)
			return true
	return false

func event(b,team:int,text:String):
	if team!=0: return
	incidents.push_front([b.time,text])
	if incidents.size()>3: incidents.pop_back()

# A station guides the search leg without restricting air-to-air contacts.
func station(f:Flight) -> Vector2:
	if f.task==Catalog.CAS: return center(f.sector)
	var lane:float=[.50,.28,.72,.39,.61][(f.number-1)%5]
	return Vector2(extent*.5,extent*lane)

func launch(b,f:Flight):
	var anchor:=station(f)
	var track=intruder(f.team,anchor) if Catalog.global_task(f.task) else null
	if track: anchor=track.pos
	elif f.task==Catalog.CAS:
		var contact=ground_target(f.team,f.sector,anchor,null)
		if contact: anchor=contact.pos
	# A patrol crosses its lane as it goes on station, not after
	# passing the centre. Avoid a sharp correction immediately at launch.
	elif f.task==Catalog.CAP: anchor.x=extent*(.40 if not f.team else .60)
	# Approach the patrol lane, observed raid or support sector from a
	# friendly perimeter. Each formation commits to a single corridor.
	var sign_x:=1. if f.team==0 else -1.
	var rear:=.1 if f.team==0 else extent-.1
	var depth:=absf(anchor.x-rear)
	# Initial dispatch time selects a corridor, even on a fixed-seed map.
	# Later sorties walk through the other corridors without rerolling.
	if f.launches==0: f.first_slot=fposmod(b.time*.03683,1.)
	var key:=route_phase+f.number*.438317+f.team*.371+f.first_slot+f.launches*.618034
	var lateral:=2.*fposmod(key,1.)-1.
	var phase:=fposmod(key*.73+f.launches*.234,1.)
	var margin:=extent*.075
	var flank:bool=phase<.44 and depth>extent*.26
	if track and (anchor.y<extent*.20 or anchor.y>extent*.80): flank=false
	var inward:=Vector2(sign_x,0.)
	var at_center:=Vector2.ZERO
	if flank:
		var north:bool=anchor.y<extent*(.5+.24*lateral)
		if anchor.y<extent*.20: north=false
		if anchor.y>extent*.80: north=true
		var run:=clampf(depth*(.32+.16*lateral),margin,.27*extent)
		at_center=Vector2(rear+run*sign_x,.1 if north else extent-.1)
		inward=Vector2.DOWN if north else Vector2.UP
	else:
		var band:=minf(.39*extent,.92*maxf(.14*extent,depth))
		if track: band=minf(band,width*.124)
		var y:=clampf(anchor.y+lateral*band,margin,extent-margin)
		at_center=Vector2(rear,y)
	f.sweep_slope=clampf((anchor.y-at_center.y)/maxf(depth,extent*.11),-.65,.65)
	var departure:=2.*fposmod(route_phase*.51+f.number*.731+f.team*.23+f.first_slot+f.launches*.414214,1.)-1.
	var sweep:bool=f.task==Catalog.CAP and not track
	var exit_normal:=Vector2(-sign_x,0.)
	if sweep and flank:
		# Continue across the lane and bank toward the friendly quarter of
		# the opposite edge. Avoid a reversal into an arriving wingman.
		exit_normal=inward
	elif absf(departure)>.58: exit_normal=Vector2.UP if departure>0. else Vector2.DOWN
	for p in f.aircraft:
		if p.state!=Jet.READY: continue
		var offset:=(p.index-.5)*minf(29.,.12*width)
		var wing:=Vector2.DOWN if inward.x!=0. else Vector2.RIGHT
		var at:=at_center+wing*offset
		var toward:=anchor+wing*offset
		if track:
			toward=lead(at,track.pos,track.velocity,p.model.dash*Catalog.Pace.MAP_PER_MPS,12./Catalog.FLIGHT_RATE)
			toward=toward.clampf(margin,extent-margin)
		var dir:=at.direction_to(toward)
		if dir.dot(inward)<.32:
			dir=(dir.slide(inward)+inward*.40).normalized()
			toward=at+dir*extent*.4
		p.launch(at,toward,b.time,extent,b.DT)
		p.ingress=inward
		p.sweeping=sweep
		p.wing_offset=wing*offset
		p.outward=exit_normal
		p.exit_bias=departure*.145+(0. if sweep else (p.index-.5)*.085)
		stats[f.team].launched+=1
		f.sorties+=1
	f.requested=-1
	f.launches+=1
	runway[f.team]=b.time+LAUNCH_INTERVAL
	event(b,f.team,"%s  %s进场"%[Catalog.area_name(f.task,f.sector,side),f.aircraft[0].model.name])

func requested(f:Flight) -> bool:
	if not f.task or not f.prepared(): return false
	match f.task:
		Catalog.CAP: return true
		Catalog.INTERCEPT: return intruder(f.team,station(f))!=null
		Catalog.CAS: return ground_target(f.team,f.sector,center(f.sector),null)!=null
	return false

func advance_queue(b):
	for f in flights:
		for p in f.aircraft:
			if p.state!=Jet.SERVICE: continue
			p.service-=b.DT
			if p.service<=0.: p.refill()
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
	assigned.clear()
	for team in 2:
		active[team].clear()
		enemies[team].clear()
		defences[team].clear()
		clashes[team].clear()
	for f in flights:
		for p in f.aircraft:
			if p.active and p.hp>0 and Catalog.is_inside(p.pos,extent):
				active[f.team].append(p)
	for u in b.living:
		if u.hp<=0 or u.embarked(): continue
		if u.aerial and u.altitude>3.:
			active[u.team].append(u)
			continue
		if u.defence and u.state==0 and not b.groups[u.group].retreat:
			defences[u.team].append(u)
		if u.seen>=b.time and u.last_clash>=b.time-30 and u.state==0 and not u.aerial:
			clashes[1-u.team].append(u)
	for team in 2:
		for v in active[1-team]:
			if v.seen<b.time+1 and (v.fixed or (b.time+v.id)%3==0):
				# Early warning is strongest over friendly territory. Low
				# aircraft need actual local observers or radar coverage.
				var depth:float=v.pos.x if team==0 else extent-v.pos.x
				var contact:bool=v.altitude>1450. and depth<=extent*.53
				if not contact:
					for u in defences[team]:
						var reach:float=u.model.aa.sensor
						if u.moving: reach*=.58
						if v.altitude<180.: reach*=.67
						if v.pos.distance_squared_to(u.pos)>reach*reach: continue
						if v.altitude<260. and not b.map.air_clear(u.pos,3.,v.pos,v.altitude): continue
						contact=true
						break
				if not contact:
					for p in active[team]:
						var fighter:bool=p.fixed
						var radius:float=p.model.sensor if fighter else p.model.sight*b.map.visibility
						if v.altitude<160.: radius*=.61
						if p.pos.distance_squared_to(v.pos)>radius*radius: continue
						if not fighter and v.altitude>1250.: continue
						if minf(v.altitude,p.altitude)<130. and not b.map.air_clear(p.pos,p.altitude,v.pos,v.altitude): continue
						contact=true
						break
				if contact: v.seen=b.time+5
			if v.seen>=b.time: enemies[team].append(v)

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
		if v.fixed and v.kind==Catalog.STRIKER: value+=.36
		if not v.fixed: value-=.75
		value-=.77*int(assigned.get(v.id,0))
		if value>best:
			best=value
			result=v
	return result

func ground_target(team:int,idx:int,origin:Vector2,p):
	var result=null
	var best:=-INF
	for u in clashes[team]:
		if u.hp<=0. or not within(u.pos,idx): continue
		if p and p.attacks()>0 and (u.id==p.last_target or not p.can_follow(u.pos)): continue
		var distance:=origin.distance_to(u.pos)
		var score:float=1.+.003*minf(u.model.price,130)-distance/extent
		if p:
			if p.target==u.id: score+=.56
			score+=.33*Vector2.from_angle(p.heading).dot(origin.direction_to(u.pos))
		score-=.72*int(assigned.get(u.id,0))
		if score>best:
			best=score
			result=u
	return result

# A sortie consists of an inbound leg, one sweep or an attack pass, then
# a banked departure. Only service can make the crew available again.
func return_leg(b,p:Jet):
	var outward:=p.outward
	# In a clear sweep the two aircraft share a virtual centreline. Each
	# still integrates its own bank and airspeed and crosses its own gate.
	var offset:=p.wing_offset if p.sweeping else Vector2.ZERO
	var centerline:=p.pos-offset
	var dir:=Vector2.from_angle(p.heading)
	if p.state==Jet.EXTEND and dir.dot(outward)>.54: p.recall()
	# Commit to a gate only after the turn has developed. The exit
	# follows the current velocity and can differ from the launch point.
	if p.state==Jet.RETURN and not p.exit_gate.is_finite():
		var rear:=.1 if p.team==0 else extent-.1
		if outward.x!=0.:
			var room:=minf(absf(centerline.x-rear),extent*.72)
			var outbound:=centerline.y+dir.y*minf(room*.34,p.radius())
			var y:=lerpf(clampf(p.home.y-offset.y,extent*.21,extent*.79),outbound,.53)+p.exit_bias*room
			p.exit_gate=Vector2(rear,clampf(y,.06*extent,.94*extent))
		else:
			var edge:=.1 if outward.y<0 else extent-.1
			var x:=extent*(.22+p.exit_bias+.08*dir.x)
			p.exit_gate=Vector2(x if p.team==0 else extent-x,edge)
		p.exit_gate+=offset.slide(outward)
	var aim:Vector2
	var speed:float=p.model.speed
	if p.state==Jet.EXTEND:
		aim=p.pos+Vector2.from_angle(p.heading+p.exit_side*1.32)*width
		speed*=Jet.BREAK_SPEED
	else: aim=p.exit_gate+outward*(p.radius()+width*.45+offset.dot(outward))
	p.steer(aim,speed,maxf(p.altitude,p.model.alt*.9),b.DT)
	if p.state==Jet.RETURN and p.exit_gate.is_finite() and (p.pos-p.exit_gate).dot(outward)>.10:
		p.turnaround()
		stats[p.team].returned+=1
		event(b,p.team,"%s 已返航"%p.model.name)

func fly(b,f:Flight,p:Jet):
	if p.hp<=0.: return
	if p.fuel<=0.:
		lose(b,p,false)
		return
	var config:=p.model
	if f.task!=Catalog.CAP or p.evade_until>b.time or p.hp<config.hp: p.sweeping=false
	if not f.task or p.fuel<=p.reserve(): p.recall()
	if not p.can_attack(b.time) or p.hp<config.hp or (p.attacks()>0 and p.evade_until>b.time):
		p.break_off(extent)
	if p.leaving():
		return_leg(b,p)
		return
	var cur:=station(f)
	var strike:=f.task==Catalog.CAS
	var forward:=1. if p.team==0 else -1.
	var center_x:=p.pos.x-(p.wing_offset.x if p.sweeping else 0.)
	var depth:=center_x if p.team==0 else extent-center_x
	var aim:=cur+p.wing_offset
	var speed:float=config.speed
	var alt:float=config.alt
	if p.evade_until>b.time:
		p.reset_lock()
		aim=p.pos+Vector2.from_angle(p.heading+p.break_side*1.21)*220.
		speed=config.dash*.88
		alt=maxf(530. if strike else config.alt*.54,p.altitude-300.)
	else:
		if (within(p.pos,f.sector) if strike else depth>=extent*.40): p.stationed=true
		p.state=Jet.PATROL if p.stationed else Jet.INBOUND
		var target=ground_target(p.team,f.sector,p.pos,p) if strike else intruder(p.team,p.pos,p.target,p)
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
				# Start down early enough on smaller sectors, without changing
				# the rocket's range, sight line or release ceiling.
				var descent:float=(config.alt-Catalog.RELEASE_LIMIT)/Jet.DESCENT_RATE
				var approach:float=config.reach+speed*descent/Catalog.Pace.METRES
				if p.pos.distance_to(aim)<maxf(width*.67,approach): alt=Catalog.STRIKE_RUN
				combat.attack_ground(b,self,p,target)
			else:
				p.state=Jet.PURSUE
				var d:=p.pos.distance_to(target.pos)
				speed=config.dash if d>config.reach*1.12 else config.speed*.88
				aim=lead(p.pos,target.pos,target.velocity,speed*Catalog.Pace.MAP_PER_MPS,10./Catalog.FLIGHT_RATE)
				alt=clampf(target.altitude+640.,config.alt*.5,config.alt+420.)
				combat.attack_air(b,self,p,target)
		else:
			p.reset_lock()
			if p.attacks()>0 or (strike and p.stationed) or (f.task==Catalog.INTERCEPT and b.time>=p.contact_until):
				p.break_off(extent)
			elif not strike:
				# Sweep the middle once. Flight pairs use separate lanes.
				aim.x+=forward*extent*.32
				aim.y=clampf(cur.y+f.sweep_slope*extent*.42,.085*extent,.915*extent)+p.wing_offset.y
				# On compact maps roll in early enough to stay inside the far
				# boundary even when the outbound leg points across the wing.
				var turn_at:=clampf(extent-1.37*p.radius(config.speed),extent*.50,extent*.64)
				if depth>=turn_at: p.break_off(extent)
	# A missed approach or a track at the map edge must not keep the
	# formation circling. Leave room for a turn out of the combat area.
	var ahead:=p.pos+Vector2.from_angle(p.heading)*minf(width*.38,p.radius()*.94)
	if not Catalog.is_inside(ahead,extent): p.break_off(extent)
	if p.leaving():
		return_leg(b,p)
		return
	# Apply formation separation through steering only.
	var mate:=f.aircraft[1-p.index]
	if mate.active and not mate.leaving() and not (p.sweeping and mate.sweeping):
		var apart:=p.pos-mate.pos
		if apart.length_squared()<28.*28.:
			aim+=apart.normalized()*(28.-apart.length())*.9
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
		"fixed":v.fixed,"model":model,"era":era,"team":v.team,"shown":v.team==0 or v.seen>=b.time})

func advance_falls(b):
	for i in range(falls.size()-1,-1,-1):
		var d:=falls[i]
		if b.time==d.end:
			b.environment.wreck(d.dest,d.model,d.team,d.yaw,d.yaw,1.56 if d.fixed else 1.24,d.era)
			if d.shown and Catalog.is_inside(d.dest,extent):
				combat.flash(b,Vector3(d.dest.x,d.dest.y,0.),2.35,true)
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
	if f.alive()==0:
		f.task=Catalog.NONE
		f.sector=-1
	event(b,p.team,"%s 损失一架"%p.model.name)

# A helicopter uses ground orders and the same service queues. Its flight
# path never asks A* for a bridge. Slow down into a hover or a landing.
func helicopter(b,g,u):
	u.last_alt=u.old_alt
	u.old_alt=u.altitude
	var on_pad:bool=u.state==b.Rotation.WAITING or u.state==b.Rotation.WORKING
	if on_pad:
		u.velocity=Vector2.ZERO
		u.altitude=move_toward(u.altitude,0.,23.*b.DT)
		return
	var front:bool=u.state==b.Rotation.FRONT and not g.retreat
	var fighting:bool=front and u.contact_until>=b.time
	var speed:float=u.model.speed/u.crew_delay()
	var avoiding:bool=front and u.avoid_until>b.time
	var stop:bool=fighting and g.mode==b.ADVANCE and u.pos.distance_to(u.contact)<u.model.directRange*.65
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
	var altitude:float=47.+minf(26.,u.velocity.length()*.53)
	if fighting: altitude=80.
	if u.state==b.Rotation.OUTBOUND and not u.goals.is_empty() and u.pos.distance_to(u.goals[-1])<48.:
		altitude=14.
	u.altitude=move_toward(u.altitude,altitude,14.*b.DT)

func control(b):
	for t in 2:
		coverage[t].fill(0.)
		for v in active[t]:
			if not v.fixed or not v.active or not Catalog.is_inside(v.pos,extent): continue
			stats[t].time+=b.DT
			if v.kind==Catalog.STRIKER or v.leaving() or v.rounds==0: continue
			var idx:=region(v.pos)
			if Catalog.global_task(flights[v.flight].task): coverage[t][idx]+=1.
	for i in air_control.size():
		var delta:float=coverage[0][i]-coverage[1][i]
		air_control[i]=move_toward(air_control[i],signf(delta),b.DT*(.089 if delta else .048))
		if delta and signf(delta)==signf(air_control[i]):
			stats[0 if delta>0 else 1].supremacy+=absf(air_control[i])*b.DT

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
	while not incidents.is_empty() and incidents[-1][0]<b.time-30: incidents.pop_back()

func snapshot(b) -> Dictionary:
	var contacts:=PackedInt32Array()
	var calls:=PackedInt32Array()
	var known:=PackedFloat32Array()
	contacts.resize(side*side)
	calls.resize(side*side)
	known.resize(side*side)
	for v in enemies[0]:
		if v.hp>0 and (not v.fixed or v.active) and Catalog.is_inside(v.pos,extent):
			contacts[region(v.pos)]+=1
	for u in clashes[0]:
		if u.hp>0: calls[region(u.pos)]+=1
	# Enemy presence is shown only for live radar tracks.
	for i in known.size():
		known[i]=air_control[i] if contacts[i]>0 or air_control[i]>0 else 0.
	var roster:=[]
	var planes:=[]
	for f in flights:
		var elements:=[]
		for p in f.aircraft:
			if f.team==0:
				elements.append([p.state,p.hp/p.model.hp,p.fuel/p.model.fuel,p.rounds,p.service,p.altitude,p.speed])
			if not p.active or (p.team==1 and p.visible_until<b.time) or not Catalog.is_inside(p.pos,extent): continue
			planes.append({"id":p.id,"team":p.team,"flight":f.id,"kind":f.kind,"era":f.era,"state":p.state,
				"pos":p.pos,"prev":p.prev,"before":p.before,"heading":p.heading,"from":p.turn_from,"old":p.turn_before,
				"sight":ground_sight(b,p) if f.team==0 else 0.,"bank":p.bank,"old_bank":p.old_bank,"last_bank":p.last_bank,"last_alt":p.last_alt,"alt":p.altitude,"old_alt":p.old_alt,"hp":p.hp/p.model.hp})
		if f.team!=0: continue
		var pos:int=queue[0].find(f.id)
		roster.append({"id":f.id,"number":f.number,"kind":f.kind,"era":f.era,"task":f.task,"sector":f.sector,
			"state":f.status(),"queue":pos+1,"manual":f.manual,"alive":f.alive(),"pair":elements,"sorties":f.sorties,"losses":f.losses})
	var paths:=[]
	for r in combat.rounds:
		if not r.shown or r.kind==Combat.BURST: continue
		paths.append([r.kind,r.team,r.trail.duplicate(),r.prev,r.pos,r.before,r.age,r.origin,-1])
	for r in combat.terminal:
		if r[0]<b.time-1: continue
		paths.append([r[1],r[2],r[3].duplicate(),r[4],r[5],r[6],r[7],r[8],r[0]])
	var descending:=[]
	for d in falls:
		if d.shown: descending.append(d.duplicate())
	var notices:=[]
	for item in incidents: notices.append(item[1])
	return {"side":side,"width":width,"control":known,"contacts":contacts,"calls":calls,
		"crews":roster,"planes":planes,"falls":descending,"rounds":paths,"flak":combat.flak.duplicate(true),"effects":combat.effects.duplicate(true),"events":notices,
		"stats":stats[0].duplicate(),"cooldown":maxi(0,runway[0]-b.time)}
