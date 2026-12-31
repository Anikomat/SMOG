extends SceneTree
const Session=preload("res://sim/session.gd")
const Vision=Session.Vision
const Hex=Vision.Hex
const Arenas=preload("res://tests/arenas.gd")
const Terrain=Vision.Terrain
const Mask=preload("res://view/vision_mask.gd")
var checks:=0
var failures:=0
var vision:=Vision.new()

func check(ok:bool,what:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",what)

func fixture(ridge:=false) -> Terrain:
	var cfg:=Arenas.arena(42,0)
	cfg.grid.fill(0)
	if ridge:
		for y in 48: cfg.elevation[48*y+20]=8
	return Terrain.new(cfg)

func single(p:Vector2,radius:=280.) -> Dictionary:
	return {"pos":[p],"sprites":[0],"squads":[0],"sight":[radius],"observers":{0:p},"environment":{"ground":{}}}

func sees(map:Terrain,f:Dictionary,q:Vector2) -> bool:
	return vision.snapshot(f,map)[4*map.hex.cell(q)]==255

func run():
	var eye:=Hex.center(4,12)
	var center:=Hex.center(10,12)
	var end:=Hex.center(16,12)
	var map:=fixture()
	var frame:=single(eye)
	var props:={"HOUSE":1,"SERVICE":3,"pos":[center],"sizes":[Vector3(12.,35.,7.)],"kind":[1],"yaw":[.43],"stage":[0]}
	map.tiles.fill(3)
	check(not map.clear(eye,end,true),"abstract town cover without footprints")
	map.structures.setup(map,props)
	check(map.foliage(eye,end) and not map.clear(eye,end,true),"actual facade blocks a clear street")
	check(sees(map,frame,center),"facade visible")
	check(not sees(map,frame,end),"rotated wall casts a shadow")
	check(sees(map,frame,Hex.center(14,18)),"flank open")
	var builds:=vision.rebuilds
	check(not sees(map,frame,end) and builds==vision.rebuilds,"stationary cache")
	var room:=single(center)
	room.indoor={0:{"house":0}}
	check(sees(map,room,end),"garrison sees out of own building")
	var air:=single(eye)
	air.sight=[0.]
	air.air={"planes":[{"team":1,"pos":eye,"sight":300.,"alt":400.}]}
	check(not sees(map,air,end),"no enemy scouting")
	air.air.planes[0].team=0
	check(sees(map,air,end),"air observer clears roof")
	check(not sees(map,frame,end),"same mask back on ground")
	map.structures.set_closed(0,false)
	check(sees(map,frame,end) and map.clear(eye,end,true),"collapse restores street sight and firing line")
	map.structures.set_closed(0,true)
	check(not sees(map,frame,end),"repair restores shadow")
	frame.observers[0]=Hex.center(13,12)
	check(sees(map,frame,end),"sensor moves independently of sprite")
	frame.observers[0]=eye
	frame.pos.append(end)
	frame.squads.append(9)
	frame.sprites.append(576)
	frame.sight.append(350.)
	check(sees(map,frame,end) and not sees(map,frame,Hex.center(15,12)),"contact is not a sensor")
	frame.lingering={9:true}
	check(not sees(map,frame,end),"expired marks never enter the sensor cache")
	map=fixture(true)
	frame=single(eye)
	check(not sees(map,frame,end),"far slope occluded")
	check(sees(map,frame,Hex.center(8,12)),"near slope visible")
	check(sees(map,single(center),end),"crest sees down")
	map=fixture()
	check(sees(map,frame,end),"map change invalidates cache")
	var smoke:=PackedByteArray()
	smoke.resize(map.tiles.size())
	smoke[map.index(center)]=20
	map.put_smoke(smoke,PackedInt32Array([map.index(center)]))
	check(not sees(map,frame,end),"smoke blocks")
	map.put_smoke(PackedByteArray())
	check(sees(map,frame,end),"smoke clears")
	frame.sight[0]=140.
	check(not sees(map,frame,end),"range changes")
	frame.sight[0]=230.
	map.tiles[map.index(end)]=2
	frame.environment.ground={"version":1}
	check(not sees(map,frame,end),"woodland terminal concealment")
	map.obscurity[map.index(end)]=4
	frame.environment.ground={"version":2}
	check(sees(map,frame,end),"cleared woodland")
	compare()
	incremental()
	threaded()
	print("TERRAIN VISION native ",vision.native," checks ",checks," failures ",failures)
	quit(int(failures>0))

func compare():
	var script:=Vision.new()
	script.native=false
	script.parallel=false
	var rng:=RandomNumberGenerator.new()
	rng.seed=6024
	for n in 10:
		var map:=fixture(true)
		var p:=Hex.center(9,11)
		map.structures.setup(map,{"HOUSE":1,"SERVICE":3,"pos":[p],"sizes":[Vector3(18.,28.,8.)],"kind":[1],"yaw":[.18*n],"stage":[0]})
		for k in 120: map.tiles[rng.randi_range(0,map.tiles.size()-1)]=rng.randi_range(2,3)
		var frame:=single(Vector2(40.,142.))
		for j in 4:
			frame.pos.append(Vector2(rng.randf_range(25.,340.),rng.randf_range(25.,340.)))
			frame.squads.append(j+1)
			frame.sprites.append(64)
			frame.sight.append(rng.randf_range(100.,260.))
		if n%2: frame.special={1:Vector3(0.,0.,82.)}
		# High observers on opposite sides of a strip extend its terrain
		# bounds in both directions. Include a plume taller than the ridge.
		if n>=5:
			frame.air={"planes":[
				{"team":0,"pos":Vector2(-12.,320.),"sight":350.,"alt":520.},
				{"team":0,"pos":Vector2(210.,-5.),"sight":330.,"alt":150.}]}
			var smoke:=PackedByteArray()
			smoke.resize(map.tiles.size())
			var cells:=PackedInt32Array()
			for k in 42:
				var cell:=rng.randi_range(0,map.tiles.size()-1)
				cells.append(cell)
				smoke[cell]=rng.randi_range(5,90)
			map.put_smoke(smoke,cells)
		var actual:=vision.snapshot(frame,map)
		map.native=false
		map.structures.native=false
		var expected:=script.snapshot(frame,map)
		check(actual==expected,"script parity "+str(n))

func incremental():
	var delta:=Vision.new()
	var full:=Vision.new()
	full.incremental=false
	full.parallel=false
	var map:=fixture(true)
	map.structures.setup(map,{"HOUSE":1,"SERVICE":3,"pos":[Hex.center(7,9)],"sizes":[Vector3(19.,36.,11.)],"kind":[1],"yaw":[.32],"stage":[0]})
	var rng:=RandomNumberGenerator.new()
	rng.seed=40345
	var eyes:=[Hex.center(2,9),Hex.center(2,9),Vector2(55.,145.),Vector2(335.,310.),Vector2(322.,40.)]
	var smoke:=PackedByteArray()
	smoke.resize(map.tiles.size())
	var reused:=0
	for t in 48:
		# Change the order and remove one of two identical observers. An
		# expired contact may never become an owner of the ground sample.
		var frame:={"environment":{"ground":{}},"pos":[],"sight":[],"sprites":[],"squads":[],"special":{}}
		if t>=2: eyes[2]=Vector2(rng.randf_range(-8.,280.),rng.randf_range(-8.,392.))
		for k in eyes.size():
			var i:int=(k+t)%eyes.size()
			if (i==0 and t%3==1) or t==30: continue
			frame.pos.append(eyes[i])
			frame.sight.append(180. if i<3 else 75.)
			frame.sprites.append(64)
			frame.squads.append(i)
			if i==2 and t%2: frame.special[frame.pos.size()-1]=Vector3(0.,0.,95.)
		frame.pos.append(Hex.center(14,18))
		frame.sight.append(0.)
		frame.sprites.append(576)
		frame.squads.append(101)
		if t%2: frame.lingering={101:true}
		match t:
			3,7: map.structures.set_closed(0,t==7)
			9: map.excavate(Vector4(117.,146.,36.,t))
			12: map.put_smoke(smoke)
			13,14: map.smoke[map.index(Hex.center(4,9))]=20 if t==13 else 0
			15: map.put_smoke(PackedByteArray())
			17: map.tiles.fill(2)
			18: map.obscurity.fill(4)
			19: map.tiles.fill(0)
			23: frame.environment={}
		if t>31:
			for j in 12:
				var cell:=rng.randi_range(0,map.tiles.size()-1)
				map.tiles[cell]=rng.randi_range(0,4)
				map.obscurity[cell]=rng.randi_range(0,4)
		delta.parallel=Vision.Compute.parallel and t%4!=0
		var pixels:=delta.snapshot(frame,map)
		if not delta.changes.is_empty(): reused+=1
		# Use a fresh full raster every time, even for identical frames.
		full.previous.clear()
		check(pixels==full.snapshot(frame,map),"incremental visibility "+str(t))
	if delta.incremental: check(reused>=20,"stationary observers survive local changes")

func threaded():
	var cfg:=Arenas.arena(13,0)
	cfg.grid.fill(0)
	var s:=Session.new(cfg)
	var b:=s._battle
	b.configure_versus(false)
	for t in 2:
		var g=b.groups[t]
		g.roster.append(2)
		g.size=1
		b.spawn(g,2,Hex.center(3+16*t,12))
	s.start()
	s.request([],false)
	var until:=Time.get_ticks_msec()+8000
	var data:Dictionary={}
	while data.is_empty() and Time.get_ticks_msec()<until:
		data=s.poll()
		OS.delay_msec(1)
	s.finish()
	check(data.has("vision_pixels"),"thread publishes mask")
	if not data.has("vision_pixels"): return
	var packet:PackedByteArray=data.remote_packet
	var remote:Dictionary=bytes_to_var(packet.slice(8).decompress(packet.decode_u32(4),FileAccess.COMPRESSION_ZSTD))[1]
	check(remote.vision_pixels==Vision.new().snapshot(remote,b.map),"remote viewer")
	check(data.vision_pixels==Vision.new().snapshot(data,b.map),"local viewer")
	var eyes:=Image.create(b.map.hex.width,b.map.hex.rows,false,Image.FORMAT_RGBA8)
	var memory:=eyes.duplicate() as Image
	var mask:=Mask.new()
	mask.paint(data,eyes,memory,s.terrain)
	check(eyes.get_data()==data.vision_pixels and mask.terrain_vision.rebuilds==0,"render thread consumes bytes")

func _init():
	call_deferred("run")
