extends "collection.gd"
## Isolated experiment. All overrides are confined to the study battle.
const B=preload("res://sim/battle.gd")
const F=preload("res://sim/formation_policy.gd")
const MapSight=preload("res://sim/fire_geometry.gd")
const LABELS:=["live","slow","ride","pair","risk","risk_sight","sight","neutral","scouts","support"]
const ROUTES:=["clear","field","grove","blocks","armor"]
const LENGTH:=960
const HOME:=Vector2(100,480)
const PIN:=Vector2(680,480)

class Count:
	var side:int
	var targets:={}
	var hits:={}
	var fire_at:={}
	var armor:={}
	var first:={}
	var first_hit:={}
	var carried:={}
	var first_contact:={}
	var pending:={}
	var hits_after:=0
	var aimed_after:=0
	var out_of_range:=0
	var stationary:=0
	var silent:=0
	var at_rest:=0
	var lost:=0
	var saved:=0
	# One observation per dismounted squad. Inspect the first direct hit
	# after any previous ride, excluding occupants and indoor targets.
	func observe(tick:int,walkers:Array):
		for u in walkers:
			if u.embarked() or u.riding_car(): carried[u.id]=true
			if not pending.has(u.id): continue
			var p=pending[u.id]
			if u.hp<=0.:
				lost+=1
			elif u.pos.distance_to(p[1])>=1. or u.garrison>=0 or u.embarked() or u.riding_car() or p[2]:
				saved+=1
			elif tick-p[0]>=25:
				at_rest+=1
			else: continue
			pending.erase(u.id)
	func shot(b,u,v,_slot,person,_retained,_chance,hit):
		if u.team!=side:
			if v.team!=side or not carried.has(v.id) or v.embarked() or v.riding_car() or v.garrison>=0: return
			aimed_after+=1
			if not hit: return
			hits_after+=1
			if first_contact.has(v.id): return
			first_contact[v.id]=true
			if u.pos.distance_to(v.pos)>v.model.directRange: out_of_range+=1
			if not v.moving: stationary+=1
			if not targets.has(v.id): silent+=1
			pending[v.id]=[b.time,v.pos,false]
			return
		if not first.has(u.id): first[u.id]=b.time
		if person<0: return
		targets[u.id]=true
		if pending.has(u.id): pending[u.id][2]=true
		if hit:
			hits[u.id]=true
			if not first_hit.has(u.id): first_hit[u.id]=b.time
		if u.model.weapons[_slot].kind in ["rocket","missile"]:
			fire_at[u.id]=true
			if hit and not v.people.foot: armor[u.id]=true

# A small-scene sensitivity test only. Preserve the game's 3-tick
# observation cadence, tree cover, garrisons, LOS and shared contact memory.
# Use the same rule on BOTH sides. No aircraft are deployed here.
class Profile extends "res://sim/weapons.gd":
	var neutral:=false
	var specialists:=false
	var support:=false
	var assists:=0
	# Give an observed assailant the existing return-fire priority for a
	# single scan. This never wakes a search, moves a lock or grants LOS.
	func scan(b,u:Squad,radius:float) -> bool:
		if not support or u.people.foot or u.role>=4 or u.response>=b.time or u.close_tick==b.time:
			return super.scan(b,u,radius)
		var latest:int=b.time-15
		var attacker:=-1
		for ally in b.groups[u.group].units:
			if not ally.people.foot or ally.last_hit<latest or not ally.last_hit_by: continue
			var foe=ally.last_hit_by.get_ref()
			if not foe or foe.team==u.team or foe.hp<=0 or foe.seen<b.time or foe.embarked() or foe.pos.distance_to(u.pos)>radius: continue
			attacker=foe.id
			latest=ally.last_hit
		if attacker<0: return super.scan(b,u,radius)
		var previous:=Vector2i(u.source,u.response)
		u.source=attacker
		u.response=b.time
		assists+=1
		var found:=super.scan(b,u,radius)
		u.source=previous.x
		u.response=previous.y
		return found
	func observe_ground(b):
		for watcher in b.living:
			if (watcher.id+b.time)%3!=0 or watcher.embarked() or watcher.hp<=0.: continue
			var r:float=watcher.model.sight*b.map.visibility
			for u in b.living:
				if u.team==watcher.team or u.hp<=0. or u.embarked() or u.seen>=b.time+2: continue
				var radius:float=r
				var scout:bool=specialists and (watcher.role==3 or (watcher.people.foot and not watcher.riding_car()))
				if not neutral and not scout and u.people.foot and not u.riding_car():
					var recent:bool=Array(u.people.last_shot).max()>=b.time-15
					if not recent:
						radius*=.25 if u.prone else (.50 if u.moving else .35)
				if Geometry.in_woods(b.map,u.pos,u.altitude): radius*=.68
				if watcher.pos.distance_squared_to(u.pos)<=radius*radius and Geometry.visible(b,watcher.pos,watcher,u):
					u.seen=b.time+3

class Lifts extends "res://sim/transport.gd":
	var cautious:=false
	var side:int
	var pairs:={}
	var held:=0
	# Only veto a long-range contact release on a healthy APC. Keep the
	# original boarding, emergency, approach, and route completion rules.
	func release(b,u,car,emergency:bool):
		var g=b.groups[u.group]
		if side==u.team and not emergency and car and not car.freight and u.embarked() and g.mode==b.ADVANCE and not g.retreat and not car.state and not u.state and en_route(g,u) and en_route(g,car):
			var end:float=minf(car.pos.distance_to(u.goals[-1]),car.pos.distance_to(car.goals[-1]))
			if end>DROP_DISTANCE and car.hp>=.72*car.model.hp and b.time-car.last_hit>10 and car.avoid_until<b.time:
				var unload:=false
				for e in b.living:
					if e.team==side or e.seen<b.time-1 or e.hp<=0. or e.embarked() or e.aerial: continue
					var d:float=car.pos.distance_to(e.pos)
					if cautious and b.Defilade.danger(e,car,d)>0. and MapSight.visible(b,e.pos,e,car):
						unload=true
						break
					if d<=90.:
						unload=true
						break
					if d>u.model.directRange or not MapSight.visible(b,car.pos,car,e): continue
					for w in u.model.weapons:
						if w.min<=d and d<=w.range and u.can_fire(w) and b.Defilade.effect(u,e,w,d)>=.36:
							unload=true
							break
					if unload: break
				if not unload:
					held+=1
					return
			if b.map.tiles[b.map.index(car.pos)]!=5: pairs[car.id]=[u,b.time,g.order_id]
		super.release(b,u,car,emergency)

class Pacing extends "res://sim/reinforcements.gd":
	var side:int
	var paired:bool
	var waits:=0
	func pace(b,g:Group):
		super.pace(b,g)
		if g.team!=side or g.mode!=b.ADVANCE or g.retreat: return
		if (b.time+g.id)%5 and b.time!=g.issued_at+1: return
		if paired:
			for car in g.units:
				if car.hp<=0. or car.state or car.rider or not b.transport.pairs.has(car.id): continue
				var match_up:Array=b.transport.pairs[car.id]
				var u=match_up[0]
				if u.hp<=0. or u.state or u.ride or u.riding_car() or u.garrison>=0 or g.order_id!=match_up[2] or b.time-match_up[1]>60: continue
				if u.pos.distance_to(car.pos)>70. or car.leg>=car.goals.size(): continue
				if car.pos.distance_to(car.goals[-1])<u.pos.distance_to(car.goals[-1])-10.:
					car.march_speed=minf(car.march_speed,u.model.speed)
					waits+=1
			return
		var cap:=INF
		for u in g.units:
			if u.people.foot and u.hp>0 and not u.state and not u.ride and not u.riding_car() and not u.collecting_car() and u.garrison<0 and u.leg<u.goals.size():
				cap=minf(cap,u.model.speed)
		if is_finite(cap):
			for v in g.units:
				if v.role in [1,2,3] and not v.defence and not v.aerial:
					v.march_speed=minf(v.march_speed,cap)
					waits+=1

func mirror(p:Vector2,side:int)->Vector2:
	return Vector2(LENGTH-p.x,p.y) if side else p

func arena(layout:int,side:int):
	var tiles:=PackedByteArray()
	tiles.resize(120*120)
	var h:=PackedInt32Array()
	h.resize(tiles.size())
	var objects:=[]
	if layout==2:
		for y in range(44,76):
			for x in range(63,69):
				if y in [59,60]: continue
				tiles[(119-x if side else x)+y*120]=2
	if layout==3:
		for col in 4:
			for row in 7:
				if row==3 and col%2==0: continue
				var p:=mirror(Vector2(506+col*44,480+(row-3)*37+(col%2)*15),side)
				objects.append({"kind":"house","at":[p.x,p.y],"size":[15,21,9]})
	var dest:=mirror(PIN,side)
	return {"extent":960,"grid":tiles,"elevation":h,"points":[[dest.x,dest.y,-1]],
		"entries":[[[0,96],[0,480],[0,864]],[[960,96],[960,480],[960,864]]],
		"environment":{"objects":objects,"climate":"temperate","weather":"clear","spread":false}}

func add(b,g,ids:Array,center:Vector2,side:int,attacking:bool,rng:RandomNumberGenerator):
	g.size=ids.size()
	g.roster=ids.duplicate()
	g.replenish=false
	g.feed=false
	g.center=mirror(center,side)
	for i in ids.size():
		var dy:float=(i-(ids.size()-1)*.5)*(14. if attacking else 34.)
		var p:=center+Vector2(rng.randf_range(-4.,4.),dy+rng.randf_range(-1.5,1.5))
		b.spawn(g,ids[i],mirror(p,side))
	b.issue(g,b.HOLD,PackedVector2Array([g.center]))

func run(layout:int,side:int,seed_id:int,policy:int,pack:int,seconds:int,trace:bool):
	var b=B.new(seed_id,arena(layout,side))
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	if policy in [5,6,7,8,9]:
		b.weapons=Profile.new(LENGTH)
		b.weapons.neutral=policy==7
		b.weapons.specialists=policy in [8,9]
		b.weapons.support=policy==9
	if policy in [2,3,4,5]:
		b.transport=Lifts.new()
		b.transport.side=side
		b.transport.cautious=policy in [4,5]
	if policy in [1,3]:
		b.reinforcements=Pacing.new()
		b.reinforcements.side=side
		b.reinforcements.paired=policy==3
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var g=b.groups[side]
	var enemy=b.groups[1-side]
	var dest:=mirror(PIN,side)
	add(b,g,F.pack(b.data,pack,1),HOME,side,true,rng)
	var guard:Array=[[],[1,2,1],[7,1,0,7],[0,1,7,0],[2,1,12,2,1]][layout]
	if guard.size(): add(b,enemy,guard,PIN,side,false,rng)
	var troops:Array=g.units.duplicate()
	var foes:Array=enemy.units.duplicate()
	var count:=Count.new()
	count.side=side
	b.weapons.recorder=count
	var walkers=troops.filter(func(u):return u.people.foot)
	var foot_ids={}
	var heads:=0
	var asset:=0.
	var vehicle_cost:=0.
	for u in troops:
		if u.role>=4: continue
		asset+=u.model.price
		if u.people.foot:
			heads+=u.people.alive
			foot_ids[u.id]=1
		else: vehicle_cost+=u.model.price
	b.issue(g,b.ADVANCE,PackedVector2Array([dest+Vector2(0,-84),dest+Vector2(0,84)]))
	var first_entry:=-1
	var first_foot:=-1
	var first_capture:=-1
	var active:={}
	var lost_before_fire:=0
	var shot_foot:=0
	var shot_at:=0
	var shot_vehicle:=0
	var maximum:=0.
	var separated:=0
	var foot_sec:=0
	var focus_sec:=0
	var same_zone:=0
	var visited:={}
	var rode:={}
	var drops:={}
	var events:=[]
	var mobile:=0
	var still:=0
	var previous:Vector2=g.capture_position()
	var separated_at_entry:=-1
	var walker_at_entry:=-1
	var nearby:={}
	var joint:=false
	var carried_sec:=0
	var solo_sec:=0
	var gap_ten:=0
	var initial_order:int=g.order_id
	var replay:=[]
	for i in seconds*5:
		b.step()
		count.observe(b.time,walkers)
		for s in b.weapons.shots:
			if s[3]!=side: continue
			var who:int=int(s[10])/8
			if foot_ids.has(who):
				shot_foot+=1
				if s[2] in ["rocket","missile"]: shot_at+=1
				active[who]=true
			else: shot_vehicle+=1
		for u in walkers:
			if u.embarked(): rode[u.id]=1
			elif rode.has(u.id) and not drops.has(u.id):
				drops[u.id]=roundi(2.*u.pos.distance_to(dest))
				if trace: events.append([b.time,u.id,"drop",drops[u.id]])
		if b.time%5==0:
			var mark:Vector2=g.capture_position()
			var t:int=b.time/5
			var near:=false
			if b.presence[0]&(1<<side):
				if first_entry<0: first_entry=t
				focus_sec+=1
				near=true
			if b.owner[0]==side and first_capture<0: first_capture=t
			if mark.is_finite() and previous.is_finite() and not near:
				mobile+=1
				if mark.distance_to(previous)<.5: still+=1
			previous=mark
			var ready:=false
			var here:=0
			var missing:=0
			for u in walkers:
				if u.hp<=0.: continue
				if u.embarked() or u.riding_car():
					carried_sec+=1
					continue
				if b.sectors.contains(0,u.badge_position()-dest):
					if first_foot<0: first_foot=t
					visited[u.id]=1
					here+=1
					ready=true
					if near: nearby[u.id]=1
				if not mark.is_finite(): continue
				var lag:float=(u.pos.distance_to(dest)-mark.distance_to(dest))*2.
				maximum=maxf(maximum,lag)
				foot_sec+=1
				if lag>200.:
					separated+=1
					missing+=1
			if first_entry==t:
				separated_at_entry=missing
				walker_at_entry=here
			if near and ready: same_zone+=1
			if near and not ready: solo_sec+=1
			if near and ready and b.owner[0]==side: joint=true
			if near and not ready and t<=first_entry+9: gap_ten+=1
			if trace:
				var poses:=[]
				for u in troops+foes:
					poses.append([roundi(u.pos.x*2.),roundi(u.pos.y*2.),u.people.alive,int(u.embarked() or u.riding_car()),int((Array(u.people.last_shot).max() if u.people.foot else u.last_shot)>b.time-5),int(u.seen>=b.time)])
				replay.append([t,[roundi(mark.x*2.),roundi(mark.y*2.)] if mark.is_finite() else [],b.owner[0],poses])
		if b.winner>=0: break
	var alive:=0
	var left:=0.
	var cars_left:=0.
	for u in troops:
		if u.role>=4: continue
		var value:float=u.model.price*maxf(0.,u.hp)/u.model.hp
		left+=value
		if u.people.foot:
			alive+=u.people.alive
			if u.hp<=0 and not active.has(u.id): lost_before_fire+=1
		else: cars_left+=value
	var survivors:=0
	for u in foes: survivors+=int(u.hp>0.)
	assert(g.order_id==initial_order,"unexpected command change")
	assert(count.targets.size()==active.size(),"weapon event count mismatch")
	var row={"layout":ROUTES[layout],"side":side,"seed":seed_id,"pack":pack,"mode":LABELS[policy],
		"first_hit_count":count.first_contact.size(),"outside_range":count.out_of_range,"not_moving":count.stationary,
		"no_prior_shot":count.silent,"first_dead":count.lost,"no_response":count.at_rest,"responded":count.saved,
		"ride_count":count.carried.size(),"received":count.hits_after,"targeted":count.aimed_after,
		"support_scans":b.weapons.assists if policy==9 else 0,
		"t":b.time/5,"first":first_entry,"foot":first_foot,"capture":first_capture,"own":int(b.owner[0]==side),"allies":heads,"alive":alive,"inf":walkers.size(),
		"veh":snappedf(cars_left/vehicle_cost,.0001),"left":snappedf(left/asset,.0001),"foes":survivors,"shots":shot_foot,"at":shot_at,"vshots":shot_vehicle,
		"fires":active.size(),"visited":visited.size(),"silent_loss":lost_before_fire,"drops":drops.values(),"rescues":b.transport.rescues[side],"rode":rode.size(),
		"lag":roundi(maximum),"far":separated,"time_on_foot":foot_sec,"presence":focus_sec,"together":same_zone,"still":still,"outside":mobile,
		"hits":count.hits.size(),"at_fired":count.fire_at.size(),"at_hit":count.armor.size(),"arrived":nearby.size(),"joint":int(joint),
		"rifles":walkers.filter(func(u):return u.model.id!=7 and count.targets.has(u.id)).size(),
		"rifle_hits":walkers.filter(func(u):return u.model.id!=7 and count.hits.has(u.id)).size(),
		"at_teams":walkers.filter(func(u):return u.model.id==7 and count.targets.has(u.id)).size(),
		"solo":solo_sec,"aboard":carried_sec,"entry_lag":separated_at_entry,"entry_foot":walker_at_entry,"gap_ten":gap_ten,
		"waits":b.reinforcements.waits if policy in [1,3] else 0,"veto":b.transport.held if policy in [2,3,4,5] else 0}
	if trace:
		row.events=events
		row.frames=replay
		row.units=(troops+foes).map(func(u):return [u.id,u.model.name,u.team,u.role,u.model.seats])
		row.zone=Array(b.sectors.outlines[0]).map(func(p):return [roundi(p.x*2.),roundi(p.y*2.)])
	print("DATA ",JSON.stringify(row))

# Optional two-second tactical pause for a controlled comparison. Keep
# current riders only while safe. No instant pickups or faster movement.
class PauseLift extends "res://sim/transport.gd":
	func release(b,u,car,emergency:bool):
		var g=b.groups[u.group]
		if not emergency and g.halted and g.mode==b.HOLD and not g.retreat and u.embarked() and car and not car.state and car.hp>=.65*car.model.hp and not threatened(b,car): return
		super.release(b,u,car,emergency)

class PauseCar extends "res://sim/squad_car.gd":
	func step(b,g,u) -> bool:
		if mode==MOUNTED and g.halted and g.mode==b.HOLD and not g.retreat and b.time-u.last_hit>10 and not b.transport.threatened(b,u):
			before=prev
			prev=pos
			u.before=u.prev
			u.prev=u.pos
			u.moving=false
			return true
		return super.step(b,g,u)

# Hand a normal player command to the live command decoder, on the same
# tick in each paired run. Check the actual units in addition to the badge.
const Commands=preload("res://sim/player_commands.gd")
func aboard(walkers:Array)->int:
	var aboard_count:=0
	for u in walkers:
		if u.hp>0 and (u.embarked() or u.riding_car()): aboard_count+=1
	return aboard_count

func check_input(layout:int,side:int,seed_id:int,variant:int,pack:int,second:int):
	var b=B.new(seed_id,arena(layout,side))
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var g=b.groups[side]
	var enemy=b.groups[1-side]
	var dest:=mirror(PIN,side)
	add(b,g,F.pack(b.data,pack,1),HOME,side,true,rng)
	if layout==3: add(b,enemy,[0,1,7,0],PIN,side,false,rng)
	var walkers=g.units.filter(func(u):return u.people.foot)
	if variant in [4,5]:
		b.transport=PauseLift.new()
		for u in walkers: u.car=PauseCar.new(b,u)
	var axis:=Vector2.LEFT if side else Vector2.RIGHT
	var route:=PackedVector2Array([dest+Vector2(0,-84),dest+Vector2(0,84)])
	Commands.apply(b,["order",[side],b.ADVANCE,route],side)
	var at:=second*5
	for t in at: b.step()
	var p0:Vector2=g.capture_position()
	var original:=aboard(walkers)
	var mounted:=original
	var original_order:int=g.order_id
	var count:=0
	var released:=-1
	var drift:=0.
	var forward:=0.
	var first:=-1
	var foot:=-1
	var capture:=-1
	var slope:=-1.
	var prev:Vector2=g.center
	if variant in [2,3,4,5]:
		Commands.apply(b,["halt",[side]],side)
		assert(g.halted and g.mode==b.HOLD)
	for i in range(at,900):
		if i==at+10:
			match variant:
				1: Commands.apply(b,["order",[side],b.ADVANCE,route],side)
				2,4: Commands.apply(b,["undo",[side]],side)
				3,5: Commands.apply(b,["order",[side],b.ADVANCE,route],side)
			assert(g.mode==b.ADVANCE and g.line==route and not g.halted)
		b.step()
		if b.time==at+1: released=original-aboard(walkers)
		if b.time==at+10:
			mounted=aboard(walkers)
			var p:Vector2=g.capture_position()
			if p0.is_finite() and p.is_finite(): drift=p.distance_to(p0)*2.
			prev=g.center
		if b.time==at+60:
			count=aboard(walkers)
			forward=axis.dot(g.center-prev)*2.
		if b.time==at+110: slope=aboard(walkers)
		if b.time%5: continue
		if b.presence[0]&(1<<side) and first<0: first=b.time/5
		if b.owner[0]==side and capture<0: capture=b.time/5
		for u in walkers:
			if u.hp<=0 or u.embarked() or u.riding_car(): continue
			if b.sectors.contains(0,u.badge_position()-dest) and foot<0: foot=b.time/5
	assert(g.order_id-original_order==[0,1,2,2,2,2][variant])
	print("DATA ",JSON.stringify({"pack":pack,"layout":ROUTES[layout],"side":side,"seed":seed_id,"mode":["continue","refresh","undo","resume","hold_undo","hold_resume"][variant],
		"pause":second,"before":original,"inf":walkers.size(),"after":mounted,"dropped":released,"car10":count,"car20":slope,
		"delta":snappedf(drift,.1),"movement":snappedf(forward,.1),"first":first,"foot":foot,"capture":capture,"own":int(b.owner[0]==side)}))

func run_job(args:PackedStringArray):
	var pack:=int(args[0])
	var first:=int(args[1])
	var n:=int(args[2])
	var secs:=int(args[3])
	for seed_id in range(first,first+n):
		for layout in args[4]:
			for side in args[5]:
				for policy in args[6]:
					if not collection_lease.active(): return
					if args.has("--input"):
						check_input(int(layout),int(side),seed_id,int(policy),pack,secs)
						continue
					run(int(layout),int(side),seed_id,int(policy),pack,secs,args.has("--trace"))
