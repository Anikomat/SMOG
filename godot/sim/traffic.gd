extends RefCounted
# One combat-space index for moving hulls, individual soldiers, fire lanes
# and blast safety. Passengers have no outside body. A house protects its
# occupants from contact but its windows still count in the blast query.
const Squad=preload("res://sim/squad.gd")
const CELL:=24.
const STRIDE:=4096
# Amortize a single native grid over driving, contacts and fire traces
# even during the opening waves, before both sides reach full strength.
const BULK_MIN:=50
# The margin is used for bin membership only. Collision and actual shots
# still use physical body radii, independent of intended weapon dispersion.
const Geometry=preload("res://sim/fire_geometry.gd")
const SAFETY_FAN=Geometry.SAFETY_FAN
const Structures=preload("res://sim/structures.gd")
const PARKING_RANGE=preload("res://sim/parking_route.gd").LIMIT
const IMPACT:={"kind":"ram","vs":[1.,1.,1.,1.,1.,1.,1.],"damage":1.,"indirect":true}
var stamp:=-1
# Sparse fallback, also exposed to the grid parity tests. The dense
# simulation reads offsets directly and never copies every occupied bin.
var _bins:={}
var bins:Dictionary:
	get:
		if _packed and _bins.is_empty():
			var w:=_grid[0]
			for j in range(_grid.size()-_grid[1],_grid.size()):
				var cell:=_grid[j]
				_bins[(cell/w-1)*STRIDE+cell%w-1]=_grid.slice(_grid[2+cell],_grid[3+cell])
		return _bins
var active:=[]
var owners:=[]
var points:=PackedVector2Array()
var radii:=PackedFloat32Array()
var motions:=PackedVector2Array()
var floors:=PackedFloat32Array()
var seats:=PackedInt32Array()
var hulls:=PackedInt32Array()
var count:=0
var native:=preload("res://sim/compute.gd").enabled
var _identity:=PackedInt32Array()
var _grid:=PackedInt32Array()
var _clearance2:=PackedFloat32Array()

# Nearby approaches share a short right-of-way lease. The axis is fixed
# for the duration so a passing manoeuvre cannot flip the priority.
const CROSS_RADIUS:=16.
const CROSS_WINDOW:=60
const CROSS_IDLE:=12
const CLEAR_TICKS:=18
class Junction:
	var at:Vector2
	var axis:Vector2
	var until:int
	var last:int
	var clear_until:int

var junctions:=[{},{}]

func junction(team:int,p:Vector2) -> Junction:
	var zones:Dictionary=junctions[team]
	var node:Junction=zones.get(Vector2i((p/CROSS_RADIUS).floor()))
	if not node or stamp-node.last>=CROSS_IDLE or p.distance_squared_to(node.at)>CROSS_RADIUS*CROSS_RADIUS: return null
	if stamp>=node.until:
		node.axis=node.axis.orthogonal()
		node.until=stamp+CROSS_WINDOW
	return node

func reserve(team:int,p:Vector2,axis:Vector2,locked:bool) -> Junction:
	var node:=Junction.new()
	node.at=p
	node.axis=axis
	node.clear_until=stamp+(CLEAR_TICKS if locked else 0)
	node.until=node.clear_until+CROSS_WINDOW
	node.last=stamp
	var zones:Dictionary=junctions[team]
	var key:=Vector2i((p/CROSS_RADIUS).floor())
	for y in range(-1,2):
		for x in range(-1,2): zones[key+Vector2i(x,y)]=node
	return node

var _tried:=false
var _packed:=false

func rebuild(b):
	stamp=b.time
	if stamp%CROSS_WINDOW==0:
		for zones:Dictionary in junctions:
			for key in zones.keys():
				if stamp-zones[key].last>=CROSS_IDLE: zones.erase(key)
	_grid.clear()
	_clearance2.clear()
	_tried=false
	var bulk:bool=native and b.living.size()>=BULK_MIN
	if _packed or bulk: _bins.clear()
	else:
		for list in active: list.clear()
	active.clear()
	_packed=false
	hulls.clear()
	var old:=count
	count=0
	for u:Squad in b.living:
		if u.hp<=0. or u.embarked() or u.altitude>3.: continue
		if bulk and u.people.foot:
			# Pack a squad in one pass. Fetch the three member columns once
			# and reserve the full span before compacting the live seats.
			var health:=u.people.health
			var current:=u.people.pos
			var previous:=u.people.prev
			var identity:=u.id*2+u.team
			if count+health.size()>owners.size(): grow(count+health.size())
			for j in health.size():
				if health[j]<=0.: continue
				owners[count]=u
				_identity[count]=identity
				seats[count]=j
				points[count]=current[j]
				radii[count]=.34
				motions[count]=current[j]-previous[j]
				count+=1
		elif u.people.foot:
			for j in u.people.health.size():
				if u.people.health[j]>0.: add(b,u,u.people.pos[j],j,.34,bulk)
		else:
			if not u.aerial:
				u.traffic_body=count
				hulls.append(count)
			add(b,u,u.pos,-1,1.14 if u.role==2 else .89,bulk)
	for i in range(count,old): owners[i]=null

	# Reuse the ordered native bins for all queries. Very small groups and
	# out-of-field staging positions can always use the sparse script grid.
	if bulk and count:
		var m=b.map
		floors=ClassDB.class_call_static(&"SmogKernel",&"body_heights",points,count,m.width,m.pitch,m.planes,m.has_relief,m.heights)
		if prepare_safety(b):
			_packed=true
			if not hulls.is_empty():
				_clearance2=ClassDB.class_call_static(&"SmogKernel",&"hull_clearance",_grid,points,_identity,hulls,count,CELL,16.)
		else:
			for i in count:
				insert(i,points[i],.34 if seats[i]>=0 else (1.14 if owners[i].role==2 else .89))

func grow(required:int):
	var n:=maxi(128,required*2)
	owners.resize(n)
	points.resize(n)
	seats.resize(n)
	_identity.resize(n)
	radii.resize(n)
	floors.resize(n)
	motions.resize(n)

func add(b,u:Squad,p:Vector2,seat:int,radius:float,bulk:bool):
	var i:=count
	count+=1
	if count>owners.size(): grow(count)
	owners[i]=u
	_identity[i]=u.id*2+u.team
	seats[i]=seat
	points[i]=p
	radii[i]=radius
	motions[i]=p-(u.prev if seat<0 else u.people.prev[seat])
	if not bulk:
		floors[i]=b.map.altitude(p)
		insert(i,p,radius)

func insert(i:int,p:Vector2,radius:float):
	# Duplicate edge bodies only. A ray visits a single chain of cells.
	var margin:=radius+.13+SAFETY_FAN
	for y in range(floori((p.y-margin)/CELL),floori((p.y+margin)/CELL)+1):
		for x in range(floori((p.x-margin)/CELL),floori((p.x+margin)/CELL)+1):
			var key:=y*STRIDE+x
			if not _bins.has(key): _bins[key]=[]
			var list:Array=_bins[key]
			if list.is_empty(): active.append(list)
			list.append(i)

func bucket(x:int,y:int):
	if not _packed: return _bins.get(x+y*STRIDE)
	var w:=_grid[0]
	if x< -1 or x>w-2 or y< -1 or y>w-2: return null
	var k:=2+(y+1)*w+x+1
	if _grid[k]==_grid[k+1]: return null
	return _grid.slice(_grid[k],_grid[k+1])

func friendly_at(b,team:int,p:Vector2,r:float,exclude=null) -> bool:
	if stamp!=b.time: rebuild(b)
	for y in range(floori((p.y-r)/CELL),floori((p.y+r)/CELL)+1):
		for x in range(floori((p.x-r)/CELL),floori((p.x+r)/CELL)+1):
			var list=bucket(x,y)
			if list==null: continue
			for i:int in list:
				var v=owners[i]
				if v!=exclude and v.team==team and v.hp>0 and points[i].distance_squared_to(p)<=r*r and (seats[i]<0 or v.people.health[seats[i]]>0.): return true
	return false

# The ordered grid is shared with vehicle collisions and direct hits.
# Owners can die or embark after indexing. Check them before resolving.
func prepare_safety(b) -> bool:
	if stamp!=b.time: rebuild(b)
	if not native or count<BULK_MIN: return false
	if not _tried:
		_tried=true
		_grid=ClassDB.class_call_static(&"SmogKernel",&"traffic_index",points,radii,count,ceili(b.map.extent/CELL)+2,CELL,SAFETY_FAN)
	return not _grid.is_empty()

func live_blocker(i:int,u:Squad,v:Squad) -> bool:
	var q:Squad=owners[i]
	return q!=v and q.hp>0. and q.team==u.team and q.garrison<0 and not q.embarked() and (seats[i]<0 or q.people.health[seats[i]]>0.)

# Empty result means the caller should run its original per-seat search.
func member_hits(m,start:Vector2,u:Squad,v:Squad,w:Dictionary,seed_id:int,bearing:float,turn:float,seat:int,checks:int) -> PackedInt32Array:
	var arc:=Geometry.arc_limits(u,w)
	var params:=PackedFloat64Array([seed_id,bearing,turn,w.cone,w.min,w.range,checks,Geometry.height(u),Geometry.height(v),
		u.garrison,v.garrison,u.id*2+u.team,seat,arc[0],arc[1],int(w.kind in Geometry.HEAVY),int(u.moving),SAFETY_FAN,Geometry.Pace.METRES,CELL])
	var s=m.structures
	var result:PackedInt32Array=ClassDB.class_call_static(&"SmogKernel",&"members",start,v.people.pos,v.people.health,params,
		_grid,points,radii,floors,_identity,seats,m.width,m.pitch,m.has_relief,m.planes,m.relief_area,m.tiles,m.obscurity,m.smoke,
		s.stride,Structures.BIN,s.rows,s.bounds_data,s.standing)
	for i in range(1,result.size()):
		if not live_blocker(result[i],u,v): return PackedInt32Array()
	return result

func risky(b,u:Squad,v:Squad,seat:int,a:Vector2,end:Vector2,za:float,zb:float,fan:float) -> bool:
	if prepare_safety(b):
		var hit:int=ClassDB.class_call_static(&"SmogKernel",&"safety",a,end,za,zb,u.id*2+u.team,seat,fan,CELL,
			_grid,points,radii,floors,_identity,seats)
		if hit==-1: return false
		if hit>=0 and live_blocker(hit,u,v): return true
	return intercept(b,u,v,seat,a,end,za,zb,true,fan).y>=0.

# Return the first body along the actual ray. Intended safety checks consider
# friendly silhouettes only. Ballistic resolution includes both teams.
func intercept(b,u,v,seat:int,a:Vector2,end:Vector2,za:float,zb:float,safety:bool,fan:=0.) -> Vector2:
	if stamp!=b.time: rebuild(b)
	if not safety and _packed and native and v!=null:
		var candidate:Vector2=ClassDB.class_call_static(&"SmogKernel",&"intercept",a,end,za,zb,u.id*2+u.team,
			v.id*2+v.team,seat,CELL,_grid,points,radii,floors,_identity,seats)
		var i:=int(candidate.y)
		if i<0: return candidate
		var q:Squad=owners[i]
		if q!=v and q.hp>0. and q.garrison<0 and not q.embarked() and (seats[i]<0 or q.people.health[seats[i]]>0.):
			return candidate
		# An earlier shot killed the first blocker, or a squad went indoors.
		# Only the ordered live trace can find the next valid body.
	return trace_live(u,v,seat,a,end,za,zb,safety,fan)

func trace_live(u,v,seat:int,a:Vector2,end:Vector2,za:float,zb:float,safety:bool,fan:=0.) -> Vector2:
	var d:=end-a
	var length2:=d.length_squared()
	var best:=Vector2(1.,-1.)
	if length2<=.0001: return best
	var c:=Vector2i((a/CELL).floor())
	var finish:=Vector2i((end/CELL).floor())
	var step:=Vector2i(d.sign())
	var sx:=CELL/absf(d.x) if d.x else INF
	var sy:=CELL/absf(d.y) if d.y else INF
	var tx:=((c.x+int(d.x>0))*CELL-a.x)/d.x if d.x else INF
	var ty:=((c.y+int(d.y>0))*CELL-a.y)/d.y if d.y else INF
	while true:
		var list=bucket(c.x,c.y)
		if list!=null:
			for i:int in list:
				var q=owners[i]
				if q==v or q.hp<=0. or (safety and q.team!=u.team) or q.garrison>=0 or q.embarked(): continue
				if q==u and (seats[i]==seat or seat<0): continue
				if seats[i]>=0 and q.people.health[seats[i]]<=0.: continue
				var rel:=points[i]-a
				var t:=d.dot(rel)/length2
				if t<=.00001 or t>=1.: continue
				var r:=radii[i]+(.13+t*fan if safety else 0.)
				var cross:=rel.cross(d)
				var perpendicular:=cross*cross/length2
				if perpendicular>r*r: continue
				var entry:=maxf(.00001,t-sqrt((r*r-perpendicular)/length2))
				if entry>=best.x: continue
				var height:=lerpf(za,zb,t)-floors[i]
				if height<-.25 or height>(1.89 if seats[i]>=0 else 3.2): continue
				best=Vector2(entry,i)
		if c==finish or (best.y>=0 and best.x<=minf(tx,ty)): break
		if c.y==finish.y or (c.x!=finish.x and tx<ty):
			c.x+=step.x
			tx+=sx
		else:
			c.y+=step.y
			ty+=sy
	return best

static func shoulder(map,u:Squad,center:Vector2,offset:Vector2,dest:Vector2) -> Vector2:
	for side:float in [1.,-1.]:
		var via:=center+offset*side
		if via.x<1. or via.y<1. or via.x>map.extent-1. or via.y>map.extent-1.: continue
		if map.passable(u.pos,via,u.swim,u.clearance) and map.passable(via,dest,u.swim,u.clearance):
			return via
	return Vector2.INF

# The narrow phase below still reads each current rider, order, casualty
# and lane. Only positions, allegiance and the current driver's axis
# participate in the native broad phase.
func forward_bodies(u:Squad,axis:Vector2,reach:float) -> PackedInt32Array:
	var a:=u.pos
	if _packed and native and reach<=4096.:
		return ClassDB.class_call_static(&"SmogKernel",&"forward_bodies",a,axis,reach,CELL,u.id*2+u.team,_grid,points,_identity)
	var results:=PackedInt32Array()
	for y in range(floori((a.y-reach)/CELL),floori((a.y+reach)/CELL)+1):
		for x in range(floori((a.x-reach)/CELL),floori((a.x+reach)/CELL)+1):
			var list=bucket(x,y)
			if list==null: continue
			for j:int in list:
				var rel:=points[j]-a
				if owners[j]!=u and owners[j].team==u.team and rel.length_squared()<=reach*reach and rel.dot(axis)>=.01:
					results.append(j)
	return results

# Predict the intersection of two active approaches. Each vehicle that
# follows sees the same temporary priority, including the opposing lane.
func detect_junction(u:Squad,axis:Vector2,distance:float,bodies:PackedInt32Array) -> Junction:
	var stopped:=u.pos.distance_squared_to(u.before)<.01
	for j in bodies:
		if seats[j]>=0: continue
		var v:Squad=owners[j]
		if v.leg>=v.goals.size() or v.hp<=0. or v.aerial or v.embarked(): continue
		var lane:=Vector2.from_angle(v.heading)
		var rel:=points[j]-u.pos
		var stationary:=stopped and motions[j].length_squared()<.01
		if stationary and rel.length_squared()<5.*5. and lane.dot(axis)<-.94 and absf(rel.cross(axis))<2.:
			return reserve(u.team,u.pos+rel*.5,axis,true)

		var cross:=axis.cross(lane)
		if absf(cross)<.8: continue
		var mine:=rel.cross(lane)/cross
		var theirs:=rel.cross(axis)/cross
		if minf(mine,theirs)<=0. or maxf(mine,theirs)>14. or mine>distance: continue
		var boxed:=maxf(mine,theirs)<7. and stationary
		if not boxed and minf(mine,theirs)<5.: continue
		# A tracked unit pivoting in place does not yet commit to its
		# transient heading. Retain the ordinary bumper checks and the
		# special clearing manoeuvre if both vehicles are stationary.
		if not stationary and ((stopped and u.tracked) or (v.tracked and motions[j].length_squared()<.01)):
			continue
		var p:=u.pos+axis*mine
		var zone:=junction(u.team,p)
		return zone if zone else reserve(u.team,p,axis if mine<=theirs else lane,boxed)
	return null

# Predict short crossings from the previous completed step. Every driver
# sees the same motion snapshot, independent of the order of group updates.
# A stopped vehicle may still pivot to clear a blocked route.
func safe_speed(u:Squad,dest:Vector2,speed:float,dt:float,map=null) -> float:
	u.bypass_mark=Vector2.INF
	u.follow_speed=INF
	if count==0 or speed<=0.: return speed
	var a:Vector2=u.pos
	var distance:=a.distance_to(dest)
	var stride:=minf(speed*dt,distance)
	var passing:bool=map!=null and distance>8. and stamp>=u.bypass_after and u.shunt_left==0.
	var reach:=maxf(15. if map!=null and distance>5. else 7.,stride*2.3+3.8)
	# Vehicles fanning out onto assigned parking marks have intersecting
	# headings by design. Leave their final approach to ParkingRoute.
	var through:=map!=null and u.leg<u.goals.size() and (u.freight or u.pos.distance_squared_to(u.goals[-1])>PARKING_RANGE*PARKING_RANGE)
	var zone:=junction(u.team,a) if through and not junctions[u.team].is_empty() else null
	# A subsequent leg can start away from the indexed point. A fresh
	# reinforcement or a dismounted passenger may have no current row.
	var i:=u.traffic_body
	if not zone and i>=0 and i<_clearance2.size() and reach*reach<_clearance2[i] and native and owners[i]==u and points[i]==a and _identity[i]==u.id*2+u.team:
		return speed
	var aim:=a.direction_to(dest)
	var axis:=Vector2.from_angle(u.heading)
	# A wide forward turn can start with the goal behind the doors.
	# Match Drive's reverse threshold before looking for the next bumper.
	if map==null:
		if axis.dot(aim)<0.: axis=-axis
	elif u.shunt_left<0. or (u.shunt_left==0. and not u.tracked and distance<u.model.wheel_radius*3. and axis.dot(aim)<cos(PI*.56)):
		axis=-axis
	# Reserve tight parking clearances for the final approach. An occupied
	# intermediate bend still needs enough room to pivot onto its tangent.
	var maneuver:bool=map!=null and u.route_attempt>0 and u.leg==u.goals.size()-1 and u.shunt_left==0.
	if maneuver and not u.tracked:
		# At a crowded corner a wheeled vehicle cannot pivot before
		# steering. Test the tangent of its next short arc, not the
		# infinite line along its old heading.
		var turn:=axis.angle_to(aim)
		# Inside the wheel's minimum turning circle Drive sets up the
		# next arc in the opposite gear, including on a reverse approach.
		var radius:float=u.model.wheel_radius
		if u.parking_route and radius>0. and distance<2.*radius and absf(turn)<PI*.5 \
				and 2.*absf(sin(turn))>distance*(1./radius+.00001):
			axis=-axis
		axis=axis.rotated(clampf(turn,-.26,.26))
	var obstacle:=-1
	var blocked_waypoint:=-1
	var nearest:=minf(distance-2.,reach)
	var own:=1.14 if u.role==2 else .89
	var bodies:PackedInt32Array
	if _packed and native and reach<=4096.:
		bodies=ClassDB.class_call_static(&"SmogKernel",&"driving_bodies",a,axis,reach,CELL,u.id*2+u.team,
			_grid,points,_identity,seats,motions,radii,own,stride)
	else:
		bodies=forward_bodies(u,axis,reach)

	var result:=speed
	if bodies.is_empty() and not zone: return speed
	if not zone and through and distance>7.:
		zone=detect_junction(u,axis,distance,bodies)
	var lane_mark:=Vector2.INF
	if zone:
		var left:=(zone.at-a).dot(axis)
		var side:=(zone.at-a).cross(axis)
		if left> -8. and absf(side)<7. and distance>left-2.:
			# Clear a pre-existing lock only briefly. A car that already
			# crossed the stop line must be allowed to finish its turn.
			if stamp<zone.clear_until and left>0.:
				zone.last=stamp
				u.cross_wait=stamp
				u.back_out=left<12.
				return 0.
			if absf(axis.dot(zone.axis))>=.7 and left>0.: zone.last=stamp
			if left>5. and absf(axis.dot(zone.axis))<.7:
				result=minf(speed,maxf(0.,(left-10.)*1.8))
				u.cross_wait=stamp
				if result<.18: return 0.
			elif distance>maxf(14.,left+10.) and aim.dot(axis)>.8 and u.shunt_left==0.:
				# One moving look-ahead on our side of the road. Never
				# require a truck to park exactly on a temporary lane point.
				var along:=zone.axis if absf(aim.dot(zone.axis))>.707 else zone.axis.orthogonal()
				if along.dot(aim)<0.: along=-along
				var via:=a+along*10.+along.orthogonal()*clampf((zone.at-a).dot(along.orthogonal())+3.4,-4.,4.)
				if via==via.clampf(1.,map.extent-1.) and map.passable(a,via,u.swim,u.clearance) and map.passable(via,dest,u.swim,u.clearance):
					lane_mark=via
	var loading=u.rider.get_ref() if u.rider else null
	var cruising:=through and not zone and not maneuver and aim.dot(axis)>.91 and distance>6.
	for j:int in bodies:
		var rel:=points[j]-a
		var v:Squad=owners[j]
		if v==loading or v.aerial or v.garrison>=0 or v.hp<=0. or v.embarked(): continue
		if seats[j]>=0 and v.people.health[seats[j]]<=0.: continue
		var ahead:=rel.dot(axis)
		var gap:=own+radii[j]+.38
		var other:=motions[j]
		# A route node is only a guide. Keep the actual order, but move a
		# blocked internal node off a parked hull before starting the turn.
		if passing and seats[j]<0 and v.leg>=v.goals.size() and u.waypoint+1<u.route.size() and points[j].distance_squared_to(dest)<gap*gap:
			blocked_waypoint=j
		if seats[j]<0 and v.leg<v.goals.size():
			var lane:=Vector2.from_angle(v.heading)
			# Start matching a moving bumper before collision prediction
			# has to intervene. Sample the same completed step for all cars,
			# including those whose orders belong to a different group.
			if cruising and lane.dot(axis)>.94 and absf(rel.cross(axis))<gap and other.dot(axis)>.1:
				var rolling:=other.dot(axis)/dt
				var margin:=ahead-gap-.9-.56*rolling
				u.follow_speed=minf(u.follow_speed,maxf(0.,rolling+margin*.52))
			if passing and lane.dot(aim)<-.85 and ahead<nearest and absf(rel.cross(aim))<gap and rel.dot(aim)>4.:
				obstacle=j
				nearest=ahead
			var cross:=axis.cross(lane)
			if absf(cross)>.75:
				# Arbitrate a crossing before either bumper gets
				# there, including the moment both vehicles stop.
				var mine:=rel.cross(lane)/cross
				var theirs:=rel.cross(axis)/cross
				if zone and mine>0. and mine<14. and theirs>0. and theirs<14.:
					zone.last=stamp
					if theirs>gap+1. and v.cross_wait>=stamp-2: continue
				if mine>0. and theirs>0. and maxf(mine,theirs)<10.:
					if mine>theirs+.6 or (absf(mine-theirs)<=.6 and u.id>v.id):
						var wait:=maxf(0.,(mine-gap-1.1)*1.8)
						if wait<result:
							result=wait
							u.yield_until=stamp+2
						if wait==0.: return wait
						continue
					if theirs>gap+.1: continue
		if passing and seats[j]<0 and ahead<nearest and absf(rel.cross(aim))<gap and rel.dot(aim)>4.:
			var opposed:=other.dot(aim)<-.07
			if opposed or (other.length_squared()<.001 and v.leg>=v.goals.size()):
				obstacle=j
				nearest=ahead
		var closing:=axis*stride-other
		var t:=rel.dot(closing)
		if t<0.: continue
		var following:=seats[j]<0 and other.dot(axis)>=-.01 and absf(other.cross(axis))<.24
		t=minf(3.7 if following else 2.3,t/maxf(.0001,closing.length_squared()))
		if (rel-closing*t).length_squared()>gap*gap: continue
		# Speed-match a convoy. Meet an oncoming crossing at a crawl,
		# with both drivers below the combined damage threshold.
		var lead:=maxf(0.,other.dot(axis)/dt)
		var cap:=maxf(1.36,lead+maxf(0.,ahead-gap-.6)*.88)
		# Match the lead vehicle without the old rolling minimum.
		# Use the previous completed tick for every neighbour so
		# order of movement cannot change its perceived velocity.
		if following:
			var free:=ahead-gap-(.35 if u.back_out else 2.05)
			if maneuver and other.length_squared()<.01:
				# While threading a stationary line the free longitudinal
				# distance is measured to the hull, not its bounding box.
				var side:=rel.cross(axis)
				free=ahead-sqrt(maxf(0.,gap*gap-side*side))-.42
			cap=maxf(0.,lead+free*1.65)
			if cap<.18: cap=0.
			# A tracked vehicle pivoting beside the turning circle can yield in place.
			# Both the current heading and the turn tangent must clear its
			# bumper by at least half a metre. All other speed caps still apply.
			if cap==0. and maneuver and not u.tracked and seats[j]<0 and v.leg<v.goals.size() \
					and v.tracked and v.slewing and other.length_squared()<.0001 \
					and absf(rel.cross(axis))>=own+radii[j]+.25 \
					and absf(rel.cross(Vector2.from_angle(u.heading)))>=own+radii[j]+.25:
				cap=1.36
			# A wheeled vehicle may be waiting for an adjacent tracked vehicle
			# to pass before it can turn. After both have retried, let the
			# aligned tracks crawl along a clear tangent without turning in.
			elif cap==0. and maneuver and u.tracked and u.route_attempt>=2 and v.route_attempt>=2 \
					and not v.tracked and v.leg<v.goals.size() and other==Vector2.ZERO and ahead<1. \
					and axis.dot(aim)>.999 and not lane_mark.is_finite() and u.steering_force.dot(rel)<=0. \
					and absf(rel.cross(axis))>=own+radii[j]+.25 and absf(rel.cross(aim))>=own+radii[j]+.25:
				cap=1.36
		elif seats[j]<0 and ahead<gap+1. and other.dot(axis)<0.:
			# The crawl floor still lets two slow, oncoming hulls pass
			# through each other below impact speed. Share the remaining
			# distance equally. Allow 70 cm for the next bend or 12 cm
			# on the final approach, which may already be tightly packed.
			var bend:=u.waypoint+1<u.route.size() or v.waypoint+1<v.route.size()
			var room:=rel.length()-own-radii[j]-(.35 if bend else .06)
			cap=minf(cap,maxf(0.,room*.5/dt))
		if cap<result:
			if v.cross_wait>=stamp-2: u.cross_wait=v.cross_wait
			result=cap
			# Matching a moving lead is not a junction yield. The latter
			# enforces a low ceiling for two more ticks, even on a free lane.
			if not following or cap<=2.75 or lead<.5: u.yield_until=stamp+2
			if cap==0.:
				# A valid tangent between parked vehicles may start inside
				# a wheel's turning circle. Make room for the turn once,
				# checking behind through the same grid and wall tests.
				if maneuver and not u.tracked and u.parking_route and u.route_attempt>=2 and seats[j]<0 and v.leg>=v.goals.size() and stamp>u.parking_back+25 and u.prev==u.before:
					u.parking_back=stamp+6
					u.back_out=true
					return cap
				if map!=null and stamp>=u.bypass_after and u.route_attempt>0 and u.tracked and seats[j]<0 and v.leg>=v.goals.size():
					# The preceding truck may have parked after our
					# last approach. Leave the lane tangentially.
					var turn:=axis.orthogonal()
					if rel.dot(turn)>0.: turn=-turn
					u.bypass_mark=shoulder(map,u,points[j],turn*4.8,u.goals[u.leg])
					if u.bypass_mark.is_finite(): u.bypass_after=stamp+18
				return cap
	if blocked_waypoint>=0:
		var via:=shoulder(map,u,points[blocked_waypoint],aim.orthogonal()*4.6,u.route[u.waypoint+1])
		if via.is_finite():
			u.route.remove_at(u.waypoint)
			u.bypass_mark=via
			u.bypass_after=stamp+18
			return result
	if lane_mark.is_finite():
		u.lane_guide=lane_mark
		return result
	if obstacle>=0:
		# Pass on the same hand from both approaches. Only commit a
		# waypoint when both legs are navigable, including the bridge deck.
		var origin:=points[obstacle]
		var lateral:=aim.orthogonal()
		if owners[obstacle].leg<owners[obstacle].goals.size():
			origin=a.lerp(origin,.68)
		elif (a-origin).dot(lateral)<-.3: lateral=-lateral
		u.bypass_mark=shoulder(map,u,origin,lateral*3.65,dest)
		u.bypass_after=stamp+(18 if u.bypass_mark.is_finite() else 6)
	return result

func hull_pairs() -> PackedInt32Array:
	return ClassDB.class_call_static(&"SmogKernel",&"hull_pairs",_grid,points,motions,hulls,count,CELL)

func contacts(b):
	if stamp!=b.time: rebuild(b)
	if _packed and native and not hulls.is_empty():
		var pairs:=hull_pairs()
		if not pairs.is_empty():
			for k in range(1,pairs.size(),2):
				var i:=pairs[k]
				touch(b,i,pairs[k+1],motions[i])
			return
	for idx in hulls:
		var u=owners[idx]
		if u.hp<=0. or u.crash_until>=b.time: continue
		var path:Vector2=u.pos-u.prev
		if path.length_squared()<.0001: continue
		var p:Vector2=u.pos
		var checked:={}
		var reach:=maxf(6.,path.length()+3.)
		for y in range(floori((p.y-reach)/CELL),floori((p.y+reach)/CELL)+1):
			for x in range(floori((p.x-reach)/CELL),floori((p.x+reach)/CELL)+1):
				var list=bucket(x,y)
				if list==null: continue
				for j:int in list:
					if j==idx or checked.has(j) or p.distance_squared_to(points[j])>reach*reach: continue
					checked[j]=true
					touch(b,idx,j,path)

func touch(b,i:int,j:int,path:Vector2):
	var u=owners[i]
	var v=owners[j]
	var seat:=seats[j]
	if v.hp<=0. or u.hp<=0. or v.garrison>=0 or u.crash_until>=b.time or v.aerial: return
	if seat>=0 and v.people.health[seat]<=0.: return
	if u.rider and u.rider.get_ref()==v: return
	var prev:Vector2=v.prev if seat<0 else v.people.prev[seat]
	var motion:=points[j]-prev
	var approach:=path-motion
	var diff:Vector2=prev-u.prev
	var span:=diff.length()
	if span<.01 or approach.dot(diff)<=0.: return
	var forward:=path.dot(diff)/span
	if forward<=0.: return
	var speed:float=approach.dot(diff)/span/b.DT
	var close:=diff-approach*clampf(diff.dot(approach)/maxf(.00001,approach.length_squared()),0.,1.)
	var radius:=radii[i]+radii[j]
	# Slow down before entering a friendly crossing. Persistent walking overlap
	# and coincident spawns are not ram impacts.
	var in_line:=seat<0 and motion.dot(path)>0. and absf(motion.cross(path))<.25*path.length() and close.length_squared()>(radius+.6)*(radius+.6)
	if not in_line and u.team==v.team and diff.dot(path)>0. and absf(diff.cross(path))<path.length()*(radius+.65):
		u.yield_until=b.time+3
	if close.length_squared()>radius*radius or span<radius*.90 or speed<3.4: return
	if not b.map.passable(u.prev,prev,true,.05): return
	if seat>=0:
		if forward/b.DT<3.3: return
		b.discipline.run_over[u.team]+=1
		var severity:=clampf((forward/b.DT-2.)/4.,.35,1.6)
		b.weapons.damage(b,v,IMPACT,u,points[j],v.people.max_hp*severity,seat)
		u.yield_until=b.time+4
		return
	if b.time-u.last_collision<9 or b.time-v.last_collision<9: return
	if forward< -motion.dot(diff)/span: return
	u.last_collision=b.time
	v.last_collision=b.time
	u.crash_until=b.time+3
	v.crash_until=b.time+3
	b.discipline.crashes[u.team]+=1
	var weight:float=(1.65 if u.role==2 else 1.)/(1.65 if v.role==2 else 1.)
	var amount:=clampf((speed-2.)*.98,1.,23.)
	b.weapons.damage(b,v,IMPACT,u,v.pos,amount*weight)
	# Recoil belongs to the initiating driver as well on a friendly collision.
	b.weapons.damage(b,u,IMPACT,u if u.team==v.team else v,u.pos,amount*.55/weight)
