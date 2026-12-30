extends SceneTree
# Paired mobile-fire exercises. An identical observed shot is replayed with
# each legal action through the ordinary movement, traverse and weapons code.
const Battle=preload("res://sim/battle.gd")
const Controller=Battle.FirePace
const P:=Vector2(320,320)
const CASES:=[
	[0,0,0],[0,0,2],[0,2,3],[0,1,4],[6,0,0],[7,0,0],[7,1,2],
	[1,0,-1],[1,1,-1],[1,2,-1],[8,0,-1],[9,0,-1],[9,1,-1],
	[2,0,-1],[2,1,-1],[2,2,-1],[10,0,-1],[11,0,-1],[13,0,-1],[3,0,-1],[12,0,-1]]
const TILES:=[0,1,2,3,0,0,6,4]
var b:Battle
var rand:=RandomNumberGenerator.new()
var rows:=[]
var rejected:=0

class Sampler:
	var action:=0
	var x:=PackedFloat32Array()
	var trigger:=-1
	var record:=[]
	var when:=0
	var selected:=0
	func decide(features:PackedFloat32Array,u,v,slot:int,person:int) -> int:
		if x.is_empty():
			x=features
			trigger=when
			selected=slot
		return action
	func shot(game,u,v,i,person,retained,chance,hit):
		if u.id==0 and record.is_empty() and i==selected:
			record=[game.time-trigger,snappedf(chance,.00001),int(hit),snappedf(retained,.00001)]
var sampler:=Sampler.new()

func create_field():
	var grid:=PackedByteArray()
	grid.resize(80*80)
	var heights:=PackedInt32Array()
	heights.resize(grid.size())
	b=Battle.new(72,{"extent":640,"grid":grid,"elevation":heights,"points":[[320,320,-1]],
		"entries":[[[2,80],[2,320],[2,540]],[[638,80],[638,320],[638,540]]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.tactics.fire_pace.enabled=[true,true]
	b.tactics.fire_pace.observer=sampler
	b.weapons.recorder=sampler
	b.map.blockers.clear()
	for g in b.groups:
		g.size=1
		g.feed=false
		g.replenish=false

func place(g,sku:int,site:Vector2,heading:float,rate:float,travel:bool) -> Battle.Squad:
	g.units.clear()
	g.mode=b.HOLD
	g.retreat=false
	g.org=1.
	g.changes.clear()
	var u:=b.spawn(g,sku,site)
	u.heading=heading
	u.face=heading
	u.turn_from=heading
	u.turn_before=heading
	g.mode=b.COLUMN if travel else b.ADVANCE
	var goal:Vector2=site+Vector2.from_angle(heading)*rand.randf_range(31.,129.)
	goal=goal.clampf(3.,637.)
	u.goals=PackedVector2Array([goal])
	u.route=u.goals.duplicate()
	u.speed=u.speed.duplicate()
	u.speed.fill(rate)
	u.prev=u.pos-Vector2.from_angle(heading)*rate*u.model.step_speed
	u.seen=1000
	u.cooldown.fill(50.)
	u.people.reload_at.fill(500)
	u.people.relay=false
	u.next_plan=1000
	return u

func play(seed_id:int,action:int)->Array:
	rand.seed=seed_id
	b.rng.seed=seed_id+1009
	b.seq=0
	b.living.clear()
	# A trial rewinds the battle clock. Do not reuse body bins or a
	# collision stamp from another action at the same tick number.
	b.traffic=preload("res://sim/traffic.gd").new()
	b.time=100
	b.map.budget=24
	b.map.tiles.fill(0)
	b.map.debris.fill(0.)
	b.environment.fires.clear()
	b.heat=0.
	sampler.x.clear()
	sampler.trigger=-1
	sampler.action=action
	sampler.record=[]
	var spec:Array=CASES[seed_id%CASES.size()]
	var era:=rand.randi_range(0,2)
	var team:=seed_id%2
	var sku:=Battle.Eras.sku(spec[0],era)
	var slot:int=spec[1]
	var member:int=spec[2]
	var travel:=rand.randf()<.30
	var tile:int=TILES[rand.randi()%TILES.size()]
	var ground:=b.map.index(P)
	var debris:=rand.randf_range(0.,.7) if rand.randf()<.12 else 0.
	for col in range(-2,3):
		for row in range(-2,3):
			var cell:=ground+col+row*b.map.width
			b.map.tiles[cell]=tile
			b.map.debris[cell]=debris
	var yaw:=rand.randf_range(-PI,PI)
	var rate:=rand.randf_range(.21,1.43)
	var u:=place(b.groups[team],sku,P,yaw,rate,travel)
	u.ammo=rand.randf_range(14.,100.)
	if u.at_rounds: u.at_rounds=rand.randi_range(1,u.at_rounds)
	u.hp*=rand.randf_range(.42,1.)
	u.response=110 if rand.randf()<.3 else -1
	var w:Dictionary=u.model.weapons[slot]
	var contact:=rand.randf_range(-PI,PI)
	var gap:=rand.randf_range(maxf(15.,w.min+3.),minf(267.,w.range*1.02))
	var armored:bool=w.anti_tank or w.kind in ["cannon","light"]
	var target:int=[1,2,8,11][rand.randi()%4] if armored else [0,5,0,5][rand.randi()%4]
	var v:=place(b.groups[1-team],Battle.Eras.sku(target,rand.randi_range(0,2)),P+Vector2.from_angle(contact)*gap,rand.randf_range(-PI,PI),rand.randf_range(.4,1.4) if rand.randf()<.62 else 0.,false)
	b.groups[v.team].retreat=true
	u.gun_yaw=contact
	u.gun_from=contact
	u.gun_before=contact
	u.sight_angle=contact
	u.sight_id=v.id
	u.sight_tick=b.time
	u.steady_at=99
	u.sight_slot=slot
	u.locked=weakref(v)
	u.search_at=200
	u.heading=yaw-rand.randf_range(-.18,.18) if rand.randf()<.54 else yaw
	u.drive_load=Vector3(rate,rate*Battle.Stability.roughness(b.map,u.pos),0.)
	if member<0: u.cooldown[slot]=0.
	else:
		var k:int=u.model.kits[member].find(float(slot))
		assert(k>=0)
		u.people.reload_at[member*2+k]=0
		u.people.facing[member]=contact
		u.people.old_face[member]=contact
		u.people.prev[member]=u.people.pos[member]-Vector2.from_angle(yaw)*rate*u.model.step_speed
	var eye:Vector2=u.pos if member<0 else u.people.pos[member]
	var dest:Vector2=u.goals[0]
	var start:=eye.distance_to(dest)
	for frame in 10:
		b.time+=1
		sampler.when=b.time
		for actor in [u,v]:
			b.move(actor,b.groups[actor.team])
			if actor.people.foot: actor.people.follow(b,actor)
			actor.orient(b.time)
			if not actor.people.foot: Battle.Stability.update(actor,b.map)
		b.weapons.resolve(b)
		if sampler.trigger<0:
			if frame>=4 or not b.weapons.shots.is_empty(): return []
			continue
		if b.time>=sampler.trigger+4: break
	if sampler.x.is_empty() or sampler.selected!=slot: return []
	var end:Vector2=u.pos if member<0 else u.people.pos[member]
	var progress:float=(start-end.distance_to(dest))/u.model.step_speed
	var record:=sampler.record if not sampler.record.is_empty() else [5,0.,0,0.]
	return record+[snappedf(progress,.0001),1 if not sampler.record.is_empty() else 0]

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3: quit(1); return
	create_field()
	var first:=int(args[1])
	for trial in int(args[2]):
		var key:=first+trial
		var baseline:=play(key,0)
		if baseline.is_empty() or baseline[0]!=0 or not baseline[5]:
			rejected+=1
			continue
		var x:=sampler.x.duplicate()
		var arms:=[baseline]
		for a in (1 if x[23]>.5 else 2):
			var row:=play(key,a+1)
			if row.is_empty() or sampler.x!=x:
				printerr("Unpaired trials ",key," at ",a," expected ",x," actual ",sampler.x," row ",row)
				quit(2)
				return
			arms.append(row)
		var features:=[]
		for f in x: features.append(snappedf(f,.00001))
		rows.append([key,features,arms])
	var out:=FileAccess.open(args[0],FileAccess.WRITE)
	out.store_string(JSON.stringify(rows))
	out.close()
	print("DRILL ",first," rows ",rows.size()," rejected ",rejected)
	quit(0 if rows.size()>int(args[2])*.40 else 1)
