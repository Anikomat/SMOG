extends SceneTree
const B=preload("res://sim/battle.gd")
const Maps=preload("res://sim/map_catalog.gd")
const Supply=B.Rotation.FieldSupply
const Policy=B.Rotation.FreightPolicy

class Probe extends Policy:
	var options:=[]
	var pick:=0
	func value(x:PackedFloat32Array) -> float:
		options.append(Array(x))
		return 100. if options.size()==pick+1 else 0.

func add(b,g,id:int,p:Vector2):
	g.size+=1
	g.roster.append(id)
	return b.spawn(g,id,b.map.landing(p,false,b.seq,1.05))

func _init():
	var args:=OS.get_cmdline_user_args()
	var name:=args[0]
	var seed_id:=int(args[1])
	var pick:=int(args[2])
	var limit:=int(args[3])
	var cfg:=Maps.load_map(Maps.folder(name),true,false)
	assert(not cfg.has("error"))
	var b:=B.new(seed_id,cfg)
	assert(b.map.extent==5000)
	var base:=Policy.new()
	if not base.load_config(JSON.parse_string(FileAccess.get_file_as_string(args[4]))):
		quit(1)
		return
	base.wide=pick==-2
	b.rotation.freight_policy=base
	b.pilot=[false,false]
	b.income=0.
	b.money=[0.,0.]
	b.air.auto_enabled=false
	var side:=seed_id%2
	var axis:=1. if side==0 else -1.
	var other=b.groups[1-side]
	other.feed=false
	other.replenish=false
	var routes:=[]
	var patrols:=[]
	var rand:=RandomNumberGenerator.new()
	rand.seed=seed_id
	for i in 6:
		var g=b.create(side,"Freight",i%3)
		g.replenish=false
		var y:=400.+840.*i+rand.randf_range(-55.,55.)
		var start:=Vector2(5. if side==0 else 4995.,y)
		var rear:bool=(seed_id+i)%4==0
		var distance:=rand.randf_range(620.,980.) if rear else rand.randf_range(960.,1710.)
		var end:=start+Vector2(axis*distance,rand.randf_range(-75.,75.))
		var t=add(b,g,[5,16,17][(i+seed_id)%3],end-Vector2(axis*50.,0.) if rear else start)
		t.hp*=rand.randf_range(.68,1.)
		if rear: t.cargo=0.
		var u=add(b,g,2,end)
		u.ammo=0.
		u.cooldown.fill(9999.)
		var v=add(b,g,4,end+Vector2(0,12))
		v.ammo=0.
		v.cooldown.fill(9999.)
		var multiple:bool=(i+seed_id/2)%2==0
		var flank:=1. if rand.randf()>.5 else -1.
		for j in (2 if multiple else 1):
			var p:=start.lerp(end,rand.randf_range(.32,.68))
			p.y+=flank*rand.randf_range(45.,202.)*(1 if j==0 else -1)
			var foe=add(b,other,[0,6][rand.randi_range(0,1)],p)
			foe.seen=4
			patrols.append(foe)
		routes.append({"group":g,"t":t,"model":t.model.id,"lane":i,"map":name,"seed":seed_id,"back":rear,"distance":distance,"multi":multiple,"pick":pick,"start":t.hp,"last":t.hp,"loss":0.,"arrival":-1,"x":[],"finished":false})
	for row in routes:
		var probe:=Probe.new()
		probe.pick=pick
		probe.wide=true
		if pick>=0: b.rotation.freight_policy=probe
		b.map.budget=32
		Supply.step(b,row.group)
		if pick>=0:
			if pick<probe.options.size(): row.x=probe.options[pick]
			row.t.next_route_check=limit+5
	b.rotation.freight_policy=base
	for tick in limit:
		for foe in patrols: foe.seen=b.time+3
		b.step()
		var active:=false
		for row in routes:
			if row.finished: continue
			var t=row.t
			row.loss+=maxf(0.,row.last-t.hp)/t.model.hp
			row.last=t.hp
			if t.delivered>0 and row.arrival<0: row.arrival=b.time
			if t.hp<=0 or (row.arrival>=0 and b.time-row.arrival>=60) or tick==limit-1 or b.winner>=0:
				row.finished=true
				row.dead=int(t.hp<=0)
				row.delivered=t.delivered
				row.seconds=b.time*.2
				row.remaining=t.pos.distance_to(row.group.center)
				row.utility=Supply.DELIVERY_REWARD*t.delivered/15.*minf(1.5,row.distance/7.*(2. if row.back else 1.)/row.seconds)-Supply.LOSS_PENALTY*(row.loss+row.dead)
			else: active=true
		if not active: break
	for row in routes:
		row.erase("group")
		row.erase("t")
	var out:=FileAccess.open(args[5],FileAccess.WRITE)
	out.store_string(JSON.stringify({"rows":routes,"calls":base.calls,"ticks":b.time},"",false,true))
	out.close()
	print(name," ",seed_id," ",pick," ticks ",b.time," ms ",Time.get_ticks_msec())
	quit()
