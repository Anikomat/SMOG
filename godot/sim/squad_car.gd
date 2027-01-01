extends RefCounted
## Organic transport belongs to a squad, never to the roster or targeting
## lists. Occupants stay exposed as the original damageable members.
const Pace=preload("res://sim/pace.gd")
const Supply=preload("res://sim/field_supply.gd")
enum { ESCORT, COLLECT, MOUNTED, TO_GATE, RETURN }
# Friendly snapshots and currently visible occupied transports only.
enum Row { PREV, POS, YAW, MODE, CARGO, NATO, SIDE, BEFORE, OCCUPANTS, TRAVEL }
const ROAD_KMH:=54.
# Send only the current wheel phase, in map units, to the display.
const REVOLUTION:=TAU*.446/Pace.METRES
const TERRAIN:=[.78,1.,.58,.68,.55,0.,.87]
const LOAD:=3.6
const RUN:=82.
const DROP:=19.
const CAPACITY:=2 # replacements per gate trip
var before:Vector2
var pos:Vector2
var prev:Vector2
var yaw:float
var travel:=0.
var mode:=ESCORT
var cargo:=0
var route:=PackedVector2Array()
var target:=Vector2.INF
var retry:=0
var ready:=0
var deadline:=0
var next_delivery:=0
var order:=-1

func _init(b,u):
	yaw=u.face
	pos=b.map.safe_point((u.pos-Vector2.from_angle(yaw)*2.6).clampf(1.,b.map.extent-1.),false,b.Terrain.Structures.HULL)
	prev=pos
	before=pos

func snapshot(nato:bool,side:int,heads:=0) -> Array:
	return [prev,pos,yaw,mode,cargo,nato,side,before,heads if mode==MOUNTED else cargo,fposmod(travel,REVOLUTION)]

func change(job:int):
	mode=job
	route.clear()
	target=Vector2.INF
	retry=0

func close(b,p:Vector2,d:float) -> bool:
	return pos.distance_squared_to(p)<=d*d and b.map.passable(pos,p,false)

# Keep a moving rendezvous until the last few metres. Never take a shortcut
# through water or walls, even if a building changed after planning.
func drive(b,goal:Vector2) -> bool:
	if b.time<retry: return false
	var pad:float=b.Terrain.Structures.HULL
	if target.distance_squared_to(goal)>12.*12.: route.clear()
	if route.is_empty():
		target=goal
		if b.map.passable(pos,goal,false,pad):
			route.append(goal)
		elif b.map.budget>0:
			route=b.map.route(pos,goal,false,pad)
			if route.is_empty():
				retry=b.time+25
				return false
		else: return true
	var mark:=route[0]
	var cell:int=b.map.index(pos)
	var speed:float=Pace.from_kmh(ROAD_KMH)*TERRAIN[b.map.tiles[cell]]*b.environment.mobility(cell,false,false)
	var point:=pos.move_toward(mark,speed*b.DT)
	if speed<=0 or not b.map.passable(pos,point,false,pad):
		route.clear()
		retry=b.time+12
		return false
	if pos!=point:
		yaw=pos.angle_to_point(point)
		travel+=pos.distance_to(point)
	pos=point
	if pos==mark: route.remove_at(0)
	return true

func dismount(b,u):
	change(ESCORT)
	u.disengage()
	ready=b.time+35
	u.remount_after=ready
	u.route.clear()
	u.waypoint=0
	u.retry=0
	u.next_plan=b.time
	u.moving=false

func supply_allowed(b,g,u) -> bool:
	return g.feed and g.replenish and not (b.deathmatch or g.cut or g.retreat or u.isolated or u.state or u.ride) and u.people.alive<u.model.seats and b.money[g.account]>=u.model.wage and Supply.linked(b,g.team,u.pos)

func shuttle(b,g,u):
	if not supply_allowed(b,g,u) or g.stock>=1.:
		cargo=0
		change(ESCORT)
		return
	if mode==TO_GATE:
		var gate:Vector2=g.entry.clampf(1.,b.map.extent-1.)
		if not close(b,gate,5.):
			drive(b,gate)
			return
		if not Supply.linked(b,g.team,pos): return
		cargo=mini(CAPACITY,u.model.seats-u.people.alive)
		change(RETURN)
		next_delivery=b.time+10
	var rendezvous:Vector2=u.house_gate if u.garrison>=0 and u.house_gate.is_finite() else u.pos
	if not close(b,rendezvous,5.):
		drive(b,rendezvous)
		return
	if b.time<next_delivery or b.time-u.last_hit<25 or b.time-u.last_clash<25 or b.transport.threatened(b,u): return
	# Pay only for a successful handoff. A cancelled trip or a field
	# supply delivery cannot charge the account twice.
	var prior:float=u.people.effective(u)
	u.people.replace_one(b,u)
	Supply.spend(b,g,0.,u.model.wage)
	g.record(b.time,0.,maxf(0.,u.people.effective(u)-prior))
	cargo-=1
	next_delivery=b.time+10
	if cargo==0 or u.people.alive==u.model.seats:
		cargo=0
		change(ESCORT)

func collected(b,u) -> bool:
	if not close(b,u.pos,LOAD): return false
	for j in u.people.health.size():
		if u.people.health[j]>0 and not close(b,u.people.pos[j],LOAD+2.4): return false
	return true

func march(b,g,u) -> bool:
	if mode==COLLECT:
		if b.time>=deadline or order!=g.order_id:
			dismount(b,u)
			return false
		if not collected(b,u):
			if not close(b,u.pos,1.5): drive(b,u.pos)
			u.before=u.prev
			u.prev=u.pos
			u.moving=false
			return true
		change(MOUNTED)
		u.locked=null
		u.people.release()
		u.route.clear()
		u.waypoint=0
		deadline=b.time+60
	if order!=g.order_id:
		order=g.order_id
		route.clear()
		target=Vector2.INF
	while u.leg+1<u.goals.size() and close(b,u.goals[u.leg],2.5):
		u.leg+=1
		route.clear()
	if u.leg==u.goals.size()-1 and close(b,u.goals[-1],DROP):
		dismount(b,u)
		return false
	if b.time>=deadline or not drive(b,u.goals[u.leg]):
		dismount(b,u)
		return false
	if pos!=prev: deadline=b.time+60
	u.before=u.prev
	u.prev=u.pos
	u.pos=pos
	u.face=yaw
	u.moving=u.prev!=pos
	return true

# True consumes the squad's movement tick. A lone car travelling to the
# gate or following a foot patrol never changes the squad's own orders.
func step(b,g,u) -> bool:
	before=prev
	prev=pos
	if mode in [TO_GATE,RETURN]:
		shuttle(b,g,u)
		return false
	var travel:bool=g.car_lift and not u.deploying() and u.leg<u.goals.size() and u.garrison<0 and u.house_goal<0 \
		and not (u.state or u.ride or (g.retreat and not g.disbanding) or u.avoid_until>=b.time)
	if travel and g.mode==b.ADVANCE and g.exposed_car(u.pos,b.time): travel=false
	if mode in [MOUNTED,COLLECT]:
		if travel and b.time-u.last_hit>10 and not b.transport.threatened(b,u):
			return march(b,g,u)
		dismount(b,u)
		return false
	if u.ride:
		if not close(b,u.pos,6.) and b.map.tiles[b.map.index(u.pos)]!=5: drive(b,u.pos)
		return false
	if b.time>=ready and b.time>=u.remount_after and (b.time==1 or b.time%5==0):
		if travel and (u.leg+1<u.goals.size() or u.pos.distance_squared_to(u.goals[-1])>RUN*RUN) and b.time-u.last_hit>10 and not b.transport.threatened(b,u):
			if close(b,u.pos,8.):
				change(COLLECT)
				order=g.order_id
				deadline=b.time+85
				u.fire_site=null
				u.people.guard.fill(0)
				u.people.shelter.fill(Vector2.INF)
				return march(b,g,u)
		elif g.stock<1. and supply_allowed(b,g,u) and b.time-u.last_hit>=25 and b.time-u.last_clash>=25:
			change(TO_GATE)
			shuttle(b,g,u)
			return false
	if u.garrison<0 and not close(b,u.pos,4.5):
		drive(b,u.pos)
	return false
