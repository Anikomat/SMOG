extends "res://tests/site_drill.gd"
# Run with no arguments against the installed policy. Optional arguments
# point to a separate candidate and to Python-generated inference samples.
var failures:=0
var checks:=0
var policy:Policy
var path:=Policy.PATH
const A:=Vector2(292,320)
const B:=Vector2(374,342)

func check(ok:bool,what:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<15: printerr("FAIL ",what)

func models(args:PackedStringArray):
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
	var bad_features:=manifest.duplicate(true)
	bad_features.features.reverse()
	var bad_size:=manifest.duplicate(true)
	bad_size.layers[1].w.pop_back()
	var bad_margin:=manifest.duplicate(true)
	bad_margin.margins.pop_back()
	var large:=manifest.duplicate(true)
	large.layers[2].b[0]=1.e9
	var cached:=policy.layers.duplicate(true)
	for broken in [bad_features,bad_size,bad_margin,large]:
		var f:=FileAccess.open("user://site_bad.json",FileAccess.WRITE)
		f.store_string(JSON.stringify(broken))
		f.close()
		check(not policy.load_model("user://site_bad.json") and cached==policy.layers,"invalid weights rejected")
	if args.size()<2: return
	var cases:Array=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var worst:=0.
	for sample in cases:
		var y:=policy.predict(b.tactics,PackedFloat32Array(sample[0]))
		worst=maxf(worst,absf(y-sample[1]))
	check(worst<.0001,"network parity")
	print("POSITION PARITY ",cases.size()," max error ",worst)

func reset_pair(id:=2,mode:=Battle.ADVANCE):
	b.map.tiles.fill(0)
	b.map.heights.fill(0)
	b.map.debris.fill(0.)
	b.map.shelter.fill(-1.)
	b.living.clear()
	b.seq=0
	b.time=110
	u=place(0,id,A,0.,114.,mode)
	v=place(1,8,B,PI,0.,b.HOLD)
	u.cooldown.fill(.0)
	u.people.reload_at.fill(0)
	u.gun_yaw=0.
	u.locked=weakref(v)
	op=Policy.operator(b,u,v)

func force_site(at:Vector2,stop:=true):
	var x:=PackedFloat32Array()
	x.resize(44)
	x[20]=.75
	policy.commit(b,u,v,op,[at,stop,x])

func travel():
	reset_pair()
	check(op.x==-1 and op.y==0,"tank primary selected")
	var g=b.groups[0]
	u.route=PackedVector2Array([A+Vector2(39,0),A+Vector2(57,3),u.goals[0]])
	var initial:=u.route.duplicate()
	var goals:=u.goals.duplicate()
	var mark:=A+Vector2(.16,0)
	force_site(mark,false)
	b.move(u,g)
	check(u.pos.x>mark.x and not u.fire_site,"continue in the same tick with leftover movement")
	check(u.route==initial and u.goals==goals and u.leg==0 and u.waypoint==0,"ordered bend and endpoint preserved")
	force_site(u.pos)
	var held:=u.pos
	b.move(u,g)
	check(u.fire_site.arrived==b.time and u.pos==held,"plant at current position")
	for k in 5:
		b.time+=1
		policy.review(b,g,u)
		b.move(u,g)
	check(not u.fire_site and u.pos!=held and u.route==initial,"bound the wait and return to route")
	force_site(u.pos)
	b.issue(g,b.COLUMN,PackedVector2Array([A+Vector2(100,-3),A+Vector2(140,12)]))
	check(not u.fire_site and u.site_after==0,"new order supersedes local route")
	reset_pair(2,b.COLUMN)
	force_site(A)
	policy.review(b,g,u)
	check(not u.fire_site,"column cannot plant")
	force_site(A+Vector2(18,2),false)
	check(u.fire_site.valid(b,g,u),"rolling alternative in a column")
	u.waypoint=u.route.size()
	policy.review(b,g,u)
	check(not u.fire_site,"discard completed waypoint")

func release():
	for why in ["retreat","evade","rotate","seen","dead","bridge","leg","supply","disabled","range","hold","newpath"]:
		reset_pair()
		var g=b.groups[0]
		force_site(A+Vector2(8,3))
		check(u.fire_site.valid(b,g,u),"initially legal")
		match why:
			"retreat": g.retreat=true
			"evade": u.avoid_until=b.time+1
			"rotate": u.state=1
			"seen": v.seen=b.time-1
			"dead": v.hp=0.
			"bridge": b.map.routing_epoch+=1
			"leg": u.leg=1
			"supply": u.ammo=0.
			"disabled": policy.enabled[0]=false
			"range": v.pos+=Vector2(u.model.weapons[op.y].range+30.,0)
			"hold": g.mode=b.HOLD
			"newpath": u.route[0]+=Vector2.ONE
		policy.review(b,g,u)
		policy.enabled[0]=true
		check(not u.fire_site,"interrupt on "+why)
	reset_pair(7)
	check(op.x>=0 and u.model.weapons[op.y].anti_tank,"eligible launcher")
	force_site(u.people.pos[op.x]+Vector2(4,0))
	u.at_rounds=0
	policy.review(b,b.groups[0],u)
	check(not u.fire_site and Policy.operator(b,u,v).y<0,"spent AT rounds")
	reset_pair(7)
	force_site(u.people.pos[op.x])
	u.people.health[op.x]=0
	policy.review(b,b.groups[0],u)
	check(not u.fire_site,"lost specialist")
	reset_pair()
	force_site(A+Vector2(2,0))
	var site:=u.fire_site
	check(not site.waiting(0,v,1,-1,A,4.) and not site.waiting(0,u,0,-1,A,4.),"other slots and targets independent")
	for tick in 6:
		check(site.waiting(110+tick,v,op.y,-1,A,4.)==(tick<3),"three tick ceiling")
	check(site.wait_from==110 and u.ammo==100.,"wait did not spend ammunition")

func stopping_distance():
	# A vehicle may finish just short when the shot is already reserved.
	# Do not stop short if it would lose cover, contact, or the aiming slot.
	for kind in ["ready","too_early","cover","wrong_mount","turn","far","blocked"]:
		reset_pair()
		u.pos=Vector2(299.75,323.)
		var planned:=u.pos+Vector2(1.12 if kind!="far" else 4.,0.)
		force_site(planned)
		u.sight_slot=op.y if kind!="wrong_mount" else op.y+1
		u.sight_tick=b.time-1
		u.sight_id=v.id if kind!="turn" else v.id+1
		u.fire_site.wait_from=b.time-(1 if kind=="too_early" else 2)
		if kind=="cover": b.map.shelter[b.map.index(planned)]=.85
		if kind=="blocked":
			for j in range(1,7): b.map.tiles[b.map.index(u.pos.lerp(v.pos,j/8.))]=4
		var route:=u.route.duplicate()
		policy.review(b,b.groups[u.team],u)
		if kind=="ready":
			check(u.fire_site.point==u.pos and u.fire_site.arrived==b.time,"brake within tolerance with clear sight")
			var current:=u.pos
			b.move(u,b.groups[0])
			check(u.pos==current and not u.moving and route==u.route,"settle without changing route")
			check(not u.fire_site.waiting(b.time+1,v,op.y,-1,u.pos,1.),"no extra deadline")
		else:
			check(u.fire_site.point==planned and u.fire_site.arrived<0,"keep original mark when "+kind)

func choices():
	var use:=[0,0,0,0,0]
	var rolling:=0
	var columns:=0
	var verify_operators:=0
	var protected:=0
	var all_choices:=0
	for key in range(23884000,23886200):
		if not restore(key): continue
		var g=b.groups[u.team]
		var from:Vector2=u.people.pos[op.x] if op.x>=0 else u.pos
		var prev:=u.route.duplicate()
		var original:=u.goals.duplicate()
		var end:Vector2=u.route[0] if not u.people.foot else u.pos
		var available:=Policy.options(b,g,u,v,op)
		check(prev==u.route and original==u.goals and not u.fire_site,"options are read only")
		if available.is_empty(): continue
		for item in available:
			var p:Vector2=item[0]
			var x:PackedFloat32Array=item[2]
			check(b.map.traversable(from,p) and b.map.traversable(p,end),"both legs dry")
			check(b.map.tiles[b.map.index(p)] not in [5,6],"no firing position on bridge or water")
			check(x.size()==44 and x[role]==1. and x[27]>0.,"usable firing aperture")
			if u.people.foot:
				check(p.distance_to(u.pos)<=14.001 and item[1],"operator near squad")
			elif g.mode==b.COLUMN:
				columns+=1
				check(not item[1] and absf(from.direction_to(end).cross(p-from))<=2.51,"preserve column")
			if not u.people.foot and from.distance_to(b.points[0])<=57. and end.distance_to(b.points[0])<=57.:
				protected+=1
				check(p.distance_to(b.points[0])<=57.001,"do not leave an occupied point")
			all_choices+=1
		var pick:=policy.select(b.tactics,available,role)
		if pick<0: continue
		use[role]+=1
		rolling+=int(not available[pick][1])
		policy.commit(b,u,v,op,available[pick])
		check(u.fire_site.slot==op.y and u.fire_site.member==op.x,"selected actual operator")
		if op.x<0 or verify_operators>=20: continue
		var other:=u.people.pos.duplicate()
		var goal:=u.fire_site.point
		u.people.follow(b,u)
		check(u.people.pos[op.x].distance_to(goal)<=from.distance_to(goal)+.001,"specialist closes on selected position")
		var next:=u.people.pos.duplicate()
		if not restore(key): check(false,"deterministic operator"); continue
		check(other==u.people.pos,"same starting point")
		u.people.follow(b,u)
		for j in next.size():
			if j!=op.x: check(next[j]==u.people.pos[j],"other members keep their destinations")
		verify_operators+=1
	check(verify_operators==20 and columns>0 and protected>0,"representative coverage")
	check(use.min()>0 and rolling>0,"all roles and rolling decisions")
	print("POSITION CASES ",all_choices," alternatives ",use," moving ",rolling," column alternatives ",columns," on point ",protected)

func _init():
	new_field()
	var args:=OS.get_cmdline_user_args()
	policy=b.tactics.positions
	if "--no-fire-sites" in args:
		check(policy.enabled==[false,false] and b.tactics.fire_pace.enabled==[true,true],"disable only placement")
		print("POSITION SWITCH ",failures," failures")
		quit(int(failures>0))
		return
	if args.size()>0:
		path=args[0]
		if policy.load_model(path): policy.enabled=[true,true]
	if policy.enabled!=[true,true]:
		printerr("FAIL policy missing")
		quit(1)
		return
	models(args)
	travel()
	release()
	stopping_distance()
	choices()
	print("POSITIONS ",policy.run," ",checks," checks ",failures," failures")
	quit(int(failures>0))
