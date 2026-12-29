	var browser:=""
	for name in ["ProgramFiles(x86)","ProgramFiles","LOCALAPPDATA"]:
		var folder:=OS.get_environment(name)
		if folder.is_empty(): continue
		for target in ["Microsoft/Edge/Application/msedge.exe","Google/Chrome/Application/chrome.exe"]:
			var candidate:=folder.path_join(target)
			if FileAccess.file_exists(candidate):
				browser=candidate
				break
		if not browser.is_empty(): break
	if browser.is_empty():
		map_status = "找不到 Edge 或 Chrome，请选择预设地图"
		return
	pending_map=profile_dir+("/mapB" if map_folder.ends_with("mapA") else "/mapA")
	var options:=[size_km,int(map_seed),style,int(no_bridge),swim,Time.get_ticks_msec()]
	generating=builder.start(generate_map.bind(browser,options,pending_map))==OK
	if not generating: map_status="地图生成失败，已保留原对局"

# Only the game can specify file names. A private loopback origin exists
# solely for this one local render job. No user files are served.
static func generate_map(browser:String,options:Array,folder:String) -> int:
	var server:=TCPServer.new()
	if server.listen(0,"127.0.0.1")!=OK: return ERR_CANT_CREATE
	var token:="/"+Crypto.new().generate_random_bytes(24).hex_encode()+"/"
	var base:="http://127.0.0.1:"+str(server.get_local_port())
	var path:=OS.get_cache_dir().path_join("FieldRenderer/Offline")
	if DirAccess.make_dir_recursive_absolute(path)!=OK: return ERR_CANT_CREATE
	var html:="<!doctype html><meta charset=utf-8><link rel=icon href=data:,><body><script>window.settings="+JSON.stringify(options)+";"+FileAccess.get_file_as_string("res://assets/cartography.bin")+"</script>"
	var args:=PackedStringArray(["--headless","--no-first-run","--no-default-browser-check","--disable-background-networking","--disable-extensions","--disable-sync","--user-data-dir="+path,"--dump-dom",base+token])
	if OS.create_process(browser,args)<0: return ERR_CANT_FORK
	var count:=8 if options[2]==4 or options[0]==8 else 16
	var files:=PackedStringArray(["map.json","lod/levels.json","lod/surface3d/layout.json","lod/height.png","lod/illumination.png","lod/horizon.png","lod/top.png","lod/surface3d/region.png"])
	for y in count:
		for x in count: files.append("lod/surface3d/page_%d_%d.png"%[x,y])
	if DirAccess.make_dir_recursive_absolute(folder+"/lod/surface3d")!=OK: return ERR_CANT_CREATE
	var next:=0
	var limit:=Time.get_ticks_msec()+30000
	var opened:=false
	while Time.get_ticks_msec()<limit:
		if not server.is_connection_available():
			OS.delay_msec(3)
			continue
		var peer:=server.take_connection()
		var packet:=_read_local_headers(peer)
		var answer:="HTTP/1.1 404 Not Found"
		var body:=PackedByteArray()
		var valid:=packet.size()==2
		if valid and packet[0].begins_with("GET "+token+" HTTP/1.1\r\n") and not opened:
			body=html.to_utf8_buffer()
			answer="HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; connect-src 'self'; img-src data:"
			opened=true
			limit=Time.get_ticks_msec()+180000
		elif valid and opened and packet[0].begins_with("POST "+token+str(next)+" HTTP/1.1\r\n") and packet[0].to_lower().contains("\r\norigin: "+base+"\r\n"):
			var length:=int(packet[0].to_lower().get_slice("\r\ncontent-length: ",1).get_slice("\r\n",0))
			if not _receive_art(peer,packet[1],length,folder+"/"+files[next]): return ERR_FILE_CORRUPT
			next+=1
			answer="HTTP/1.1 200 OK"
			limit=Time.get_ticks_msec()+120000
		elif valid and packet[0].begins_with("POST "+token+"error HTTP/1.1\r\n"):
			return ERR_CANT_CREATE
		var header:=answer+"\r\nConnection: close\r\nCache-Control: no-store\r\nContent-Length: "+str(body.size())+"\r\n\r\n"
		peer.put_data(header.to_ascii_buffer())
		if not body.is_empty(): peer.put_data(body)
		peer.disconnect_from_host()
		if next==files.size():
			server.stop()
			return OK
	server.stop()
	return ERR_TIMEOUT

static func _read_local_headers(peer:StreamPeerTCP) -> Array:
	var response:=PackedByteArray()
	var end_time:=Time.get_ticks_msec()+1600
	while Time.get_ticks_msec()<end_time and response.size()<16384:
		peer.poll()
		if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED: return []
		var size:=mini(16384,peer.get_available_bytes())
		if not size:
			OS.delay_msec(2)
			continue
		var chunk:=peer.get_data(size)
		if chunk[0]!=OK: return []
		response.append_array(chunk[1])
		var h:=response.get_string_from_ascii().find("\r\n\r\n")
		if h>=0:
			return [response.slice(0,h+4).get_string_from_ascii(),response.slice(h+4)]
	return []

static func _receive_art(peer:StreamPeerTCP,data:PackedByteArray,length:int,dest:String) -> bool:
	if length<12 or length>33554432 or length<data.size(): return false
	var end_time:=Time.get_ticks_msec()+30000
	while data.size()<length and Time.get_ticks_msec()<end_time:
		peer.poll()
		if peer.get_status()!=StreamPeerTCP.STATUS_CONNECTED: return false
		var size:=mini(length-data.size(),peer.get_available_bytes())
		if not size:
			OS.delay_msec(1)
			continue
		var chunk:=peer.get_data(size)
		if chunk[0]!=OK: return false
		data.append_array(chunk[1])
	if data.size()!=length: return false
	if dest.ends_with(".png"):
		if data.decode_u32(0)!=0x474e5089: return false
	elif not JSON.parse_string(data.get_string_from_utf8()) is Dictionary: return false
	var file:=FileAccess.open(dest,FileAccess.WRITE)
	if not file: return false
	return file.store_buffer(data)
