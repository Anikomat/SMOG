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
var _commands: Array = []
var _step := false
var _stop := false
var _result: Dictionary = {}
var busy := false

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
	assert(not busy)
	busy = true
	_lock.lock()
	_commands = commands.duplicate(true)
	_step = step
	_lock.unlock()
	_wake.post()

func poll() -> Dictionary:
	_lock.lock()
	var result := _result
	_result = {}
	_lock.unlock()
	if not result.is_empty():
		busy = false
	return result

func _loop():
	while true:
		_wake.wait()
		_lock.lock()
		var stop := _stop
		var commands := _commands
		var step := _step
		_lock.unlock()
		if stop:
			return
		var start := Time.get_ticks_usec()
		for c in commands:
			_apply(c)
		if step:
			_battle.step()
		var frame := _snapshot(step)
		frame.ms = (Time.get_ticks_usec() - start) / 1000.0
		_lock.lock()
		_result = frame
		_lock.unlock()

func apply_options(options:Dictionary):
	# Same validation as the interactive controls. Only used before threading.
	assert(not _thread.is_started())
	for key in ["opening","rate","weather","hour"]:
		if options.has(key): _apply([key,options[key]])

func _apply(c):
	Commands.apply(_battle,c)

func _snapshot(advanced:bool) -> Dictionary:
	var projection:=FrameProjection.new()
	var frame:=projection.build(_battle,advanced,_fading)
	_fading=projection.confirmed
	return frame
