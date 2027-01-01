extends SceneTree
## Paired maintenance drill for the two rotation heads used in ordinary
## battles. Ground vehicles use FieldSupply and are never rotation clients.
const Battle=preload("res://sim/battle.gd")
const Neural=Battle.Rotation.Neural
const STEPS:=180

class Counter extends Neural:
	var visits:=PackedInt32Array([0,0,0,0,0,0,0])
	func act(obs:PackedFloat32Array,head:int,tick:int,id:int) -> bool:
		visits[head]+=1
		return super.act(obs,head,tick,id)

func play(seed_id:int,policy:Counter) -> Array:
	var tiles:=PackedByteArray()
	tiles.resize(900)
	var elevation:=PackedInt32Array()
	elevation.resize(900)
	var b:=Battle.new(seed_id,{"extent":240,"grid":tiles,"elevation":elevation,"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],"points":[[120,120,-1]]})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.rotation.net=policy
	var g:=b.groups[0]
	g.size=5
	b.money[0]=60.+seed_id%120
	g.replenish=true
	g.feed=true
	g.entry=Vector2(4,120)
	g.center=Vector2(104,120)
	var r:=RandomNumberGenerator.new()
	r.seed=seed_id
	var fleet:=[]
	for j in 4:
		var p:=Vector2(r.randf_range(48.,124.),66.+36.*j)
		var u:=b.spawn(g,Battle.Eras.sku(Battle.Catalog.HIND,(seed_id+j)%3),p)
		u.hp*=r.randf_range(.24,1.)
		u.ammo=r.randf_range(9.,55.)
		u.at_rounds=r.randi_range(0,u.model.at_capacity)
		if j==0 and seed_id%2==0: u.engaged_until=40
		fleet.append(u)
	b.spawn(g,5 if seed_id%2 else 16,Vector2(42,114))
	var active:=0.
	var fuel:=0.
	var present:=0
	for step in STEPS:
		b.time+=1
		for u:Battle.Squad in fleet:
			u.prev=u.pos
			if u.state!=b.Rotation.FRONT: b.move(u,g)
			u.orient(b.time)
		if b.time%5!=0: continue
		b.rotation.step(b)
		for u:Battle.Squad in fleet:
			var power:=u.people.effective(u)
			if u.state==b.Rotation.FRONT:
				present+=1
				active+=power
				# Fixed demand, tied to the scenario and not to RNG draws
				# made by a particular policy while away for maintenance.
				if (seed_id+b.time/5+u.id)%4==0: u.ammo=maxf(0.,u.ammo-2.)
			if step==STEPS-1: fuel+=power
	return [seed_id,active/(STEPS/5)+fuel*.55-.003*g.spent-.01*b.rotation.blocked,active/(STEPS/5),fuel,g.spent,b.rotation.completed,b.rotation.decisions,present]

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=4:
		printerr("Expected model, output, first seed, count")
		quit(1)
		return
	var policy:=Counter.new()
	if not policy.load_model(args[0]):
		quit(1)
		return
	var rows:=[]
	for i in int(args[3]): rows.append(play(int(args[2])+i,policy))
	var f:=FileAccess.open(args[1],FileAccess.WRITE)
	f.store_string(JSON.stringify({"rows":rows,"heads":Array(policy.visits)},"",false,true))
	f.close()
	print("ROTOR ",rows.size()," head visits ",policy.visits)
	quit(int(policy.visits[1]+policy.visits[6]==0))
