extends RefCounted

# One existing APC/IFV carries one existing foot squad in its own group.
# No replacement entities, pooled ammunition or extra capture/vision sources.
const Group=preload("res://sim/battlegroup.gd")
const Squad=preload("res://sim/squad.gd")
const Weapons=preload("res://sim/weapons.gd")
const Rotation=preload("res://sim/rotation.gd")
const CARRIERS:=[1,8,9]
const LOAD_DISTANCE:=4.6
const START_DISTANCE:=78.
const DROP_DISTANCE:=28.
const RESCUE:={"kind":"bailout","indirect":true,"damage":1.,"vs":[1.,1.,1.,1.,1.,1.,1.]}
var pickups:=[0,0]
var drops:=[0,0]
var rescues:=[0,0]

static func near_entry(b,g,m:int,default_pos:Vector2) -> Vector2:
	var origin:=pair_origin(b,g,m,default_pos)
	if b.data.units[m].id==b.Catalog.HIND: return origin
	var foot:bool=b.data.units[m].k==0
	var best:=origin
	var space:=-1.
	var margin:float=b.Terrain.Structures.FOOT if foot else b.Terrain.Structures.HULL
	# New groups sharing the same entrance should not be born on top of
	# one another. Keep the edge coordinate and use a short strip of the gate.
	var nearby:=[]
	for v in b.living:
		if v.hp>0. and not v.aerial and not v.embarked() and absf(v.pos.x-origin.x)<8. and absf(v.pos.y-origin.y)<47.:
			nearby.append(v)
	for i in 15:
		var p:=origin
		if i: p.y+=(1. if i%2 else -1.)*((i+1)/2)*5.5
		if p.y<1. or p.y>b.map.extent-1. or not b.map.passable(p,p,false,margin): continue
		var clear:=1.
		for v in nearby:
			var gap:=5.2 if foot or v.people.foot else 4.8
			clear=minf(clear,p.distance_squared_to(v.pos)/(gap*gap))
		if clear>=1.: return p
		if clear>space:
			best=p
			space=clear
	return best

static func pair_origin(b,g,m:int,default_pos:Vector2) -> Vector2:
	if not g.mode in [b.HOLD,b.MOVE,b.ADVANCE,b.COLUMN]: return default_pos
	var id:int=b.data.units[m].id
	var foot:bool=b.data.units[m].k==0
	if not foot and not id in CARRIERS: return default_pos
	# Pack templates alternate carriers and their own passengers.
	for j in range(g.units.size()-1,-1,-1):
		var v=g.units[j]
		if v.state or v.hp<=0. or v.ride or v.rider or v.garrison>=0 or v.house_goal>=0: continue
		if (foot and not v.model.id in CARRIERS) or (not foot and not v.people.foot): continue
		# The last carrier of a dense wave may be pushed to the edge of
		# the deconfliction strip by near_entry (81 + 5 + 7 * 5.5).
		# Spawn its walkers on the same side before pairing, without
		# letting each new vehicle extend the entrance down the map.
		var strip:=125. if foot and v.staging else 81.
		if absf(v.pos.x-g.entry.x)>34. or absf(v.pos.y-g.entry.y)>strip: continue
		# Reinforcements always enter on the edge, never beside a distant carrier.
		# Give staged assault infantry a full gate interval. The 5.2-unit
		# pedestrian clearance in near_entry otherwise rejects this pair.
		var gap:=5.5 if foot and v.staging and g.mode==b.ADVANCE else 5.
		return Vector2(default_pos.x,clampf(v.pos.y+(-gap if foot else gap),2.,b.map.extent-2.))
	return default_pos

static func threatened(b,u:Squad) -> bool:
	if u.engaged_until>=b.time or u.contact_until>=b.time or b.time-u.last_clash<14 or u.avoid_until>=b.time: return true
	return nearby_contact(b,u)

static func nearby_contact(b,u:Squad) -> bool:
	var grid:Weapons=b.weapons
	var team:=1-u.team
	if grid.occupied[team].is_empty(): return false
	var reach:=77.
	var x0:=floori((u.pos.x-reach)/grid.CELL)
	var x1:=1+floori((u.pos.x+reach)/grid.CELL)
	var low:PackedInt32Array=grid.live_left[team]
	var high:PackedInt32Array=grid.live_right[team]
	for y in range(maxi(0,floori((u.pos.y-reach)/grid.CELL)),mini(grid.side,1+floori((u.pos.y+reach)/grid.CELL))):
		for x in range(maxi(low[y],x0),mini(high[y],x1)):
			for v:Squad in grid.bins[team][x+y*grid.side]:
				if v.hp>0. and v.seen>=b.time-1 and not v.embarked() and v.pos.distance_squared_to(u.pos)<reach*reach: return true
	return false

# New arrivals can have a real travel order even if the rest of the group
# is holding. Maintenance crews may join a ride only on their return trip.
# When the order changes, rotation updates the rendezvous on its next step.
static func en_route(g:Group,u:Squad) -> bool:
	return not u.staging and (u.state==Rotation.FRONT or (u.state==Rotation.RETURNING and u.saved_order==g.order_id)) and u.leg<u.goals.size()

static func available(b,g:Group,u:Squad) -> bool:
	if g.mode==b.ADVANCE and (u.deploying() or g.risky_pickup(u.pos,b.time)): return false
	return u.hp>0. and not u.deploying() and not u.riding_car() and not u.collecting_car() and en_route(g,u) and u.house_goal<0 and u.garrison<0 and not u.ride and not u.rider and u.remount_after<=b.time and u.pos.distance_squared_to(u.goals[-1])>START_DISTANCE*START_DISTANCE

static func exit_on_contact(b,u:Squad,car:Squad) -> bool:
	var g:Group=b.groups[u.group]
	if g.mode==b.ADVANCE and g.risky_pickup(car.pos,b.time): return true
	if u.boarding or g.mode!=b.ADVANCE or g.retreat or g.spear or u.state or car.state \
			or not b.tactics or not b.tactics.enabled[g.team]:
		return threatened(b,car)
	# A flank contact can be useful to the turret but outside the order
	# corridor for the passengers. No approach decision in that case is
	# intentional. Never mistake the turret's own shot for incoming fire.
	if u.deploying() or b.time-car.incoming<=12 or b.time-car.last_hit<=12: return true
	if car.avoid_until>=b.time or car.hp<.70*car.model.hp: return true
	if not u.engagement:
		# Only a fresh, harmless contact qualifies for this exception.
		# The turret can see further than the passengers' approach search.
		var track:Squad=car.locked.get_ref() if car.locked else null
		if not track or track.seen<b.time or track.hp<=0. or track.embarked() or car.sight_tick<b.time-2:
			# When the last exchange was our own shot, do not confuse
			# the recoil timer with an incoming round. Continue only the
			# already approved ride, with no inference about the lost target.
			if u.ride_review>=b.time and car.last_clash>car.incoming \
					and b.time-car.last_clash<=16 and car.sight_tick<=car.last_clash:
				return nearby_contact(b,car)
			return threatened(b,car)
		if b.Defilade.danger(track,car,track.pos.distance_to(car.pos))>0.: return true
	return nearby_contact(b,car)

# A distant pickup is slower than leaving in an already collected
# squad car. Keep the APC option on exposed routes and manual orders.
static func prefer_car(b,g:Group,u:Squad) -> bool:
	if g.mode!=b.ADVANCE or not g.car_lift or g.plan_order!=g.order_id: return false
	if not g.allied_ai and not b.pilot[g.team]: return false
	if not u.car or u.car.mode!=u.car.ESCORT or u.car.ready>b.time or g.exposed_car(u.pos,b.time): return false
	return u.pos.distance_squared_to(u.goals[-1])>u.car.RUN*u.car.RUN and u.car.collected(b,u)

func plan(b,g:Group):
	var pair_now:bool=not g.retreat and (b.time==1 or b.time%5==0)
	var idle:Array[Squad]=[]
	var walkers:Array[Squad]=[]
	for u:Squad in g.units:
		if u.ride:
			var car:Squad=u.ride.get_ref()
			if not car or car.hp<=0.:
				release(b,u,car,true)
				continue
			if car.freight:
				if g.retreat or car.state!=Rotation.RETURNING or car.saved_order!=g.order_id or not en_route(g,u) or threatened(b,car) or car.pos.distance_to(u.goals[-1])<=DROP_DISTANCE or car.pos.direction_to(u.goals[-1]).dot(car.pos.direction_to(car.delivery_point))<=0.:
					release(b,u,car,false)
				continue
			var stop:bool=g.retreat or not en_route(g,u) or not en_route(g,car) or car.hp<.42*car.model.hp
			if not stop:
				stop=car.pos.distance_squared_to(car.goals[-1])<DROP_DISTANCE*DROP_DISTANCE or (not u.goals.is_empty() and car.pos.distance_squared_to(u.goals[-1])<DROP_DISTANCE*DROP_DISTANCE)
			if not stop and not u.boarding:
				# Count net travel on every order, even when an advance or
				# column has no contacts. Shunting in place is not progress.
				var quiet_ride:bool=g.mode in [b.ADVANCE,b.COLUMN] and not (u.engagement or u.state or car.state)
				var queued:bool=car.regroup or car.cross_wait>=b.time-5
				if u.ride_origin.distance_squared_to(car.pos)>25. or (quiet_ride and queued):
					u.ride_origin=car.pos
					u.ride_check=b.time+85
				elif b.time>=u.ride_check and b.map.tiles[b.map.index(car.pos)]!=5:
					# Give an ordinary queue time to clear. Repeated attempts
					# to route round a blockage warrant an earlier dismount.
					if not quiet_ride or car.route_attempt>=2 or b.time>=u.ride_check+65:
						car.failed_lift_order=g.order_id
						stop=true
			if u.boarding and (b.time>u.rendezvous_until or threatened(b,u) or b.time-u.last_hit<=12): stop=true
			if stop or exit_on_contact(b,u,car):
				release(b,u,car,false)
		elif pair_now and available(b,g,u):
			if u.people.foot: walkers.append(u)
			elif u.model.id in CARRIERS and u.hp>=.65*u.model.hp and u.failed_lift_order!=g.order_id: idle.append(u)
	for car in idle:
		if walkers.is_empty(): break
		if threatened(b,car) or b.map.tiles[b.map.index(car.pos)]==5: continue
		var partner=null
		var best:=76.*76.
		for u in walkers:
			var dist:float=car.pos.distance_squared_to(u.pos)
			if dist>=best or threatened(b,u) or b.map.tiles[b.map.index(u.pos)]==5: continue
			if dist>18.*18. and prefer_car(b,g,u): continue
			# A service trip stores one rendezvous point, not the entire
			# ordered route. Don't skip intermediate column waypoints.
			if g.mode==b.COLUMN and (car.state or u.state): continue
			if car.pos.direction_to(car.goals[-1]).dot(u.pos.direction_to(u.goals[-1]))<.40: continue
			partner=u
			best=dist
		if partner==null: continue
		walkers.erase(partner)
		partner.ride=weakref(car)
		partner.boarding=true
		partner.rendezvous_until=b.time+105
		partner.people.guard.fill(0)
		partner.people.shelter.fill(Vector2.INF)
		partner.fire_site=null
		partner.route.clear()
		car.rider=weakref(partner)
		car.fire_site=null
		car.route.clear()
		car.shunt_left=0.
	hitch(b,g)

# A passing supply truck never enters the APC pickup state, stops to
# collect the last soldier, spends cargo or changes its freight route.
func hitch(b,g):
	if g.retreat: return
	for t:Squad in g.units:
		if not t.freight or t.state!=Rotation.RETURNING or t.rider or t.hp<=0 or t.leg>=t.goals.size() or t.saved_order!=g.order_id: continue
		var heading:=t.pos.direction_to(t.delivery_point)
		for u:Squad in g.units:
			if not u.people.foot or u.state or not available(b,g,u): continue
			# Do not skip a player-drawn bend. A column's final leg is safe.
			if g.mode==b.COLUMN and u.leg+1<u.goals.size(): continue
			if t.pos.distance_squared_to(u.pos)>7.*7. or heading.dot(u.pos.direction_to(u.goals[-1]))<.75: continue
			if threatened(b,t) or threatened(b,u) or not b.map.passable(t.pos,u.pos,false): continue
			t.rider=weakref(u)
			u.ride=weakref(t)
			u.boarding=false
			u.fire_site=null
			u.route.clear()
			u.locked=null
			u.seen=-1
			u.people.release()
			pickups[t.team]+=1
			sync(u,t)
			break

static func collecting(u:Squad) -> bool:
	if not u.rider: return false
	var walker=u.rider.get_ref()
	return walker!=null and walker.boarding

func pickup(b,car):
	var squad=car.rider.get_ref()
	if not squad or squad.hp<=0.:
		car.rider=null
		return
	var dist:float=car.pos.distance_to(squad.pos)
	if dist<=LOAD_DISTANCE and b.map.passable(car.pos,squad.pos,false,.08):
		for j in squad.people.health.size():
			if squad.people.health[j]>0. and squad.people.pos[j].distance_to(car.pos)>LOAD_DISTANCE+2.4: return
		squad.boarding=false
		squad.ride_origin=car.pos
		squad.ride_check=b.time+85
		squad.seen=-1
		squad.locked=null
		squad.hold_fire=false
		squad.contact_until=-1
		car.route.clear()
		car.retry=0
		pickups[car.team]+=1
		sync(squad,car)
		return
	if car.route.is_empty():
		car.route=b.map.route(car.pos,squad.pos,false,car.clearance)
		car.waypoint=0
		if car.route.is_empty():
			if b.map.budget>0: release(b,squad,car,false)
			return
	var dest:Vector2=car.route[car.waypoint]
	var k:int=b.map.index(car.pos)
	var speed:float=car.model.speed*car.speed[b.map.tiles[k]]*b.environment.mobility(k,false,car.tracked)/car.crew_delay()
	if speed<=0.: return
	if b.time<=car.yield_until: speed=minf(speed,2.75)
	speed=b.traffic.safe_speed(car,dest,minf(speed,dist*1.7),b.DT)
	b.Drive.advance(car,b.map,dest,speed,b.DT)
	if car.pos.distance_squared_to(dest)<.0001:
		car.waypoint+=1
		if car.waypoint>=car.route.size(): car.route.clear()

# A building entrance or alley can be reachable by a foot squad alone.
# Look for a dry staging point on the last leg and verify both routes.
# Never bypass a player-drawn intermediate waypoint or consume the order.
func drop_route(b,g,car) -> PackedVector2Array:
	var u=car.rider.get_ref()
	if not u or not u.embarked(): return PackedVector2Array()
	if car.leg==car.goals.size()-1 and not u.goals.is_empty():
		var goal:Vector2=car.goals[-1]
		for back in [14.,22.,8.,33.]:
			if b.map.budget<=0: return PackedVector2Array()
			var p:Vector2=b.map.safe_point(goal.move_toward(car.pos,back),false,car.clearance)
			if p.distance_squared_to(car.pos)<1. or p.distance_to(u.goals[-1])>52.: continue
			var path:PackedVector2Array=b.map.route(car.pos,p,car.swim,car.clearance)
			if path.is_empty() or b.map.route(p,u.goals[-1],u.swim,u.clearance).is_empty(): continue
			car.goals[-1]=p
			return path
	# A first search can fail at a narrow gateway even when the next
	# lateral approach is clear. Keep passengers aboard through two
	# short retries on a long journey. Stops for danger are independent.
	if car.route_attempt<3 and not u.goals.is_empty() and car.pos.distance_squared_to(u.goals[-1])>START_DISTANCE*START_DISTANCE:
		return PackedVector2Array()
	if b.map.budget>0 and b.map.tiles[b.map.index(car.pos)]!=5:
		car.failed_lift_order=g.order_id
		release(b,u,car,false)
	return PackedVector2Array()

static func sync(u:Squad,car:Squad):
	u.pos=car.pos
	u.prev=car.prev
	u.before=car.before
	u.moving=car.moving
	if not car.freight: u.leg=mini(car.leg,maxi(0,u.goals.size()-1))
	u.people.pos.fill(car.pos)
	u.people.prev.fill(car.prev)
	u.people.before.fill(car.before)

func release(b,u,car,emergency:bool):
	var aboard:bool=u.embarked()
	if aboard and car and not emergency and b.map.tiles[b.map.index(car.pos)]==5: return
	u.disengage()
	u.ride=null
	u.boarding=false
	u.ride_review=-1
	u.remount_after=b.time+45
	u.retry=0
	u.route.clear()
	u.next_plan=b.time
	if car:
		car.rider=null
		if not aboard:
			car.route.clear()
			car.remount_after=b.time+26
			car.retry=0
	if not aboard or u.hp<=0.: return
	if not emergency and car and not car.freight:
		# Two consecutive drops on the same patch should give this
		# section enough time to walk clear before calling another lift.
		if car.pos.distance_squared_to(u.last_drop)<14.*14.: u.remount_after=b.time+150
		u.last_drop=car.pos
	drops[u.team]+=1
	if emergency: rescues[u.team]+=1
	var center:Vector2=car.pos if car else u.pos
	var back:=Vector2.from_angle(car.heading+PI) if car else Vector2.LEFT
	var anchor:=Vector2.INF
	if not emergency or b.map.tiles[b.map.index(center)]!=5:
		var best:=-INF
		var ahead:=back
		var vehicles:=[]
		for v in b.living:
			if v!=car and not v.people.foot and not v.aerial and v.hp>0. and v.pos.distance_squared_to(center)<256.:
				vehicles.append(v)
		for angle:float in [0.,.62,-.62,1.3,-1.3,2.1,-2.1,PI]:
			var away:=back.rotated(angle)
			var p:Vector2=(center+away*3.6).clampf(1.,b.map.extent-1.)
			if p.distance_squared_to(center)<=3. or not b.map.passable(center,p,false): continue
			var clear:=1.
			for v in vehicles:
				# Reserve space for the whole squad, including the back rank.
				var future:Vector2=v.pos+(v.pos-v.prev)*1.5
				var nearest:=Geometry2D.get_closest_point_to_segment(p+away*.8,v.pos,future)
				clear=minf(clear,nearest.distance_squared_to(p+away*.8)/21.)
			var quality:=clear-absf(angle)*.032
			if quality>best:
				best=quality
				ahead=away
				anchor=p
			if clear>=1.: break
		back=ahead
		if not anchor.is_finite(): anchor=b.map.safe_point(center,false)
	else: anchor=b.map.dry(center)
	var sunk:bool=anchor.distance_to(center)>10.
	u.pos=anchor
	u.prev=anchor
	u.before=anchor
	u.moving=false
	u.search_at=0
	u.face=car.heading if car else u.face
	var attacker=car.last_hit_by.get_ref() if car and car.last_hit_by else null
	for j in u.people.pos.size():
		var p:Vector2=(anchor+back.orthogonal()*(j%3-1)*1.45+back*(j/3)*1.4).clampf(1.,b.map.extent-1.)
		if not b.map.passable(anchor,p,false): p=anchor
		u.people.pos[j]=p
		u.people.prev[j]=p
		u.people.before[j]=p
		u.people.facing[j]=u.face
		u.people.old_face[j]=u.face
		u.people.last_face[j]=u.face
		if emergency and u.people.health[j]>0.:
			var injury:float=u.people.max_hp*(2. if sunk else b.rng.randf_range(.12,1.28))
			b.weapons.damage(b,u,RESCUE,attacker,p,injury,j,Vector2.INF,car.last_hit_team if car else -1)

func after_move(b):
	for u:Squad in b.living:
		if u.embarked():
			var car:Squad=u.ride.get_ref()
			if car: sync(u,car)

func casualties(b):
	for car:Squad in b.living:
		if not car.rider: continue
		var u=car.rider.get_ref()
		if not u or u.hp<=0.: car.rider=null
		elif car.hp<=0.: release(b,u,car,true)
