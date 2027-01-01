extends RefCounted
## Local actions for an A order. A single battle group retains its flag,
## formation slots, objective, route, capture credit and undo history.
const Group=preload("res://sim/battlegroup.gd")
const Squad=Group.Squad
const Action=Squad.Engagement
const Geometry=preload("res://sim/fire_geometry.gd")
const Route=preload("res://sim/assault_route.gd")
const Armour=preload("res://sim/armour.gd")
const Weapons=preload("res://sim/weapons.gd")

static func eligible(b,u:Squad) -> bool:
	return u.hp>0. and not u.state and not u.staging and u.leg<u.goals.size() and u.garrison<0 \
		and u.house_goal<0 and u.force_move_until<=b.time and not u.rejoin_idle and u.crash_until<b.time

static func observed(v:Squad,now:int) -> bool:
	# Movement sees the completed ground reports from the previous step.
	return v!=null and v.seen>=now and v.hp>0. and not v.aerial and not v.embarked()

# Keep the nearest three of each class. A crowd of tanks cannot push the
# only soft target out of a rifle squad's search, or the reverse.
static func contacts(b,u:Squad) -> Array:
	var gun:Weapons=b.weapons
	var team:=1-u.team
	var result:=[null,null,null,null,null,null,null,null,null]
	var radius:=maxf(805.,minf(1100.,u.model.directRange+100.))
	var gap:=[INF,INF,INF,INF,INF,INF,INF,INF,INF]
	var p:=u.pos
	var side:=gun.side
	var lo:=Vector2i((p-Vector2.ONE*radius)/gun.CELL)
	var hi:=Vector2i((p+Vector2.ONE*radius)/gun.CELL)
	for key in gun.occupied[team]:
		var x:int=key%side
		var y:int=key/side
		if x<lo.x or x>hi.x or y<lo.y or y>hi.y: continue
		for v:Squad in gun.bins[team][key]:
			if not observed(v,b.time): continue
			var d:=p.distance_squared_to(v.pos)
			if d>radius*radius: continue
			var j:=0 if v.people.foot else (3 if v.role==2 else 6)
			if d>=gap[j+2]: continue
			var i:=j+2
			while i>j and gap[i-1]>d:
				result[i]=result[i-1]
				gap[i]=gap[i-1]
				i-=1
			result[i]=v
			gap[i]=d
	return result

# Use only a reported type and facing to estimate the match. Never ask
# about a hostile crew, magazine, current fire order or remaining panels.
static func weapon(b,u:Squad,v:Squad,mask:int,d:float,origin:=Vector2.INF) -> int:
	var slot:=-1
	var highest:=0.
	for i in u.model.weapons.size():
		if not (mask&(1<<i)): continue
		var w:Dictionary=u.model.weapons[i]
		if w.get("air_only",false) or w.min>d or w.vs[v.protection]<=0.: continue
		if w.anti_tank and (v.protection==5 or (v.role==3 and u.at_rounds<=1 and not (u.response>=b.time and v.id==u.source))): continue
		var effect:float=w.vs[v.protection]*w.damage
		if not v.people.foot:
			var plate:float=v.model.armour[Armour.face(v,origin if origin.is_finite() else u.pos,false)]
			if Armour.penetration(w,minf(d,w.range))<=.55*plate: continue
		if effect<.36: continue
		# The first useful weapon determines the approach. Individual
		# shooters still pick their own targets, aim points and release times.
		var value:float=minf(w.range,d)+minf(24.,effect)
		if value>highest:
			highest=value
			slot=i
	return slot

static func commit(b,g:Group,u:Squad,v:Squad,mode:int,duration:int,slot:=-1) -> Squad.Engagement:
	var action:=Action.new(mode,g,u,v,b.time+duration)
	action.slot=slot
	action.last_seen=b.time
	u.engagement=action
	if u.people.foot and mode in [Action.CLOSE,Action.FIRE] and not u.ride and not u.riding_car():
		# A momentary break in observation should not summon a new pickup
		# in the middle of a foot approach. Do not interrupt a real lift.
		u.remount_after=maxi(u.remount_after,b.time+40)
	if mode in [Action.FIRE,Action.SUPPORT]:
		u.hold_fire=false
		u.fire_site=null
		u.settle_until=-1
	if mode==Action.SUPPORT:
		u.covering_ally=-1
		u.cover_after=action.until+24
	return action

# The front of a squad can cross the range ring several seconds before
# its launcher. Brake for a living operator with a viable stationary shot,
# not for a map icon. Friendly clearance is checked again at release.
static func operator(b,u:Squad,v:Squad,slot:int) -> int:
	var w:Dictionary=u.model.weapons[slot]
	for j in u.people.health.size():
		if u.people.health[j]<=0. or (j==u.people.health.size()-1 and u.man_hold>=b.time): continue
		var channel:int=u.model.kits[j].find(float(slot))
		if channel<0 or u.people.reload_at[2*j+channel]>b.time+3: continue
		var start:=u.people.pos[j]
		var p:=v.pos
		if v.people.foot:
			p=b.weapons.member_target(b,start,v,w,u.id+j,0.,INF,0.,null,-1,3)
			if not p.is_finite(): continue
		if not Geometry.can_reach(b,u,v,w,start,p,j,false): continue
		var d:=start.distance_to(p)
		if Weapons.worthwhile(w,Weapons.hit_chance(b.map,v,w,start,p,d,1.),d): return j
	return -1

# If the known threat is still screened, the leading vehicle on that
# side takes the precaution first. A whole column should not unload
# merely because one flank reported a launcher beyond a treeline.
static func leads(g:Group,car:Squad,v:Squad) -> bool:
	if not car or g.tempo==Group.Tempo.CAREFUL: return true
	var gap:=car.pos.distance_to(v.pos)
	for other:Squad in g.units:
		if other==car or other.state or other.staging or other.hp<=0.: continue
		if other.people.foot:
			# Once a section is out on this flank, the next carrier is
			# not a new lead just because the first one is now empty.
			if other.ride or other.riding_car() or other.collecting_car() or other.garrison>=0: continue
			if other.pos.distance_squared_to(car.pos)<70.*70. and other.pos.distance_to(v.pos)<gap+30.: return false
		elif other.rider and not other.freight and other.pos.distance_to(v.pos)<gap-5.: return false
	return true

# An engaged friendly hull ahead can cover a short mounted bound.
# Stay behind it, never count a truck, scout, unseen target or damaged
# carrier as protection. Incoming fire and deployment always take priority.
static func screened(b,g:Group,car:Squad,v:Squad,reach:float) -> bool:
	if not car or car.role!=1 or not v or g.tempo==Group.Tempo.CAREFUL: return false
	var gap:=car.pos.distance_to(v.pos)
	if gap<=maxf(238.,reach+46.) or car.leg>=car.goals.size(): return false
	var axis:=car.pos.direction_to(v.pos)
	if axis.dot(car.pos.direction_to(car.goals[car.leg]))<.56: return false
	for other in g.units:
		if other==car or other.role not in [1,2] or other.aerial or other.defence or other.rider: continue
		if other.hp<.4*other.model.hp or other.state or other.staging: continue
		var delta:Vector2=other.pos-car.pos
		if delta.dot(axis)<24. or absf(delta.cross(axis))>64. or delta.length_squared()>215.*215.: continue
		if other.sight_id==v.id and other.sight_tick>=b.time-3 and b.time-other.last_shot<=24: return true
	return false

static func foot(b,g:Group,u:Squad):
	var car:Squad=u.ride.get_ref() if u.ride else null
	if car and (car.freight or car.state): return
	var aboard:=car!=null or u.riding_car() or u.collecting_car()
	var bearer:=car if car and not u.boarding else u
	var danger:Squad
	var priority:=0.
	var target:Squad
	var slot:=-1
	var best:=-INF
	var clear:=false
	var gap:=INF
	var near:=false
	var car_exposed:=false
	var warned:Squad
	var goal:=u.goals[u.leg]
	var axis:=u.pos.direction_to(goal)
	var mask:int=b.defilade.ready(u,b.data.units.size(),true).mask
	for v:Squad in contacts(b,u):
		if not v: continue
		var d:=u.pos.distance_to(v.pos)
		var valid:=weapon(b,u,v,mask,d)
		var threat:float=b.Defilade.danger(v,bearer,d)
		if d<=83.: near=true
		var ray:=Geometry.visible(b,u.pos,u,v)
		# A known anti-armour team overlooking the next part of the route
		# is reason to leave the carrier while the screen still holds.
		# Only current reports count. This does not authorize a shot.
		if aboard and not ray and v.people.foot and threat>6. and g.tempo!=Group.Tempo.PRESSURE \
				and d<=u.model.sight*b.map.visibility and (v.pos-u.pos).dot(axis)>0. \
				and Geometry2D.get_closest_point_to_segment(v.pos,u.pos,goal).distance_squared_to(v.pos)<95.*95. \
				and leads(g,car,v):
			warned=v
		# An exposed squad car is easier to identify than a walking squad.
		# Check the proposed pickup before it briefly reveals all passengers.
		if ray and threat>0. and not car and d<=v.model.sight*b.map.visibility: car_exposed=true
		# Estimate exposure on the next upright step. Otherwise going low
		# just outside recognition range makes the squad stand up again.
		var closing_armor:bool=valid>=0 and not v.people.foot and u.model.weapons[valid].anti_tank \
				and d<=minf(v.model.sight*b.map.visibility,Geometry.RESOLUTION[1]+10.)
		if ray and threat>priority and (aboard or closing_armor or Geometry.identifies(b,v,u)):
			priority=threat
			danger=v
		if valid<0: continue
		var w:Dictionary=u.model.weapons[valid]
		var fire:bool=ray and d<=w.range
		var forward:float=axis.dot(u.pos.direction_to(v.pos))
		var edge:bool=d<w.range+23. and forward>.02 and goal.distance_to(u.pos)>36.
		if not edge and not fire and (forward<.20 or goal.distance_to(v.pos)>d+8. and forward<.58): continue
		if d>w.range+u.pos.distance_to(goal)+12.: continue
		var score:float=2.4*float(fire)+.50*float(ray)+forward-.004*d
		if v.people.foot: score+=.48
		# Prefer deploying the team's long weapon while its target is
		# exposed. Sidearms can still engage nearby infantry independently.
		if fire and w.kind=="missile": score+=1.85
		if v.id==u.source and u.response>=b.time: score+=.82
		if score<=best: continue
		best=score
		target=v
		slot=valid
		clear=ray
		gap=d
	if car_exposed and u.car:
		u.car.ready=maxi(u.car.ready,b.time+16)
	if not target and not danger and not warned: return
	var reach:float=u.model.weapons[slot].range if target else 0.
	var useful:=clear and gap<=reach
	var launcher:bool=target!=null and u.model.weapons[slot].anti_tank
	var imminent:=target!=null and gap<reach+26.
	var exposed:bool=b.time-bearer.incoming<=12 or b.time-bearer.last_hit<=12
	if u.boarding:
		# A reservation is not armour. If a firing opportunity opens
		# while the vehicle is on the way, give the section its legs back.
		if useful or imminent or near or exposed or (danger and Geometry.identifies(b,danger,u)):
			b.transport.release(b,u,car,false)
			u.review_at=b.time+1
		return
	if aboard:
		# A carrier's long-range shot is not a hit on its passengers. Keep
		# a safe ride only until the squad has a useful lane, a nearby
		# approach on foot, or the hull comes under actual threat.
		var shield:=screened(b,g,car,danger,reach)
		var at_cover:bool=b.map.sheltered(u.pos) and ((danger!=null and not shield) or imminent)
		var unsafe:bool=near or exposed or at_cover or car_exposed or warned!=null or bearer.avoid_until>=b.time
		if car and car.hp<.7*car.model.hp: unsafe=true
		if danger and not shield and (not car or danger.role==2 or priority>6.): unsafe=true
		if not unsafe and not useful and (not imminent or not clear):
			commit(b,g,u,target if target else danger,Action.RIDE,3,slot)
			if car: u.ride_review=b.time+18
			return
		# Rebuild the route from the real exit position on the next pass.
		commit(b,g,u,warned if warned else (target if target else danger),Action.CLOSE,6,slot)
		u.review_at=b.time+1
		return
	var man:=-1
	if clear and gap<=reach+6. and b.time>=u.bound_after and (launcher or gap<=reach*.96 or u.incoming>=b.time-10):
		man=operator(b,u,target,slot)
	if man>=0:
		var duration:int=[17,11,6][g.tempo]
		var volley:=commit(b,g,u,target,Action.FIRE,duration,slot)
		volley.gunner=man
		volley.low=launcher
		u.bound_after=b.time+duration+[19,30,42][g.tempo]
		if u.concealment: b.Defilade.reset(u)
		return
	# Outside walking distance leave room for a real lift. A team without a
	# working armour weapon can still move along protected ground.
	if not imminent and not danger and (not target or gap>reach+114.): return
	var contact:=target if target else danger
	var task:=commit(b,g,u,contact,Action.CLOSE,21,slot)
	# Cross the last exposed stretch low. This costs actual travel speed,
	# and firing gives the position away even when the squad stays low.
	var margin:=122. if launcher else 74.
	task.low=(not useful or launcher) and (danger!=null or exposed) and (gap<=reach+margin or exposed) and g.tempo!=Group.Tempo.PRESSURE
	if not useful and (not target or gap<=reach+156. or danger):
		Route.choose(b,g,u,contact,danger if danger else contact,task)
	if not target and not task.covered and not task.low:
		u.disengage(b.time+16)
		return
	if not task.marks.is_empty() or task.covered or task.low:
		if u.concealment: b.Defilade.reset(u)
	u.review_at=b.time+10+u.id%4

# Only one available, sighted gun pauses at a time. Others keep advancing.
# An existing lock has passed normal arc, crew, safety and muzzle checks.
static func support(b,g:Group):
	var gun:Squad
	var buddy:Squad
	var victim:Squad
	var best:=-INF
	for u:Squad in g.units:
		if u.role not in [1,2] or u.defence or u.aerial or u.rider or u.engagement or u.fire_site: continue
		if not eligible(b,u) or u.avoid_until>=b.time or b.time<u.cover_after or u.incoming>=b.time-5: continue
		if u.pos.distance_squared_to(u.goals[u.leg])<40.*40. or u.hp<u.model.hp*.48: continue
		if not u.locked or u.sight_tick<b.time-2 or u.sight_slot<0: continue
		var v:Squad=u.locked.get_ref()
		if not observed(v,b.time) or u.cooldown[u.sight_slot]>1.2: continue
		var d:=u.pos.distance_to(v.pos)
		var w:Dictionary=u.model.weapons[u.sight_slot]
		if d<75. or not b.weapons.can_engage(b,u,v,w,d) or not Geometry.visible(b,u.pos,u,v): continue
		for foot:Squad in g.units:
			if not foot.engagement or foot.engagement.mode!=Action.CLOSE or foot.ride or foot.riding_car(): continue
			if foot.state or foot.hp<=0. or foot.garrison>=0 or foot.house_goal>=0: continue
			var gap:=foot.pos.distance_to(u.pos)
			if gap>155. or foot.pos.distance_to(v.pos)+120.<d: continue
			var score:=float(u.role==2)+float(foot.incoming>=b.time-10)+minf(d,320.)*.002-gap*.004
			if score<=best: continue
			best=score
			gun=u
			victim=v
			buddy=foot
	if gun:
		var hold:int=[35,23,9][g.tempo]
		var action:=commit(b,g,gun,victim,Action.SUPPORT,hold,gun.sight_slot)
		action.partner=weakref(buddy)

static func valid(b,g:Group,u:Squad) -> bool:
	var task:=u.engagement
	if task.order!=g.order_id or task.leg!=u.leg or task.until<=b.time: return false
	var v:Squad=task.target.get_ref() if task.target else null
	if not observed(v,b.time):
		# Retain only the short, already surveyed walk through cover. Do
		# not update it from a hidden unit or grant firing permission.
		return task.mode==Action.CLOSE and task.covered and not task.marks.is_empty() and b.time-task.last_seen<=35
	task.last_seen=b.time
	if task.mode==Action.RIDE:
		return (u.embarked() or u.riding_car() or u.collecting_car()) and u.incoming<b.time-8
	if task.mode==Action.SUPPORT:
		var ally:Squad=task.partner.get_ref()
		return ally and eligible(b,ally) and ally.engagement and ally.engagement.mode==Action.CLOSE \
			and not u.rider and u.incoming<b.time-5 and u.avoid_until<b.time and u.sight_tick>=b.time-2 \
			and u.sight_id==v.id and b.weapons.can_engage(b,u,v,u.model.weapons[task.slot],u.pos.distance_to(v.pos)) \
			and Geometry.visible(b,u.pos,u,v)
	if task.mode==Action.FIRE:
		if u.ride or u.riding_car() or u.avoid_until>b.time or u.people.health[task.gunner]<=0.: return false
		var w:Dictionary=u.model.weapons[task.slot]
		return u.can_fire(w) and Route.ray(b,u,v,w,u.people.pos[task.gunner])
	if b.time<u.review_at: return true
	if task.marks.is_empty() or v.pos.distance_squared_to(task.focus)>26.*26.: return false
	if task.slot>=0:
		var w:Dictionary=u.model.weapons[task.slot]
		if not u.can_fire(w) or Route.ray(b,u,v,w,u.pos): return false
	u.review_at=b.time+7
	return true

static func plan(b,g:Group):
	if g.mode!=b.ADVANCE or g.retreat or g.disbanding: return
	if b.time%5==0: g.review_road(b.time)
	var release:bool=g.release_until>=b.time or g.spear!=null or not b.tactics or not b.tactics.enabled[g.team]
	var contact:bool=not b.weapons.occupied[1-g.team].is_empty()
	var escort:=false
	var closing:=false
	for u:Squad in g.units:
		if not u.people.foot and not u.engagement: continue
		if release or not eligible(b,u):
			if u.engagement: u.disengage()
			continue
		if u.engagement and not valid(b,g,u): u.disengage()
		if u.people.foot and contact and not u.engagement and b.time>=u.review_at:
			u.review_at=b.time+5+u.id%3
			foot(b,g,u)
		if not u.engagement: continue
		if u.engagement.mode==Action.SUPPORT: escort=true
		if u.engagement.mode==Action.CLOSE: closing=true
	if not escort and closing and contact and (b.time+g.id)%3==0: support(b,g)
