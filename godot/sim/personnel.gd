extends RefCounted
const Pace=preload("res://sim/pace.gd")

# A row is a soldier or an internal crew position. Only infantry allocate
# spatial data. Shared target queries stay at squad granularity.
const FirePace=preload("res://sim/fire_pace.gd")
var fire_windows:Array[Vector4i]=[]
var health := PackedFloat32Array()
var alive := 0
var foot := false
var max_hp := 1.0
var pos := PackedVector2Array()
var prev := PackedVector2Array()
var before := PackedVector2Array()
var offset := PackedVector2Array()
var facing := PackedFloat32Array()
var old_face := PackedFloat32Array()
var last_face := PackedFloat32Array()
var active := PackedInt32Array()
var reload_at := PackedInt32Array()
var relay:=false
var watch:=0
var watch_focus:=Vector2.ZERO
var previous_watch:=0
var handoff:=0
var shelter:=PackedVector2Array()
var selected_ids:=PackedInt32Array()
var selected_ticks:=PackedInt32Array()

func release():
	watch=0
	previous_watch=0
	handoff=0
	guard.fill(0)
	shelter.fill(Vector2.INF)

func planted(j:int,now:int) -> bool:
	return guard[j]>now
var nearby:=PackedVector2Array()
var walked:=PackedFloat32Array()
var motion_start:=PackedInt32Array()
var guard:=PackedInt32Array()
var last_shot:=PackedInt32Array()
var belt := PackedInt32Array()

static func catalog(data: Dictionary, rules: Dictionary):
	for m in data.units:
		var id := int(m.id)
		m.kits=rules.inf.get(str(id),[])
		m.seats=m.kits.size() if m.k==0 else int(rules.crew[id])
		m.wage=int(rules.wage[id])
		m.equipment=int(m.price)-m.wage*m.seats
		assert(m.equipment>0)
		if id==0 and m.weapons.size()==2:
			m.weapons.append(data.units[6].weapons[0])
			m.weapons.append(data.units[6].weapons[1])
			m.directRange=maxf(m.directRange,m.weapons[2].range)
			m.range=m.directRange

func setup(b,u):
	foot=u.model.k==0
	alive=u.model.seats
	max_hp=float(u.model.hp)/alive if foot else Pace.UNIT_HP
	health.resize(alive)
	health.fill(max_hp)
	if not foot: return
	fire_windows.resize(alive)
	fire_windows.fill(FirePace.EMPTY)
	reload_at.resize(alive*2)
	guard.resize(alive)
	relay=b.tactics!=null and b.tactics.enabled[u.team] and b.tactics.approach.relay[u.team]
	selected_ids.resize(alive)
	selected_ids.fill(-1)
	selected_ticks.resize(alive)
	selected_ticks.fill(-100)
	shelter.resize(alive)
	shelter.fill(Vector2.INF)
	last_shot.resize(alive)
	last_shot.fill(-100)
	walked.resize(alive)
	motion_start.resize(alive)
	motion_start.fill(-100)
	for j in alive:
		offset.append(Vector2((j%3-1)*3.3,(-1 if j<3 else 1)*1.82).rotated(.18*((u.id%5)-2)))
		if b.tactics:
			# Widen the files without moving the rear rifle team and its
			# short-range launcher farther from the front on entry.
			offset[j]=Vector2((1 if j<3 else -1)*4,(j%3-1)*9+(2 if j<3 else -2)).rotated(u.face)
		var p := spot(b.map,u,j)
		pos.append(p)
		prev.append(p)
		before.append(p)
		facing.append(u.face)
		old_face.append(u.face)
		last_face.append(u.face)
		active.append(int(u.model.kits[j][0]))
		reload_at[2*j]=b.time+(j+u.id)%5
		belt.append(7*u.id+3*j)

# Choose a legal position for each live kit. Alternate the covering pairings
# independently of the squad's path, and reserve spots already selected.
func deploy(b,u,g):
	var contact:bool=u.contact_until>=b.time
	var focus:Vector2=u.contact
	var forward:=Vector2.RIGHT.rotated(u.face)
	if contact: forward=u.pos.direction_to(focus)
	elif u.leg<u.goals.size(): forward=u.pos.direction_to(u.goals[u.leg])
	if forward.length_squared()<.1: forward=Vector2.RIGHT.rotated(PI*u.team)
	var across:=forward.orthogonal()
	var taken:=PackedVector2Array()
	var trained:bool=u.posture.size()==11
	var min_gap:float=5.6+u.posture[0]*2.8 if trained else 6.2
	var half:int=(b.time/8+u.id)%2
	var seek:bool=relay and contact and g.mode==b.ADVANCE and u.leg<u.goals.size()
	var probes:=PackedVector2Array([Vector2.ZERO,across*4,-across*4,forward*5,-forward*5])
	var candidates:=PackedFloat64Array()
	var batch:bool=b.map.native and focus.is_finite()
	if seek:
		probes.append(forward*6.+across*5.)
		probes.append(forward*6.-across*5.)
	for j in health.size():
		if health[j]<=0: continue
		var w:Dictionary=u.model.weapons[int(u.model.kits[j][0])]
		var support:bool=w.kind in ["mg","missile"]
		var width:float=[9.,11.5,8.][u.shape]
		var side:float=(j%3-1)*width+(2.5 if j<3 else -2.5)
		var depth:=5.2 if j<3 else -5.2
		if u.shape==2: depth-=absf(side)*.47
		if trained:
			# Stable personal offsets avoid ranks snapping at each update.
			var variation:=float((u.id*17+j*11)%23)/22.-.5
			side=side*(.82+.48*u.posture[0])+variation*3.6
			depth+=sin(u.id*1.73+j*4.23)*2.4
		if support: depth-=2.
		var base:Vector2=u.pos+across*side+forward*depth
		var best:Vector2=u.pos
		var rating:=-INF
		var bound:bool=not relay and contact and g.mode==b.ADVANCE and (support or j%2==half)
		if not relay: guard[j]=b.time+4 if bound else 0
		var lane_bonus:float=(1.3 if support else .5)+(u.posture[10]*1.8 if trained else 1.)
		var cover_bonus:float=.55+u.posture[1]*2.3 if trained else (2.4 if u.shape==1 or health[j]<max_hp else 1.15)
		var reach2:float=w.range*w.range
		if seek:
			# Move towards a fixed patch, staggered across the team, instead
			# of translating all six soldiers with the squad's anchor.
			var ahead:float=2.+float((j*7+u.id*11+b.time/8)%5)
			base+=u.pos.direction_to(u.goals[u.leg])*minf(ahead,u.pos.distance_to(u.goals[u.leg])*.35)
		if batch:
			candidates.append_array(PackedFloat64Array([base.x,base.y,pos[j].x,pos[j].y,reach2,lane_bonus,cover_bonus]))
			continue
		for delta in probes:
			var p:Vector2=(base+delta).clampf(1,b.map.extent-1)
			if not b.map.passable(u.pos,p,u.swim): continue
			var score:float=-.018*p.distance_squared_to(base)-.025*p.distance_to(pos[j])
			if b.map.sheltered(p):
				score+=cover_bonus
				if seek: score+=.95
			if contact:
				var range_bonus:=.65 if p.distance_squared_to(focus)<=reach2 else 0.
				# After the lane and range bonuses all remaining terms are penalties.
				if score+lane_bonus+range_bonus<=rating: continue
				if b.map.clear(p,focus,true): score+=lane_bonus
				score+=range_bonus
			if score<=rating: continue
			for neighbor in nearby:
				var separation:=neighbor.distance_squared_to(p)
				if separation<100.: score-=(100.-separation)*.045
			for q in taken:
				var d:=q.distance_squared_to(p)
				if d<min_gap*min_gap: score-=5.+(min_gap-sqrt(d))*.7
			if score>rating:
				best=p
				rating=score
		taken.append(best)
		offset[j]=best-u.pos
		# A chosen patch of trees or housing stays fixed on the ground
		# while the anchor walks past it. Release anyone falling behind.
		if relay:
			shelter[j]=best if seek else Vector2.INF

	if batch and not candidates.is_empty():
		var flags:=int(u.swim)+2*int(contact)+4*int(seek)
		taken=b.map.formation(u.pos,focus,flags,min_gap,candidates,probes,nearby)
		var index:=0
		for j in health.size():
			if health[j]<=0: continue
			offset[j]=taken[index]-u.pos
			if relay: shelter[j]=taken[index] if seek else Vector2.INF
			index+=1

func spot(map,u,j:int) -> Vector2:
	var compact:bool=u.collecting_car() or u.boarding or u.house_goal>=0
	var p: Vector2=(u.pos+offset[j]*(.13 if compact else 1.)).clampf(1,map.extent-1)
	return p if map.passable(u.pos,p,u.swim) else u.pos

func follow(b,u):
	if u.riding_car():
		before.fill(u.before)
		prev.fill(u.prev)
		pos.fill(u.pos)
		last_face.fill(u.face)
		old_face.fill(u.face)
		facing.fill(u.face)
		return
	# Only the member's guard, aim and fire window can change inside
	# this pass. Resolve the common orders once for the whole squad.
	var now:int=b.time
	var group=b.groups[u.group]
	var retreating:bool=group.retreat
	var open:bool=not u.collecting_car() and not u.boarding and u.house_goal<0
	var forward:bool=open and u.state==0 and not retreating
	var hiding:bool=u.concealment>0 and u.state==0 and open
	var prone:bool=hiding and u.prone and u.avoid==u.pos and u.concealment==1
	var holding_line:bool=relay and u.state==0 and u.leg>=u.goals.size() and group.mode==b.ADVANCE and not retreating
	var front:Vector2=group.entry.direction_to(u.pos) if holding_line else Vector2.ZERO
	var guard_ready:=forward and not hiding
	var braking:bool=forward and u.avoid_until<=now
	var settled:bool=open and not hiding and not u.moving
	var keep_cover:bool=forward and u.avoid_until<=now and u.contact_until>=now
	for j in health.size():
		if health[j]<=0: continue
		before[j]=prev[j]
		prev[j]=pos[j]
		last_face[j]=old_face[j]
		old_face[j]=facing[j]
		if j==health.size()-1 and u.man_hold>=now and u.has_launcher() and not u.boarding and u.state==0 and not retreating: continue
		if prone:
			guard[j]=now+1
			continue
		if guard_ready and u.engagement and u.engagement.gunner==j:
			guard[j]=now+1
			continue
		if guard_ready and guard[j]>now and (relay or pos[j].distance_squared_to(u.pos)<196):
			if relay and now-last_shot[j]>2:
				facing[j]=rotate_toward(facing[j],pos[j].direction_to(watch_focus).angle(),u.model.hull_step)
			continue
		var positioning:bool=u.fire_site!=null and u.fire_site.member==j
		if settled and not positioning and pos[j].is_equal_approx(u.pos+offset[j]):
			if relay and now-last_shot[j]>2: look_out(u,j,now,holding_line,front)
			continue
		var dest:Vector2=spot(b.map,u,j)
		if open and relay and shelter[j].is_finite():
			if not keep_cover or u.pos.distance_squared_to(shelter[j])>16.*16.: shelter[j]=Vector2.INF
			else: dest=shelter[j]
		if positioning: dest=u.fire_site.point
		if hiding:
			var row:=j/2
			var shadow:Vector2=u.cover_axis*(row*1.5)+u.cover_axis.orthogonal()*(-.65 if j%2 else .65)
			dest=u.pos+shadow
			if not b.map.passable(u.pos,dest,u.swim): dest=u.pos
		var stride:=Pace.foot_step(b,u,pos[j])
		if braking and fire_windows[j].x>=now and pos[j].distance_squared_to(u.pos)<=256.:
			if fire_windows[j].y==FirePace.STOP: continue
			if fire_windows[j].y==FirePace.SLOW: stride*=FirePace.CREEP
		var next:=pos[j].move_toward(dest,stride)
		if next!=pos[j] and not b.map.passable(pos[j],next,u.swim):
			next=pos[j].move_toward(u.prev,stride)
			if not b.map.passable(pos[j],next,u.swim):
				next=pos[j]
				if (u.id+j+now)%4==0:
					var path:PackedVector2Array=b.map.structures.detour(b.map,pos[j],u.pos,u.swim,u.clearance)
					if not path.is_empty(): next=pos[j].move_toward(path[0],stride)
		# Keep the shoulders aligned with the burst for its short duration.
		var travel:=next.distance_squared_to(pos[j])
		if travel>.001 and now-last_shot[j]>2:
			facing[j]=rotate_toward(facing[j],pos[j].direction_to(next).angle(),u.model.hull_step)
		elif relay and travel<=.001 and now-last_shot[j]>2:
			look_out(u,j,now,holding_line,front)
		if positioning and next==dest and u.fire_site.arrived<0: u.fire_site.arrived=now
		if before[j]==prev[j] and travel>.0001: motion_start[j]=now
		walked[j]+=pos[j].distance_to(next)
		pos[j]=next

# A final step to the side should not leave an entire squad looking at its
# own rear. Only turn the sprite, never change a firing order or a position.
func look_out(u,j:int,now:int,holding_line:bool,front:Vector2):
	if u.contact_until>=now:
		facing[j]=rotate_toward(facing[j],pos[j].direction_to(u.contact).angle(),u.model.hull_step)
	elif holding_line:
		facing[j]=rotate_toward(facing[j],front.angle()+clampf(offset[j].dot(front.orthogonal())*.024,-.38,.38),u.model.hull_step*.67)

func hit(b,u,amount:float,point:Vector2,seat:=-1,impact:=Vector2.INF,blast:=false) -> float:
	if amount<=0 or u.hp<=0: return 0
	var prior:float=u.hp
	if foot:
		var nearest:=seat
		if nearest<0:
			var dist:=INF
			for j in health.size():
				if health[j]<=0: continue
				var d:=pos[j].distance_squared_to(point)
				if d<dist:
					nearest=j
					dist=d
		if nearest<0 or health[nearest]<=0: return 0
		var actual:=minf(health[nearest],amount)
		health[nearest]-=actual
		if health[nearest]<.0001:
			health[nearest]=0
			alive-=1
			b.environment.remains.record(b,u,nearest,impact,blast)
		u.hp=maxf(0,prior-actual) if alive else 0
	else:
		u.hp=maxf(0,prior-amount)
		if u.hp<=0:
			health.fill(0)
			alive=0
		elif alive>1 and b.rng.randf()<b.rules.crew_hit*minf(1,amount/10):
			# The last operator can always drive the hull out for service.
			var i:int=b.rng.randi_range(0,health.size()-1)
			while health[i]<=0: i=(i+1)%health.size()
			health[i]=maxf(0.,health[i]-1.)
			if health[i]<=0.: alive-=1
	return prior-u.hp

func replace_one(b,u):
	if b.deathmatch: return
	for j in health.size():
		if health[j]>0: continue
		health[j]=max_hp
		alive+=1
		if foot:
			u.hp=minf(u.model.hp,u.hp+max_hp)
			pos[j]=spot(b.map,u,j)
			prev[j]=pos[j]
			before[j]=pos[j]
			last_shot[j]=-100
			motion_start[j]=-100
			fire_windows[j]=FirePace.EMPTY
			if u.fire_site and u.fire_site.member==j: u.fire_site=null
			active[j]=int(u.model.kits[j][0])
			reload_at[2*j]=b.time+3
			reload_at[2*j+1]=b.time+3
		return

func effective(u) -> float:
	if u.hp<=0: return 0
	var fraction:=float(alive)/health.size()
	var condition:float=u.hp/u.model.hp
	var ammo_factor:=.4+.6*minf(1,u.ammo/20.)
	if u.model.at_capacity>0 and u.at_rounds==0:
		ammo_factor*=.55 if u.model.id==7 else .88
	return (.6*fraction+.4*condition if foot else condition*(.45+.55*fraction))*ammo_factor*u.health_scale()

func ready(u,now:int) -> bool:
	u.cooldown.fill(1.0)
	var kits:Array=u.model.kits
	var weapons:Array=u.model.weapons
	var checked:=0
	var available:=false
	for j in health.size():
		if health[j]<=0: continue
		var loadout:Array=kits[j]
		for k in loadout.size():
			if reload_at[j*2+k]>now: continue
			var slot:=int(loadout[k])
			# Squad ammunition is shared. Test each slot once until fire()
			# begins spending it in seat order.
			if checked&(1<<slot): continue
			checked|=1<<slot
			if u.can_fire(weapons[slot]):
				u.cooldown[slot]=0
				available=true
	return available

func fire(b,u,gun):
	var kits:Array=u.model.kits
	var weapons:Array=u.model.weapons
	var tactical:bool=b.tactics!=null
	var now:int=b.time
	var primary:Array=gun.targets
	var alternate:Array=gun.alternate
	for j in health.size():
		if health[j]<=0 or (j==health.size()-1 and u.man_hold>=now): continue
		var loadout:Array=kits[j]
		var best:=0.0
		var choice:=-1
		var target=null
		var aim_point:=Vector2.INF
		# The native tail contains one decision per person. Kills and cover
		# changes invalidate the entire remaining tape. A shared magazine
		# can also run dry between two members, requiring a new choice.
		if tactical and gun.orders_ready and not gun.volley.is_empty():
			var order:=int(gun.volley[gun.volley.size()-health.size()+j])
			if order==-1: continue
			if order>=0:
				var weapon:=int(loadout[order/2])
				var victim=primary[weapon] if order%2==0 else alternate[weapon]
				if victim and victim.hp>0. and u.can_fire(weapons[weapon]):
					var seat:=int(gun.volley[4*j+order])
					choice=order/2
					target=victim
					aim_point=victim.pos if seat<0 else victim.people.pos[seat]
		if choice<0:
			for k in loadout.size():
				if reload_at[2*j+k]>now: continue
				var slot:=int(loadout[k])
				if not primary[slot] and (not tactical or not alternate[slot]): continue
				var w:Dictionary=weapons[slot]
				if not u.can_fire(w): continue
				for index in (2 if tactical else 1):
					var victim=primary[slot] if index==0 else alternate[slot]
					if not victim or victim.hp<=0: continue
					var utility:float=(gun.scores[slot] if index==0 else gun.alt_scores[slot])*w.damage
					if utility<=best: continue
					var point:Vector2=victim.pos
					var member:bool=tactical and victim.people.foot
					if member:
						# Keep the burst on a visible member reachable this turn.
						var seed_id:int=u.id+j+maxi(1,reload_at[2*j+k])
						point=gun.volley_target(b,u,victim,w,j,k,index,seed_id)
						if not point.is_finite(): continue
					var d:=pos[j].distance_to(point)
					if d>w.range or d<w.min: continue
					if tactical:
						utility*=1.-.32*d/w.range
						if utility<=best: continue
					if not gun.viable(b,u,victim,w,pos[j],point,j,d): continue
					if member or gun.Geometry.can_reach(b,u,victim,w,pos[j],point,j):
						best=utility
						choice=k
						target=victim
						aim_point=point
		if choice<0: continue
		var slot:=int(loadout[choice])
		var w:Dictionary=weapons[slot]
		active[j]=slot
		selected_ids[j]=target.id
		selected_ticks[j]=now
		# Keep one turn budget when a shot takes priority over marching.
		var bearing:float=(aim_point-pos[j]).angle()
		facing[j]=rotate_toward(old_face[j],bearing,u.model.hull_step)
		if absf(angle_difference(facing[j],bearing))>w.cone: continue
		if tactical and b.tactics.enabled[u.team] and b.tactics.fire_pace.defer_shot(b,u,target,slot,j,aim_point): continue
		if gun.shoot(b,u,target,slot,j,aim_point if tactical else Vector2.INF):
			reload_at[j*2+choice]=now+ceili(w.cycle/b.DT)
			u.engaged_until=now+5
