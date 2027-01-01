extends RefCounted
const Link=preload("res://sim/lan_link.gd")
const Commands=preload("res://sim/player_commands.gd")
const Maps=preload("res://sim/map_catalog.gd")
# Hold just the connection across the normal scene reload, never the old UI.
static var transfer
static var address:=""
var link:Link
var allies:=false
var active:=false
var guest:=false
var opened:=false
var from_menu:=false
var loading:=false
var ready_local:=false
var ready_peer:=false
var started:=false
var status:=""
var ips:=PackedStringArray()
var remote:=[]
var snapshot:={}
var synced:=false
var handshake:=false
var signature:=0
var peer_slots:Array=[]

func open(c):
	c.router.cancel(c)
	c.conditions.expanded=false
	c.popup=""
	opened=true
	scan_ips()
	c.queue_redraw()

func scan_ips():
	ips.clear()
	for ip in IP.get_local_addresses():
		if not Link.local(ip) or ip.begins_with("127."): continue
		if ip.begins_with("169.254."): ips.append(ip)
		else: ips.insert(0,ip)

func connect_room(c,hosting:bool,port:=Link.PORT):
	if link or active: return
	if hosting and Maps.at(c.map_folder).is_empty():
		status="请先选择预设战场，自定义地图暂不支持联机"
		return
	if hosting and c.frame.opening==0 and c.frame.income==0:
		status="请先设置初始资金或收入"
		return
	begin(hosting,port)
	c.queue_redraw()

func begin(hosting:bool,port:=Link.PORT):
	guest=not hosting
	handshake=false
	peer_slots=[]
	link=Link.new()
	if hosting:
		link.listen(port)
		status="房间已开放，等待对手加入"
	else:
		link.join(address,port)
		status="正在连接  "+address

func cancel(c):
	if active and not link.error.is_empty(): return
	if link and not active:
		link.fail("")
		link=null
		status=""
	elif from_menu and not active:
		loading=true
		c.get_tree().call_deferred("change_scene_to_file","res://view/briefing/menu.tscn")
	else:
		opened=false
	c.queue_redraw()

func _reload(c,folder:String):
	loading=true
	active=true
	transfer=self
	c.map_folder=folder
	c.get_tree().call_deferred("reload_current_scene")

func enter(c):
	loading=false
	opened=false
	status=""
	c.speed=1
	c.live=true
	c.paused=true
	c.selected=[1 if guest else 0]
	c.frame=c.session.configure_lan(guest,allies)
	signature=hash([c.extent,c.session.terrain.tiles,c.session.data.units,c.frame.points])
	if guest:
		link.send(["loaded",signature])
	else:
		publish(c.frame)
	c.notify("局域网对战   编制部队后点击准备")

func publish(frame:Dictionary):
	link.enqueue(frame.remote_packet)
	frame.erase("remote_packet")

# Both the room terminal and the battlefield lobby use the same handshake.
# Only a recognized preset can end the lobby and start the simulation.
func negotiate(msg:Array,local_id:String,slots:Array)->String:
	if not handshake and msg==[Link.VERSION]:
		handshake=true
		if guest:link.send(["deck",slots])
		return ""
	if not guest and handshake and msg.size()==2 and msg[0]=="deck":
		if not Commands.Battle.Loadout.valid(msg[1]) and not (slots.is_empty() and msg[1] is Array and msg[1].is_empty()):
			link.fail("出战编制无效")
			return ""
		peer_slots=msg[1].duplicate()
		link.send(["map",local_id,allies])
		return local_id
	if guest and handshake and msg.size()==3 and msg[0]=="map" and msg[2] is bool:
		for preset in Maps.presets:
			if preset.id==msg[1]:
				allies=msg[2]
				return preset.id
	link.fail("版本或地图不匹配")
	return ""

func _lobby(c,msg:Array):
	var id:=negotiate(msg,Maps.at(c.map_folder).get("id",""),c.match_slots)
	if id.is_empty():return
	if not guest:
		var f:Dictionary=c.frame
		c.match_options={"opening":f.opening,"rate":f.income,"duration":f.time_limit/300,"weather":f.start_weather,"hour":f.start_hour}
	_reload(c,Maps.folder(id))

func _receive(c,msg:Array):
	if msg.size()!=2:
		link.fail("联机协议不兼容")
		return
	match msg[0]:
		"loaded":
			if not guest and msg[1]==signature:
				synced=true
				link.send(["sync",true])
				return
			link.fail("战场或单位数据不一致")
		"sync":
			if guest and msg[1]==true:
				synced=true
				c.queue_redraw()
		"frame":
			if guest and msg[1] is Dictionary and msg[1].get("points")==c.frame.points:
				snapshot=msg[1]
				return
			link.fail("战场数据不一致")
		"orders":
			if guest or not synced or not msg[1] is Array or msg[1].size()+remote.size()>256:
				link.fail("指令数据异常")
				return
			for cmd in msg[1]:
				if Commands.allowed(cmd,c.extent): remote.append(cmd)
		"ready":
			if synced and msg[1]==true:
				ready_peer=true
				c.queue_redraw()
		_: link.fail("未知联机消息")

func toggle_ready(c):
	if not synced or started or ready_local: return
	_flush_orders(c)
	ready_local=true
	link.send(["ready",true])
	c.queue_redraw()

func _flush_orders(c):
	if c.pending.is_empty(): return
	var valid:=[]
	for cmd in c.pending:
		if Commands.allowed(cmd,c.extent): valid.append(cmd)
	c.pending=valid
	if guest:
		if synced and not valid.is_empty(): link.send(["orders",valid])
		c.pending=[]

# Return true when the local simulation and ordinary input must stay frozen.
func update(c) -> bool:
	if loading: return true
	if not link: return opened
	link.poll()
	while not link.received.is_empty():
		var msg:Array=link.received.pop_front()
		if active: _receive(c,msg)
		else: _lobby(c,msg)
		if loading: return true
	if not link.error.is_empty():
		if status!=link.error:
			status=link.error
			if active:
				c.paused=true
				open(c)
			else:
				link=null
			c.queue_redraw()
		return true
	if not active: return true
	_flush_orders(c)
	if not started and ready_local and ready_peer:
		started=true
		c.paused=false
		c.notify("双方已准备，开始作战")
	return false

func leave(c):
	loading=true
	link.fail("")
	if from_menu:c.get_tree().call_deferred("change_scene_to_file","res://view/briefing/menu.tscn")
	else:c.get_tree().call_deferred("reload_current_scene")

func input(c,event:InputEvent) -> bool:
	if loading: return true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F2 and not c.generating:
		if opened: cancel(c)
		else: open(c)
		return true
	if not opened: return active and (not synced or not link.error.is_empty())
	if event is InputEventKey and event.pressed:
		if event.keycode==KEY_ESCAPE: cancel(c)
		elif not link:
			if event.keycode==KEY_BACKSPACE: address=address.left(maxi(0,address.length()-1))
			elif event.keycode==KEY_ENTER: connect_room(c,false)
			elif event.ctrl_pressed and event.keycode==KEY_V: address=DisplayServer.clipboard_get().strip_edges().left(15)
			elif event.unicode in range(48,58) or event.unicode==46:
				address=(address+String.chr(event.unicode)).left(15)
			status="" if not link else status
	if event is InputEventMouse:
		c.cursor=event.position
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			for button in c.buttons:
				if not button[0].has_point(c.cursor): continue
				match button[1]:
					"lan_ai": allies=not allies
					"lan_host": connect_room(c,true)
					"lan_join": connect_room(c,false)
					"lan_clear": address=""
					"lan_copy":
						DisplayServer.clipboard_set(ips[button[2]])
						status="已复制本机地址   "+ips[button[2]]
					"lan_ips":
						ips.append(ips[0])
						ips.remove_at(0)
					"lan_leave": leave(c)
					"lan_cancel": cancel(c)
				break
	c.queue_redraw()
	return true

func draw(c):
	if not opened: return
	c.buttons.clear()
	c.pixel_block(Rect2(Vector2.ZERO,c.Hud.WINDOW),Color(c.INK,.76))
	c.skin.housing(c,Rect2(360,222,720,452))
	c.box(Rect2(366,228,708,440),Color("061b18"),c.GREEN)
	c.label(400,276,"局域网对战    /    "+("2 v 2" if allies else "1 v 1"),c.GREEN,23)
	c.label(879,274,"TCP   %d"%Link.PORT,c.DIM,16)
	var title:String=Maps.at(c.map_folder).get("title","自定义地图")
	c.label(400,320,"战场    "+title+"      /      房主模拟    ·    固定 1×",c.LIGHT,17)
	if active:
		c.label(400,385,("加入方" if guest else "房主")+"     对手  "+("已准备" if ready_peer else "未准备"),c.GREEN,19)
		if allies: c.label(400,412,"双方各一名 AI 队友，独立编制、资金和战备",c.GREEN,15)
		c.label(400,436,"离开将结束双方对局，返回单人战场。",c.GOLD,16)
		c.btn(400,581,180,42,"离开对局","lan_leave")
	else:
		c.label(400,365,"本机地址",c.GREEN,16)
		if ips.is_empty(): c.label(506,365,"未找到局域网地址",c.DIM,15)
		for i in mini(3,ips.size()):
			c.btn(505+177*i,343,169,30,ips[i],"lan_copy",i)
		if ips.size()>3: c.btn(400,371,88,21,"下一页","lan_ips")
		c.label(505,394,"点击地址复制。仅与可信设备联机，连接后按房主设置重新开局。",c.DIM,14)
		if not link:
			c.btn(400,433,166,44,"创建房间","lan_host")
			c.label(605,427,"输入房主 IPv4 地址",c.DIM,14)
			c.box(Rect2(603,433,244,44),c.PANEL,c.CYAN)
			c.label(617,462,address+"_",c.CYAN,19)
			c.btn(849,433,50,44,"清空","lan_clear")
			c.btn(909,433,126,44,"加入房间","lan_join")
			c.btn(400,579,180,44,"AI 队友   "+("开启" if allies else "关闭"),"lan_ai",0,allies)
			c.label(598,605,"房主设置，每方一名，独立资金与战备",c.LIGHT,14)
		c.label(400,510,"双方可在开战前编制部队、预设命令，均准备后自动开战。",c.LIGHT,15)
	c.label(400,553,status,c.GOLD,17)
	if active and not link.error.is_empty(): return
	c.btn(865,581,170,42,"取消连接" if link and not active else "返回","lan_cancel")
