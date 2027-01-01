extends SceneTree
## Same two room codecs and worker as a LAN game, on an ephemeral loopback
## port. No discovery, external listener, renderer or second game process.
const Room=preload("res://view/lan_room.gd")
const Session=preload("res://sim/session.gd")
const Arenas=preload("res://tests/arenas.gd")
var host=Room.new()
var guest=Room.new()
var game=Session.new(Arenas.arena(41,0))
var client:={"extent":384,"frame":{},"pending":[]}
var authority:Dictionary
var checks:=0
var faults:=0

func check(ok:bool,note:String):
	checks+=1
	if not ok:
		faults+=1
		printerr("FAIL ",note)

func receive(room:Room,key:String) -> Array:
	var deadline:=Time.get_ticks_msec()+4000
	while Time.get_ticks_msec()<deadline:
		host.link.poll()
		guest.link.poll()
		if not room.link.error.is_empty(): break
		if not room.link.received.is_empty():
			var message:Array=room.link.received.pop_front()
			check(message[0]==key,"expected "+key)
			return message
		OS.delay_msec(1)
	check(false,"timeout waiting for "+key+" "+host.link.error+guest.link.error)
	return []

func send_orders(commands:Array):
	client.pending=commands
	guest._flush_orders(client)
	var msg=receive(host,"orders")
	if faults: return
	host._receive(client,msg)
	check(host.remote==commands,"order round trip")

func advance(n:int):
	for i in n:
		game.request([],true,host.remote)
		host.remote=[]
		var deadline:=Time.get_ticks_msec()+4000
		while game.busy and Time.get_ticks_msec()<deadline:
			authority=game.poll()
			if authority.is_empty(): OS.delay_msec(1)
		if authority.is_empty():
			check(false,"worker did not return")
			return
	host.publish(authority)
	var msg=receive(guest,"frame")
	if faults: return
	guest._receive(client,msg)
	client.frame=guest.snapshot
	check(client.frame.tick==authority.tick,"same clock")
	check(authority.groups.size()==1 and authority.groups[0].id==0 and authority.ledger.disbanded==0 and authority.ledger.returned==0,"host unaffected")

func run():
	host.link=Room.Link.new()
	guest.link=Room.Link.new()
	guest.guest=true
	host.link.host=true
	check(host.link.listener.listen(0,"127.0.0.1")==OK,"loopback")
	if faults: return
	guest.link.join("127.0.0.1",host.link.listener.get_local_port())
	host.negotiate(receive(host,Room.Link.VERSION),"plains",[])
	guest.negotiate(receive(guest,Room.Link.VERSION),"plains",[])
	check(host.negotiate(receive(host,"deck"),"plains",[])=="plains","accept deck")
	check(guest.negotiate(receive(guest,"map"),"plains",[])=="plains","accept host map")
	if faults: return
	var b=game._battle
	b.income=0.
	var g=b.groups[1]
	check(b.buy(g,[2,1]),"guest purchase")
	for i in 2:
		var u=b.spawn(g,g.arrivals[0].sku,Vector2(212,147+12*i),g.arrivals[0])
		u.joined=true
		u.in_body=true
	b.Reinforcements.track_body(g,b.time)
	var cash=b.money[1]
	var estimate=b.demobilization.estimate(g)
	authority=game.configure_lan(false)
	client.frame=authority
	host.synced=true
	guest.synced=true
	send_orders([["disband",0],["disband",1]])
	advance(1)
	if faults: return
	check(client.frame.money==cash and client.frame.groups[0].disbanding and client.frame.groups[0].estimate==estimate,"receiver sees pending exit, no credit")
	send_orders([["keep_group",1]])
	advance(1)
	if faults: return
	check(not client.frame.groups[0].disbanding and client.frame.money==cash,"cancel in transit")
	send_orders([["disband",1],["disband",1]])
	advance(360)
	if faults: return
	check(client.frame.groups.is_empty() and client.frame.ledger.disbanded==1 and client.frame.ledger.returned==estimate and client.frame.money==cash+estimate,"physical return paid once")
	send_orders([["new",1],["disband",1],["keep_group",1]])
	advance(1)
	if faults: return
	check(client.frame.groups.size()==1 and client.frame.groups[0].id==2 and client.frame.money==cash+estimate,"late packet cannot remove a new group")

func _init():
	run()
	game.finish()
	host.link.fail("")
	guest.link.fail("")
	print("DEMOBILIZATION LAN checks ",checks," failures ",faults)
	quit(int(faults!=0))
