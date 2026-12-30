extends RefCounted
const Battle = preload("res://sim/battle.gd")
const Commands=preload("res://sim/player_commands.gd")
const FrameProjection=preload("res://sim/frame_projection.gd")
var _battle: Battle
# Publish startup capabilities before the worker starts.
var tactics_available:bool
var rotation_available:bool
var spacing_enabled:bool
# UI owns this copy of the terrain. Known damage and visible smoke are
# applied to the copy. The worker has its own simulation arrays.
var data: Dictionary
var terrain: Battle.Terrain
var start_weather:String:
	get: return _battle.start_weather
# Arrays of last confirmed poses for the six-tick presentation interval.
# Only when a report expires is a pose copied. Neither side can target it.
var _fading:={}

func _init(custom := {}):
	_battle = Battle.new(int(custom.get("seed",74219)),custom)
	tactics_available=_battle.tactics!=null
	rotation_available=_battle.rotation.available
	spacing_enabled=tactics_available and _battle.tactics.siting.guard_spacing
	# Keep the map source for replay and terrain reuse. Copy the small editable
	# catalogues once. Large baked map layers are immutable and shared.
	data = _battle.data.duplicate()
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

func request(commands: Array, step: bool):
	assert(has_room())
	_outstanding+=1
	var request_data:=[commands.duplicate(true),step]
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
		if step:
			_battle.step()
		var projected:=Time.get_ticks_usec()
		var frame := _snapshot(step)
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

func _snapshot(advanced:bool) -> Dictionary:
	var projection:=FrameProjection.new()
	var frame:=projection.build(_battle,advanced,_fading)
	_fading=projection.confirmed
	return frame
