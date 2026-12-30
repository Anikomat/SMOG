extends SceneTree
# Ordinary click / painted orders with the commander disabled. Empty opposition
# isolates navigation from losses and defensive interruptions.
const Session=preload("res://sim/session.gd")
const B=Session.Battle
const F=B.Deployment.Formation

static func prepare(map_name:String,mode:int,gate:int,roster:int,swarm:bool) -> Session:
	var data=B.Maps.load_map(B.Maps.folder(map_name),true,false)
	var session=Session.new(data)
	var b=session._battle
	b.pilot=[false,false]
	b.money[0]=6000.
	b.income=0.
	var g=b.groups[0]
	session._apply(["gate",0,gate])
	var entry:Vector2=g.entry
	var dest:Vector2=Vector2(b.map.extent*.58,b.map.extent*.51)
	if map_name=="freight": dest=Vector2(590,478)
	var path=PackedVector2Array([dest])
	if mode==b.COLUMN:
		for t in [0.11,.23,.34,.51,.69,.79,.9]:
			path.insert(path.size()-1,entry.lerp(dest,t)+Vector2(0,sin(t*6.2)*b.map.extent*.075))
	if mode==b.ADVANCE: path=PackedVector2Array([dest-Vector2(0,84),dest+Vector2(0,84)])
	var packages:=F.pack(b.data,roster,1)
	if swarm: packages.append_array(F.pack(b.data,roster+1,1))
	session._apply(["buy",0,packages])
	session._apply(["order",[0],mode,path])
	return session

func run_order(map_name:String,mode:int,gate:int,roster:int,swarm:bool):
	var session:=prepare(map_name,mode,gate,roster,swarm)
	var b=session._battle
	var g=b.groups[0]
	var order:int=g.order_id
	var last:={}
	var freeze:={}
	var timeouts:={}
	var moving:={}
	var distances:={}
	var checkpoint:={}
	var duration:=int(b.map.extent*.82)+230
	if "--extended" in OS.get_cmdline_user_args(): duration*=2
	for tick in duration:
		b.step()
		if tick%10: continue
		for u in g.units:
			if u.goals.is_empty() or u.leg>=u.goals.size() or u.garrison>=0: continue
			# Riders share their carrier's real position. Check for progress
			# here too, so a passenger in transit is never counted idle.
			if not checkpoint.has(u.id) or u.pos.distance_to(checkpoint[u.id])>6.:
				checkpoint[u.id]=u.pos
				last[u.id]=tick
			var stalled=tick-last[u.id]
			freeze[u.id]=maxi(freeze.get(u.id,0),stalled)
			if u.moving: moving[u.id]=moving.get(u.id,0)+1
			if u.route.is_empty() and u.retry>tick: timeouts[u.id]=timeouts.get(u.id,0)+1
			if tick+10>=duration/2 and not distances.has(u.id): distances[u.id]=roundi(u.pos.distance_to(u.goals[-1]))
		if "--extended" in OS.get_cmdline_user_args() and tick>100 and g.queue.is_empty() and g.units.all(func(u):return (u.leg>=u.goals.size() or u.garrison>=0) and not u.embarked()):
			duration=tick+1
			break
	var near:=0
	var ready:=0
	var mid:=0
	var stalled:=0
	var travelled:=0
	var worst:=0
	for u in g.units:
		var gap:float=u.pos.distance_to(u.goals[-1]) if not u.goals.is_empty() else INF
		var done:bool=(u.leg>=u.goals.size() or u.garrison>=0) and (not u.embarked())
		if done: ready+=1
		if done or gap<38.: near+=1
		if distances.get(u.id,0)<38: mid+=1
		if not done and gap>=38. and duration-int(last.get(u.id,duration))>110: stalled+=1
		travelled+=int(moving.get(u.id,0))
		worst=maxi(worst,freeze.get(u.id,0))
		if not done and (gap>=38. or duration-int(last.get(u.id,duration))>110):
			print(" GAP ",u.model.name," id ",u.id," slot ",u.slot," at ",u.pos.round()," gap ",roundi(gap)," leg ",u.leg,"/",u.goals.size()," next ",u.goals[u.leg].round() if u.leg<u.goals.size() else Vector2.ZERO," route ",u.route.size()," retry ",timeouts.get(u.id,0)," wait ",duration-last.get(u.id,duration)," ride ",int(u.embarked())," move ",moving.get(u.id,0)," state ",u.state)
	print("ORDER ",map_name," ",mode," gate ",gate," kit ",roster," slots ",g.size," alive ",g.units.size()," arrived ",ready," near ",near," mid ",mid," stalled ",stalled," longest ",worst," pickups ",b.transport.pickups[0]," actions ",g.order_id-order," losses ",g.lost_value)
	return [g.units.size(),ready,near,mid,stalled]

func _init():
	var args:=OS.get_cmdline_user_args()
	var maps:=["freight","west","plains","crossing","lake","basin"] if "--full" in args else ["freight"]
	if args.size()>0 and not args[0].begins_with("--"): maps=[str(args[0])]
	for id in maps:
		var types:=[B.MOVE,B.ADVANCE,B.COLUMN]
		for mode in types:
			run_order(id,mode,1,2,true)
			if "--extra" in args: run_order(id,mode,0,8,true)
	print("FIELD ORDERS PROBE done")
	quit()
