extends RefCounted

const Geometry=preload("res://sim/fire_geometry.gd")
const Pace=preload("res://sim/pace.gd")
const Stability=preload("res://sim/stability.gd")
const Squad=preload("res://sim/squad.gd")
const Terrain=preload("res://sim/terrain.gd")
const Armour=preload("res://sim/armour.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const Compute=preload("res://sim/compute.gd")
var table:=preload("res://sim/fire_table.gd").new()
var native:=Compute.enabled
var selection:=preload("res://sim/fire_selection.gd").new()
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
var occupied:=[PackedInt32Array(),PackedInt32Array()]
var parallel:=Compute.parallel
var _watchers:=[[],[]]
var _sensors:=[PackedFloat64Array(),PackedFloat64Array()]
var _kinds:=[PackedByteArray(),PackedByteArray()]
var _by_profile:=[[],[]]
var _radii:=[PackedFloat64Array(),PackedFloat64Array()]
var _samples:Array[int]=[]
var _reports:Array[Array]=[]

# One job owns one compact list of targets. All observers, health, terrain,
# smoke and poses remain read-only until the barrier. Personnel and vehicles
# on both sides still see the first eligible observer in battle order.
func _spot(index:int,b):
	var found:Array=[]
	var checks:=0
	for target:Squad in noticed[index]:
		if target.hp<=0. or target.embarked() or target.seen>=b.time+2: continue
		var team:=1-target.team
		var profile:=Geometry.signature(b.map,target,b.time)
		if native:
			var result:int=b.map.observe(target.pos,Geometry.height(target),target.garrison,_by_profile[team][profile])
			checks+=absi(result)
			if result>0: found.append(target)
			continue
		var radii:PackedFloat64Array=_radii[team]
		var observers:Array=_watchers[team]
		for j in observers.size():
			var observer:Squad=observers[j]
			if observer.pos.distance_squared_to(target.pos)>radii[j]*Geometry.detection_sq(_kinds[team][j],profile): continue
			checks+=1
			if Geometry.visible(b,observer.pos,observer,target):
				found.append(target)
				break
	_samples[index]=checks
	_reports[index]=found

func observe_ground(b):
	# Small encounters and training traces keep the observer-oriented loop.
	# The latter additionally records the order of discovery in the ledger.
	var split:bool=(native or parallel) and not b.monitor and noticed.size()>=12 and b.living.size()>=48
	if split:
		for team in 2:
			_watchers[team].clear()
			_radii[team].clear()
			_sensors[team].clear()
			_kinds[team].clear()
	for u:Squad in b.living:
		if (u.id+b.time)%3!=0 or u.embarked() or u.hp<=0.: continue
		var radius:float=u.model.sight*b.map.visibility
		if not split:
			observe(b,u.team,u.pos,u.altitude,radius,u)
			continue
		_kinds[u.team].append(Geometry.sensor(u))
		if native:
			var sensors:PackedFloat64Array=_sensors[u.team]
			sensors.append(u.pos.x)
			sensors.append(u.pos.y)
			sensors.append(Geometry.height(u))
			sensors.append(u.garrison)
			sensors.append(radius*radius)
		else:
			_watchers[u.team].append(u)
			_radii[u.team].append(radius*radius)
	if not split: return
	if native:
		for team in 2:
			# All jobs read the same immutable radius tables. Scale once per
			# observer instead of unpacking the native ray loop for each target.
			_by_profile[team]=[_sensors[team]]
			for profile in range(1,Geometry.SIGNATURES*2):
				var scaled:PackedFloat64Array=_sensors[team].duplicate()
				for j in _kinds[team].size():
					scaled[5*j+4]*=Geometry.detection_sq(_kinds[team][j],profile)
				_by_profile[team].append(scaled)
	_samples.resize(noticed.size())
	_reports.resize(noticed.size())
	if parallel:
		var task:=WorkerThreadPool.add_group_task(_spot.bind(b),noticed.size(),4,true,"Ground observation")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for i in noticed.size(): _spot(i,b)
	for i in noticed.size():
		tested+=_samples[i]
		for target:Squad in _reports[i]: target.seen=b.time+3
	_reports.clear()
	for team in 2: _watchers[team].clear()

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
# Valid only inside one Personnel.fire. A casualty or a shot that can
# change cover clears all pending rays before the next soldier acts.
# The fused result carries integer codes in a Float64 tail. Accept the
# older Int32 tape too, without converting either to a boxed Array.
var volley=PackedInt32Array()
var orders_ready:=false
var max_dist:=PackedFloat64Array([0.,0.,0.,0.])
var min_dist:=PackedFloat64Array([0.,0.,0.,0.])
var base_range:=PackedFloat64Array([0.,0.,0.,0.])
var at_slot:=PackedByteArray([0,0,0,0])
var bonuses:=[null,null,null,null]

func _init(extent := 1600):
	side = ceili(float(extent)/CELL)
	for team in 2:
		for bounds in [live_left,live_right,fog_left,fog_right]: bounds[team].resize(side)
		live_left[team].fill(side)
		fog_left[team].fill(side)
		for i in side * side:
			bins[team].append([])
			pending[team].append([])

static func consume(b,u,w:Dictionary):
	if w.anti_tank: u.at_rounds-=1
	else: u.ammo=maxf(0.,u.ammo-w.cost)
	if b.monitor: b.monitor.fire(u,w.cost)

func resolve(b):
	prepare(b)
	resolve_ready(b)

func prepare(b):
	selection.reset()
	if b.traffic.stamp!=b.time: b.traffic.rebuild(b)
	shots.clear()
	tested = 0
	for bucket in active: bucket.clear()
	active.clear()
	for bucket in noticed: bucket.clear()
	noticed.clear()
	for team in 2:
		occupied[team].clear()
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
			# Reassess on reload, including the tracked weapon. Keep the
			# previous other-slot-only timing for training comparisons.
			if u.cooldown[i]>.0001 and u.cooldown[i]<=b.DT+.0001 and (selection.enabled[u.team] or not u.locked or i!=u.sight_slot): u.search_at=0
			u.cooldown[i] -= b.DT

# Called for the contacts reported this tick and for individually spotted
# units in drills. Keep spatial bins, range bounds and occupied cells in sync.
func add_contact(u:Squad):
	var p:=Vector2i(u.pos / CELL).clampi(0,side-1)
	var bucket:Array=bins[u.team][p.x+p.y*side]
	live_reach[u.team]=maxf(live_reach[u.team],u.model.directRange)
	if u.defence or u.people.foot:
		sky_reach[u.team]=maxf(sky_reach[u.team],u.model.aa.range if u.defence else u.model.manpads.range)
	if bucket.is_empty():
		active.append(bucket)
		occupied[u.team].append(p.x+p.y*side)
		live_left[u.team][p.y]=mini(p.x,live_left[u.team][p.y])
		live_right[u.team][p.y]=maxi(p.x+1,live_right[u.team][p.y])
	bucket.append(u)

# A resident can be ejected before ground observation (arriving shell)
# or between two shooters (direct hit). Scouts may still inspect pending
# targets later. Reindex only existing entries. A move grants no sight.
func move_observation(u:Squad,index:int,cell:Vector2i):
	var prior:Array=pending[u.team][index]
	if not prior.has(u): return
	if prior.size()==1: noticed.erase(prior)
	prior.erase(u)
	var next:Array=pending[u.team][cell.x+cell.y*side]
	# A previous sighting may have emptied an already registered bucket.
	if next.is_empty():
		if not noticed.any(func(row:Array): return is_same(row,next)): noticed.append(next)
		fog_left[u.team][cell.y]=mini(cell.x,fog_left[u.team][cell.y])
		fog_right[u.team][cell.y]=maxi(cell.x+1,fog_right[u.team][cell.y])
	next.append(u)

func relocate_contact(b,u:Squad,previous:Vector2):
	if u.hp<=0. or (active.is_empty() and noticed.is_empty()): return
	var old_cell:=Vector2i(previous/CELL).clampi(0,side-1)
	var cell:=Vector2i(u.pos/CELL).clampi(0,side-1)
	var index:=old_cell.x+old_cell.y*side
	if cell!=old_cell: move_observation(u,index,cell)
	var old:Array=bins[u.team][index]
	if not old.has(u): return
	volley.clear()
	if cell==old_cell:
		if table.active: table.refresh(u)
		return
	if old.size()==1:
		active.erase(old)
		occupied[u.team].erase(index)
	old.erase(u)
	add_contact(u)
	if not table.active: return
	# Restore the new bucket order for ties, retaining prior commitments.
	table.finish()
	table.prepare(b,self)
	for list:Array in table.contacts:
		for v:Squad in list:
			if selection.pending.has(v.id): table.committed(v,selection.pending[v.id])

# Impacts and fire decisions can read hull and turret orientation.
func resolve_ready(b):
	for i in range(shells.size() - 1, -1, -1):
		var q: Array = shells[i]
		if q[0] <= b.time:
			impact(b, q[1], q[2], q[3],q[4])
			shells.remove_at(i)
	# Stagger observations, keep contacts briefly between scans.
	observe_ground(b)
	# Rebuild the visible contact list in the original encounter order.
	for u:Squad in b.living:
		if u.embarked() or u.seen<b.time or u.hp<=0: continue
		add_contact(u)
	if native: table.prepare(b,self)
	for u:Squad in b.living:
		var was_prone:=u.prone
		b.defilade.update(b,u)
		if u.people.foot: u.record_stance(b.time)
		if was_prone!=u.prone and table.active: table.posture(u)
		if u.embarked() or u.riding_car() or u.hp<=0 or (u.ammo<u.model.min_cost and u.at_rounds==0) or u.cooldown.is_empty(): continue
		if not u.aerial and b.map.tiles[b.map.index(u.pos)]==5: continue
		if u.state in [Rotation.WAITING,Rotation.WORKING]: continue
		var withdrawing:bool=u.state!=Rotation.FRONT or (b.groups[u.group].retreat and not b.groups[u.group].covering(u))
		var close:=false
		if not u.aerial and not u.people.foot and u.model.directRange>0.:
			close=local_contact(b,u)
		if withdrawing:
			# A moving crew can defend itself on the way to or from service.
			# No indirect missions, pursuit, or fire during service.
			if close and not u.defence: direct_fire(b,u,CLOSE)
			continue
		if not close and u.hold_fire and b.time<u.next_plan-3 and not (u.model.k==4 and b.fire_zone(b.groups[u.group].account).z>0): continue
		var spec: Array = u.model.weapons
		if u.model.k==0:
			targets.fill(null)
			scores.fill(0)
			if scan(b,u,u.model.directRange+(16 if b.tactics else 4)):
				u.people.fire(b,u,self)
				volley.clear()
			continue
		# Air defence resolves after aircraft movement. A self-defence burst
		# may only use the mount if the air director leaves it free.
		if u.defence: continue
		if spec[0].indirect:
			if ((u.team and not b.versus) or (b.fire_budget(b.groups[u.group].account) and b.groups[u.group].supporting)) and u.cooldown[0]<=.0001 and u.can_fire(spec[0]):
				if barrage(b,u,spec[0]): continue
			if spec.size()==1: continue
		direct_fire(b,u)
	if table.active: table.finish()
	targets.fill(null)
	alternate.fill(null)

func defend_ground(b,u:Squad):
	if u.model.weapons.size()<2 or u.state!=0 or (b.groups[u.group].retreat and not b.groups[u.group].covering(u)) or u.hp<=0: return
	if (u.hold_fire and b.time<u.next_plan-3 and u.close_tick!=b.time) or b.map.tiles[b.map.index(u.pos)]==5: return
	direct_fire(b,u)
	targets.fill(null)

# Reuse the observed enemy bins. A long-range lock must not hide a new
# threat crossing the bow between scheduled scans.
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
	if v.people.foot and not Geometry.identifies(b,u,v): return false
	if w.indirect or w.get("air_only",false) or d>w.range or d<w.min or not u.can_fire(w): return false
	if w.vs[v.protection]<=0: return false
	if w.anti_tank and (v.protection==5 or (v.role==3 and u.at_rounds<=1 and not (u.response>=b.time and v.id==u.source))): return false
	return v.people.foot or Armour.factor(v,w,u.pos,d)>0.

func sight_point(b,u:Squad,v:Squad,w:Dictionary,probe:=false) -> Vector2:
	var point:=v.pos
	if v.people.foot:
		if not Geometry.identifies(b,u,v): return Vector2.INF
		# Keep the same visible soldier in the sight across consecutive
		# simulation steps, advancing only if that member is no longer valid.
		var limited:bool=probe and u.pos.distance_squared_to(v.pos)>CLOSE*CLOSE and b.living.size()>160
		point=member_target(b,u.pos,v,w,u.id+v.id+(b.time/3 if limited else 0),u.altitude,u.gun_yaw,maxf(.001,u.model.ring_step),u,-1,2 if limited else 10)
		if not point.is_finite(): return Vector2.INF
	elif not Geometry.can_reach(b,u,v,w,u.pos,point): return Vector2.INF
	return point if viable(b,u,v,w,u.pos,point) else Vector2.INF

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
				if not safe_impact(b,u,target,w,aim): aim=Vector2.INF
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
			if candidate.id==u.sight_id and u.sight_tick>=now-1 and not selection.enabled[u.team]: rating*=1.19
			if u.cooldown[i]>.0001:
				if selection.enabled[u.team]:
					rating/=1.+minf(u.cooldown[i],4.)*(2.4 if urgent else .85)
				else: rating*=.12 if urgent else .82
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
		if selection.enabled[u.team]: u.search_at=now+(3 if urgent else 4+u.id%3)
	if u.contact_until<now: u.next_plan=mini(u.next_plan,now+1)
	u.contact=aim
	u.contact_until=now+8
	if not u.track(now,target.id,slot,aim,spec[slot]):
		if selection.enabled[u.team]:
			selection.reserve(u,target,slot)
			if table.active: table.committed(target,selection.pending.get(target.id,0.))
		return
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

func safe_impact(b,u:Squad,v:Squad,w:Dictionary,point:Vector2) -> bool:
	return not (point.is_finite() and w.kind=="cannon" and v.people.foot and b.traffic.friendly_at(b,u.team,point,Ballistics.CANNON_RADIUS,u))

# Validate vetoes only as their candidate is reached. A previous shot may
# have killed a blocker, requiring a fresh search before counting anything.
func checked_seat(b,u:Squad,v:Squad,seats,code:int) -> int:
	var at:=-4-code
	for j in range(at+2,at+2+int(seats[at+1])):
		if not b.traffic.live_blocker(int(seats[j]),u,v): return table.LIVE
	b.discipline.blocked(u,b.time)
	return int(seats[at])

func volley_target(b,u:Squad,v:Squad,w:Dictionary,j:int,k:int,index:int,seed_id:int) -> Vector2:
	if not volley.is_empty():
		var seat:=int(volley[4*j+2*k+index])
		if seat<table.CLEAR_HULL: seat=checked_seat(b,u,v,volley,seat)
		if seat!=table.LIVE: return v.people.pos[seat] if seat>=0 else Vector2.INF
	return member_target(b,u.people.pos[j],v,w,seed_id,0.,u.people.old_face[j],u.model.hull_step,u,j)

func member_target(b,start:Vector2,v:Squad,w:Dictionary,seed_id:int,alt:=0.,bearing:=INF,turn:=0.,shooter:Squad=null,seat:=-1,checks:=10) -> Vector2:
	var people:=v.people
	var size:int=people.health.size()
	if native and shooter!=null and size>=3 and seed_id>=0 and not shooter.aerial and not v.aerial and v.altitude<=3. and b.map.native and b.traffic.stamp==b.time and b.traffic.prepare_safety(b):
		if shooter.embarked() or v.embarked() or v.hp<=0. or shooter.hp<=0. or v.team==shooter.team: return Vector2.INF
		var result:PackedInt32Array=b.traffic.member_hits(b.map,start,shooter,v,w,seed_id,bearing,turn,seat,checks)
		if not result.is_empty():
			if result.size()>1: b.discipline.blocked(shooter,b.time)
			return people.pos[result[0]] if result[0]>=0 else Vector2.INF
	var fallback:=Vector2.INF
	for i in size:
		var j:=(seed_id+i)%size
		if people.health[j]<=0: continue
		var p:Vector2=people.pos[j]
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
	var kind:=Geometry.sensor(observer)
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
				var dist_sq:=p.distance_squared_to(target.pos)
				if dist_sq<=radius_sq and (observer!=null or target.altitude<=3.) and dist_sq<=radius_sq*Geometry.detection_sq(kind,Geometry.signature(b.map,target,tick)):
					tested+=1
					if (Geometry.visible(b,p,observer,target) if observer else b.map.air_clear(p,maxf(2.,altitude),target.pos,Geometry.height(target),-1,target.garrison)):
						if observer and b.monitor and target.seen<tick: b.monitor.contact(observer,target,tick)
						target.seen=tick+3
						continue
				if list[keep]!=target: list[keep]=target
				keep+=1
			if keep<list.size(): list.resize(keep)

func scan(b, u:Squad, radius:float) -> bool:
	var tick:int=b.time
	var tactical:bool=b.tactics!=null
	var pad:=(16. if b.tactics else 4.) if u.model.k==0 else 0.
	var source:int=u.source if u.response>=tick else -1
	var ranked:bool=table.active and not table.contacts[1-u.team].is_empty()
	var urgent:=pad==0. and u.close_tick==tick
	var limit:=6 if tactical and not urgent and b.living.size()>160 else 12
	var cap:=2 if tactical and pad>0. else limit
	direct_slots.clear()
	if pad>0. and tactical:
		orders_ready=false
		alternate.fill(null)
		alt_scores.fill(0.)
	var found:=false
	var result:=PackedFloat64Array()
	if ranked and table.combined:
		result=table.acquire(b,u,selection.weights,radius,pad,source,urgent,cap,CLOSE)
	if not result.is_empty():
		# Restore the same slot order and aggregate cooldowns used by the
		# live scan, even when no eligible enemy is inside the radius.
		var end:=1+4*(1+2*cap)
		var available:=int(result[end])
		if pad>0.: u.cooldown.fill(1.)
		for slot in u.cooldown.size():
			if not (available&(1<<slot)): continue
			direct_slots.append(slot)
			if pad>0.: u.cooldown[slot]=0.
		found=ranked_scan(b,u,result,urgent,cap,pad,true)
	else:
		if pad>0. and not u.people.ready(u,tick): return false
		found=scan_slots(b,u,radius,pad,source,urgent,tick,cap,ranked)
	if tactical and found and pad>0.:
		if u.engagement and u.engagement.gunner>=0: reserve_lane(b,u)
		for i in direct_slots:
			if targets[i]:
				if u.contact_until<tick: u.next_plan=mini(u.next_plan,tick+1)
				u.contact=targets[i].pos
				u.contact_until=tick+8
				break
	return found

# A squad ranks two candidates per weapon before trying actual muzzles.
# Keep one lane for a reported third contact when the chosen operator
# would otherwise stare at two obstructions. Never reuse a native aim
# tape after replacing one of the contacts that it was computed against.
func reserve_lane(b,u:Squad):
	var task:=u.engagement
	var slot:=task.slot
	if not slot in direct_slots or not targets[slot]: return
	var v:Squad=task.target.get_ref()
	if not v or v.seen<b.time or v.hp<=0 or v==targets[slot] or v==alternate[slot]: return
	var start:=u.people.pos[task.gunner]
	var w:Dictionary=u.model.weapons[slot]
	var d:=start.distance_to(v.pos)
	if not can_engage(b,u,v,w,d) or not Geometry.visible(b,start,u,v): return
	if alternate[slot] and Geometry.visible(b,start,u,alternate[slot]): return
	var score:float=w.vs[v.protection]*(1.-.55*d/w.range)
	if not v.people.foot: score*=Armour.factor(v,w,start,d)
	if score<=0.: return
	alternate[slot]=v
	alt_scores[slot]=score
	orders_ready=false
	volley.clear()

# Reference path and compatibility with a pre-acquisition extension. The
# personnel pass has already checked costs for individual loadouts.
func scan_slots(b,u:Squad,radius:float,pad:float,source:int,urgent:bool,tick:int,cap:int,ranked:bool) -> bool:
	var weapons:Array=u.model.weapons
	if not ranked and pad==0.:
		for list:Array in shortlist: list.clear()
	var reach:=0.0
	var mask:=0
	for i in weapons.size():
		if u.cooldown[i]>.0001 and pad>0.: continue
		var w:Dictionary=weapons[i]
		if w.indirect or w.get("air_only",false) or (pad==0 and not u.can_fire(w)): continue
		direct_slots.append(i)
		if ranked:
			# The native catalogue already holds ranges and armour matchups.
			# Only this shooter's available slots and scan radius can change.
			mask|=1<<i
			reach=maxf(reach,w.range+pad)
			continue
		max_dist[i]=w.range+pad
		# A rear launcher can be outside the blind zone even when the
		# squad anchor is inside it. The muzzle check remains exact.
		min_dist[i]=w.min-pad
		base_range[i]=w.range
		bonuses[i]=w.vs
		at_slot[i]=int(w.anti_tank)
		reach=maxf(reach,max_dist[i])
	if direct_slots.is_empty(): return false
	radius=minf(radius,reach)
	if ranked:
		var result:=table.rank(selection.weights,u,radius,pad,source,urgent,tick,cap,mask,CLOSE*1.25)
		return ranked_scan(b,u,result,urgent,cap,pad,false)
	return script_scan(b,u,radius,source,urgent,pad,cap)

func ranked_scan(b,u:Squad,result:PackedFloat64Array,urgent:bool,cap:int,pad:float,combined:bool) -> bool:
	tested+=int(result[0])
	if result[0]==0.: return false
	var list:Array=table.contacts[1-u.team]
	var seats=PackedInt32Array()
	if combined:
		var start:=2+4*(1+2*cap)
		if result.size()>start: seats=result.slice(start)
	elif not pad:
		seats=table.sight(b,self,u,result,urgent,cap)
	var found:=false
	var foot:=false
	for i in direct_slots:
		var base:=1+i*(1+2*cap)
		var n:=int(result[base])
		if not n: continue
		if pad>0.:
			targets[i]=list[int(result[base+1])]
			scores[i]=result[base+2]
			if targets[i].people.foot: foot=true
			if n>1:
				alternate[i]=list[int(result[base+3])]
				alt_scores[i]=result[base+4]
				if alternate[i].people.foot: foot=true
			found=true
			continue
		var w:Dictionary=u.model.weapons[i]
		for j in n:
			var v:Squad=list[int(result[base+1+2*j])]
			if v.people.foot and not Geometry.identifies(b,u,v): continue
			var seat:=int(seats[i*cap+j]) if not seats.is_empty() else table.LIVE
			if seat<table.CLEAR_HULL: seat=checked_seat(b,u,v,seats,seat)
			if seat==table.OCCLUDED: continue
			var point:Vector2
			if seat!=table.LIVE:
				point=v.pos if seat==table.CLEAR_HULL else v.people.pos[seat]
				if not viable(b,u,v,w,u.pos,point): continue
			else: point=sight_point(b,u,v,w,not urgent)
			if not point.is_finite() or not safe_impact(b,u,v,w,point): continue
			aim_points[i]=point
			scores[i]=result[base+2+2*j]
			targets[i]=v
			found=true
			break
	if pad>0. and combined and table.orders and not seats.is_empty():
		orders_ready=true
		volley=seats
	elif foot: volley=seats if combined else table.volley(b,u,result)
	return found

func script_scan(b,u:Squad,radius:float,source:int,urgent:bool,pad:float,limit:int) -> bool:
	var p:Vector2=u.pos
	var buckets:Array=bins[1-u.team]
	var left_edge:PackedInt32Array=live_left[1-u.team]
	var right_edge:PackedInt32Array=live_right[1-u.team]
	var weapons:Array=u.model.weapons
	var tick:int=b.time
	var tactical:bool=b.tactics!=null
	var aim:int=u.aim
	var rank:bool=selection.enabled[u.team]
	var individual:bool=tactical and pad>0.
	var found:=false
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
				var tracking:=pad==0. and v.id==u.sight_id and u.sight_tick>=tick-1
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
					if tracking and not rank: bias*=1.25
				if rank: bias*=selection.rating(u,v,d,tracking)
				for i in direct_slots:
					if d>max_dist[i] or d<min_dist[i] or (v.altitude>3. and not Geometry.air_capable(weapons[i])):
						continue
					# Keep scarce AT rounds for armour when regular weapons suffice.
					if at_slot[i] and (v.protection==5 or (kind==3 and u.at_rounds<=1 and v.id!=source)):
						continue
					var value:float=bonuses[i][v.protection]*(1.0-0.55*d/base_range[i])
					if tracking and not rank: value*=1.23
					if value<=0: continue
					if kind!=0:
						# Skip the armour calculation only when even its strict upper
						# bound cannot reach the shortlist. The infantry pass keeps two.
						var bound:=value*1.2801
						if tactical or urgent or rank: bound*=bias
						elif v.id==source: bound+=5.
						if bound<=(alt_scores[i] if individual else scores[i]): continue
						value*=Armour.factor(v,weapons[i],p,d)
						if value<=0: continue
					if tactical or urgent or rank: value*=bias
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
						var cap:=limit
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
				if not safe_impact(b,u,pair[1],weapons[i],point): continue
				aim_points[i]=point
				scores[i]=pair[0]
				targets[i]=pair[1]
				found=true
				break
			shortlist[i].clear()
	return found

func damage(b, v, w: Dictionary, attacker=null, point:=Vector2.INF, factor:=1.0,seat:=-1,muzzle:=Vector2.INF,responsible:=-1):
	if v.hp<=0 or factor<=0 or w.vs[v.model.protection]<=0: return
	var base:=-1.
	if not v.people.foot and w.has("pen") and (attacker!=null or w.indirect):
		var origin:Vector2=muzzle if muzzle.is_finite() else (attacker.pos if attacker!=null else v.pos)
		if native and settlement and v.garrison<0:
			var result:=Armour.impact(b.map,v,w,origin,factor)
			factor=result[0]
			base=result[5]
		else:
			factor*=Armour.factor(v,w,origin,origin.distance_to(v.pos),true)
		v.last_hit=b.time
		if factor<=0.:
			if table.active: table.refresh(v,true)
			return
	if base<0.:
		var cover_point:Vector2=point if v.people.foot and point.is_finite() else v.pos
		var cover:float=1.-.22*b.map.cover_at(b.map.index(cover_point)) if v.altitude<=3. else 1.
		if v.garrison>=0: cover*=b.Garrison.reduction(b.environment.props.stage[v.garrison],w.get("kind",""))
		elif v.prone and v.people.foot and not v.moving and not v.riding_car() and w.get("kind","")=="shell":
			# A low silhouette helps against fragments from a later blast.
			# A direct or very close hit still carries its full damage.
			cover*=lerpf(.48,1.,smoothstep(.22,.58,factor))
		base=w.damage*factor*w.vs[v.model.protection]*cover
	var loss:float=base*b.rng.randf_range(.95,1.05)
	if attacker!=null and attacker.isolated: loss*=b.ISOLATED_FIRE
	# Full-effect peer tank hits should finish a pristine hull in three.
	# Retain the armour calculation for weak hits, range and older guns.
	if v.role==2 and attacker!=null and attacker.role==2 and w.get("kind","")=="cannon" and factor>=.9 and not attacker.isolated:
		if (attacker.model.id==10)==(v.model.id==10):
			loss=maxf(loss,v.model.hp*.334)
	if v.people.foot and v.garrison<0 and w.get("kind","")=="auto" and factor>0.:
		loss=maxf(loss,v.people.max_hp)
	loss=minf(v.hp,loss/v.health_scale())
	var old:float=v.people.effective(v)
	var was:int=v.people.alive
	var explosive:bool=v.people.foot and w.get("kind","") in ["shell","bomb","rocket","missile","mortar","grenade","collapse","nuclear"]
	var impact:=point if explosive and point.is_finite() else muzzle
	if not impact.is_finite() and attacker!=null: impact=attacker.pos
	loss=v.people.hit(b,v,loss,point if point.is_finite() else v.pos,seat,impact,explosive)
	if was!=v.people.alive: volley.clear()
	if table.active: table.refresh(v,true)
	if loss<=0.: return
	v.last_hit=b.time
	var team:int=attacker.team if attacker!=null else responsible
	v.last_hit_team=team
	v.last_hit_by=weakref(attacker) if attacker!=null else null
	var friendly:bool=team==v.team
	if friendly: b.discipline.charge(b,v,attacker,team,loss,was,w.get("support",w.get("kind","")))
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
		if (v.model.k==5 or (v.aerial and (v.hp<v.model.hp*.35 or v.ammo<.5))) and not v.concealment:
			# Keep one escape point under sustained fire. The old seven-tick
			# reverse expired just before the next hit, causing repeated
			# forward/reverse changes instead of a withdrawal.
			if v.avoid_until<=b.time:
				v.avoid=v.pos.move_toward(group.entry,18.)
			v.avoid_until=b.time+(38 if v.role==5 else 18)
		elif attacker.seen>=b.time:
			v.source=attacker.id
	group.last_loss=b.time
	if not friendly and team>=0: b.report_contact(v)
	if not friendly: b.heat = minf(1, b.heat + loss * 0.0027)

# Signed solution up to the fire decision. A failed track cannot be turned
# into a lucky hit by rounding up a negative value before dispersion.
static func hit_chance(map:Terrain,v:Squad,w:Dictionary,start:Vector2,end:Vector2,d:float,retained:float,speed:=0.) -> float:
	var chance:float=Ballistics.accuracy(w,d)*retained*Stability.target_factor(v,start,end)*map.atomic_visibility
	if v.altitude<=3.:
		var cell:=map.index(end)
		chance*=1.-.12*map.cover_at(cell)
		if Geometry.wooded_cell(map,cell): chance*=.64
	if v.prone and not v.moving and not v.aerial: chance*=.61 if v.people.foot else .88
	var guided:bool=w.kind=="missile"
	var far:=maxf(0.,(d*Pace.METRES-600.)/3000.)
	var edge:=Ballistics.falloff(w,d)
	# Even a guided round needs a continuous track. At the edge of range
	# walking with a shoulder weapon also leaves little time to hold aim.
	chance-=edge*((.03 if guided else .067)+speed*(.14 if w.mount==Stability.HAND else .062))
	chance-=far*far*speed*(.32 if guided else .56)
	return minf(chance,.97)

static func worthwhile(w:Dictionary,chance:float,d:float) -> bool:
	# Cost per attempt matters most for the limited AT magazine.
	return chance>.035+.055*Ballistics.falloff(w,d)+(.09 if w.anti_tank else 0.)

static var settlement:=ClassDB.class_exists(&"SmogKernel") and ClassDB.class_has_method(&"SmogKernel",&"shot_solution") \
	and ClassDB.class_has_method(&"SmogKernel",&"plate_impact") and ClassDB.class_has_method(&"SmogKernel",&"blast_field")

# One evaluation for acquisition or release. The body actually intercepted
# by a dispersed shot can still require a different power calculation.
static func solution(map:Terrain,v:Squad,w:Dictionary,start:Vector2,end:Vector2,d:float,motion:Vector4) -> PackedFloat64Array:
	var low:=1.
	if v.prone and not v.moving and not v.aerial: low=.61 if v.people.foot else .88
	var profile:Array=Ballistics.PROFILE[w.kind]
	return ClassDB.class_call_static(&"SmogKernel",&"shot_solution",start,end,v.pos,v.prev,v.people.pos,v.people.prev,
		float(v.model.step_speed),float(w.range),float(w.accuracy),w.kind=="missile",w.mount==Stability.HAND,bool(w.anti_tank),
		d,motion.x,motion.dot(w.sensitivity),map.width,map.pitch,map.tiles,map.shelter,map.obscurity,map.atomic_visibility,
		v.altitude,low,Pace.METRES,profile[0],profile[1],profile[2])

static func viable(b,u,v,w:Dictionary,start:Vector2,end:Vector2,person:=-1,d:=-1.) -> bool:
	if d<0.: d=start.distance_to(end)
	var motion:=Stability.load_at(u,person)
	# Acquisition precedes the turn. Ignore transient slew only in this
	# estimate, then use the actual swing at release.
	motion.w=0.
	if settlement and b.map.native:
		return solution(b.map,v,w,start,end,d,motion)[2]>0.
	var p:=hit_chance(b.map,v,w,start,end,d,Stability.retention(w,motion,d),motion.x)
	return worthwhile(w,p,d)

func shoot(b,u,v,i:int,person:=-1,aim_point:=Vector2.INF) -> bool:
	var w:Dictionary=u.model.weapons[i]
	if v.hp<=0. or u.hp<=0. or not u.can_fire(w) or w.vs[v.model.protection]<=0: return false
	if v.people.foot and not Geometry.identifies(b,u,v): return false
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
	if not safe_impact(b,u,v,w,aim):
		b.discipline.blocked(u,b.time)
		return false
	var d:=start.distance_to(aim)
	var motion:=Stability.load_at(u,person)
	var moving:=motion.x>.01
	var result:=solution(b.map,v,w,start,aim,d,motion) if native and settlement else PackedFloat64Array()
	var retained:=result[1] if not result.is_empty() else Stability.retention(w,motion,d)
	var chance:=result[0] if not result.is_empty() else hit_chance(b.map,v,w,start,aim,d,retained,motion.x)
	var release:=result[2]>0. if not result.is_empty() else worthwhile(w,chance,d)
	if not release:
		if person<0: u.search_at=0
		return false
	if person<0: u.engaged_until=maxi(u.engaged_until,b.time+ceili(w.cycle/b.DT))
	if not u.aerial and not v.aerial:
		u.last_clash=b.time
		v.last_clash=b.time
		v.incoming=b.time
		if v.riding_car() or (not v.people.foot and (w.anti_tank or w.kind=="cannon")):
			var group=b.groups[v.group]
			if v.riding_car() or v.rider:
				group.lift_risk=v.pos
				group.lift_risk_until=b.time+80
			group.car_risk=v.pos
			group.car_risk_at=b.time
			group.car_risk_order=group.order_id
	var delta:=Ballistics.deviation(b.rng,w,d,chance,moving,retained,result[4] if not result.is_empty() else -1.)
	var hit:=Ballistics.inside(delta)
	if w.kind=="auto" and v.people.foot and v.garrison<0:
		hit=Ballistics.inside(delta/1.15)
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
		scale*=result[3] if not result.is_empty() and point==aim else Ballistics.power(w,start.distance_to(point))
		if w.kind=="cannon" and struck.people.foot:
			blast_squad(b,struck,w,u,point,Ballistics.CANNON_RADIUS,scale*.5,true)
			if not blast_field(b,point,Ballistics.CANNON_RADIUS,scale*.5,w,u,-1,struck):
				# During a relay a living member can lag far behind the
				# squad anchor. Test the same bodies as the safety check.
				for nearby:Squad in b.living:
					if nearby==struck or nearby.hp<=0. or nearby.embarked() or not nearby.people.foot: continue
					blast_squad(b,nearby,w,u,point,Ballistics.CANNON_RADIUS,scale*.5)
		else:
			damage(b,struck,w,u,point,scale,seat,start)
	if struck.altitude<=3. and w.kind not in ["rifle","mg","hmg"]:
		volley.clear()
		b.environment.impact(end,w)
		b.quarters.flush(b,u,u.team)
	consume(b,u,w)
	var round_id:int=u.round_index[i]
	if person<0:
		u.cooldown[i] = w.cycle * u.crew_delay()
		if i==0: u.last_shot=b.time
		u.round_index[i]+=int(w.trace[0])
	else:
		u.last_shot=b.time
		u.people.last_shot[person]=b.time
		round_id=u.people.belt[person]
		u.people.belt[person]+=int(w.trace[0])
	# Immutable sprite geometry for the display thread, including secondary slots.
	var source:=Vector4(u.model.id,i,u.heading,u.gun_yaw if person<0 else u.people.facing[person])
	if person>=0:
		source.z=float(not moving and (u.people.planted(person,b.time) or w.kind=="missile"))
	b.report_contact(u)
	shots.append([start,end,w.kind,u.team,u.seen>=b.time,w.trace,round_id,hit and struck.model.k!=0,0.,source,8*u.id+person+1])
	if person<0 and u.model.nato: shots[-1].append(u.model.sku)
	fired += 1
	return true

func select_barrage(b,u:Squad,w:Dictionary) -> Vector2:
	u.spot=null
	var dest:=Vector2.INF
	var area:Vector3=b.fire_zone(b.groups[u.group].account)
	if area.z > 0:
		for j in 8:
			var p: Vector2 = Vector2(area.x, area.y) + Vector2.RIGHT.rotated(b.rng.randf() * TAU) * sqrt(b.rng.randf()) * area.z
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
	if not u.can_fire(w) or b.fire_budget(b.groups[u.group].account)<=0: return false
	var zone:Vector3=b.fire_zone(b.groups[u.group].account)
	if zone!=u.mission_zone or u.sight_tick<b.time-1 or u.sight_slot!=0:
		u.mission=Vector2.INF
	# An ordered zone keeps its chosen point during traverse. A moving
	# carriage can still cross either range boundary before release.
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
	var flight := ceili((0.88 + Pace.metres(distance) * 0.00155) / b.DT)
	shells.append([b.time+flight,dest,1-u.team,w,u])
	u.last_shot=b.time
	var source:=Vector4(u.model.id,0,u.heading,u.gun_yaw)
	if zone==Vector3.ZERO: b.report_contact(u)
	shots.append([u.pos,dest,w.kind,u.team,u.seen>=b.time,[1,0,flight*b.DT],0,false,w.blast,source,8*u.id])
	if u.model.nato: shots[-1].append(u.model.sku)
	u.cooldown[0] = w.cycle * u.crew_delay() * 100.0 / b.fire_budget(b.groups[u.group].account)
	consume(b,u,w)
	b.groups[u.group].next_gun = b.time + 3
	fired += 1
	return true

# Shrapnel only. Use the standing walls and terrain at impact, before
# this round can demolish the obstacle. Ignore the occupied building
# itself because its stage already sets the occupant's protection.
static func fragment(b,v,origin:Vector2,point:Vector2,factor:float) -> float:
	if origin.distance_squared_to(point)<3.*3.: return factor
	var za:float=b.map.altitude(origin)+1.
	var zb:float=b.map.altitude(point)+(.44 if v.prone else 1.25)
	if v.garrison>=0: zb=b.map.altitude(point)+3.25
	if b.map.obstruction(origin,point,za,zb,-1,v.garrison)<1.: return factor*.30
	return factor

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
		if w.get("kind","")=="shell": factor=fragment(b,v,p,point,factor)
		damage(b,v,w,gunner,point,factor,j,Vector2.INF,responsible)

func impact(b,p:Vector2,team:int,w:Dictionary,gunner=null):
	# Soldier positions can extend outside the squad's cell, including
	# across a bridge. Check actual positions, not only the squad anchor.
	var radius:float=w.blast
	if not blast_field(b,p,radius,.68,w,gunner,1-team):
		for v:Squad in b.living:
			if v.hp<=0 or v.altitude>3. or v.embarked(): continue
			if v.people.foot:
				blast_squad(b,v,w,gunner,p,radius,.68,false,1-team)
			else:
				var d2:=p.distance_squared_to(v.pos)
				if d2<radius*radius:
					damage(b,v,w,gunner,v.pos,Ballistics.splash(sqrt(d2),radius),-1,Vector2.INF,1-team)
	# Resolve the footprint once, even if there is nobody in the blast radius.
	b.environment.impact(p,w,b,1-team,gunner)
	b.quarters.flush(b,gunner,1-team)
	b.Defilade.concussion(b,p,radius)

# A collapse can eject residents after the body rebuild. Ignore this
# snapshot for the rest of the step, then reuse the next fresh one.
var blast_evacuations:=0
var blast_invalid_tick:=-1

func blast_field(b,p:Vector2,radius:float,scale:float,w:Dictionary,gunner,responsible:int,primary:Squad=null) -> bool:
	var t=b.traffic
	if not native or not settlement or not t._packed or t.stamp!=b.time or radius<=0.: return false
	var evacuations:int=b.quarters.evacuations[0]+b.quarters.evacuations[1]
	if evacuations!=blast_evacuations:
		blast_evacuations=evacuations
		blast_invalid_tick=b.time
	if blast_invalid_tick==b.time: return false
	var hits:PackedFloat64Array=ClassDB.class_call_static(&"SmogKernel",&"blast_field",p,radius,scale,t.points,t.seats,t.count)
	for j in range(0,hits.size(),2):
		var idx:=int(hits[j])
		var v:Squad=t.owners[idx]
		var seat:int=t.seats[idx]
		if v.hp<=0 or v.embarked() or (seat>=0 and v.people.health[seat]<=0.): continue
		if primary!=null and (v==primary or seat<0): continue
		var factor:=hits[j+1]
		if seat>=0 and w.get("kind","")=="shell": factor=fragment(b,v,p,t.points[idx],factor)
		damage(b,v,w,gunner,t.points[idx],factor,seat,Vector2.INF,responsible)
	return true
