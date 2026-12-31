extends SceneTree
## Development-only simulation benchmark. Default is a normal AI v AI start.
## -- plains 1500 0 [out.csv] or -- freight 160 240 [out.csv] for a dense engagement.
## Append --vision for the local terrain mask, or --versus for both views
## and the compressed guest packet. No sockets or renderer are involved.
const Session=preload("res://sim/session.gd")
const Battle=Session.Battle
const Maps=Battle.Maps

static func deploy(b:Battle,count:int,mixed_eras:=false):
	b.pilot=[false,false]
	b.air.auto_enabled=false
	var center:=Vector2.ONE*b.map.extent*.5
	for i in count:
		var team:=i%2
		var g:=b.groups[team] if i<40 else (b.create(team,"群",1) if i%40<2 else b.groups[b.groups.size()-2+team])
		g.replenish=false
		var pos:=center+Vector2((-135. if team==0 else 135.)+(i/40)*8,(i%40-20)*9.)
		var sku:int=[0,1,2,8,3,6,7,5][(i/2)%8]
		if mixed_eras: sku=Battle.Eras.sku((i/2+team*7)%21,(i/42+team)%3)
		g.roster.append(sku)
		g.size=g.roster.size()
		var u:=b.spawn(g,sku,pos)
		u.seen=180
	for g in b.groups:
		b.issue(g,b.ADVANCE,PackedVector2Array([center+Vector2(0,-180),center+Vector2(0,180)]))

static func digest(b:Battle) -> int:
	var states:=[b.time,b.scores,b.money,b.rng.state,b.air.rng.state,b.weapons.fired,b.owner]
	for g in b.groups: states.append([g.id,g.mode,g.center,g.joined_ratio(),g.retreat,g.order_id,g.staged,g.spent])
	for u in b.living:
		states.append([u.id,u.pos,u.hp,u.ammo,u.seen,u.leg,u.at_rounds,u.state,u.gun_yaw,u.people.alive,u.sight_id])
	return hash(states)

func _init():
	var args:=OS.get_cmdline_user_args()
	var versus:="--versus" in args
	var vision:=versus or "--vision" in args
	for flag in ["--script-only","--sim-serial","--vision","--versus"]:
		if flag in args: args.remove_at(args.find(flag))
	var key:=args[0] if args.size() else "plains"
	var ticks:=int(args[1]) if args.size()>1 else 500
	var count:=int(args[2]) if args.size()>2 else 0
	var cfg:=Maps.load_map(Maps.folder(key),true,false)
	if cfg.get("map_id","")!=key or ticks<=0:
		printerr("Bad map or duration ",key)
		quit(1)
		return
	var sim:=Session.new(cfg)
	var b:=sim._battle
	if versus: b.configure_versus(false)
	print("CONFIG map ",key," seed ",cfg.get("seed",74219)," native ",b.map.native," parallel ",b.parallel," vision ",vision," versus ",versus," budget_5x_ms ",Battle.DT*200.)
	b.pilot=[true,true]
	if count>0: deploy(b,count)
	var out:FileAccess
	var labels:=PackedStringArray(["orders","motion","front","combat","recovery","snapshot"])
	var keys:=PackedStringArray(["tick","live","tested","shots","total"])
	keys.append_array(labels)
	keys.append("state")
	if vision: keys.append_array(["vision","mask_hash","packet_hash"])
	if versus: labels[5]="both_views_and_packet"
	elif vision: labels.append("vision")
	if args.size()>3:
		out=FileAccess.open(args[3],FileAccess.WRITE)
		if not out:
			printerr("Cannot write ",args[3])
			quit(1)
			return
		out.store_csv_line(keys)
	var series:=PackedFloat64Array()
	var elapsed_us:=0
	var stages:=PackedInt64Array([0,0,0,0,0,0,0])
	var dropped:=0
	var over_1x:=0
	var peak:=0
	var frame:Dictionary
	var epoch:=b.map.routing_epoch
	for i in ticks:
		var start:=Time.get_ticks_usec()
		b.step()
		var snap:=Time.get_ticks_usec()
		frame=sim._snapshot(true,versus)
		# Isolate single-view raster time. In versus mode both views and
		# encoding are part of the session snapshot, and may overlap.
		var projected:=Time.get_ticks_usec()
		if vision and not versus: frame.vision_pixels=sim._vision.snapshot(frame,b.map)
		var end:=Time.get_ticks_usec()
		var total:=end-start
		elapsed_us+=total
		if b.map.routing_epoch!=epoch:
			epoch=b.map.routing_epoch
			print("TERRAIN ",epoch," tick ",b.time," craters ",b.map.craters.size()," recovery_ms %.2f total_ms %.2f"%[b.timings[3]*.001,total*.001])
		peak=maxi(peak,b.living.size())
		series.append(total*.001)
		if total>Battle.DT*200000.: dropped+=1
		if total>Battle.DT*1000000.: over_1x+=1
		var costs:=[b.timings[0],b.timings[1]-b.front_us,b.front_us,b.timings[2],b.timings[3],
			projected-snap,end-projected if vision and not versus else 0]
		for j in stages.size(): stages[j]+=costs[j]
		if out:
			var values:=[b.time,b.living.size(),b.weapons.tested,b.weapons.fired,total]
			values.append_array(costs.slice(0,6))
			values.append(digest(b) if i%25==0 else 0)
			if vision:
				values.append_array([costs[6],hash(frame.vision_pixels),hash(frame.remote_packet) if versus else 0])
			out.store_csv_line(PackedStringArray(values))
		if b.time%250==0:
			if out: out.flush()
			print("AT ",b.time," live ",b.living.size()," shots ",b.weapons.fired," state ",digest(b))
		if b.winner>=0: break
	if out: out.close()
	if b.map.dry_graph:
		var dry:=b.map.dry_graph
		var wet:=b.map.swim_graph
		print("ROUTES searches ",b.map.searches," predicted ",dry.launched+wet.launched," used ",dry.used+wet.used)
		print("CACHE landings ",b.map.landing_hits," anchors ",b.map.anchor_hits,
			" chains ",dry.cache_hits+wet.cache_hits," retained points ",dry.cache_points+wet.cache_points)
	series.sort()
	var n:=series.size()
	var breakdown:=PackedStringArray()
	for j in labels.size():
		breakdown.append("%s %.2f"%[labels[j],stages[j]*.001/n])
	print("MEAN ms total %.2f "%[elapsed_us*.001/n]," ".join(breakdown)," over_1x ",over_1x)
	print("PROFILE ",key," steps ",n," peak ",peak," shots ",b.weapons.fired," score ",b.scores," state ",digest(b),
		" total ms p50/p95/p99/max %.2f/%.2f/%.2f/%.2f >40ms %d"%[series[n/2],series[floori(n*.95)],series[floori(n*.99)],series[-1],dropped])
	quit(int(frame.tick!=b.time))
