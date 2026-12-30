extends RefCounted

const Geometry=preload("res://sim/fire_geometry.gd")
const Stability=preload("res://sim/stability.gd")
const Squad=preload("res://sim/squad.gd")
const Armour=preload("res://sim/armour.gd")
const Ballistics=preload("res://sim/ballistics.gd")
var side := 25
const CELL := 64
const CLOSE:=32.
const Rotation=preload("res://sim/rotation.gd")
# Visible bins were built at the end of the last move. A squad processed
# earlier this tick may sit just beyond its bin. Pad broad-phase bounds
# by the fastest possible ground step, including roads and avoidance.
var ground_step:=.01
var bins := [[], []]
# Only revocable contacts need line-of-sight checks. Keep the resulting
# firing buckets separate so an observer can never influence priority order.
var pending:=[[],[]]
# Restrict scan rows to occupied columns. The visible grid is rebuilt
# after observation, retaining the original unit order for tie-breaking.
var live_left:=[PackedInt32Array(),PackedInt32Array()]
var live_right:=[PackedInt32Array(),PackedInt32Array()]
# Nominal ranges of reported enemies only. A hidden weapon never expands a scan.
var live_reach:=PackedFloat32Array([0.,0.])
var sky_reach:=PackedFloat32Array([0.,0.])
var fog_left:=[PackedInt32Array(),PackedInt32Array()]
var fog_right:=[PackedInt32Array(),PackedInt32Array()]
var active:Array[Array]=[]
var noticed:Array[Array]=[]
var shots: Array = []
var shells: Array = []
var tested := 0
var fired := 0
var recorder # Optional headless measurements, no calls on the normal client.
var shortlist:=[[],[],[],[]]
var alternate:=[null,null,null,null]
var alt_scores:=PackedFloat32Array([0,0,0,0])
var targets := [null, null, null, null]
var aim_points:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
var scores := PackedFloat32Array([0, 0, 0, 0])
var direct_slots := PackedInt32Array()
var max_dist:=PackedFloat64Array([0.,0.,0.,0.])
var min_dist:=PackedFloat64Array([0.,0.,0.,0.])
var base_range:=PackedFloat64Array([0.,0.,0.,0.])
var at_slot:=PackedByteArray([0,0,0,0])
var bonuses:=[null,null,null,null]

func _init(extent := 1600):
	side = ceili(float(extent)/CELL)
	for team in 2:
		for bounds in [live_left,live_right,fog_left,fog_right]: bounds[team].resize(side)
		for i in side * side:
			bins[team].append([])
			pending[team].append([])

static func consume(b,u,w:Dictionary):
	if w.anti_tank: u.at_rounds-=1
	else: u.ammo=maxf(0.,u.ammo-w.cost)
	if b.monitor: b.monitor.fire(u,w.cost)

func resolve(b):
	if b.traffic.stamp!=b.time: b.traffic.rebuild(b)
	shots.clear()
	tested = 0
	for bucket in active: bucket.clear()
	active.clear()
	for bucket in noticed: bucket.clear()
	noticed.clear()
	for team in 2:
		live_left[team].fill(side)
		live_reach[team]=0.
		sky_reach[team]=0.
		live_right[team].fill(0)
		fog_left[team].fill(side)
		fog_right[team].fill(0)
	for u:Squad in b.living:
		if u.embarked() or u.hp<=0.: continue
		if u.seen<b.time+2:
			var p:=Vector2i(u.pos / CELL).clampi(0,side-1)
			var bucket:Array=pending[u.team][p.x+p.y*side]
			if bucket.is_empty():
				noticed.append(bucket)
				fog_left[u.team][p.y]=mini(p.x,fog_left[u.team][p.y])
				fog_right[u.team][p.y]=maxi(p.x+1,fog_right[u.team][p.y])
			bucket.append(u)
		if u.model.k==0: continue
		for i in u.cooldown.size():
			# The currently tracked weapon is already checked every step.
			# A different, newly available slot may warrant a new priority.
			if u.cooldown[i]>.0001 and u.cooldown[i]<=b.DT+.0001 and (not u.locked or i!=u.sight_slot): u.search_at=0
			u.cooldown[i] -= b.DT
	for i in range(shells.size() - 1, -1, -1):
		var q: Array = shells[i]
		if q[0] <= b.time:
			impact(b, q[1], q[2], q[3],q[4])
			shells.remove_at(i)
	# Stagger observations, keep contacts briefly between scans.
	for u:Squad in b.living:
		if not u.embarked() and u.hp > 0 and (u.id + b.time) % 3 == 0:
			observe(b,u.team,u.pos,u.altitude,u.model.sight*b.map.visibility,u)
	# Rebuild the visible contact list in the original encounter order.
	for u:Squad in b.living:
		if u.embarked() or u.seen<b.time or u.hp<=0: continue
		var p:=Vector2i(u.pos / CELL).clampi(0,side-1)
		var bucket:Array=bins[u.team][p.x+p.y*side]
		live_reach[u.team]=maxf(live_reach[u.team],u.model.directRange)
		if u.defence or u.people.foot:
			sky_reach[u.team]=maxf(sky_reach[u.team],u.model.aa.range if u.defence else u.model.manpads.range)
		if bucket.is_empty():
			active.append(bucket)
			live_left[u.team][p.y]=mini(p.x,live_left[u.team][p.y])
			live_right[u.team][p.y]=maxi(p.x+1,live_right[u.team][p.y])
		bucket.append(u)
	for u:Squad in b.living:
		b.defilade.update(b,u)
		if u.embarked() or u.hp<=0 or (u.ammo<u.model.min_cost and u.at_rounds==0) or u.cooldown.is_empty(): continue
		if not u.aerial and b.map.tiles[b.map.index(u.pos)]==5: continue
		if u.state in [Rotation.WAITING,Rotation.WORKING]: continue
		var withdrawing:bool=u.state!=Rotation.FRONT or b.groups[u.group].retreat
		var close:=false
		if not u.aerial and not u.people.foot and u.model.directRange>0.:
			close=local_contact(b,u)
		if withdrawing:
			# A moving crew can defend itself on the way to or from service.
			# No indirect missions, pursuit, or fire during service.
			if close and not u.defence: direct_fire(b,u,CLOSE)
			continue
		if not close and u.hold_fire and b.time<u.next_plan-3 and not (u.model.k==4 and u.team==0 and b.zone.z>0): continue
		var spec: Array = u.model.weapons
		if u.model.k==0:
			if not u.people.ready(u,b.time): continue
			targets.fill(null)
			scores.fill(0)
			if scan(b,u,u.model.directRange+(16 if b.tactics else 4)):
				u.people.fire(b,u,self)
			continue
		# Air defence resolves after aircraft movement. A self-defence burst
		# may only use the mount if the air director leaves it free.
		if u.defence: continue
		if spec[0].indirect:
			if (u.team or (b.budget and b.groups[u.group].supporting)) and u.cooldown[0]<=.0001 and u.can_fire(spec[0]):
				if barrage(b,u,spec[0]): continue
			if spec.size()==1: continue
		direct_fire(b,u)
	targets.fill(null)
	alternate.fill(null)

func defend_ground(b,u:Squad):
	if u.model.weapons.size()<2 or u.state!=0 or b.groups[u.group].retreat or u.hp<=0: return
	if (u.hold_fire and b.time<u.next_plan-3 and u.close_tick!=b.time) or b.map.tiles[b.map.index(u.pos)]==5: return
	direct_fire(b,u)
	targets.fill(null)

# Reuse the observed enemy bins. A long-range lock must not hide a new
# threat crossing the bow during the normal 12-15 tick refresh interval.
func local_contact(b,u:Squad) -> bool:
	var p:=u.pos
	var enemy:=1-u.team
	var left:=maxi(0,floori((p.x-CLOSE)/CELL))
	var right:=mini(side,floori((p.x+CLOSE)/CELL)+1)
	var found:=false
	u.headway=INF
	var forward:=Vector2.from_angle(u.heading)
	for y in range(maxi(0,floori((p.y-CLOSE)/CELL)),mini(side,floori((p.y+CLOSE)/CELL)+1)):
		for x in range(maxi(left,live_left[enemy][y]),mini(right,live_right[enemy][y])):
			for v:Squad in bins[enemy][x+y*side]:
				if v.hp<=0 or v.embarked(): continue
				var offset:=v.pos-p
				var d2:=offset.length_squared()
				if d2>CLOSE*CLOSE: continue
				var ahead:=forward.dot(offset)
				var crossing:=ahead>0. and ahead<u.headway and absf(forward.cross(offset))<9.
				if found and not crossing: continue
				var d:=sqrt(d2)
				for w:Dictionary in u.model.weapons:
					if not can_engage(b,u,v,w,d): continue
					# A squad's command point can be in the road while every
					# surviving rifleman is behind a building (or vice versa).
					if v.people.foot:
						var actual:=sight_point(b,u,v,w)
						if not actual.is_finite() or p.distance_squared_to(actual)>CLOSE*CLOSE: continue
						ahead=forward.dot(actual-p)
						crossing=ahead>0. and ahead<u.headway and absf(forward.cross(actual-p))<9.
					elif not Geometry.can_reach(b,u,v,w,p,v.pos): continue
					found=true
					if crossing: u.headway=ahead
					break
	if found:
		if u.close_tick<b.time-1: u.search_at=0
		u.close_tick=b.time
	return found

func can_engage(b,u:Squad,v:Squad,w:Dictionary,d:float) -> bool:
	if v.embarked() or (v.altitude>3. and not Geometry.air_capable(w)): return false
	if w.indirect or w.get("air_only",false) or d>w.range or d<w.min or not u.can_fire(w): return false
	if w.vs[v.protection]<=0: return false
	if w.anti_tank and (v.protection==5 or (v.role==3 and u.at_rounds<=1 and not (u.response>=b.time and v.id==u.source))): return false
	return v.people.foot or Armour.factor(v,w,u.pos,d)>0.

func sight_point(b,u:Squad,v:Squad,w:Dictionary,probe:=false) -> Vector2:
	if v.people.foot:
		# Keep the same visible soldier in the sight across consecutive
		# simulation steps, advancing only if that member is no longer valid.
		var limited:bool=probe and u.pos.distance_squared_to(v.pos)>CLOSE*CLOSE and b.living.size()>160
		return member_target(b,u.pos,v,w,u.id+v.id+(b.time/3 if limited else 0),u.altitude,u.gun_yaw,maxf(.001,u.model.ring_step),u,-1,2 if limited else 10)
	var clear:=Geometry.can_reach(b,u,v,w,u.pos,v.pos)
	return v.pos if clear else Vector2.INF

# A single physical ring drives the cannon, coax and carrier missiles.
# Reconsider priorities periodically, but validate the current line of sight
# every step, including reloads. Store no strong unit-to-unit references.
func direct_fire(b,u:Squad,limit:=INF):
	var spec:Array=u.model.weapons
	var now:int=b.time
	# Stagger cold searches at observation frequency. A new order, a hit,
	# or a ready weapon can wake the search before the normal revisit.
	if not u.locked and now<u.search_at: return
	var target:Squad
	var urgent:=u.close_tick==now
	var slot:=u.sight_slot
	var aim:=Vector2.INF
	if u.locked and now<u.search_at and u.sight_tick>=now-1:
		target=u.locked.get_ref()
		if target and target.hp>0 and target.seen>=now and not target.embarked() and slot>=0:
			var w:Dictionary=spec[slot]
			var d:=u.pos.distance_to(target.pos)
			if d<=limit and can_engage(b,u,target,w,d):
				aim=sight_point(b,u,target,w)
				if is_finite(limit) and u.pos.distance_squared_to(aim)>limit*limit: aim=Vector2.INF
	var fresh:=not aim.is_finite()
	if fresh:
		u.search_at=now+3 if u.search_at>0 else now+1+(u.id%3)
		targets.fill(null)
		scores.fill(0.)
		if not scan(b,u,minf(limit,u.model.directRange)):
			u.locked=null
			return
		var best:=0.
		for i in direct_slots:
			var candidate:Squad=targets[i]
			if not candidate: continue
			var w:Dictionary=spec[i]
			var rating:float=scores[i]*w.damage
			# Finish a traverse instead of hunting between similar targets.
			if candidate.id==u.sight_id and u.sight_tick>=now-1: rating*=1.19
			if u.cooldown[i]>.0001: rating*=.12 if urgent else .82
			if rating<=best: continue
			var point:=aim_points[i]
			if is_finite(limit) and u.pos.distance_squared_to(point)>limit*limit: continue
			best=rating
			aim=point
			slot=i
			target=candidate
		if best<=0.:
			u.locked=null
			return
		if not u.locked or u.locked.get_ref()!=target: u.locked=weakref(target)
		u.search_at=now+(5 if urgent else 12+u.id%4)
	if u.contact_until<now: u.next_plan=mini(u.next_plan,now+1)
	u.contact=aim
	u.contact_until=now+8
	if not u.track(now,target.id,slot,aim,spec[slot]): return
	var waiting:bool=not urgent and u.cooldown[slot]<=.0001 and b.tactics and b.tactics.enabled[u.team] and b.tactics.fire_pace.defer_shot(b,u,target,slot,-1,aim)
	for i in spec.size():
		if waiting and i==slot: continue
		if u.cooldown[i]>.0001: continue
		var w:Dictionary=spec[i]
		var v:=target
		var point:=aim
		if v.hp<=0 or not can_engage(b,u,v,w,u.pos.distance_to(point)):
			# A different target is legal for a second slot only when it is
			# already under the same sight. Never slew twice in one tick.
			if i==slot or not fresh or not targets[i] or targets[i]==target: continue
			v=targets[i]
			if v.hp<=0: continue
			point=member_target(b,u.pos,v,w,u.id+v.id,u.altitude,u.gun_yaw,0.,u) if v.people.foot else v.pos
			if not point.is_finite(): continue
		shoot(b,u,v,i,-1,point)

func member_target(b,start:Vector2,v,w:Dictionary,seed_id:int,alt:=0.,bearing:=INF,turn:=0.,shooter=null,seat:=-1,checks:=10) -> Vector2:
	var size:int=v.people.health.size()
	var fallback:=Vector2.INF
	for i in size:
		var j:=(seed_id+i)%size
		if v.people.health[j]<=0: continue
		var p:Vector2=v.people.pos[j]
		var reachable:bool=not is_finite(bearing) or absf(angle_difference(bearing,(p-start).angle()))<=w.cone+turn
		# A coaxial mount requires alignment. A soldier with time to turn
		# can fall back to a visible target outside the current arc.
		if not reachable and (turn==0. or fallback.is_finite()): continue
		var d:=start.distance_squared_to(p)
		if d>w.range*w.range or d<w.min*w.min: continue
		if checks<=0: break
		checks-=1
		if shooter!=null:
			if not Geometry.can_reach(b,shooter,v,w,start,p,seat): continue
		elif not (b.map.air_clear(start,alt,p,2.,-1,v.garrison) if alt>3. else b.map.clear(start,p,true,-1,v.garrison)): continue
		if reachable: return p
		fallback=p
	return fallback

# Ground squads and overflying aircraft use the same spatial bins and contact
# memory. Only a squad observer owns a row in the ground reward ledger.
func observe(b,team:int,p:Vector2,altitude:float,radius:float,observer:Squad=null):
	var buckets:Array=pending[1-team]
	var left_edge:PackedInt32Array=fog_left[1-team]
	var right_edge:PackedInt32Array=fog_right[1-team]
	var tick:int=b.time
	var radius_sq:=radius*radius
	var left := maxi(0, floori((p.x - radius) / CELL))
	var right := mini(side, floori((p.x + radius) / CELL) + 1)
	for y in range(maxi(0, floori((p.y - radius) / CELL)), mini(side, floori((p.y + radius) / CELL) + 1)):
		for x in range(maxi(left,left_edge[y]), mini(right,right_edge[y])):
			var list:Array=buckets[y * side + x]
			if list.is_empty(): continue
			if list.size()>4:
				var dx:=p.x-clampf(p.x,x*CELL,(x+1)*CELL)
				var dy:=p.y-clampf(p.y,y*CELL,(y+1)*CELL)
				if dx*dx+dy*dy>radius_sq+.05: continue
			# Contacts that pass sight once need no more observations on
			# this step. Keep the remaining list stable and compact.
			var keep:=0
			for target:Squad in list:
				if target.hp<=0 or target.embarked() or target.seen>=tick+2: continue
				if p.distance_squared_to(target.pos)<=radius_sq and (observer!=null or target.altitude<=3.):
					tested+=1
					if (Geometry.visible(b,p,observer,target) if observer else b.map.air_clear(p,maxf(2.,altitude),target.pos,Geometry.height(target),-1,target.garrison)):
						if observer and b.monitor and target.seen<tick: b.monitor.contact(observer,target,tick)
						target.seen=tick+3
						continue
				if list[keep]!=target: list[keep]=target
				keep+=1
			if keep<list.size(): list.resize(keep)

func scan(b, u:Squad, radius:float) -> bool:
	var p:Vector2=u.pos
	var buckets:Array=bins[1-u.team]
	var left_edge:PackedInt32Array=live_left[1-u.team]
	var right_edge:PackedInt32Array=live_right[1-u.team]
	var weapons: Array = u.model.weapons
	var found:=false
	var tick:int=b.time
	var tactical:bool=b.tactics!=null
	var aim:int=u.aim
	var pad:=(16. if b.tactics else 4.) if u.model.k==0 else 0.
	var source:int=u.source if u.response>=tick else -1
	# During a scan the magazine, cooldowns and ranges are invariant.
	# The personnel pass has already checked costs for individual loadouts.
	direct_slots.clear()
	if pad==0.:
		for list:Array in shortlist: list.clear()
	if pad>0 and b.tactics:
		alternate.fill(null)
		alt_scores.fill(0.)
	var reach:=0.0
	for i in weapons.size():
		if u.cooldown[i]>.0001 and pad>0.: continue
		var w:Dictionary=weapons[i]
		if w.indirect or w.get("air_only",false) or (pad==0 and not u.can_fire(w)): continue
		direct_slots.append(i)
		max_dist[i]=w.range+pad
		min_dist[i]=w.min
		base_range[i]=w.range
		bonuses[i]=w.vs
		at_slot[i]=int(w.anti_tank)
		reach=maxf(reach,max_dist[i])
	if direct_slots.is_empty(): return false
	radius=minf(radius,reach)
	var individual:bool=tactical and pad>0
	var urgent:=pad==0. and u.close_tick==tick
	var radius_sq:=radius*radius
	var left := maxi(0, floori((p.x - radius) / CELL))
	var right := mini(side, floori((p.x + radius) / CELL) + 1)
	for y in range(maxi(0, floori((p.y - radius) / CELL)), mini(side, floori((p.y + radius) / CELL) + 1)):
		for x in range(maxi(left,left_edge[y]), mini(right,right_edge[y])):
			var list:Array=buckets[y * side + x]
			if list.is_empty(): continue
			if list.size()>4:
				var dx:=p.x-clampf(p.x,x*CELL,(x+1)*CELL)
				var dy:=p.y-clampf(p.y,y*CELL,(y+1)*CELL)
				if dx*dx+dy*dy>radius_sq+.05: continue
			for v:Squad in list:
				if v.hp<=0: continue
				var d:=p.distance_squared_to(v.pos)
				if d>radius_sq: continue
				tested+=1
				if v.embarked(): continue
				d = sqrt(d)
				var kind:int=v.role
				var bias:=1.
				if tactical:
					if aim==1: bias=2.-v.hp/v.model.hp
					elif aim==2: bias=1.8 if kind==1 or kind==2 or kind==4 else .85
					if v.id==source: bias*=3. if aim==2 else 1.25
				if urgent and d<CLOSE*1.25:
					# Prefer an achievable shot. Reversing a slow ring halfway
					# through a slew can otherwise cost the entire encounter.
					var error:=absf(angle_difference(u.gun_yaw,(v.pos-p).angle()))
					var access:=1.-smoothstep(.08,1.75,error)
					var proximity:=1.-smoothstep(10.,CLOSE*1.25,d)
					bias*=1.+proximity*(2.+3.5*access)
					if v.id==u.sight_id and u.sight_tick>=tick-1: bias*=1.25
				for i in direct_slots:
					if d>max_dist[i] or d<min_dist[i] or (v.altitude>3. and not Geometry.air_capable(weapons[i])):
						continue
					# Keep scarce AT rounds for armour when regular weapons suffice.
					if at_slot[i] and (v.protection==5 or (kind==3 and u.at_rounds<=1 and v.id!=source)):
						continue
					var value:float=bonuses[i][v.protection]*(1.0-0.55*d/base_range[i])
					if pad==0. and v.id==u.sight_id and u.sight_tick>=tick-1: value*=1.23
					if value<=0: continue
					if kind!=0:
						# Skip the armour calculation only when even its strict upper
						# bound cannot reach the shortlist. The infantry pass keeps two.
						var bound:=value*1.2801
						if tactical or urgent: bound*=bias
						elif v.id==source: bound+=5.
						if bound<=(alt_scores[i] if individual else scores[i]): continue
						value*=Armour.factor(v,weapons[i],p,d)
						if value<=0: continue
					if tactical or urgent: value*=bias
					elif value>0 and v.id==source: value+=5
					if individual:
						# The actual muzzle and target member determine visibility.
						if value<=alt_scores[i]: continue
						if value<=scores[i]:
							alternate[i]=v
							alt_scores[i]=value
							continue
						alternate[i]=targets[i]
						alt_scores[i]=scores[i]
					elif value<=scores[i]: continue
					elif pad==0.:
						# Rank first. Do not trace six almost identical rays for
						# every low-ranked contact reported by a distant observer.
						var list_i:Array=shortlist[i]
						var insert:=list_i.size()
						while insert>0 and list_i[insert-1][0]<value: insert-=1
						list_i.insert(insert,[value,v])
						var cap:=6 if tactical and not urgent and b.living.size()>160 else 12
						if list_i.size()>cap: list_i.pop_back()
						if list_i.size()==cap: scores[i]=list_i[-1][0]
						continue
					else:
						if not Geometry.can_reach(b,u,v,weapons[i],p,v.pos): continue
						aim_points[i]=v.pos
					scores[i] = value
					targets[i] = v
					found=true
	if pad==0.:
		for i in direct_slots:
			scores[i]=0.
			for pair:Array in shortlist[i]:
				var point:=sight_point(b,u,pair[1],weapons[i],not urgent)
				if not point.is_finite(): continue
				aim_points[i]=point
				scores[i]=pair[0]
				targets[i]=pair[1]
				found=true
				break
			shortlist[i].clear()
	if tactical and found and pad>0.:
		for i in direct_slots:
			if targets[i]:
				if u.contact_until<tick: u.next_plan=mini(u.next_plan,tick+1)
				u.contact=targets[i].pos
				u.contact_until=tick+8
				break
	return found

func damage(b, v, w: Dictionary, attacker=null, point:=Vector2.INF, factor:=1.0,seat:=-1,muzzle:=Vector2.INF,responsible:=-1):
	if v.hp<=0 or factor<=0 or w.vs[v.model.protection]<=0: return
	if not v.people.foot and w.has("pen") and (attacker!=null or w.indirect):
		var origin:Vector2=muzzle if muzzle.is_finite() else (attacker.pos if attacker!=null else v.pos)
		factor*=Armour.factor(v,w,origin,origin.distance_to(v.pos),true)
		v.last_hit=b.time
		if factor<=0.: return
	var cover_point:Vector2=point if v.people.foot and point.is_finite() else v.pos
	var cover:float=1.-.22*b.map.cover_at(b.map.index(cover_point)) if v.altitude<=3. else 1.
	if v.garrison>=0: cover*=b.Garrison.reduction(b.environment.props.stage[v.garrison],w.get("kind",""))
	var loss:float=w.damage*factor*w.vs[v.model.protection]*cover*b.rng.randf_range(.95,1.05)
	if attacker!=null and attacker.isolated: loss*=b.ISOLATED_FIRE
	loss=minf(v.hp,loss/v.health_scale())
	var old:float=v.people.effective(v)
	var was:int=v.people.alive
	var explosive:bool=v.people.foot and w.get("kind","") in ["shell","bomb","rocket","missile","mortar","grenade","collapse","nuclear"]
	var impact:=point if explosive and point.is_finite() else muzzle
	if not impact.is_finite() and attacker!=null: impact=attacker.pos
	loss=v.people.hit(b,v,loss,point if point.is_finite() else v.pos,seat,impact,explosive)
	if loss<=0.: return
	var team:int=attacker.team if attacker!=null else responsible
	v.last_hit_team=team
	v.last_hit_by=weakref(attacker) if attacker!=null else null
	var friendly:bool=team==v.team
	if friendly: b.discipline.charge(b,v,attacker,team,loss,was,w.get("kind",""))
	if b.monitor and (not friendly or attacker!=null or v.team==0): b.monitor.damage(v,attacker,loss,was,b.time)
	var group=b.groups[v.group]
	group.casualties+=was-v.people.alive
	group.lost_value+=(was-v.people.alive)*v.model.wage
	if v.hp<=0: group.lost_value+=v.model.equipment
	group.record(b.time,old-v.people.effective(v),0)
	if attacker!=null and not friendly: b.groups[attacker.group].damage_dealt+=loss
	if v.garrison<0 and attacker!=null and not friendly and not w.indirect and v.hp>0 and v.response<b.time:
		v.response=b.time+8
		v.search_at=0
		if (v.hp < .35*v.model.hp or v.model.k==5 or v.ammo<.5) and not v.concealment:
			# Keep one escape point under sustained fire. The old seven-tick
			# reverse expired just before the next hit, causing repeated
			# forward/reverse changes instead of a withdrawal.
			if v.avoid_until<=b.time:
				v.avoid=v.pos.move_toward(b.groups[v.group].entry,18)
			v.avoid_until=b.time+(7 if v.people.foot else (38 if v.role==5 else 18))
		elif attacker.seen>=b.time:
			v.source=attacker.id
	var g = b.groups[v.group]
	g.org = maxf(0, g.org - loss / (maxf(g.maximum, 80) * maxi(1, g.units.size())))
	if not friendly and team>=0: b.report_contact()
	if not friendly: b.heat = minf(1, b.heat + loss * 0.0027)

static func hit_chance(map,v,w:Dictionary,start:Vector2,end:Vector2,d:float,retained:float) -> float:
	var chance:=Ballistics.accuracy(w,d)*retained*Stability.target_factor(v,start,end)
	if v.altitude<=3.: chance*=1.-.12*map.cover_at(map.index(end))
	if v.prone and not v.moving and not v.aerial: chance*=.61 if v.people.foot else .88
	return clampf(chance,.035,.97)

func shoot(b,u,v,i:int,person:=-1,aim_point:=Vector2.INF) -> bool:
	var w:Dictionary=u.model.weapons[i]
	if v.hp<=0. or u.hp<=0. or not u.can_fire(w) or w.vs[v.model.protection]<=0: return false
	var start:Vector2=u.pos if person<0 else u.people.pos[person]
	var aim:Vector2=aim_point if aim_point.is_finite() else v.pos
	if v.model.k==0 and not aim_point.is_finite():
		if v.people.alive<=0: return false
		aim=member_target(b,start,v,w,u.id+v.id,u.altitude,INF,0.,u,person)
		if not aim.is_finite(): return false
	if person<0 and absf(angle_difference(u.gun_yaw,(aim-start).angle()))>w.cone: return false
	if not Geometry.can_reach(b,u,v,w,start,aim,person):
		if person<0: u.search_at=0
		return false
	if w.kind=="cannon" and v.people.foot and b.traffic.friendly_at(b,u.team,aim,10.,u):
		b.discipline.blocked(u,b.time)
		return false
	if person<0: u.engaged_until=maxi(u.engaged_until,b.time+ceili(w.cycle/b.DT))
	if not u.aerial and not v.aerial:
		u.last_clash=b.time
		v.last_clash=b.time
	var d:=start.distance_to(aim)
	var motion:=Stability.load_at(u,person)
	var moving:=motion.x>.01
	var retained:=Stability.retention(w,motion,d)
	var chance:=hit_chance(b.map,v,w,start,aim,d,retained)
	var delta:=Ballistics.deviation(b.rng,w,d,chance,moving,retained)
	var hit:=Ballistics.inside(delta)
	var end:=aim+delta.rotated((aim-start).angle())
	var za:float=b.map.altitude(start)+Geometry.height(u)
	var zb:float=b.map.altitude(aim)+Geometry.height(v)
	var wall:float=b.map.obstruction(start,end,za,zb,u.garrison,v.garrison)
	var blocker:Vector2=b.traffic.intercept(b,u,v,person,start,end,za,zb,false)
	var struck=v
	var seat:=-1
	var point:=aim
	if blocker.y>=0. and blocker.x<wall:
		var body:=int(blocker.y)
		struck=b.traffic.owners[body]
		seat=b.traffic.seats[body]
		point=b.traffic.points[body]
		end=start.lerp(end,blocker.x)
		hit=true
	elif wall<1.:
		end=start.lerp(end,wall)
		hit=false
	if recorder!=null: recorder.shot(b,u,v,i,person,retained,chance,hit and struck==v)
	if u.fire_site and u.fire_site.stop and u.fire_site.member==person and u.fire_site.slot==i: u.fire_site=null
	if hit:
		var scale:=1.0
		if person>=0 and w.kind in ["rifle","mg"]:
			scale=.20 if u.model.id==0 else (.48 if u.model.id==6 else .4)
		scale*=Ballistics.power(w,start.distance_to(point))
		if w.kind=="cannon" and struck.people.foot:
			blast_squad(b,struck,w,u,point,10.,scale*.5,true)
			for nearby:Squad in b.living:
				if nearby==struck or nearby.hp<=0. or nearby.embarked() or not nearby.people.foot: continue
				if nearby.pos.distance_squared_to(point)<=900.: blast_squad(b,nearby,w,u,point,10.,scale*.5)
		else:
			damage(b,struck,w,u,point,scale,seat,start)
	if struck.altitude<=3. and w.kind not in ["rifle","mg","hmg"]:
		b.environment.impact(end,w)
		b.quarters.flush(b,u,u.team)
	consume(b,u,w)
	var round_id:int=u.round_index[i]
	if person<0:
		u.cooldown[i] = w.cycle * u.crew_delay()
		if i==0: u.last_shot=b.time
		u.round_index[i]+=int(w.trace[0])
	else:
		u.people.last_shot[person]=b.time
		round_id=u.people.belt[person]
		u.people.belt[person]+=int(w.trace[0])
	# Immutable sprite geometry for the display thread, including secondary slots.
	var source:=Vector4(u.model.id,i,u.heading,u.gun_yaw if person<0 else u.people.facing[person])
	if person>=0:
		source.z=float(not moving and (u.people.planted(person,b.time) or w.kind=="missile"))
	b.report_contact()
	shots.append([start,end,w.kind,u.team,u.seen>=b.time,w.trace,round_id,hit and struck.model.k!=0,0.,source,8*u.id+person+1])
	fired += 1
	return true

func select_barrage(b,u:Squad,w:Dictionary) -> Vector2:
	u.spot=null
	var dest:=Vector2.INF
	if u.team == 0 and b.zone.z > 0:
		for j in 8:
			var p: Vector2 = Vector2(b.zone.x, b.zone.y) + Vector2.RIGHT.rotated(b.rng.randf() * TAU) * sqrt(b.rng.randf()) * b.zone.z
			var d := p.distance_to(u.pos)
			if d >= w.min and d <= w.range:
				dest = p
				break
	else:
		var best := 0.0
		var options:=[]
		var smart:bool=b.tactics!=null and u.posture.size()==11
		for v:Squad in b.living:
			if v.team == u.team or v.hp <= 0 or v.seen < b.time or v.altitude>3. or v.embarked():
				continue
			var d: float = u.pos.distance_to(v.pos)
			if d >= w.min and d <= w.range:
				if b.traffic.friendly_at(b,u.team,v.pos,w.blast*.84,u): continue
				var weight: float = w.vs[v.model.protection] * b.rng.randf_range(0.5, 1.5)
				if b.tactics:
					if u.aim==1: weight*=2.-v.hp/v.model.hp
					elif u.aim==2 and v.model.k in [1,2,4]: weight*=2.
				if smart:
					options.append([weight,v,d])
					continue
				if weight > best:
					best = weight
					dest = v.pos
					u.spot=weakref(v)
		if smart:
			# Limit density queries to a fixed number of promising contacts.
			options.sort_custom(func(a,c): return a[0]>c[0])
			for j in mini(10,options.size()):
				var option:Array=options[j]
				var target=option[1]
				var mass:float=b.tactics.doctrine.concentration(b,u,target,w)
				var discount:float=u.posture[8]*minf(.85,option[2]/w.range)
				var value:float=(option[0]+u.posture[7]*mass)*(1.-discount)
				if value>best:
					best=value
					dest=target.pos
					u.spot=weakref(target)
			if dest.is_finite(): b.tactics.doctrine.concentrations+=1
	return dest

# True means the main carriage owns this step, including preparation.
# Sample one mission per round. Never re-roll the zone while traversing
# or train the barrel onto the random point of impact.
func barrage(b,u:Squad,w:Dictionary) -> bool:
	if not u.can_fire(w) or (u.team==0 and b.budget<=0): return false
	var zone:Vector3=b.zone if u.team==0 and b.zone.z>0 else Vector3.ZERO
	if zone!=u.mission_zone or u.sight_tick<b.time-1 or u.sight_slot!=0:
		u.mission=Vector2.INF
	if u.mission.is_finite() and zone==Vector3.ZERO:
		var v:Squad=u.spot.get_ref() if u.spot else null
		if not v or v.hp<=0 or v.seen<b.time or v.altitude>3. or v.embarked(): u.mission=Vector2.INF
		else: u.mission=v.pos
	if u.mission.is_finite():
		var d:=u.pos.distance_to(u.mission)
		if d<w.min or d>w.range: u.mission=Vector2.INF
	if not u.mission.is_finite():
		u.mission_zone=zone
		u.mission=select_barrage(b,u,w)
		if not u.mission.is_finite(): return false
		u.locked=null
		u.steady_at=-1
		u.sight_id=-1
	var dest:=u.mission
	var observer=u.spot.get_ref() if u.spot else null
	if b.traffic.friendly_at(b,u.team,dest,w.blast*.84,u) or not Geometry.arc_clear(b,u,dest,observer.garrison if observer else -1):
		b.discipline.blocked(u,b.time)
		u.mission=Vector2.INF
		u.spot=null
		return false
	if zone==Vector3.ZERO:
		u.contact=dest
		u.contact_until=b.time+16
	if not u.track(b.time,-2,0,dest,w): return true
	# The battery staggers departures, not laying. Other guns keep their
	# point, traverse budget and aim time while waiting for a firing slot.
	if b.groups[u.group].next_gun>b.time: return true
	u.mission=Vector2.INF
	u.spot=null
	var distance:=dest.distance_to(u.pos)
	var retained:=Stability.retention(w,Stability.load_at(u),distance)
	var radius:=Ballistics.scatter(distance,w.range,u.model.spread,false)*Stability.spread_factor(retained)
	dest += Vector2.RIGHT.rotated(b.rng.randf() * TAU) * radius * sqrt(b.rng.randf())
	var flight := ceili((0.88 + distance * 0.0031) / b.DT)
	shells.append([b.time+flight,dest,1-u.team,w,u])
	u.last_shot=b.time
	var source:=Vector4(u.model.id,0,u.heading,u.gun_yaw)
	if zone==Vector3.ZERO: b.report_contact()
	shots.append([u.pos,dest,w.kind,u.team,u.seen>=b.time,[1,0,flight*b.DT],0,false,w.blast,source,8*u.id])
	u.cooldown[0] = w.cycle * u.crew_delay() * 100.0 / (65 if u.team else b.budget)
	consume(b,u,w)
	b.groups[u.group].next_gun = b.time + 3
	fired += 1
	return true

func blast_squad(b,v,w:Dictionary,gunner,p:Vector2,radius:float,scale:float,direct:=false,responsible:=-1):
	var people=v.people
	var primary:=direct
	for j in people.health.size():
		if people.health[j]<=0: continue
		var point:Vector2=people.pos[j]
		var d2:=p.distance_squared_to(point)
		if d2>=radius*radius: continue
		var factor:=scale*Ballistics.splash(sqrt(d2),radius)
		if primary and d2<.0001:
			factor=scale*2.
			primary=false
		damage(b,v,w,gunner,point,factor,j,Vector2.INF,responsible)

func impact(b,p:Vector2,team:int,w:Dictionary,gunner=null):
	# Soldier positions can extend outside the squad's cell, including
	# across a bridge. Check actual positions, not only the squad anchor.
	var radius:float=w.blast
	for v:Squad in b.living:
		if v.hp<=0 or v.altitude>3. or v.embarked(): continue
		if v.people.foot:
			blast_squad(b,v,w,gunner,p,radius,.68,false,1-team)
		else:
			var d2:=p.distance_squared_to(v.pos)
			if d2<radius*radius:
				damage(b,v,w,gunner,v.pos,Ballistics.splash(sqrt(d2),radius),-1,Vector2.INF,1-team)
	# Resolve the footprint once, even if there is nobody in the blast radius.
	b.environment.impact(p,w)
	b.quarters.flush(b,gunner,1-team)
