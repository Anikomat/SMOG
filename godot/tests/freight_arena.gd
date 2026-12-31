extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Policy=preload("res://sim/freight_policy.gd")
const Supply=Battle.Rotation.FieldSupply
var mixed:=false

class Probe extends Policy:
	var options:=[]
	var pick:=0
	func value(x:PackedFloat32Array) -> float:
		options.append(Array(x))
		return 100. if options.size()==pick+1 else 0.

func spawn(b,g,id:int,at:Vector2):
	g.size+=1
	g.roster.append(id)
	return b.spawn(g,id,at)

func trial(seed_id:int,pick:int,model) -> Dictionary:
	if model: model.calls=0
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_id
	var grid:=PackedByteArray()
	grid.resize(3600)
	var heights:=PackedInt32Array()
	heights.resize(3600)
	var lane:=rng.randi_range(10,49)
	for i in 60:
		grid[lane*60+i]=1
		grid[(lane+1)*60+i]=1
	for i in (seed_id%4)*10:
		var idx:=rng.randi_range(2,53)*60+rng.randi_range(3,52)
		for y in 4:
			for x in 4: grid[idx+x+y*60]=2
	var b:=Battle.new(seed_id,{"extent":480,"grid":grid,"elevation":heights,"entries":[[[0,30],[0,60],[0,450]],[[480,30],[480,60],[480,450]]],"points":[[240,450,-1]],"environment":{"objects":[],"climate":"temperate","spread":false}})
	b.pilot=[false,false]
	b.air.auto_enabled=false
	b.income=0
	b.money=[0.,0.]
	b.map.budget=24
	var side:=seed_id%2
	var g=b.groups[side]
	var other=b.groups[1-side]
	g.replenish=false
	other.replenish=false
	other.feed=false
	var sign_x:=1. if not side else -1.
	var base:=Vector2(6. if not side else 474.,rng.randf_range(155.,325.))
	var at:=base+Vector2(sign_x*rng.randf_range(330.,430.),rng.randf_range(-64.,64.))
	var rear:=seed_id%5<2
	var t=spawn(b,g,[5,16,17][seed_id%3],at-Vector2(sign_x*40.,0.) if rear else base)
	t.heading=PI*(1-side if rear else side)
	t.hp*=rng.randf_range(.55,1.)
	if rear: t.cargo=0.
	var client=spawn(b,g,2,at)
	client.cooldown.fill(500.)
	client.ammo=0.
	var escort=spawn(b,g,4,at+Vector2(0,12))
	escort.ammo=0.
	escort.cooldown.fill(500.)
	var contact:=base.lerp(at,rng.randf_range(.29,.66))
	var flank:=1. if seed_id%7<3 else -1.
	contact.y=clampf(contact.y+flank*rng.randf_range(70.,224.),14.,466.)
	var v=spawn(b,other,[0,0,6,8][rng.randi_range(0,3)],contact)
	v.heading=PI*(1-side)
	v.gun_yaw=v.heading
	v.seen=4
	var patrol=null
	if mixed:
		var p:=base.lerp(at,.68)
		p.y=clampf(p.y-flank*rng.randf_range(160.,245.),14.,466.)
		patrol=spawn(b,other,6,p)
		patrol.seen=4

	var probe:=Probe.new()
	probe.pick=pick
	b.rotation.freight_policy=probe if pick>=0 else model
	Supply.step(b,g)
	if pick>=0:
		if pick>=probe.options.size(): return {}
		b.rotation.freight_policy=null
		t.next_route_check=1000
	var arrived:=-1

	var last:float=t.hp
	var losses:=0.
	for tick in (630 if rear else 390):
		# A scout reports the ambusher throughout this exercise. Only visible
		# positions enter the truck's route comparison.
		v.seen=b.time+3
		if patrol: patrol.seen=b.time+3
		b.step()
		losses+=maxf(0.,last-t.hp)
		last=t.hp
		if t.delivered>0. and arrived<0: arrived=b.time
		if t.hp<=0. or (arrived>=0 and b.time-arrived>=60): break
		if b.winner>=0: break
	var elapsed:=maxf(1.,b.time*.2)
	var loss:float=losses/t.model.hp+float(t.hp<=0.)
	var utility:float=Supply.DELIVERY_REWARD*t.delivered/15.*(45./elapsed)-Supply.LOSS_PENALTY*loss
	return {"seed":seed_id,"back":rear,"pick":pick,"x":probe.options[pick] if pick>=0 else [],"delivered":t.delivered,"time":elapsed,"loss":loss,"dead":int(t.hp<=0.),"utility":utility,"calls":model.calls if model else 0}

func _init():
	mixed=OS.get_environment("SMOG_MIXED_PATROL")=="1"
	var args:=OS.get_cmdline_user_args()
	var model:=Policy.new()
	var train:=args[0]=="train"
	if not train and not model.load_config(JSON.parse_string(FileAccess.get_file_as_string(args[0]))):
		quit(1)
		return
	var rows:=[]
	for i in int(args[2]):
		var s:=int(args[1])+i
		if train:
			for j in 5:
				var result:=trial(s,j,null)
				if not result.is_empty(): rows.append(result)
		else:
			rows.append(trial(s,-1,null))
			rows.append(trial(s,-1,model))
	var output:=FileAccess.open(args[3],FileAccess.WRITE)
	output.store_string(JSON.stringify(rows,"",false,true))
	output.close()
	quit()
