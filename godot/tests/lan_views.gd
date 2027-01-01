extends SceneTree
const Session=preload("res://sim/session.gd")
const Arenas=preload("res://tests/arenas.gd")
const Commands=Session.Commands
const BattleGroup=Session.Battle.Group
const Link=Session.Link
var failures:=0
var checks:=0

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func _init():
	check(Link.local("192.168.23.4") and Link.local("172.16.0.1") and Link.local("10.0.0.1"),"private networks")
	check(not Link.local("8.8.8.8") and not Link.local("example.com") and not Link.local("172.32.1.1"),"no public targets")
	for cmd in [["opening",9999],["weather","auto"],["pilot",true],["hour",5.],["rate",5.],["duration",0],["order",[1],1,PackedVector2Array([Vector2.INF])]]:
		check(not Commands.allowed(cmd,384),"blocked "+cmd[0])
	var s:=Session.new(Arenas.arena(41,0))
	var b:=s._battle
	b.configure_versus(false)
	b.time=4
	b.money=[5000.,4500.]
	b.front.zones[0]=1
	b.owner[0]=1
	b.point_masks[0]=1
	b.occupation[0]=3
	b.presence[0]=2
	for side in 2:
		var g:=b.groups[side]
		g.roster.append(2)
		g.size=1
		var u:=b.spawn(g,2,Vector2(150+side*40,180))
		u.seen=-1
		u.cooldown.fill(0.)
	Commands.apply(b,["gate",0,0],1)
	Commands.apply(b,["air_buy",0],1)
	Commands.apply(b,["zone",Vector3(180,200,40)],1)
	check(b.groups[0].entry.y!=b.data.entries[0][0][1],"wrong gate denied")
	check(b.fire_zone(0)==Vector3.ZERO and b.fire_zone(1).z==40,"independent artillery")
	var first:=s._snapshot(false)
	var red:=decode(first)
	check(first.groups.size()==1 and first.groups[0].id==0,"host fog")
	check(red.groups.size()==1 and red.groups[0].id==1 and red.groups[0].team==0,"guest fog")
	check(first.air.crews.is_empty() and red.air.crews.size()==1,"private aircraft")
	check(red.money==b.money[1] and first.money==5000.,"private money")
	check(red.zones[0]==2 and b.front.zones[0]==1 and red.owner[0]==0 and red.point_masks[0]==2,"ownership")
	var parallel:=b.parallel
	b.parallel=false
	var serial:=s._snapshot(false,true)
	b.parallel=true
	var threaded:=s._snapshot(false,true)
	b.parallel=parallel
	check(threaded==serial,"threaded guest compression and local mask")
	check(decode(threaded).vision_pixels==s._remote_vision.snapshot(red,b.map),"guest mask")
	b.front.zones[0]=2
	check(decode(s._snapshot(false)).zones[0]==1 and decode(threaded).zones[0]==2,"zone cache invalidation and isolation")
	b.front.zones[0]=1
	check(red.presence[0]==1 and red.occupation[0]==-3 and first.occupation[0]==3,"capture")
	check(first.presence[0]==0 and b.presence[0]==2,"uncontested enemy garrison is private")
	b.readiness(1).level=1
	var early:=s._snapshot(false)
	var private_view:=decode(early)
	check(private_view.defcon.nukes[0].ready and not early.defcon.nukes[1].ready,"enemy readiness not broadcast")
	b.readiness(1).level=5
	check(red.defcon.nukes[0].team==0 and red.defcon.nukes[1].team==1,"support")
	var target:=b.groups[0].units[0]
	target.seen=b.time
	red=decode(s._snapshot(false))
	check(red.groups.size()==2 and red.groups[0].team==1 and not red.groups[0].has("entry"),"guest contact")
	check(red.groups[1].strength==PackedByteArray([BattleGroup.Strength.FIELD]),"own roster available over wire")
	check(not red.groups[0].has("strength") and not red.groups[0].has("incoming"),"no enemy slot disclosure")
	var at:Vector2=red.groups[0].center
	target.pos+=Vector2(30,5)
	b.time+=1
	red=decode(s._snapshot(false))
	check(red.groups[0].center==at and red.lingering.has(target.id),"frozen pose")
	b.time+=7
	check(decode(s._snapshot(false)).groups.size()==1,"report expired")
	for i in 40:
		b.step()
		var blue:=s._snapshot(true)
		red=decode(blue)
		if not blue.shots.is_empty() and not red.shots.is_empty():
			check(blue.shots[0][3]!=red.shots[0][3],"relative fire")
			break
	check(not red.shots.is_empty(),"live fire")
	b.scores[1]=b.victory_target
	b.time=100
	b.capture()
	first=s._snapshot(true)
	red=decode(first)
	check(first.winner==1 and red.winner==0 and red.scores[0]==first.scores[1],"victory")
	parked_views()
	print("LAN VIEWS checks ",checks," failures ",failures)
	quit(int(failures>0))

func parked_views():
	var s:=Session.new(Arenas.arena(42,0))
	var b:=s._battle
	b.configure_versus(false)
	b.time=4
	for g in b.groups:
		g.roster.append(2)
		g.size=1
		b.spawn(g,2,Vector2(150+g.team*80,180)).seen=b.time
	var initial:=s._snapshot(false,true)
	var baseline:=[initial,decode(initial)]
	var trucks:=[]
	for g in b.groups:
		for i in 1+g.team:
			g.roster.append(5)
			g.size+=1
			var u:=b.spawn(g,5,Vector2(3+g.team*378,40+i*25))
			u.seen=b.time
			trucks.append(u)
	# Record contacts immediately before parking, without advancing time.
	# Neither a stale pose nor an active target may survive the removal.
	s._snapshot(false)
	for u in trucks: b.park_truck(b.groups[u.group],u)
	var host:=s._snapshot(false,true)
	var views:=[host,decode(host)]
	for side in 2:
		var frame:Dictionary=views[side]
		var own:Dictionary=frame.groups[side]
		check(own.parked==1+side and own.deployed[5]==own.parked and own.losses==0,"private truck roster")
		check(own.people==own.seats and own.carried[5]==own.parked*b.data.units[5].seats,"parked crew accounted once")
		check(own.count==1 and own.service_marks.is_empty() and own.freight==Vector3i.ZERO,"no active truck markers")
		check(frame.groups[1-side]==baseline[side].groups[1-side],"enemy projection unchanged")
		check(frame.squads==baseline[side].squads and frame.vision_pixels==baseline[side].vision_pixels,"no truck rows or vision")
		check(Session.FrameProjection.contacts(b,side).size()==1 and frame.lingering.is_empty(),"no truck targets or echoes")
	b.recall_truck(b.groups[0],trucks[0],trucks[0].pos)
	host=s._snapshot(false)
	check(host.groups[0].parked==0 and host.groups[0].deployed[5]==1 and host.squads.count(trucks[0].id)==1,"recall retains one slot")
	check(not decode(host).squads.has(trucks[0].id),"recall requires a new sighting")

func decode(frame:Dictionary) -> Dictionary:
	var packet:PackedByteArray=frame.remote_packet
	return bytes_to_var(packet.slice(8).decompress(packet.decode_u32(4),FileAccess.COMPRESSION_ZSTD))[1]
