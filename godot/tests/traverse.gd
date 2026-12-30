extends SceneTree
# The test uses actual 5 Hz orders, visibility, weapon and air resolution.
# No interpolation is needed to prove that the firing gate is authoritative.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const Session=preload("res://sim/session.gd")
const SIZE:=480
const P:=Vector2(240,240)
const EPS:=.0001
var failures:=0
var checks:=0

func check(ok:bool,reason:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<=14: printerr("FAIL ",reason)

func field() -> Battle:
	var grid:=PackedByteArray()
	grid.resize((SIZE/8)**2)
	var heights:=PackedInt32Array()
	heights.resize(grid.size())
	var b:=Battle.new(739,{"extent":SIZE,"grid":grid,"elevation":heights,"points":[[30,30,-1]],
		"entries":[[[1,40],[1,240],[1,440]],[[479,40],[479,240],[479,440]]]})
	b.tactics=null
	b.pilot=[false,false]
	b.air.auto_enabled=false
	for g in b.groups:
		g.feed=false
		g.replenish=false
	return b

func add(b:Battle,team:int,sku:int,p:Vector2) -> Squad:
	var g=b.groups[team]
	g.size+=1
	g.roster.append(sku)
	var u:=b.spawn(g,sku,p)
	u.seen=500
	u.cooldown.fill(0)
	return u

func diff(a:float,c:float) -> float:
	return absf(angle_difference(a,c))

func bounds(u:Squad):
	check(diff(u.turn_from,u.heading)<=u.model.hull_step+EPS,"hull rate "+u.model.name)
	var after:=angle_difference(u.heading,u.gun_yaw)
	var before:=angle_difference(u.turn_from,u.gun_from)
	check(diff(before,after)<=u.model.ring_step+EPS,"relative traverse "+u.model.name)
	check(absf(after)<=u.model.yaw_arc+EPS,"arc "+u.model.name)

func drive():
	var b:=field()
	var u:=add(b,0,2,P)
	var g:=b.groups[0]
	var path:=PackedVector2Array([P-Vector2(25,0),P-Vector2(25,35)])
	b.issue(g,b.COLUMN,path)
	var end:=u.goals[-1]
	var started:=-1
	for t in 156:
		b.step()
		bounds(u)
		if t<10: check(u.pos==P and not u.moving,"pivot before reversing route")
		if u.moving:
			if started<0: started=t+1
			if u.prev.distance_to(u.pos)>.25:
				check(diff(u.heading,(u.pos-u.prev).angle())<.31,"no side slip on hard turn")
		if u.leg==u.goals.size(): break
	check(started>=22 and started<=26,"180 degree pivot")
	check(u.pos.distance_to(end)<.001,"column arrives at the chosen point")
	print("DRIVE reverse turn first motion ",started," arrival ",b.time)
	var a:=field()
	var evader:=add(a,0,2,P)
	evader.avoid_until=7
	evader.avoid=P-Vector2(14,0)
	a.step()
	check(evader.pos.x<P.x and diff(evader.heading,0.)<EPS,"short reverse retains front armour")
	var crew:=add(a,0,2,P+Vector2(30,0))
	crew.people.alive=1
	crew.goals=PackedVector2Array([crew.pos+Vector2(0,45)])
	a.step()
	check(crew.heading>0 and crew.heading<crew.model.hull_step,"crew losses slow steering")

func crossfire():
	var b:=field()
	var u:=add(b,0,2,P)
	var v:=add(b,1,5,P+Vector2(0,130))
	var first:=-1
	var loaded:=u.ammo
	var next_round:=u.round_index[0]
	for t in 30:
		b.step()
		bounds(u)
		check(diff(u.heading,0.)<EPS,"hull stays put during flank acquisition")
		if b.weapons.shots.size()>0:
			first=b.time
			var packet:Vector4=b.weapons.shots[0][9]
			check(diff(u.gun_yaw,PI*.5)<=u.model.weapons[0].cone,"fire only on bearing")
			check(diff(packet.w,u.gun_yaw)<EPS and diff(packet.z,u.heading)<EPS,"muzzle follows the bore, not spread")
			check(u.ammo<loaded and u.last_shot==b.time and u.cooldown[0]>0,"commit round once")
			break
		check(u.ammo==loaded and u.round_index[0]==next_round and u.last_shot<0 and u.cooldown[0]<=0,"no early commitment")
	check(first in [17,18],"T-72 90-degree response")
	print("TRAVERSE broadside T-72B ",first," ticks, ",first*b.DT," seconds")
	var start:=u.gun_yaw
	v.pos=P+Vector2(-46,120)
	v.avoid_until=-1
	b.step()
	check(u.cooldown[0]>0 and diff(u.gun_yaw,start)>.04,"tracks during reload")
	# A shared sight report cannot authorise direct fire through a hill.
	b.map.blockers.clear()
	for j in range(176,259,5): b.map.tiles[b.map.index(Vector2(j,304))]=4
	u.cooldown.fill(0.)
	var known:=u.sight_angle
	var expiry:=u.sight_tick
	v.pos=P+Vector2(-110,125)
	b.step()
	check(u.sight_tick==expiry and u.sight_angle==known and b.weapons.shots.is_empty(),"occluded track revoked")
	v.seen=-1
	for i in 35: b.step()
	check(u.locked==null and diff(u.gun_yaw,u.heading)<EPS,"return to bow without following hidden motion")

func moving():
	var b:=field()
	var u:=add(b,0,11,Vector2(150,185))
	var v:=add(b,1,2,Vector2(176,325))
	v.cooldown.fill(999.)
	u.goals=PackedVector2Array([Vector2(327,185)])
	var fired:=false
	for i in 38:
		b.step()
		bounds(u)
		for shot in b.weapons.shots:
			if shot[3]!=0 or shot[2]!="cannon": continue
			check(u.moving and u.pos.x>u.prev.x and diff(u.heading,0.)<EPS,"mobile gun preserves drive axis")
			check(diff(u.gun_yaw,(v.pos-u.pos).angle())<=u.model.weapons[0].cone,"live moving bearing")
			fired=true
	check(fired,"fires on the move")
	var old:=u.gun_yaw
	u.goals=PackedVector2Array([u.pos-Vector2(50,0)])
	u.route.clear()
	u.leg=0
	u.waypoint=0
	for i in 10:
		b.step()
		bounds(u)
	check(diff(old,u.gun_yaw)>EPS,"counter-rotation bounded relative to turning hull")

func behind():
	var b:=field()
	var u:=add(b,0,2,P)
	u.gun_yaw=deg_to_rad(178.)
	var v:=add(b,1,5,P+Vector2.from_angle(deg_to_rad(-177.))*130.)
	b.step()
	check(diff(u.gun_yaw,(v.pos-P).angle())<.001 and diff(u.gun_yaw,u.gun_from)<.1,"short path across +/-pi")
	var i:=field()
	var tank:=add(i,0,2,P)
	var heavy:=add(i,1,2,P+Vector2(0,72))
	heavy.cooldown.fill(999.)
	add(i,1,5,P+Vector2(62,0))
	tank.gun_yaw=PI*.5
	for tick in 4:
		i.step()
		bounds(tank)
		for s in i.weapons.shots:
			if s[3]==0: check(diff(s[9].w,tank.gun_yaw)<EPS and diff((s[1]-s[0]).angle(),s[9].w)<.25,"no sideways coax")
	check(tank.last_shot>=0 or tank.sight_tick==i.time,"two targets, one sight")

func indirect():
	for id in [4,14,15]:
		var b:=field()
		var gun:=add(b,0,id,Vector2(200.,102.))
		var w:Dictionary=gun.model.weapons[0]
		b.zone=Vector3(200.,gun.pos.y+w.min+50.,17.)
		var point:=Vector2.INF
		var first:=-1
		for t in 75:
			b.step()
			bounds(gun)
			if point==Vector2.INF: point=gun.mission
			if b.weapons.shells.size():
				first=b.time
				check(diff(gun.gun_yaw,(point-gun.pos).angle())<=w.cone,"shell laid on zone coordinate")
				check(diff(gun.gun_yaw,b.weapons.shots[0][9].w)<EPS,"shell source azimuth")
				check(b.weapons.shells[0][1]!=point,"retain ballistic dispersion")
				break
			check(gun.mission==point and gun.ammo==100. and gun.last_shot<0,"one stable zone point until fire")
		check(first>5 and first<75,"artillery can complete traverse "+str(id))
		check((id==15)==(diff(gun.heading,0.)>.1),"limited mount pivots chassis")
		print("BATTERY ",id," tick ",first," hull ",rad_to_deg(gun.heading)," gun ",rad_to_deg(gun.gun_yaw))
	var b:=field()
	# Both replacement zones must clear the 600 m safety envelope.
	var u:=add(b,0,4,Vector2(480,180))
	b.zone=Vector3(180,390,8)
	b.step()
	var old:=u.mission
	b.zone=Vector3(178,13,6)
	b.step()
	check(old.is_finite() and u.mission.distance_to(Vector2(178,13))<=6. and u.mission!=old,"new zone cancels old bearing")
	b.zone=Vector3.ZERO
	for i in 40: b.step()
	check(b.weapons.shells.is_empty() and u.last_shot<0,"cancelled coordinates never launch")

func battery():
	var b:=field()
	b.zone=Vector3(200,102.+Battle.Pace.units(Battle.Ballistics.MIN_METRES[4])+50.,2)
	var guns:Array[Squad]=[]
	for i in 3: guns.append(add(b,0,4,Vector2(197.+3.*i,102.)))
	b.step()
	var points:=PackedVector2Array()
	for gun in guns: points.append(gun.mission)
	var releases:=PackedInt32Array()
	for t in 48:
		b.step()
		for i in guns.size():
			var gun:=guns[i]
			bounds(gun)
			if gun.last_shot==b.time:
				releases.append(b.time)
				check(diff(gun.gun_yaw,(points[i]-gun.pos).angle())<=gun.model.weapons[0].cone,"lay on first assigned point")
			elif gun.last_shot<0:
				check(gun.mission==points[i] and gun.sight_tick==b.time,"stagger does not interrupt laying")
		if releases.size()>=3: break
	check(releases.size()==3 and releases[1]-releases[0]==3 and releases[2]-releases[1]==3,"one gun per group interval "+str(releases))

func air_priority():
	var b:=field()
	var gun:=add(b,0,19,P)
	var sky:=add(b,1,18,P+Vector2(0,120))
	sky.cooldown.fill(999.)
	add(b,1,5,P+Vector2(57,0))
	for t in 9:
		var had_contact:=sky.hp>0.
		b.step()
		bounds(gun)
		# A single confirmed burst can now destroy the helicopter. The gun
		# must release the mount for ground defence on the following step.
		if had_contact:
			check(gun.sight_id==sky.id and gun.cooldown[1]<=0,"air contact owns shared AA ring")
		else:
			check(gun.air_lock==0. and (gun.sight_id!=sky.id or gun.sight_tick<b.time),"downed aircraft releases the shared mount")
		if t<4: check(gun.last_shot<0 and gun.ammo==100.,"tracking without firing or recoil")
	check(b.air.stats[0].gun>0,"AA burst after tracking")
	var c:=field()
	var heli:=add(c,0,18,P)
	add(c,1,5,P-Vector2(113,0))
	for i in 30:
		c.step()
		bounds(heli)
		if heli.last_shot==c.time: break
	check(heli.last_shot>=16 and diff(heli.heading,PI)<.12,"helicopter points nose before firing")

func mobile_launcher():
	var b:=field()
	var launcher:=add(b,0,20,Vector2(110,150))
	# Stay outside the launcher's minimum slant range throughout the drive.
	var sky:=add(b,1,18,Vector2(132,150+launcher.model.aa.min+40.))
	sky.cooldown.fill(999.)
	var reserve:=launcher.at_rounds
	var tracking:=0
	var rest:=0
	launcher.goals=PackedVector2Array([Vector2(142,150)])
	for t in 90:
		b.step()
		bounds(launcher)
		var status:=Session.FrameProjection.sight_state(launcher,b.time)
		if launcher.moving or launcher.slewing:
			if launcher.sight_tick==b.time: check(status.z==-1,"readout requires a stop")
			rest=0
			if launcher.sight_tick==b.time and diff(launcher.gun_yaw,launcher.heading)>.1: tracking+=1
			check(launcher.air_lock==0. and launcher.at_rounds==reserve and launcher.last_shot<0,"launch platform must stop before lock")
		else:
			rest+=1
			if launcher.last_shot<0 and launcher.sight_tick==b.time: check(status.z>0,"track and acquire are distinct")
		if launcher.last_shot==b.time: break
	check(tracking>5,"launcher slews to air contacts on the move")
	check(launcher.at_rounds==reserve-1 and launcher.last_shot==b.time,"stationary launcher commits one round")
	check(launcher.model.aa.acquire<=rest*b.DT+EPS and diff(launcher.sight_angle,launcher.gun_yaw)<=launcher.model.weapons[0].cone,"acquire and align before launch")

func infantry():
	var b:=field()
	var u:=add(b,0,0,P)
	u.people.reload_at.fill(0)
	add(b,1,5,P-Vector2(21,0))
	for i in 12:
		b.step()
		for j in u.people.health.size():
			check(diff(u.people.old_face[j],u.people.facing[j])<=u.model.hull_step+EPS,"one soldier turn per tick")
		if i<4: check(b.weapons.shots.is_empty(),"no backwards rifle fire")
	check(b.weapons.fired>0,"infantry finishes turn")

func catalogue():
	var b:=field()
	for m in b.data.units:
		var u:=b.spawn(b.groups[0],m.sku,P)
		check(m.hull_step>0. and m.hull_step<.5,"positive and bounded heading")
		if u.people.foot: continue
		if m.weapons.size()>0 and not u.aerial: check(m.ring_step>0.,"gun rate")
		for k in 42:
			var angle:=3. if k<15 else -1.7
			u.steer(angle,b.DT)
			u.orient(k)
			if m.weapons.size():
				u.aim_mount(k,-angle)
				# A second slot cannot spend another turn's allowance.
				u.aim_mount(k,.7)
			bounds(u)
	check(b.data.units[10].ring_step<b.data.units[2].ring_step and b.data.units[1].ring_step>b.data.units[2].ring_step,"different rings")
	check(b.data.units[23].ring_step<b.data.units[2].ring_step and b.data.units[44].ring_step>b.data.units[2].ring_step,"era pacing")
	print("CATALOGUE ",b.data.units.size()," entries including three eras")

# Optional live checks include autonomous changes of orders, casualties,
# logistics, ground and aircraft contacts. Keep them out of short unit runs.
func live_battle(crossing:bool):
	var drill=preload("res://tests/fixtures/battlefield.gd")
	var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(drill.folder()+"/map.json")) if crossing else {}
	var b:=Battle.new(74219,config)
	if crossing: drill.setup(b)
	b.pilot=[true,true]
	var vehicles:=0
	var members:=0
	var rounds:=0
	var mobile:=0
	var locks:=0
	var dropped:=0
	var peak:=0
	for i in 900:
		b.step()
		peak=maxi(peak,b.living.size())
		for u:Squad in b.living:
			if u.people.foot:
				for j in u.people.health.size():
					if u.people.health[j]<=0: continue
					members+=1
					check(diff(u.people.old_face[j],u.people.facing[j])<=u.model.hull_step+EPS,"soldier exceeded turn rate")
				continue
			vehicles+=1
			bounds(u)
			if u.sight_tick==b.time: locks+=1
			elif u.sight_tick==b.time-1: dropped+=1
			if u.last_shot==b.time:
				rounds+=1
				if u.moving: mobile+=1
				check(u.sight_tick==b.time and u.sight_slot>=0 and u.steady_at>=0 and u.steady_at<=b.time,"actual shot requires a settled sight "+u.model.name)
				if u.sight_slot>=0: check(diff(u.gun_yaw,u.sight_angle)<=u.model.weapons[u.sight_slot].cone+EPS,"live sight bearing "+u.model.name)
		if b.winner>=0: break
	print("LIVE ",("crossing" if crossing else "plain")," steps ",b.time," peak ",peak," vehicle steps ",vehicles," soldier steps ",members," tracking ",locks," released ",dropped," primary shots ",rounds," moving ",mobile)
	check(vehicles>1000 and members>1000 and locks>0 and dropped>0 and rounds>0,"exercise live vehicle combat")

func _init():
	drive()
	crossfire()
	moving()
	behind()
	indirect()
	battery()
	air_priority()
	mobile_launcher()
	infantry()
	catalogue()
	if "--live" in OS.get_cmdline_user_args():
		live_battle(false)
		live_battle(true)
	print("TRAVERSE checks ",checks," failures ",failures)
	quit(1 if failures else 0)
