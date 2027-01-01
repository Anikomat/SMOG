extends SceneTree
# Short paired manoeuvres. The same contact, terrain, reloads and random seed
# are used for the original movement and all the legal firing positions.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const Policy=preload("res://sim/fire_position.gd")
const STEPS:=15
const SET:=[[0,1],[7,0],[0,2],[6,0],[1,0],[1,1],[8,0],[9,0],[9,1],[2,0],[10,0],[11,0],[3,0],[12,0],[13,0]]
var b:Battle
var rng:=RandomNumberGenerator.new()
var rows:=[]
var scenarios:=0
var u:Squad
var v:Squad
var op:Vector3i
var options:Array
var role:=0
var rejected:=0
var decisions:=0
var active:=false
var sources:={}
# One fixed contiguous 64x64 sample of a game map per exercise. The other
# exercises explicitly randomize the ground and debris around both paths.
# The two test maps never supply crops for training or threshold selection.
func actual_ground(key:int):
	var data_key:=key%2+(2 if key>=24870000 else 0)
	if not sources.has(data_key):
		var file:String=["res://assets/scenario.json","res://assets/winter/basin/map.json",
			"res://assets/winter/west/map.json","res://assets/winter/lake/map.json"][data_key]
		var src:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
		sources[data_key]=[PackedByteArray(src.grid),PackedInt32Array(src.elevation),int(sqrt(src.grid.size()))]
	var source:Array=sources[data_key]
	var width:int=source[2]
	var start:=rng.randi_range(0,width-64)+width*rng.randi_range(0,width-64)
	var tiles:=PackedByteArray()
	var heights:=PackedInt32Array()
	for y in 64:
		var i:=start+y*width
		tiles.append_array(source[0].slice(i,i+64))
		heights.append_array(source[1].slice(i,i+64))
	b.map.tiles=tiles
	b.map.heights=heights
	b.map.debris.fill(0.)
	b.map.shelter.fill(-1.)

class Recorder:
	var seat:int
	var slot:int
	var tick:int
	var first:=PackedFloat32Array()
	var incoming:=0.
	var dealt:=0.
	func shot(game,shooter,_target,i:int,member:int,retained:float,chance:float,hit:bool):
		if shooter.id==1:
			incoming+=chance
		elif member==seat and i==slot:
			dealt+=chance
			if first.is_empty(): first=PackedFloat32Array([game.time-tick,retained,chance,int(hit)])
var recorder:=Recorder.new()

func new_field():
	var tiles:=PackedByteArray()
	tiles.resize(64*64)
	var e:=PackedInt32Array()
	e.resize(tiles.size())
	b=Battle.new(21,{"extent":640,"source_extent":512,"grid":tiles,"elevation":e,"points":[[320,320,-1]],
		"entries":[[[2,90],[2,320],[2,520]],[[638,90],[638,320],[638,520]]]})
	b.map.blockers.clear()
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.weapons.recorder=recorder
	for g in b.groups:
		g.size=1
		g.replenish=false
		g.feed=false

func ground(start:Vector2,axis:Vector2):
	b.map.tiles.fill(0)
	b.map.heights.fill(0)
	b.map.debris.fill(0.)
	b.map.shelter.fill(-1.)
	var center:=b.map.index(start)
	for y in range(-4,5):
		for x in range(-4,5):
			var idx:=center+x+y*b.map.width
			var sample:=rng.randf()
			if sample<.15: b.map.tiles[idx]=2
			elif sample<.23: b.map.tiles[idx]=3
			elif sample<.28: b.map.tiles[idx]=4
			elif sample<.34:
				b.map.debris[idx]=rng.randf_range(.24,.82)
				b.map.shelter[idx]=rng.randf_range(.32,.9)
	if rng.randf()<.58:
		var lane:=start+axis.orthogonal()*rng.randf_range(-10.,10.)
		for i in range(-2,10):
			var idx:=b.map.index(lane+axis*(i*4.))
			b.map.tiles[idx]=1
			b.map.debris[idx]=0.
			b.map.shelter[idx]=-1.

func place(team:int,sku:int,start:Vector2,bearing:float,length:float,mode:int) -> Squad:
	var g=b.groups[team]
	g.units.clear()
	g.mode=b.HOLD
	g.retreat=false
	g.changes.clear()
	var actor:=b.spawn(g,sku,start)
	actor.face=bearing
	actor.heading=bearing
	actor.turn_from=bearing
	actor.turn_before=bearing
	g.mode=mode
	if length>0:
		actor.goals=PackedVector2Array([(start+Vector2.from_angle(bearing)*length).clampf(4.,636.)])
		actor.route=actor.goals.duplicate()
		actor.prev=start-Vector2.from_angle(bearing)*actor.model.step_speed
		actor.before=actor.prev-Vector2.from_angle(bearing)*actor.model.step_speed
		actor.moving=true
		actor.drive_load=Vector3(1.,Battle.Stability.roughness(b.map,start),0.)
	actor.next_plan=1000
	actor.seen=1000
	actor.cooldown.fill(60.)
	actor.people.reload_at.fill(900)
	return actor

func restore(key:int) -> bool:
	rng.seed=key
	b.rng.seed=key+3703
	b.seq=0
	b.living.clear()
	b.time=90+key%17
	# The very first advance consults nearby hulls before fire resolution.
	# Clear the previous arm's blockers and right-of-way leases.
	b.traffic=preload("res://sim/traffic.gd").new()
	b.weapons.shots.clear()
	b.weapons.shells.clear()
	b.map.budget=20
	b.heat=0.
	b.environment.fires.clear()
	var site:=Vector2(320,320)+Vector2(rng.randf_range(-10,10),rng.randf_range(-10,10))
	var bearing:=rng.randf_range(-PI,PI)
	var axis:=Vector2.from_angle(bearing)
	if key%7<3: actual_ground(key)
	else: ground(site,axis)
	var spec:Array=SET[key%SET.size()]
	var sku:=Battle.Eras.sku(spec[0],rng.randi_range(0,2))
	var slot:int=spec[1]
	var w:Dictionary=b.data.units[sku].weapons[slot]
	var team:=key%2
	var mode:int=b.COLUMN if b.data.units[sku].k>0 and rng.randf()<.19 else b.ADVANCE
	u=place(team,sku,site,bearing,rng.randf_range(38.,124.),mode)
	if b.map.tiles[b.map.index(site)] in [5,6]: return false
	if not b.map.traversable(site,u.goals[0]): return false
	var yaw:=bearing+rng.randf_range(-1.25,1.25)
	var gap:=rng.randf_range(maxf(w.min+4.,19.),minf(240.,w.range+6.))
	var enemy_id:int
	if w.anti_tank or w.kind in ["cannon","light"]: enemy_id=[1,2,8,10][rng.randi()%4]
	else: enemy_id=[0,5,6,0][rng.randi()%4]
	var aim:=site+Vector2.from_angle(yaw)*gap
	if b.map.tiles[b.map.index(aim)]==5: return false
	var enemy_heading:=yaw+PI+(rng.randf_range(-1.5,1.5) if rng.randf()<.6 else 0.)
	v=place(1-team,Battle.Eras.sku(enemy_id,rng.randi_range(0,2)),aim,enemy_heading,40. if rng.randf()<.44 else 0.,b.ADVANCE)
	v.gun_yaw=yaw+PI+rng.randf_range(-.3,.3)
	v.gun_from=v.gun_yaw
	v.gun_before=v.gun_yaw
	if rng.randf()<.48:
		v.cooldown.fill(rng.randf_range(.45,2.6))
		v.people.reload_at.fill(b.time+rng.randi_range(1,10))
		v.search_at=0
	u.contact_until=b.time+8
	u.contact=v.pos
	u.hp*=rng.randf_range(.62,1.)
	u.ammo=rng.randf_range(25.,100.)
	u.response=b.time+6 if rng.randf()<.27 else -1
	u.gun_yaw=yaw+rng.randf_range(-.55,.55)
	u.gun_from=u.gun_yaw
	u.gun_before=u.gun_yaw
	u.heading=bearing+rng.randf_range(-.18,.18)
	u.sight_id=v.id
	u.sight_slot=slot
	u.sight_angle=yaw
	u.sight_tick=b.time
	u.steady_at=-1
	u.locked=weakref(v)
	u.search_at=b.time+7
	if u.people.foot:
		for j in u.people.health.size():
			var k:int=u.model.kits[j].find(float(slot))
			if k>=0: u.people.reload_at[j*2+k]=b.time+rng.randi_range(0,7)
			u.people.facing[j]=bearing+rng.randf_range(-.36,.36)
			u.people.old_face[j]=u.people.facing[j]
			u.people.prev[j]=u.people.pos[j]-axis*u.model.step_speed*rng.randf_range(.4,1.4)
			u.people.before[j]=u.people.prev[j]-axis*u.model.step_speed
		u.people.deploy(b,u,b.groups[team])
	else: u.cooldown[slot]=b.DT*rng.randi_range(0,11)
	op=Policy.operator(b,u,v)
	if op.y!=slot: return false
	role=Policy.role(u,w)
	b.traffic.rebuild(b)
	return true

func run_arm(choice:int) -> Array:
	var ai=b.tactics.positions
	var g=b.groups[u.team]
	var who:=op.x
	var w:Dictionary=u.model.weapons[op.y]
	var dest:=u.goals[0]
	var start:=u.people.pos[who] if who>=0 else u.pos
	var hp:=u.hp
	var victim_hp:=v.hp
	var mark_loss:=false
	var arrived:=false
	var lane:=0.
	var cover:=0.
	var risk:=0.
	var moved:=0.
	var previous:=start
	recorder.tick=b.time
	recorder.seat=who
	recorder.slot=op.y
	recorder.first.clear()
	recorder.incoming=0.
	recorder.dealt=0.
	if choice>=0: ai.commit(b,u,v,op,options[choice])
	for t in STEPS:
		b.time+=1
		if u.fire_site: ai.review(b,g,u)
		for a:Squad in [u,v]:
			if a.hp<=0: continue
			b.move(a,b.groups[a.team])
			if a.people.foot: a.people.follow(b,a)
			a.orient(b.time)
			if not a.people.foot: Battle.Stability.update(a,b.map)
		var alive:bool=u.hp>0 and (who<0 or u.people.health[who]>0)
		var p:=u.people.pos[who] if who>=0 else u.pos
		var assumed_range:=p.distance_to(v.pos)
		var visible:=b.map.clear(p,v.pos,true)
		if u.fire_site and (u.fire_site.arrived>=0 or p.distance_squared_to(u.fire_site.point)<1.): arrived=true
		if alive:
			if visible and assumed_range<=w.range and assumed_range>=w.min: lane+=1.
			var protection:float=b.map.cover_at(b.map.index(p))
			cover+=protection
			if visible and assumed_range<v.model.directRange: risk+=1.-protection
			moved+=p.distance_to(previous)
		else: mark_loss=true
		previous=p
		b.weapons.resolve(b)
		if u.hp<=0 or v.hp<=0 or (who>=0 and u.people.health[who]<=0):
			if u.hp<=0 or (who>=0 and u.people.health[who]<=0): mark_loss=true
			break
	var r:=recorder.first
	var flight:float=(start.distance_to(dest)-previous.distance_to(dest))/(u.model.step_speed*STEPS)
	var actual:=not r.is_empty()
	return [int(actual),int(r[3]) if actual else 0,snappedf(r[2],.00001) if actual else 0.,
			int(r[0]) if actual else STEPS+1,snappedf(r[1],.00001) if actual else 0.,
			snappedf(flight,.0001),snappedf(lane/STEPS,.001),snappedf(cover/STEPS,.001),snappedf(risk/STEPS,.001),
			snappedf((hp-u.hp)/u.model.hp,.001),int(mark_loss),int(arrived),
			snappedf(recorder.dealt,.0001),snappedf(recorder.incoming,.0001),
			snappedf((victim_hp-v.hp)/v.model.hp,.001),snappedf(moved,.01)]

func exercise(key:int):
	if not restore(key): return
	var ai=b.tactics.positions
	var g=b.groups[u.team]
	options=Policy.options(b,g,u,v,op)
	if options.is_empty(): return
	scenarios+=1
	var arms:=[]
	if active:
		var pick:int=ai.select(b.tactics,options,role)
		rows.append([key,pick,run_arm(pick)])
		return
	var reference:=run_arm(-1)
	for j in options.size():
		if not restore(key):
			push_error("replay lost opportunity %d"%key)
			return
		var x:=[]
		for n in options[j][2]: x.append(snappedf(n,.00001))
		arms.append([x,run_arm(j)])
		decisions+=1
	rows.append([key,role,u.model.id,u.model.era,op.y,int(g.mode==b.COLUMN),reference,arms])

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()<3: quit(1); return
	new_field()
	var ai=b.tactics.positions
	active=args.size()>3
	if active and not ai.load_model(args[3]):
		quit(2)
		return
	ai.enabled=[true,true]
	var first:=int(args[1])
	for key in range(first,first+int(args[2])): exercise(key)
	var f:=FileAccess.open(args[0],FileAccess.WRITE)
	f.store_string(JSON.stringify(rows))
	f.close()
	print("FIRING SITES ",first," rows ",rows.size()," evaluated ",decisions," rejected ",int(args[2])-rows.size())
	quit(int(rows.is_empty()))
