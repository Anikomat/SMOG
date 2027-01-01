extends "res://tests/fire_drill.gd"
# Optional paths are a candidate, Python/Godot parity cases and a table for
# the balance report. No external data is needed for the regular smoke test.
const S=Battle.Stability
const Shots=Battle.Ballistics
const Gun=Battle.Weapons
const Session=preload("res://sim/session.gd")
var failures:=0
var checks:=0

func check(ok:bool,reason:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<=15: printerr("FAIL ",reason)

func weapon(id:int,era:=1,slot:=0) -> Dictionary:
	return b.data.units[Battle.Eras.sku(id,era)].weapons[slot]

func catalogue(path:String):
	var records:=[]
	check(b.data.units.size()==Battle.Eras.TOTAL,"catalogue")
	for m in b.data.units:
		check(m.step_speed>0.,"speed")
		for w in m.weapons:
			check(w.mount>=0 and w.mount<S.NAME.size(),"mount")
			check(w.damping.x>=0 and w.damping.x<=1 and w.damping.y>=0 and w.damping.y<=1,"normalized")
			var d:float=w.range*.5
			var still:=S.retention(w,Vector4.ZERO,d)
			var slow:=S.retention(w,Vector4(.46,.46,0,0),d)
			var road:=S.retention(w,Vector4(1,.39,0,0),d)
			var field:=S.retention(w,Vector4(1,1,0,0),d)
			var debris:=S.retention(w,Vector4(1,1.56,0,0),d)
			var turn:=S.retention(w,Vector4(1,1,1.1,0),d)
			check(still==1. and still>slow and slow>field,"speed "+m.name)
			check(still>road and road>field and field>debris and turn<field,"terrain and turns "+m.name)
			check(S.retention(w,Vector4.ONE,d*.35)>S.retention(w,Vector4.ONE,d*1.9),"range")
			# Report live motion inputs. Infantry use stride and facing, not
			# track vibration or chassis rotation. SAMs still require a stop.
			var foot:bool=m.k==0
			var mount_turn:=S.retention(w,Vector4(1,1,0,1),d)
			var residual:=S.retention(w,Vector4(0,.38 if foot else .51,0,0),d)
			if foot:
				road=field
				debris=field
				turn=mount_turn
			if w.mount==S.ROTOR:
				slow=S.retention(w,Vector4(.46,.46*.58,0,0),d)
				field=S.retention(w,Vector4(1,.58,0,0),d)
				road=field
				debris=field
				turn=S.retention(w,Vector4(1,.58,1.10,0),d)
				mount_turn=S.retention(w,Vector4(1,.58,0,1),d)
				residual=S.retention(w,Vector4(0,.58*.51,0,0),d)
			var table:=[still,slow,road,field,debris,turn,mount_turn,residual]
			if w.indirect:
				for i in table.size(): table[i]=S.spread_factor(table[i])
			if w.mount==S.LAUNCHER: table=[]
			records.append({"model":m.name,"sku":m.sku,"id":m.id,"era":m.era,"weapon":w.name,"kind":w.kind,
				"foot":foot,"mount":S.NAME[w.mount],"x":w.damping.x,"y":w.damping.y,"range":w.range*10.,
				"still":still,"slow":slow,"road":road,"field":field,"debris":debris,"turn":turn,"values":table})
	check(weapon(1,0).mount==S.NONE and weapon(1).mount==S.DUAL,"BMP generations")
	check(weapon(13,0).mount==S.NONE and weapon(13).mount==S.DUAL,"PT generations")
	check(weapon(1,1,1).mount==S.GUIDED and weapon(1,1,2).mount==S.DUAL,"separate missile rail")
	check(weapon(2).damping==weapon(2,1,1).damping and weapon(2,1,2).mount==S.NONE,"coax vs roof")
	check(weapon(3,2).mount==S.VERTICAL and weapon(3,2).damping.y==0.,"one axis only")
	check(weapon(4).mount==S.CARRIAGE and weapon(18).mount==S.ROTOR and weapon(20).mount==S.LAUNCHER,"other mounts")
	check(weapon(0,1,1).moving<weapon(0,1,2).moving and weapon(0,1,2).moving<weapon(0).moving,"RPG MG rifle")
	check(weapon(2,2).moving>weapon(2,1).moving and weapon(2,1).moving>weapon(2,0).moving,"tank progression")
	var vertical:=weapon(3,2)
	var raw:Vector4=S.PROFILE[vertical.kind]
	check(vertical.sensitivity.y<raw.y and vertical.sensitivity.z==raw.z,"vertical only")
	check(weapon(2).sensitivity.z<S.PROFILE[weapon(2).kind].z,"dual protects turning")
	if path!="":
		var f:=FileAccess.open(path,FileAccess.WRITE)
		f.store_string(JSON.stringify(records))
		f.close()
	print("CATALOGUE ",records.size()," weapons")

func movement():
	b.time=125
	var u:=place(b.groups[0],2,P,0.,1.,false)
	var v:=place(b.groups[1],8,P+Vector2.RIGHT*90.,0.,1.,false)
	var cell:=b.map.index(P)
	var w:=weapon(2)
	u.gun_from=u.gun_yaw
	b.map.tiles[cell]=1
	S.update(u,b.map)
	S.update(u,b.map)
	var road:=S.load_at(u)
	b.map.tiles[cell]=0
	S.update(u,b.map)
	var field:=S.load_at(u)
	b.map.debris[cell]=.9
	S.update(u,b.map)
	var rough:=S.load_at(u)
	b.map.debris[cell]=0
	check(is_equal_approx(road.x,field.x) and road.y<field.y and field.y<rough.y,"actual displacement & wrecks")
	u.prev=u.pos
	S.update(u,b.map)
	var brake:=S.load_at(u)
	check(brake.x==0. and brake.y>0. and brake.y<rough.y,"brake residual")
	for i in 10: S.update(u,b.map)
	check(S.load_at(u)==Vector4.ZERO,"settle")
	u.heading=u.model.hull_step
	S.update(u,b.map)
	check(S.load_at(u).z>.8,"pivot")
	u.gun_yaw+=.12
	check(S.load_at(u).w>.4,"sight slewing")
	v.prev=v.pos
	var same:=Gun.hit_chance(b.map,v,w,P,v.pos,90.,1.)
	v.prev=v.pos-Vector2.RIGHT*v.model.step_speed
	var away:=Gun.hit_chance(b.map,v,w,P,v.pos,90.,1.)
	v.prev=v.pos-Vector2.DOWN*v.model.step_speed
	var cross:=Gun.hit_chance(b.map,v,w,P,v.pos,90.,1.)
	check(same>away and away>cross,"visible target movement")
	var foot:=place(b.groups[0],0,P,0.,1.,false)
	var p=foot.people
	for i in 2:
		p.facing[i]=0.
		p.old_face[i]=0.
		p.prev[i]=p.pos[i]
		p.before[i]=p.pos[i]
	p.prev[1].x-=foot.model.step_speed
	check(S.load_at(foot,0)==Vector4.ZERO and S.load_at(foot,1).x>.98,"independent footwork")
	check(S.target_factor(foot,p.pos[1]+Vector2.UP*10,p.pos[1])<1. and S.target_factor(foot,P,p.pos[0])==1.,"individual target")
	var hits:=0
	var aim:=S.retention(w,rough,90.)
	var prob:=Gun.hit_chance(b.map,v,w,P,v.pos,90.,aim)
	for i in 12000:
		var offset=Shots.deviation(b.rng,w,90.,prob,true,aim)
		if Shots.inside(offset): hits+=1
	check(absf(hits/12000.-prob)<.02,"measured impacts agree with probability")
	var a:=RandomNumberGenerator.new()
	var c:=RandomNumberGenerator.new()
	a.seed=8
	c.seed=8
	check(Shots.deviation(a,w,90.,0.,true,aim).length()>Shots.deviation(c,w,90.,0.,false,1.).length(),"dispersion on miss")

func windows():
	var ai=b.tactics.fire_pace
	b.time=200
	b.seq=0
	b.living.clear()
	var g=b.groups[0]
	var u:=place(g,2,P,0.,1.,false)
	var v:=place(b.groups[1],8,P+Vector2.RIGHT*80.,0.,0.,false)
	b.groups[1].retreat=true
	sampler.trigger=-1
	sampler.x.clear()
	sampler.action=Controller.STOP
	sampler.record=[]
	u.cooldown[0]=0.
	u.search_at=300
	u.sight_tick=b.time
	u.sight_slot=0
	u.sight_angle=0.
	u.gun_yaw=0.
	u.sight_id=v.id
	u.steady_at=198
	u.locked=weakref(v)
	u.moving=true
	u.drive_load=Vector3.ONE
	var ammo:float=u.ammo
	for k in 4:
		if k>0:
			b.time+=1
			b.move(u,g)
			u.orient(b.time)
			S.update(u,b.map)
			check(u.pos==P,"STOP is local and bounded")
		sampler.when=b.time
		b.weapons.resolve(b)
		if k<3: check(u.cooldown[0]<=.0001 and u.ammo==ammo and sampler.record.is_empty(),"wait without expending rounds")
	check(u.cooldown[0]>0. and u.ammo<ammo and not sampler.record.is_empty() and sampler.record[0]==3,"release at +3")
	b.time+=1
	b.move(u,g)
	check(u.moving,"release braking")
	b.assign(g,u,0)
	check(u.fire_window==Controller.EMPTY,"reassignment clears brake")
	u=place(g,2,P,0.,1.,true)
	u.moving=true
	u.drive_load=Vector3.ONE
	check(ai.defer_shot(b,u,v,0,-1,v.pos) and u.fire_window.y==Controller.SLOW,"COLUMN no full stop")
	check(not ai.defer_shot(b,u,v,1,-1,v.pos),"independent secondary slot")
	b.time+=1
	b.move(u,g)
	check(u.moving and u.fire_window==Controller.EMPTY,"lost sight cancels wait")
	g.retreat=true
	check(not ai.defer_shot(b,u,v,0,-1,v.pos),"retreat")
	g.retreat=false
	u.avoid_until=b.time+5
	check(not ai.defer_shot(b,u,v,0,-1,v.pos),"emergency")
	u.avoid_until=0
	u.state=1
	check(not ai.defer_shot(b,u,v,0,-1,v.pos),"service")
	var f=place(g,0,P,0.,1.,false)
	f.people.prev[1].y-=1.
	check(ai.defer_shot(b,f,v,0,1,v.pos) and f.people.fire_windows[0]==Controller.EMPTY,"only selected soldier")
	b.assign(g,f,0)
	check(f.people.fire_windows[1]==Controller.EMPTY,"new infantry order")
	g.mode=b.HOLD
	check(not ai.defer_shot(b,f,v,0,1,v.pos),"hold")

func parity(args:PackedStringArray):
	var ai:=Controller.new()
	if args.size()==0:
		var active:bool=not "--no-fire-pace" in OS.get_cmdline_user_args()
		check(ai.enabled==[active,active],"live install")
		return
	check(ai.load_model(args[0]),"valid model")
	if args.size()<2 or ai.layers.is_empty(): return
	var cases:Array=JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var error:=0.
	for row in cases:
		var x:=PackedFloat32Array(row[0])
		var act:=ai.predict(b.tactics,x)
		for j in 2: error=maxf(error,absf(ai.value[j]-row[1][j]))
		check(act==int(row[2]) and (not x[23] or act!=Controller.STOP),"same decision")
	check(error<.0001,"runtime agreement")
	print("PARITY ",cases.size()," max error ",error)
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var swapped:=manifest.duplicate(true)
	swapped.features.reverse()
	var wrong:=manifest.duplicate(true)
	wrong.layers[0].w.pop_back()
	var invalid:=manifest.duplicate(true)
	invalid.layers[1].b[0]=1.e10
	for item in [swapped,wrong,invalid]:
		var bad:=FileAccess.open("user://broken_fire_test.json",FileAccess.WRITE)
		bad.store_string(JSON.stringify(item))
		bad.close()
		check(not ai.load_model("user://broken_fire_test.json") and ai.layers.size()==6,"bad candidate retains last valid model")

func _init():
	create_field()
	var args:=OS.get_cmdline_user_args()
	if "--no-fire-pace" in args: args.clear()
	catalogue(args[2] if args.size()>2 else "")
	movement()
	windows()
	parity(args)
	print("STABILITY ",checks," checks ",failures," failures")
	quit(int(failures>0))
