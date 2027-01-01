extends RefCounted
const Battle = preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const FrameProjection=preload("res://sim/frame_projection.gd")
const Vision=preload("res://sim/terrain_vision.gd")
var _vision:=Vision.new()
var _remote_vision:=Vision.new()
var _battle: Battle
# Publish startup capabilities before the worker starts.
var tactics_available:bool
var rotation_available:bool
var spacing_enabled:bool
# UI owns this copy of the terrain. Known damage and visible smoke are
# applied to the copy. The worker has its own simulation arrays.
var data: Dictionary
var terrain: Battle.Terrain
var sectors: Battle.Sectors
var start_weather:String:
	get: return _battle.start_weather
# Arrays of last confirmed poses for the six-tick presentation interval.
# Only when a report expires is a pose copied. Neither side can target it.
var _fading:={}
var _other_fading:={}
var _guest_zones:=FrameProjection.GuestZones.new()
const Link=preload("res://sim/lan_link.gd")

# Guest loads local render resources but never advances a second simulation.
func set_loadouts(local:Array,peer:Array):
	assert(not _thread.is_started())
	_battle.loadouts=[local.duplicate(),peer.duplicate()]

func configure_lan(guest:bool,allies:=false) -> Dictionary:
	assert(not _thread.is_started())
	_battle.configure_versus(allies)
	if guest:
		data.entries.reverse()
		return FrameProjection.new().build(_battle,false,{},1)
	return start()

func _init(custom := {}):
	_battle = Battle.new(int(custom.get("seed",74219)),custom)
	tactics_available=_battle.tactics!=null
	rotation_available=_battle.rotation.available
	spacing_enabled=tactics_available and _battle.tactics.siting.guard_spacing
	# Keep the map source for replay and terrain reuse. Copy the small editable
	# catalogues once. Large baked map layers are immutable and shared.
	data = _battle.data.duplicate()
	sectors=_battle.sectors
	for key in ["units","formations","entries","mobility","amphib"]:
		data[key]=data[key].duplicate(true)
	var m:=_battle.map
	if _battle.environment.props.spans.is_empty():
		terrain=Battle.Terrain.new({"extent":m.extent,"source_extent":m.source_extent,"display_source":m})
	else:
		# The worker edits bridge connections in place. Never share that AStar.
		terrain=Battle.Terrain.new(data)
	terrain.structures.copy_layout(m.structures)
	scenery=_battle.environment.props.catalogue
var scenery:Dictionary
var _thread := Thread.new()
var _lock := Mutex.new()
var _wake := Semaphore.new()
# At most one extra earned step can wait behind the current one. Requests
# and snapshots are both FIFO. Only the client changes the outstanding count,
# which includes results the renderer has not consumed yet.
var _requests:Array[Array]=[]
var _results:Array[Dictionary]=[]
var _stop:=false
var _outstanding:=0
var busy:bool:
	get: return _outstanding>0

func has_room() -> bool:
	return _outstanding<2

func start() -> Dictionary:
	var first := _snapshot(false)
	_thread.start(_loop)
	return first

func finish():
	_lock.lock()
	_stop = true
	_lock.unlock()
	_wake.post()
	if _thread.is_started():
		_thread.wait_to_finish()

func request(commands: Array, step: bool, remote:=[]):
	assert(has_room())
	_outstanding+=1
	var request_data:=[commands.duplicate(true),step,remote.duplicate(true)]
	_lock.lock()
	_requests.append(request_data)
	_lock.unlock()
	_wake.post()

func poll() -> Dictionary:
	_lock.lock()
	var result:Dictionary={} if _results.is_empty() else _results.pop_front()
	_lock.unlock()
	if not result.is_empty(): _outstanding-=1
	return result

func _loop():
	while true:
		_wake.wait()
		_lock.lock()
		if _stop:
			_lock.unlock()
			return
		var job:Array=_requests.pop_front()
		_lock.unlock()
		var commands:Array=job[0]
		var step:bool=job[1]
		var start := Time.get_ticks_usec()
		for c in commands:
			_apply(c)
		if _battle.versus:
			for c in job[2]:
				Commands.apply(_battle,c,1)
		if step:
			_battle.step()
		var projected:=Time.get_ticks_usec()
		var frame := _snapshot(step,true)
		var finished:=Time.get_ticks_usec()
		frame.ms = (finished - start) / 1000.0
		# Copy wall-clock diagnostics only into the threaded delivery. Replay
		# snapshots and all inputs to Battle.step remain timing-independent.
		if step:
			var front:=_battle.front_us
			frame.stage_ms=Vector4(_battle.timings[1]-front,front,_battle.timings[2],finished-projected)*.001
		_lock.lock()
		_results.append(frame)
		_lock.unlock()

func apply_options(options:Dictionary):
	# Same validation as the interactive controls. Only used before threading.
	assert(not _thread.is_started())
	for key in ["opening","rate","duration","weather","hour"]:
		if options.has(key): _apply([key,options[key]])

func _apply(c):
	Commands.apply(_battle,c)

static func _encode_guest(view:Dictionary,output:Array[PackedByteArray]):
	output[0]=Link.encode(["frame",view],true)

func _snapshot(advanced:bool,with_vision:=false) -> Dictionary:
	var projection:=FrameProjection.new()
	var frame:=projection.build(_battle,advanced,_fading)
	_fading=projection.confirmed
	var encoding:=-1
	var packet:Array[PackedByteArray]
	if _battle.versus:
		var other:=FrameProjection.new()
		other.guest_zones=_guest_zones
		var view:=other.build(_battle,advanced,_other_fading,1)
		if with_vision:
			view.vision_pixels=_remote_vision.snapshot(view,_battle.map)
			_vision.share_rooms(_remote_vision)
		_other_fading=other.confirmed
		# The guest view is complete and read-only. Compress it while the
		# host computes its own mask, joining before publishing either view.
		packet=[PackedByteArray()]
		if with_vision and _battle.parallel:
			encoding=WorkerThreadPool.add_task(_encode_guest.bind(view,packet),true,"Guest snapshot")
		else:
			_encode_guest(view,packet)
	if with_vision: frame.vision_pixels=_vision.snapshot(frame,_battle.map)
	if encoding>=0:
		WorkerThreadPool.wait_for_task_completion(encoding)
	if _battle.versus: frame.remote_packet=packet[0]
	return frame
