extends RefCounted
## One ordered, non-blocking TCP stream. No discovery, DNS or external services.
const PORT:=47621
const MAX_FRAME:=32*1024*1024
const MAX_INPUT:=64*1024
const VERSION:="SMOG-LAN-5"
var listener:=TCPServer.new()
var socket:StreamPeerTCP
var host:=false
var error:=""
var received:=[]
var _in:=PackedByteArray()
var _out:Array[PackedByteArray]=[]
var _offset:=0
var _last_rx:=0
var _last_tx:=0
var _connected:=false

static func local(ip:String) -> bool:
	if not ip.is_valid_ip_address() or ":" in ip: return false
	var a:=ip.split(".")
	return a.size()==4 and (a[0] in ["10","127"] or (a[0]=="192" and a[1]=="168") or (a[0]=="172" and int(a[1]) in range(16,32)) or (a[0]=="169" and a[1]=="254"))

func listen(port:=PORT):
	host=true
	if listener.listen(port,"0.0.0.0")!=OK: fail("端口已被占用，无法开房")

func join(ip:String,port:=PORT):
	if not local(ip):
		fail("请输入局域网 IPv4 地址")
		return
	socket=StreamPeerTCP.new()
	_last_rx=Time.get_ticks_msec()
	if socket.connect_to_host(ip,port)!=OK: fail("无法连接房主")

func fail(reason:String):
	error=reason
	if listener.is_listening(): listener.stop()
	if socket: socket.disconnect_from_host()
	socket=null
	_out.clear()
	received.clear()

static func encode(payload:Array,compress:bool) -> PackedByteArray:
	var raw:=var_to_bytes(payload)
	var body:=raw.compress(FileAccess.COMPRESSION_ZSTD) if compress else raw
	var packet:=PackedByteArray()
	packet.resize(8)
	packet.encode_u32(0,body.size())
	packet.encode_u32(4,raw.size() if compress else 0)
	packet.append_array(body)
	return packet

func send(message:Array):
	enqueue(encode(message,false))

func enqueue(packet:PackedByteArray):
	if not error.is_empty(): return
	if _out.size()>=32 or packet.size()>MAX_FRAME+8:
		fail("网络拥塞或战场数据过大")
		return
	_out.append(packet)
	_last_tx=Time.get_ticks_msec()

func poll():
	if listener.is_connection_available():
		var peer:=listener.take_connection()
		if not local(peer.get_connected_host()):
			peer.disconnect_from_host()
			return
		listener.stop()
		socket=peer
		_last_rx=Time.get_ticks_msec()
	if not socket: return
	var now:=Time.get_ticks_msec()
	if socket.poll()!=OK or socket.get_status() in [StreamPeerTCP.STATUS_ERROR,StreamPeerTCP.STATUS_NONE]:
		fail("连接已断开，请重新开房")
		return
	if now-_last_rx>(45000 if _connected else 8000):
		fail("连接超时，请检查地址和防火墙")
		return
	if socket.get_status()!=StreamPeerTCP.STATUS_CONNECTED: return
	if not _connected:
		_connected=true
		socket.set_no_delay(true)
		send([VERSION])
	if now-_last_tx>2500: send(["ping"])
	if not _out.is_empty():
		var data:=_out[0]
		var sent:=socket.put_partial_data(data if not _offset else data.slice(_offset))
		if sent[0]!=OK:
			fail("发送失败，连接已断开")
			return
		_offset+=sent[1]
		if _offset==data.size():
			_out.pop_front()
			_offset=0
	var available:=mini(socket.get_available_bytes(),MAX_FRAME if not host else MAX_INPUT)
	if available>0:
		var chunk:=socket.get_partial_data(available)
		if chunk[0]!=OK:
			fail("接收失败，连接已断开")
			return
		_in.append_array(chunk[1])
		_last_rx=now
	for i in 32:
		if _in.size()<8: break
		var size:=_in.decode_u32(0)
		var raw:=_in.decode_u32(4)
		if size<4 or size>MAX_FRAME or raw>MAX_FRAME or (host and (raw!=0 or size>MAX_INPUT)):
			fail("收到无效数据")
			return
		if _in.size()<size+8: break
		var body:=_in.slice(8,8+size)
		_in=_in.slice(8+size)
		if raw: body=body.decompress(raw,FileAccess.COMPRESSION_ZSTD)
		var message=bytes_to_var(body)
		if not message is Array or message.is_empty() or not message[0] is String:
			fail("联机协议不兼容")
			return
		if message[0]!="ping": received.append(message)
