extends RefCounted
const Stability=preload("res://sim/stability.gd")
const Pace=preload("res://sim/pace.gd")
const Catalog=preload("res://sim/air_catalog.gd")
const Jet=preload("res://sim/airframe.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const Geometry=preload("res://sim/fire_geometry.gd")
enum { AIR, SAM, BURST, ROCKET }
# Gameplay probabilities conditional on a confirmed hit, not on launch.
# A gun burst has a single collision test irrespective of tracer count.
const LETHAL_ON_HIT:=[.90/Pace.UNIT_HP,.92/Pace.UNIT_HP,.80/Pace.UNIT_HP]
const PORTABLE_LETHAL:=.56/Pace.UNIT_HP
# Display and movement use a common air-to-ground trajectory slot. At
# impact both payloads go through the normal armour, cover and splash path.
const STRIKE:={"kind":"shell","air_payload":true,"vs":[.72,1.06,1.12,1.,1.12,1.15,1.04],"indirect":true,"damage":96.,"blast":18.,"pen":32.,"chemical":false,"era":1}
const BOMB:={"kind":"shell","air_payload":true,"vs":[1.16,1.,.60,1.06,1.08,1.18,.95],"indirect":true,"damage":90.,"blast":34.,"pen":16.,"chemical":false,"era":1}
const PAIR_GAP:=2
const AIR_MPS:=[733.,817.]
const STRIKE_MPS:=610.
const BOMB_MPS:=352.
const CARPET_SECONDS:=2.4
const CARPET_JITTER:=5.
const PAIR_OFFSET:=7.
const RELEASE_MIN:=29.
const AIR_MIN:=16.
const HIT_RADIUS:=6.
const BURST_RADIUS:=8.
const BURST_GRACE:=.45/Catalog.FLIGHT_RATE
const FLARE_TICKS:=10
const ANTI_AIR:={"vs":[1.,1.,1.,1.,1.,1.,1.],"indirect":true,"damage":1.}

class Round:
	var kind:int
	var team:int
	var pos:Vector3
	var prev:Vector3
	var before:Vector3
	var origin:Vector3
	var dest:Vector3
	var velocity:Vector3
	var target
	var mark:=-1 # Booking only, never a reference for ground guidance.
	var damage:float
	var chance:float
	var lifetime:float
	var age:=0.
	var guidance:=true
	var bomb:=false
	var reacted:=false
	var diverted:=false
	var infrared:=false
	var portable:=false
	var shown:=false
	var spotted:=false
	var trail:=PackedVector3Array()
	var first:int

var rounds:Array[Round]=[]
var flak:Array[Dictionary]=[]
var effects:=[]
var decoys:Array[Dictionary]=[]
# Hold the terminal segment for the interpolated display clock only.
# Completed rounds are removed from targeting, focus and collision immediately.
var terminal:=[]
var focus:={}

static func locate(u) -> Vector3:
	return Vector3(u.pos.x,u.pos.y,u.altitude/Pace.METRES)

static func ground(v:Vector3) -> Vector2:
	return Vector2(v.x,v.y)

func add(b,air,who,target,kind:int,aim:Vector3,speed:float,damage:float,chance:float,duration:float,muzzle:=Vector3.INF):
	var r:=Round.new()
	r.team=who.team
	r.kind=kind
	r.guidance=kind==AIR or kind==SAM
	r.portable=muzzle.is_finite()
	r.infrared=r.portable or (kind==AIR and who.kind==Catalog.FIGHTER)
	r.origin=muzzle if r.portable else locate(who)
	r.pos=r.origin
	r.before=r.pos
	r.prev=r.pos
	r.dest=aim
	r.velocity=r.pos.direction_to(aim)*speed
	r.damage=damage
	r.target=target
	r.chance=chance*b.map.atomic_visibility
	r.lifetime=duration
	r.first=b.time
	r.spotted=who.seen>=b.time
	r.shown=who.team==0 or r.spotted
	r.trail.append(r.pos)
	b.report_contact(who)
	rounds.append(r)
	if kind==ROCKET: return
	focus[target.id]=int(focus.get(target.id,0))+1

# Trigger a defensive turn on an approaching weapon, not at arbitrary
# launch distance. An individual missile sees one countermeasure decision.
func defend(b,air,r:Round,p:Jet):
	if r.reacted or not r.guidance or r.kind==BURST: return
	var closing:=locate(p)-r.pos
	if closing.dot(r.velocity)<=0. or closing.length()>r.velocity.length()*1.85: return
	r.reacted=true
	# A bomber committed to a straight pass can dispense flares but
	# cannot claim an evasive turn bonus while staying on its release line.
	if p.evade_until<=b.time and (p.kind!=Catalog.BOMBER or p.leaving()):
		var cross:=Vector2.from_angle(p.heading).cross(ground(r.velocity))
		p.break_side=signf(cross) if absf(cross)>.01 else (-1. if p.index%2 else 1.)
		p.evade_until=b.time+7
		air.stats[p.team].dodges+=1
	if not r.infrared or p.decoy_ready>b.time or p.flares<=0: return
	p.flares-=1
	p.decoy_ready=b.time+10
	air.stats[p.team].flares+=1
	if b.versus or p.team==0 or p.seen>=b.time:
		decoys.append({"team":p.team,"spotted":p.seen>=b.time,"tick":b.time,"origin":locate(p),"velocity":p.velocity,"heading":p.heading})
	# A hot decoy can pull infrared guidance away. No effect on gun rounds
	# or radar missiles, and no blanket invulnerability while manoeuvring.
	if air.rng.randf()>.29+p.model.countermeasures: return
	r.diverted=true
	r.guidance=false
	var tail:Vector2=-p.velocity*.26+Vector2.from_angle(p.heading).orthogonal()*p.break_side*16.
	var bait:=closing+Vector3(tail.x,tail.y,-12.)
	r.velocity=bait.normalized()*r.velocity.length()
	r.lifetime=minf(r.lifetime,r.age+bait.length()/r.velocity.length()+.1)
	air.stats[p.team].diverted+=1

func attack_air(b,air,p:Jet,target):
	if not p.can_attack(b.time) or p.cooldown>0 or not Catalog.is_inside(p.pos,air.extent): return
	var range3:=locate(p).distance_to(locate(target))
	var direction:=Vector2.from_angle(p.heading)
	var ahead:=direction.dot(p.pos.direction_to(target.pos))
	var max_range:float=p.model.reach
	# A tail chase has less usable reach than a closing engagement.
	var opening:float=target.velocity.dot(p.pos.direction_to(target.pos))/(60.*Catalog.FLIGHT_RATE)
	var envelope:=max_range*clampf(1.-.28*opening,.65,1.)
	if range3>envelope*1.22 or ahead<.61 or range3<AIR_MIN or absf(p.bank)>1.13:
		p.lock=maxf(0.,p.lock-2.*b.DT*Catalog.FLIGHT_RATE)
		return
	p.lock+=b.DT*Catalog.FLIGHT_RATE
	if p.lock<( .85 if p.kind==Catalog.INTERCEPTOR else 1.10)+p.model.acquire or ahead<.78 or range3>envelope: return
	if focus.get(target.id,0)>0: return
	if not target.fixed and not b.map.air_clear(p.pos,p.altitude,target.pos,target.altitude): return
	var speed:float=AIR_MPS[p.kind]*Pace.MAP_PER_MPS
	var aim:Vector2=air.lead(p.pos,target.pos,target.velocity,speed,4./Catalog.FLIGHT_RATE)
	add(b,air,p,target,AIR,Vector3(aim.x,aim.y,target.altitude/Pace.METRES),speed,86.,clampf(.89-.21*range3/envelope+p.model.guidance,.15,.98),(max_range*1.43)/speed+.48/Catalog.FLIGHT_RATE)
	p.released(b.time,b.DT,target.id,air.extent,3.8*Pace.RELOAD/Catalog.FLIGHT_RATE)
	p.seen=maxi(p.seen,b.time+5)
	air.stats[p.team].air_shots+=1
	if air.flights[p.flight].task==Catalog.INTERCEPT: air.stats[p.team].interceptions+=1

static func dispersion(bomb:bool,d:float,scatter:float,visibility:float,woods:bool) -> float:
	var radius:float=(3.+.008*d if bomb else 1.+.004*d)*scatter/visibility
	return radius*1.25 if woods else radius

func attack_ground(b,air,p:Jet,target):
	if not p.can_attack(b.time) or not Catalog.is_inside(p.pos,air.extent): return
	var second:=p.next_store>=0
	if second and b.time<p.next_store: return
	if second: p.next_store=-1
	var d:=p.pos.distance_to(target.pos)
	var forward:=Vector2.from_angle(p.heading)
	var alignment:=forward.dot(p.pos.direction_to(target.pos))
	if d<RELEASE_MIN or (d<75. and alignment<.35):
		p.break_off(air.extent)
		return
	if target.people.foot and not target.riding_car():
		# A ground report guides the pass. Starting and sustaining the
		# optical lock both require the pilot to resolve the squad.
		var profile:=Geometry.signature(b.map,target,b.time)
		var sight:float=air.ground_sight(b,p)
		if d*d>sight*sight*Geometry.detection_sq(3,profile) or not b.map.air_clear(p.pos,p.altitude,target.pos,2.,-1,target.garrison):
			p.lock=0.
			return
	if d>p.model.reach*1.4 or alignment<.80:
		p.lock=0.
		return
	p.lock+=b.DT*Catalog.FLIGHT_RATE
	if not second and (p.lock<.60 or p.cooldown>0. or alignment<.929): return
	if d>p.model.reach or p.altitude>Catalog.RELEASE_LIMIT or absf(p.bank)>.88: return
	if target.embarked() or not b.map.air_clear(p.pos,p.altitude,target.pos,2.,-1,target.garrison): return
	if not second:
		p.bombing=p.use_bombs(target)
	if (p.bombs if p.bombing else p.missiles)<=0: return
	var payload:=BOMB if p.bombing else STRIKE
	var speed:=(BOMB_MPS if p.bombing else STRIKE_MPS)*Pace.MAP_PER_MPS
	var duration:=locate(p).distance_to(locate(target))/speed
	var drift:Vector2=(target.pos-target.prev)*(duration/b.DT)
	var aim:Vector2=target.pos+drift.limit_length(duration*Pace.MAP_PER_MPS*36.)*(.78 if p.bombing else .94)
	var spread:=dispersion(p.bombing,d,p.model.scatter,b.map.atomic_visibility,Geometry.in_woods(b.map,target.pos,target.altitude))
	aim+=Vector2.from_angle(air.rng.randf()*TAU)*air.rng.randf_range(0.,spread)
	if p.bombing: aim+=forward*(PAIR_OFFSET if second else -PAIR_OFFSET)
	# Check every individual release, even after a retarget or a friendly
	# advances between the two stores. Never steer an airborne bomb.
	if not Catalog.is_inside(aim,air.extent) or b.traffic.friendly_at(b,p.team,aim,payload.blast+5.):
		air.stats[p.team].aborted+=1
		b.discipline.withheld[p.team]+=1
		p.break_off(air.extent)
		return
	add(b,air,p,null,ROCKET,Vector3(aim.x,aim.y,0),speed,0.,1.,duration)
	rounds[-1].mark=target.id
	rounds[-1].bomb=p.bombing
	if p.bombing: p.bombs-=1
	else: p.missiles-=1
	air.stats[p.team]["bombs" if p.bombing else "missiles"]+=1
	if target.defence: air.stats[p.team].flak_strikes+=1
	if not second:
		if (p.bombs if p.bombing else p.missiles)>0: p.next_store=b.time+PAIR_GAP
		p.released(b.time,b.DT,target.id,air.extent,1.25)
	elif p.rounds==0: p.break_off(air.extent)
	p.seen=maxi(p.seen,b.time+6)
	air.stats[p.team].strikes+=1

static func gun_lead(air,origin:Vector3,at:Vector3,velocity:Vector3,speed:float,burst:=false) -> Vector3:
	var d:=at-origin
	# Guided rounds steer again next tick. A straight burst has only its
	# initial solution, so let it use the full simulated time of flight.
	var limit:=d.length()/speed+BURST_GRACE if burst else 1.4
	var t:float=air.flight_time(d.length_squared(),d.dot(velocity),velocity.length_squared(),speed,limit)
	return at+velocity*t

# One probability/damage roll per burst. Render its individual shots from
# the firing solution only. Neither target nor gun is retained by the trail.
func record_flak(b,air,u,w:Dictionary,v,speed:float,velocity:Vector3):
	var count:=int(w.trace[0])
	var gap:=float(w.trace[1])
	var muzzle:=locate(u)
	var aim_at:=locate(v)
	var motion:Vector2=(u.pos-u.prev)/b.DT
	var shells:=PackedVector4Array()
	var until:=0.
	for i in count:
		var delay:=i*gap
		var start:=muzzle+Vector3(motion.x,motion.y,0.)*delay
		var end:=gun_lead(air,start,aim_at+velocity*delay,velocity,speed,true)
		var phase:float=(u.id*13+b.time*5+i*31)*.713
		var scale:=minf(2.4,.013*start.distance_to(end))
		if i>0: end+=Vector3(sin(phase),cos(phase*.63),sin(phase*1.73))*scale
		var duration:=maxf(.005,start.distance_to(end)/speed)
		shells.append(Vector4(end.x,end.y,end.z,duration))
		until=maxf(until,delay+duration)
	flak.append({"team":u.team,"spotted":u.seen>=b.time,"tick":b.time,"key":8*u.id,"origin":u.pos,"drift":motion,"yaw":u.gun_yaw,"fixed":v.fixed,
		"gap":gap,"shells":shells,"expires":b.time+ceili((until+.12)/b.DT)+2})

func ground_fire(b,air,u):
	var sam:bool=u.model.id==Catalog.SAM
	var spec:Dictionary=u.model.aa
	var w:Dictionary=u.model.weapons[0]
	if not u.can_fire(w) or u.hp<=0.:
		u.air_lock=0.
		return
	var candidate=null
	var best:=-INF
	var distance:=0.
	var origin:=locate(u)
	for v in air.enemies[u.team]:
		if v.hp<=0 or (v.fixed and not v.active) or v.altitude>spec.ceiling or v.altitude<4.: continue
		var d:=origin.distance_to(locate(v))
		if d>spec.range or d<spec.min: continue
		var rise:float=v.altitude+b.map.altitude(v.pos)-b.map.altitude(u.pos)-3.
		if rise>Pace.metres(u.pos.distance_to(v.pos))*spec.slope: continue
		if not b.map.air_clear(u.pos,3.,v.pos,v.altitude): continue
		var score:float=1.-d/spec.range
		if v.id==u.air_target: score+=.37
		if v.fixed and v.kind in [Catalog.STRIKER,Catalog.BOMBER]: score+=.3
		if not v.fixed and not sam: score+=.26
		if focus.get(v.id,0)>0: score-=.65
		if score>best:
			distance=d
			candidate=v
			best=score
	if not candidate:
		u.air_lock=0.
		if not sam: b.weapons.defend_ground(b,u)
		return
	u.locked=null
	if candidate.id!=u.air_target:
		u.air_target=candidate.id
		u.air_lock=0.
	# A launcher can train while in transit. Its launch lock requires
	# a stationary chassis, even after an in-place turn.
	var transit:bool=sam and (u.moving or u.slewing)
	u.air_lock=0. if transit else u.air_lock+b.DT
	var speed:float=spec.mps*Pace.MAP_PER_MPS
	var velocity:=Vector3(candidate.velocity.x,candidate.velocity.y,(candidate.altitude-candidate.old_alt)/Pace.METRES/b.DT)
	var intercept:=gun_lead(air,origin,locate(candidate),velocity,speed,not sam)
	var aim:=ground(intercept)
	if not u.track(b.time,candidate.id,0,aim,w) or transit: return
	if u.air_lock<spec.acquire*u.crew_delay() or u.cooldown[0]>.0001: return
	if sam and focus.get(candidate.id,0)>0: return
	var chance:float=(.88 if sam else .85)-.26*distance/spec.range+spec.guidance
	if not sam: chance*=Stability.retention(w,Stability.load_at(u),distance)
	if candidate.fixed and not sam: chance*=.81
	var duration:float=spec.range*1.38/speed+.32/Catalog.FLIGHT_RATE if sam else distance/speed+BURST_GRACE
	add(b,air,u,candidate,SAM if sam else BURST,intercept,speed,spec.damage,chance,duration)
	if not sam and (b.versus or u.team==0 or u.seen>=b.time):
		record_flak(b,air,u,w,candidate,speed,velocity)
	u.last_shot=b.time
	u.last_aa_fire=b.time
	u.cooldown[0]=spec.cycle*u.crew_delay()
	u.air_lock=0. if sam else spec.acquire
	u.engaged_until=b.time+4
	b.weapons.consume(b,u,w)
	u.seen=maxi(u.seen,b.time+6)
	air.stats[u.team]["sam" if sam else "gun"]+=1

# The last rifleman in each infantry section carries a short-range tube.
# Target acquisition competes with firing his rifle and uses his actual
# position. No additional unit, radar picture, capture body or AT round.
# A dismounted squad approaching the line should not mark its position
# for a passing fighter. Only the visible class and bearing are used;
# enemy weapons, mission assignments and attack orders remain private.
static func approaching(b,u) -> bool:
	var group=b.groups[u.group]
	return (u.staging or (group.mode in [b.ADVANCE,b.COLUMN] and u.leg<u.goals.size())) and not group.retreat

static func ground_threat(v,point:Vector2) -> bool:
	if not v.fixed: return true
	if v.kind not in [Catalog.STRIKER,Catalog.BOMBER]: return false
	var track:=Vector2.from_angle(v.heading)
	var delta:=point-Vector2(v.pos)
	return track.dot(delta)>0. and absf(track.cross(delta))<68. and delta.length_squared()<395.*395.

func shoulder_fire(b,air,u):
	if u.hp<=0. or not u.has_launcher() or u.man_ready>b.time:
		u.air_lock=0.
		return
	var man:int=u.people.health.size()-1
	var spec:Dictionary=u.model.manpads
	var p:Vector2=u.people.pos[man]
	var origin:=Vector3(p.x,p.y,1.5/Pace.METRES)
	var chosen=null
	var best:=-INF
	var distance:=0.
	var screening:=approaching(b,u)
	for v in air.enemies[u.team]:
		if v.hp<=0. or (v.fixed and not v.active) or v.seen<b.time or v.altitude>spec.ceiling or v.altitude<4.: continue
		if v.fixed and screening:
			if u.prone or not ground_threat(v,p): continue
			if u.staging or (u.pos.distance_squared_to(b.groups[u.group].entry)<95.*95. and b.time-u.last_hit>20): continue
		if focus.get(v.id,0)>0: continue
		var d:=origin.distance_to(locate(v))
		if d<spec.min or d>spec.range or not b.map.air_clear(p,1.5,v.pos,v.altitude): continue
		var score:float=1.-d/spec.range+(.28 if v.id==u.air_target else 0.)+(.22 if not v.fixed else 0.)
		if score>best:
			best=score
			chosen=v
			distance=d
	if not chosen:
		u.air_lock=0.
		u.man_hold=-1
		return
	if chosen.id!=u.air_target or u.man_hold<b.time-1:
		u.air_lock=0.
		u.air_target=chosen.id
	u.man_hold=b.time+1
	var bearing:float=p.direction_to(chosen.pos).angle()
	u.people.facing[man]=rotate_toward(u.people.old_face[man],bearing,u.model.hull_step)
	if p.distance_squared_to(u.people.prev[man])>.04 or u.people.last_shot[man]==b.time or absf(angle_difference(u.people.facing[man],bearing))>.28:
		u.air_lock=0.
		return
	u.air_lock+=b.DT
	if u.air_lock<spec.acquire: return
	var speed:float=spec.mps*Pace.MAP_PER_MPS
	var velocity:=Vector3(chosen.velocity.x,chosen.velocity.y,(chosen.altitude-chosen.old_alt)/Pace.METRES/b.DT)
	var aim:=gun_lead(air,origin,locate(chosen),velocity,speed)
	var chance:float=spec.chance-.19*distance/spec.range+(.12 if not chosen.fixed else 0.)
	add(b,air,u,chosen,SAM,aim,speed,spec.damage,chance,spec.range*1.48/speed+.25,origin)
	u.last_aa_fire=b.time
	u.man_rounds-=1
	u.man_ready=b.time+spec.reload_ticks
	u.air_lock=0.
	u.people.last_shot[man]=b.time
	u.last_shot=b.time
	u.engaged_until=b.time+5
	u.seen=maxi(u.seen,b.time+5)
	air.stats[u.team].manpads+=1

func flash(b,pos:Vector3,size:float,hit:bool,viewer:=-1):
	if viewer==1 and not b.versus: return
	effects.append([pos,size,b.time,hit,viewer])

# Independent stores follow the normal bomb trajectory and area damage
# path. Lost contact, recall or the loss of a carrier cannot steer them.
func carpet(b,air,p:Jet,center:Vector2,forecast:bool):
	var area:=Catalog.footprint(center,air.extent)
	var advance:float=p.model.speed*Pace.MAP_PER_MPS
	var direction:=1. if p.team==0 else -1.
	var lead_time:=minf(CARPET_SECONDS,maxf(.15,(absf(center.x-p.home.x)-area.size.x*.5)/advance))
	while p.bombs>0:
		var column:=Catalog.RACK-p.bombs if p.team==0 else p.bombs-1
		var mark:=Catalog.drop_point(area,p.index,column)
		if (mark.x-p.pos.x)*direction>advance*lead_time: break
		p.bombs-=1
		p.rounds-=1
		if forecast: continue
		var drift:Vector2=Vector2.from_angle(air.rng.randf()*TAU)*air.rng.randf()*CARPET_JITTER*float(p.model.scatter)
		var point:Vector2=(mark+drift).clampf(1.,air.extent-1.)
		add(b,air,p,null,ROCKET,Vector3(point.x,point.y,0.),advance,BOMB.damage,1.,CARPET_SECONDS)
		rounds[-1].bomb=true
		air.stats[p.team].bombs+=1
		air.stats[p.team].strikes+=1
		p.seen=maxi(p.seen,b.time+6)
	p.state=Jet.ATTACK if p.attacks()>0 else Jet.INBOUND
	if p.bombs==0: p.break_off(air.extent)
	else: p.steer(p.sweep_goal,p.model.speed,p.model.alt,b.DT)

func detonate(b,air,r:Round):
	var dest:=ground(r.dest)
	var before:=0.
	var after:=0.
	for u in b.living:
		if u.team!=r.team and u.hp>0.: before+=u.hp
	b.weapons.impact(b,dest,1-r.team,BOMB if r.bomb else STRIKE)
	for u in b.living:
		if u.team!=r.team and u.hp>0.: after+=u.hp
	air.stats[r.team].support+=maxf(0.,before-after)
	if before>after: air.stats[r.team].assist+=1
	flash(b,r.dest,3.6 if r.bomb else 1.95,true,-1 if r.spotted or before>after else r.team)

func hit_air(b,air,r:Round):
	var v=r.target
	var chance:=r.chance
	if v.fixed:
		chance-=v.model.countermeasures-.075
		if v.evade_until>=b.time: chance-=.13
	else: chance-=[-.045,0.,.085][v.model.era]
	if not r.guidance and r.kind!=BURST: chance*=.22
	if air.rng.randf()>=clampf(chance,0.,1.):
		flash(b,r.pos,.39,false)
		return
	var old:float=v.hp
	var fatal:bool=air.rng.randf()<(PORTABLE_LETHAL if r.portable else LETHAL_ON_HIT[r.kind])
	# Critical hits still destroy the airframe. Size ordinary damage by
	# the original model so added durability buys additional hits.
	var reference:float=v.model.hp/Pace.UNIT_HP
	var loss:float=old if fatal else clampf(r.damage*air.rng.randf_range(.86,1.15),.53*reference,.68*reference)
	if v.fixed:
		v.hp=maxf(0.,old-loss)
		if v.hp<=0.: air.lose(b,v)
		else: v.break_off(air.extent)
	else:
		# Preserve crew, casualty costs and the normal wreck path.
		# The ground damage routine includes a small roll of its own.
		b.weapons.damage(b,v,ANTI_AIR,null,v.pos,old*1.2 if fatal else loss)
		if v.hp<=0.: air.stats[r.team].kills+=1
	flash(b,locate(v),1.52 if v.hp<=0. else .76,true)
	air.stats[r.team].air_damage+=old-v.hp

func travel(b,air,r:Round) -> bool:
	if r.first==b.time: return true
	r.before=r.prev
	r.prev=r.pos
	r.age+=b.DT
	if r.kind==ROCKET:
		var progress:=minf(1.,r.age/r.lifetime)
		r.pos=r.origin.lerp(r.dest,progress)
		if r.bomb: r.pos.z=r.origin.z*(1.-progress*progress)
		if r.age>=r.lifetime:
			detonate(b,air,r)
			return false
	else:
		var v=r.target
		if not v or v.hp<=0 or (v.fixed and not v.active): return false
		if v.seen<b.time-2: r.guidance=false
		if v.fixed and not r.reacted: defend(b,air,r,v)
		var at:=locate(v)
		var last:=Vector3(v.prev.x,v.prev.y,v.old_alt/Pace.METRES)
		if r.guidance and r.kind!=BURST:
			var speed:=r.velocity.length()
			var delta:=last-r.pos
			var intercept:Vector2=air.lead(ground(r.pos),ground(last),v.velocity,speed,3./Catalog.FLIGHT_RATE)
			var desired:=Vector3(intercept.x,intercept.y,at.z)-r.pos
			if delta.dot(r.velocity)<0.: r.guidance=false
			elif desired.length_squared()>.0001:
				var angle:=r.velocity.angle_to(desired)
				var weight:=minf(1.,(1.67*b.DT*Catalog.FLIGHT_RATE)/maxf(.0001,angle))
				r.velocity=r.velocity.slerp(desired.normalized()*speed,weight)
		r.pos+=r.velocity*b.DT
		# Relative segment test avoids tunnelling on the 5 Hz simulation.
		var start:=r.prev-last
		var change:=(r.pos-at)-start
		var t:=clampf(-start.dot(change)/maxf(.00001,change.length_squared()),0.,1.)
		var closest:=(start+t*change).length_squared()
		if closest< (BURST_RADIUS if r.kind==BURST else HIT_RADIUS)**2:
			r.pos=r.prev.lerp(r.pos,t)
			hit_air(b,air,r)
			return false
		if r.age>r.lifetime:
			if r.diverted: flash(b,r.pos,.58,false,-1 if r.spotted else r.team)
			return false
	r.trail.append(r.pos)
	if r.trail.size()>7: r.trail.remove_at(0)
	return true

func step(b,air):
	while not decoys.is_empty() and decoys[0].tick<b.time-FLARE_TICKS-1: decoys.pop_front()
	for i in range(flak.size()-1,-1,-1):
		if flak[i].expires<b.time: flak.remove_at(i)
	while not terminal.is_empty() and terminal[0][0]<b.time-1: terminal.pop_front()
	while not effects.is_empty() and effects[0][2]<b.time-5: effects.pop_front()
	for t in 2:
		for u in air.defences[t]:
			ground_fire(b,air,u)
		for u in air.shoulders[t]: shoulder_fire(b,air,u)
	for i in range(rounds.size()-1,-1,-1):
		var r:=rounds[i]
		if travel(b,air,r): continue
		if r.kind!=BURST and (r.shown or b.versus) and r.pos!=r.prev:
			r.trail.append(r.pos)
			terminal.append([b.time,r.kind,r.team,r.trail,r.prev,r.pos,r.before,r.age,r.origin,r.bomb,r.spotted])
		rounds.remove_at(i)
	focus.clear()
	for r in rounds:
		if r.target: focus[r.target.id]=int(focus.get(r.target.id,0))+1
