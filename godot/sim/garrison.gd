extends RefCounted
# One small-arms squad per intact house. Claims expire if the squad cannot
# reach the door. Service buildings, bridges, burning houses and ruins never host.
const Geometry=preload("res://sim/fire_geometry.gd")
const COVER_TICKS:=30
const SETTLE_TICKS:=15
const SETTLE_RADIUS:=32.
var claims:={}
var entries:=[0,0]
var evacuations:=[0,0]
const COLLAPSE:={"kind":"collapse","indirect":true,"damage":1.,"vs":[1.,1.,1.,1.,1.,1.]}

static func reduction(stage:int,kind:String) -> float:
	var base:=.27
	match kind:
		"cannon","auto","light": base=.19
		"shell","bomb","rocket","missile": base=.48
	return lerpf(base,1.,[0.,.2,.55,1.][clampi(stage,0,3)])

func suitable(b,id:int) -> bool:
	var props=b.environment.props
	return id>=0 and props.kind[id]==props.HOUSE and props.stage[id]<3 and not b.environment.fires.has(id) and b.map.tiles[props.cells[id]]!=5

func unclaimed(id:int) -> bool:
	if not claims.has(id): return true
	var occupant=claims[id].get_ref()
	if occupant==null or occupant.hp<=0. or (occupant.house_goal!=id and occupant.garrison!=id):
		claims.erase(id)
		return true
	return false

static func door(b,u,id:int) -> Vector2:
	var r:Rect2=b.map.structures.boxes[id].grow(.92)
	var c:=r.get_center()
	var best:=Vector2.INF
	var cost:=INF
	for p:Vector2 in [Vector2(c.x,r.position.y),Vector2(r.end.x,c.y),Vector2(c.x,r.end.y),Vector2(r.position.x,c.y)]:
		p=b.map.structures.world_point(id,p)
		if p!=p.clampf(1.,b.map.extent-1.) or not b.map.passable(p,p,false): continue
		var d:=p.distance_to(u.pos)
		if not b.map.passable(u.pos,p,u.swim): d+=13.
		if d<cost:
			best=p
			cost=d
	return best

func destination(b,p:Vector2) -> int:
	if b.map.structures.bins.is_empty(): return -1
	var id:=int(b.map.structures.first(p,p).y)
	return id if suitable(b,id) else -1

static func nearest(g,p:Vector2,id:int):
	var winner=null
	var best:=INF
	for unit in g.units:
		if not unit.people.foot or unit.hp<=0. or unit.state: continue
		if unit.garrison==id: return unit
		var distance:float=unit.pos.distance_squared_to(p)
		if distance<best:
			best=distance
			winner=unit
	return winner

# Multi-group MOVE normally fans out around slot zero. Give that slot to
# the nearest available infantry, even when armour was selected first.
# Pending infantry count only if no deployed squad can take the order.
func prioritize(b,groups:Array,p:Vector2):
	var id:=destination(b,p)
	if id<0: return
	var lead=null
	var pending=null
	var best:=INF
	for group in groups:
		var unit=nearest(group,p,id)
		if unit:
			var distance:float=-1. if unit.garrison==id else unit.pos.distance_squared_to(p)
			if distance<best:
				best=distance
				lead=group
		elif not pending:
			for ticket in group.arrivals:
				if b.data.units[ticket.sku].k==0:
					pending=group
					break
	if not lead: lead=pending
	if lead and lead!=groups[0]:
		groups.erase(lead)
		groups.push_front(lead)

# The slot is an order, never a remote reservation. Only squads near an
# entrance can claim it, and another team may arrive first.
func direct(b,g):
	g.settled_since=-1
	g.shelter_id=-1
	g.shelter_squad=-1
	if g.mode!=b.MOVE or g.line.is_empty(): return
	var p:Vector2=g.line[-1]
	g.shelter_id=destination(b,p)
	if g.shelter_id<0: return
	var unit=nearest(g,p,g.shelter_id)
	if unit:
		g.shelter_squad=unit.id
		unit.house_after=0

# An ADVANCE can borrow a firing position from a reported contact.
# Evaluate the actual window height, living loadout and the other house
# (if any). A wall between the buildings still blocks the shot.
static func window(b,u,id:int,contacts:Array,mask:int) -> float:
	var p:Vector2=b.environment.props.pos[id]
	var quality:=-INF
	var floor_height:float=b.map.altitude(p)+3.25
	for v in contacts:
		if not v: continue
		var d:float=p.distance_to(v.pos)
		var slot:int=b.Assault.weapon(b,u,v,mask,d,p)
		if slot<0: continue
		var w:Dictionary=u.model.weapons[slot]
		if d>w.range: continue
		var height:=Geometry.height(v)
		if not Geometry.within_arc(u,w,d,b.map.altitude(v.pos)+height-floor_height): continue
		if not b.map.clear(p,v.pos,true,id,v.garrison,3.25,height): continue
		# Prefer the subject of the current exchange and enough range to
		# keep the lane when the enemy takes a few steps back.
		var score:=5.*clampf(1.-d/w.range,0.,1.)
		if v.id==u.source and u.response>=b.time: score+=6.
		if w.anti_tank: score+=3.
		quality=maxf(quality,score)
	return quality

# The whole formation need not have halted before one squad reaches its
# assigned end of the line. Do not divert an intermediate route leg.
static func field_post(b,g,u,temporary:bool) -> bool:
	if g.mode!=b.ADVANCE or g.spear or g.release_until>=b.time or u.force_move_until>b.time: return false
	if not b.tactics or not b.tactics.enabled[g.team] or u.rejoin_idle: return false
	if temporary:
		if u.engagement and u.engagement.mode==u.Engagement.FIRE: return false
		if b.weapons.occupied[1-u.team].is_empty() and b.time-u.last_hit>20: return false
		if u.leg>=u.goals.size() or u.goals[u.leg].distance_squared_to(u.pos)<9.: return false
	return true

# Count arrivals, not low speed. A traffic jam, a firing pause or a column
# waiting at a bend must never turn an unfinished march into a garrison.
static func observe_stop(b,g):
	if g.retreat or b.map.structures.bins.is_empty():
		g.settled_since=-1
		return
	var present:=0
	var stopped:=0
	for u in g.units:
		if u.hp<=0 or u.staging or u.state or u.aerial or u.role>=4 or u.ride: continue
		present+=1
		if u.leg>=u.goals.size() and (not u.moving or u.house_goal>=0): stopped+=1
	if stopped*2<=present: g.settled_since=-1
	elif g.settled_since<0: g.settled_since=b.time

static func same_sector(b,end:Vector2,post:Vector2) -> bool:
	for i in b.points.size():
		if not b.point_masks[i]: continue
		var p:Vector2=b.points[i]
		if b.sectors.contains(i,end-p) and not b.sectors.contains(i,post-p): return false
	return true

# Choose one extra firing post along an AI advance. Squad-level cover
# choices below still work for both human and computer orders.
const POST_FIRE:=75
const POST_WATCH:=125

static func automated(b,g) -> bool:
	return g.mode==b.ADVANCE and g.plan_order==g.order_id and (g.allied_ai or b.pilot[g.team])

static func unsafe_post(b,p:Vector2) -> bool:
	for channel in [b.support,b.ally_support]:
		if not channel: continue
		for strike in channel.nukes:
			if strike.due>=b.time and strike.impact<0 and p.distance_to(strike.target)<=b.ranges.edge+35.:
				return true
	return false

# Before a target actually enters range, watch a public objective or a
# clear stretch ahead of a reported contact. This does not grant a shot.
static func watches_lane(b,u,id:int,point:Vector2,contacts:Array,mask:int) -> bool:
	var p:Vector2=b.environment.props.pos[id]
	var reach:float=minf(192.,u.model.directRange)
	if p.distance_squared_to(point)<=reach*reach and b.map.clear(p,point,true,id,-1,3.25,1.48): return true
	var forward:Vector2=u.pos.direction_to(u.goals[-1])
	for v in contacts:
		if not v or v.pos.distance_squared_to(p)>365.*365. or (v.pos-p).dot(forward)<=0.: continue
		if b.Assault.weapon(b,u,v,mask,p.distance_to(v.pos),p)<0: continue
		var approach:Vector2=p.move_toward(v.pos,reach*.74)
		if b.map.clear(p,approach,true,id,-1,3.25,1.48): return true
	return false

static func passing(b,g,u,point:Vector2) -> bool:
	if not u.people.foot or u.staging or u.state or u.hp<=0. or u.leg!=u.goals.size()-1: return false
	if u.resume_order or u.avoid_until>b.time or u.crash_until>=b.time or u.boarding: return false
	if u.house_order==g.order_id or u.house_goal>=0 or u.garrison>=0: return false
	if not field_post(b,g,u,false) or b.map.tiles[b.map.index(u.pos)]==5: return false
	if u.engagement and u.engagement.mode==u.Engagement.FIRE: return false
	if u.ride:
		var car=u.ride.get_ref()
		if not car or car.freight or car.state: return false
	return u.pos.distance_squared_to(point)<=310.*310. or u.pos.distance_squared_to(u.goals[-1])<=128.*128. \
		or u.deploying() or u.incoming>=b.time-40

func overwatch(b,g):
	if not automated(b,g) or g.retreat or g.cut: return
	if g.objective<0 or not b.point_masks[g.objective] or b.map.structures.bins.is_empty(): return
	if g.tempo==b.Group.Tempo.PRESSURE or (b.time+g.id)%6!=0: return
	var active:=0
	for u in g.units:
		if u.staging or u.state or u.hp<=0. or u.role>=4 or u.aerial or u.defence: continue
		if u.people.foot and u.house_order==g.order_id and (u.house_goal>=0 or u.garrison>=0): return
		active+=1
	var point:Vector2=b.points[g.objective]
	var best:=-INF
	var unit=null
	var house:=-1
	var gate:=Vector2.INF
	var dwell:=-1
	var prior:=0.
	var observation:=PackedFloat32Array()
	var field:bool=b.field_policy.enabled()
	for u in g.units:
		if not passing(b,g,u,point): continue
		var goal:Vector2=u.goals[-1]
		var mask:=-1
		var contacts:=[]
		# A known firing lane can justify a longer approach than an
		# empty watch. Reserve time for the last soldier at the door.
		var step:float=b.Pace.foot_step(b,u,u.pos)
		var reach:=clampf(step*235.,23.,42.) if field else 23.
		var radius:=maxf(32.,reach+6.)
		for id:int in b.map.structures.nearby(u.pos,radius):
			var p:Vector2=b.environment.props.pos[id]
			var gap:=p.distance_squared_to(u.pos)
			if gap>radius*radius or not suitable(b,id) or not unclaimed(id) or unsafe_post(b,p): continue
			var end:bool=p.distance_squared_to(goal)<=38.*38. and same_sector(b,goal,p)
			if not end and (active<3 or p.distance_to(goal)>u.pos.distance_to(goal)+6.): continue
			if g.plan_screen.is_finite() and b.sectors.contains(g.objective,p-point): continue
			if mask<0:
				mask=b.defilade.ready(u,b.data.units.size(),true).mask
				if mask==0: break
				contacts=b.Assault.contacts(b,u)
			var aim:=window(b,u,id,contacts,mask)
			var has_shot:=is_finite(aim)
			if not has_shot and (gap>32.*32. or not watches_lane(b,u,id,point,contacts,mask)): continue
			var entrance:=door(b,u,id)
			if not entrance.is_finite() or not b.map.passable(u.pos,entrance,u.swim,u.clearance): continue
			var walk:float=u.pos.distance_to(entrance)
			if not end and walk>(reach if has_shot else 23.): continue
			if gap>32.*32. and walk>reach: continue
			var x:=PackedFloat32Array([1.,float(has_shot),float(end),minf(1.,walk/24.),
				float(u.ride!=null or u.riding_car()),float(u.incoming>=b.time-40),minf(1.,active/8.),
				minf(1.,p.distance_to(point)/310.),float(u.model.id==6),minf(1.,b.environment.props.stage[id]*.5)])
			var preference:float=b.infantry.post(g.id,x)
			if not field and preference<0.: continue
			# A viable shot takes precedence over an empty observation
			# post. Within each tier prefer the paired policy's nominees.
			var score:float=preference+(20.+aim if has_shot else 0.)-walk/24.
			if preference<0.: score-=5.
			if score<=best: continue
			best=score
			if field:
				prior=preference
				observation=x
				observation.append_array(PackedFloat32Array([
					minf(1.,walk/maxf(.01,step*235.)),clampf(aim/10.,0.,1.) if has_shot else 0.,
					float(b.owner[g.objective]==1-g.team or b.presence[g.objective]==3),
					float(g.plan_screen.is_finite())]))
			unit=u
			house=id
			gate=entrance
			dwell=-1 if end else (POST_FIRE if has_shot else POST_WATCH)
	if not unit: return
	if field and not b.field_policy.window(b,g,unit,observation,prior): return
	if unit.ride:
		b.transport.release(b,unit,unit.ride.get_ref(),false)
		if unit.ride: return
	elif unit.riding_car() or unit.collecting_car():
		unit.car.dismount(b,unit)
	claim(b,g,unit,house,gate,dwell>=0,dwell)

func reserve(b,g,u):
	if b.map.structures.bins.is_empty() or u.house_after>b.time: return
	var directed:bool=g.mode==b.MOVE and g.shelter_id>=0 and g.shelter_squad==u.id
	if not directed and (u.resume_order or u.avoid_until>b.time): return
	var end:Vector2=u.pos
	var radius:=SETTLE_RADIUS
	var temporary:=false
	var tactical:=false
	var settling:=false
	if directed:
		end=g.line[-1]
		if u.pos.distance_squared_to(u.goals[-1] if not u.goals.is_empty() else end)>625.: return
		radius=13.
	elif u.leg<u.goals.size():
		if not field_post(b,g,u,true): return
		tactical=true
		var dest:Vector2=u.goals[u.leg]
		settling=u.leg==u.goals.size()-1 and u.pos.distance_squared_to(dest)<42.*42. and g.tempo!=b.Group.Tempo.PRESSURE
		temporary=not settling
		if settling:
			end=dest
			radius=22.
		else:
			radius=[48.,40.,22.][g.tempo]
	elif not u.moving and not u.goals.is_empty() and field_post(b,g,u,false):
		tactical=true
		radius=26.
	elif g.settled_since<0 or b.time-g.settled_since<SETTLE_TICKS or u.moving:
		return
	u.house_after=b.time+10+u.id%4
	var best:=INF
	var best_id:=-1
	var gate:=Vector2.INF
	var options:Array=b.map.structures.nearby(end,radius)
	if options.is_empty(): return
	var contacts:Array=[]
	var mask:=-1
	var under_fire:bool=b.time-maxi(u.last_hit,u.incoming)<20
	for id:int in options:
		if id==g.shelter_id and g.shelter_squad>=0 and not directed: continue
		if temporary and u.house_order==g.order_id and id==u.passed_house: continue
		if not suitable(b,id) or not unclaimed(id): continue
		var props=b.environment.props
		var p:Vector2=props.pos[id]
		var distance:=p.distance_to(end)
		if distance>radius: continue
		if automated(b,g) and unsafe_post(b,p): continue
		if tactical and not temporary and not same_sector(b,end,p): continue
		if settling:
			if u.pos.distance_squared_to(p)>46.*46. or u.pos.distance_squared_to(p)>4.+u.pos.distance_squared_to(end)*1.5: continue
		var score:float=distance+.35*p.distance_to(u.pos)+props.stage[id]*4.
		if directed and id==g.shelter_id: score=-1.
		if tactical:
			if temporary:
				var goal:Vector2=u.goals[u.leg]
				if p.distance_to(goal)>u.pos.distance_to(goal)+4. or (p-u.pos).dot(u.pos.direction_to(goal))< -2.: continue
			if mask<0:
				contacts=b.Assault.contacts(b,u)
				mask=b.defilade.ready(u,b.data.units.size(),true).mask
			var aim:=window(b,u,id,contacts,mask)
			if is_finite(aim): score-=60.+aim
			elif temporary and (not under_fire or distance>16.): continue
		if score>=best: continue
		var entrance:=door(b,u,id)
		if not entrance.is_finite(): continue
		if (temporary or settling) and not b.map.passable(u.pos,entrance,u.swim,u.clearance): continue
		gate=entrance
		best=score
		best_id=id
	if best_id<0: return
	claim(b,g,u,best_id,gate,temporary)

func claim(b,g,u,best_id:int,gate:Vector2,temporary:bool,dwell:=COVER_TICKS):
	u.disengage()
	u.house_goal=best_id
	# Duration while approaching, absolute deadline once inside.
	u.house_cover_until=dwell if temporary else -1
	u.house_order=g.order_id
	u.house_gate=gate
	u.house_timeout=b.time+150
	# A directed AT section can need more than 30 s just to walk the
	# final 50 m. Allow time for the last soldier to reach the door.
	# Keep incidental cover claims short and bound blocked approaches.
	if temporary or g.mode==b.ADVANCE or (g.mode==b.MOVE and g.shelter_squad==u.id and g.shelter_id==best_id):
		var step:float=b.Pace.foot_step(b,u,u.pos)
		var travel:=ceili(u.pos.distance_to(gate)/maxf(.01,step))
		u.house_timeout=b.time+clampi(travel+25,150,300)
	claims[best_id]=weakref(u)
	u.fire_site=null
	u.fire_window.x=-1
	u.people.guard.fill(0)
	u.people.shelter.fill(Vector2.INF)
	u.route.clear()
	u.hold_fire=false

func cancel(b,u):
	if u.house_goal>=0: claims.erase(u.house_goal)
	u.house_goal=-1
	u.house_cover_until=-1
	u.house_after=b.time+12
	u.route.clear()

func enter(b,u):
	var id:int=u.house_goal
	var rect:Rect2=b.map.structures.boxes[id]
	u.house_goal=-1
	u.garrison=id
	u.pos=rect.get_center()
	u.prev=u.pos
	u.before=u.pos
	u.route.clear()
	if u.house_cover_until>=0:
		# A firing post has its own deadline. Time spent walking to the
		# door does not come out of the time available to use it.
		u.house_cover_until+=b.time
		u.house_timeout=b.time+[180,125,65][b.groups[u.group].tempo]
	else: u.leg=u.goals.size()
	u.moving=false
	u.avoid_until=-1
	u.search_at=0
	u.hold_fire=false
	entries[u.team]+=1
	var team=u.people
	for j in team.pos.size():
		var angle:float=TAU*(j+.5)/team.pos.size()
		var side:=Vector2.from_angle(angle)
		var p:Vector2=u.pos+side*rect.size*.42/maxf(absf(side.x),absf(side.y))
		p=b.map.structures.world_point(id,p)
		angle+=b.environment.props.yaw[id]
		team.pos[j]=p
		team.prev[j]=p
		team.before[j]=p
		team.facing[j]=angle
		team.old_face[j]=angle
		team.last_face[j]=angle

func leave(b,u,fallen:=false,attacker=null,team:=-1):
	if u.garrison<0: return
	var from:Vector2=u.pos
	claims.erase(u.garrison)
	if u.house_cover_until>=0: u.passed_house=u.garrison
	u.garrison=-1
	u.house_cover_until=-1
	u.house_after=b.time+28
	u.route.clear()
	u.retry=0
	u.pos=b.map.safe_point(u.house_gate,false)
	u.prev=u.pos
	u.before=u.pos
	u.search_at=0
	var squad=u.people
	for j in squad.pos.size():
		var p:Vector2=(u.pos+Vector2.from_angle(j*2.4)*(.55+.26*j)).clampf(1.,b.map.extent-1.)
		if not b.map.passable(u.pos,p,false): p=u.pos
		squad.pos[j]=p
		squad.prev[j]=p
		squad.before[j]=p
		if fallen and squad.health[j]>0.:
			var injury:float=squad.max_hp*b.rng.randf_range(.23,.7)
			b.weapons.damage(b,u,COLLAPSE,attacker,p,injury,j,Vector2.INF,team)
	if fallen:
		evacuations[u.team]+=1
		b.weapons.relocate_contact(b,u,from)

func flush(b,attacker=null,team:=-1):
	for id:int in b.environment.fallen:
		if unclaimed(id): continue
		var u=claims[id].get_ref()
		if u.garrison==id: leave(b,u,true,attacker,team)
		else: cancel(b,u)
	b.environment.fallen.clear()

func prepare(b,g,u):
	if not u.people.foot or u.ride!=null or u.hp<=0.: return
	var eligible:bool=not g.retreat and u.state==0
	var id:int=maxi(u.garrison,u.house_goal)
	if id>=0:
		if (u.resume_order or g.release_until>=b.time) and u.house_cover_until>=0: eligible=false
		var changed:bool=g.order_id!=u.house_order
		if changed and (g.mode==b.HOLD or (g.mode==b.MOVE and not g.line.is_empty() and b.map.structures.contains(id,g.line[-1]))):
			u.house_order=g.order_id
			u.house_cover_until=-1
			changed=false
		if u.garrison>=0 and u.house_cover_until>=0:
			# Only an actual exchange, not a shared or stale marker, can
			# extend a temporary stay. Keep the unfinished leg on departure.
			u.house_cover_until=maxi(u.house_cover_until,u.last_clash+COVER_TICKS)
			if b.time>=mini(u.house_cover_until,u.house_timeout): eligible=false
		if automated(b,g) and unsafe_post(b,b.environment.props.pos[id]): eligible=false
		if not eligible or changed or not suitable(b,id) or (u.house_goal>=0 and b.time>u.house_timeout):
			if u.garrison>=0: leave(b,u,b.environment.props.stage[id]==3)
			else: cancel(b,u)
	elif eligible: reserve(b,g,u)

func approach(b,u):
	if u.pos.distance_to(u.house_gate)<.56:
		for j in u.people.health.size():
			if u.people.health[j]>0. and u.people.pos[j].distance_to(u.house_gate)>3.4: return
		enter(b,u)
		return
	if u.route.is_empty():
		u.route=b.map.route(u.pos,u.house_gate,u.swim,u.clearance)
		u.waypoint=0
		if u.route.is_empty():
			if b.map.budget>0: cancel(b,u)
			return
	var dest:Vector2=u.route[u.waypoint]
	var p:Vector2=u.pos.move_toward(dest,b.Pace.foot_step(b,u,u.pos))
	if not b.map.passable(u.pos,p,u.swim):
		u.route.clear()
		return
	u.face=(dest-u.pos).angle()
	u.moving=u.pos!=p
	u.pos=p
	if p==dest:
		u.waypoint+=1
		if u.waypoint==u.route.size(): u.route.clear()
