extends Node2D
signal tile_loaded
# Only decoded images cross the worker boundary. Texture upload stays on the main thread.
const LIMIT := 40
var folder: String
var scale_px := 0.0
var side := 600
var overview: Texture2D
var needed := {}
var cache := {}
var active := {}
var jobs := {}
var pending := []
var layer: ShaderMaterial
var alignments:Dictionary={}

class Decode:
	var image: Image
	var task: int
	func read(path: String):
		image = Image.load_from_file(path)

func setup(path: String,extent: int,mat: ShaderMaterial):
	set_process(false)
	folder=ProjectSettings.globalize_path(path)
	layer=mat
	if not FileAccess.file_exists(folder+"/levels.json"): return
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(folder+"/levels.json"))
	if data.get("ground") is Dictionary: alignments=data.ground
	scale_px=float(data.scale)*data.extent/extent
	side=int(data.tile)
	overview=ImageTexture.create_from_image(Image.load_from_file(folder+"/iso.png"))

func update_view(origin: Vector2,zoom: float,size: Vector2,extent: int):
	if not scale_px: return
	needed.clear()
	pending.clear()
	position=origin
	scale=Vector2.ONE*zoom/scale_px
	if zoom>=minf(2.8,scale_px*.65):
		var n := roundi(extent*scale_px/side)
		var a := (-origin/scale/side).floor()
		var b := ((size-origin)/scale/side).ceil()
		for y in range(maxi(0,int(a.y)),mini(n,int(b.y))):
			for x in range(maxi(-n,int(a.x)),mini(n,int(b.x))):
				if absf(x+.5)*.5+absf(y+.5-n*.5)>n*.5+1: continue
				var key := "iso_%d_%d"%[x,y]
				needed[key]=Vector2(x,y)*side
	for key in active.keys():
		if not needed.has(key):
			active[key].queue_free()
			active.erase(key)
	for key in needed:
		if active.has(key): continue
		if cache.has(key):
			display(key,cache[key])
		elif not jobs.has(key):
			pending.append(key)
	set_process(not jobs.is_empty() or not pending.is_empty())

func display(key: String,tex: Texture2D):
	cache.erase(key)
	cache[key]=tex
	if cache.size()>LIMIT:
		for old in cache.keys():
			if not needed.has(old):
				cache.erase(old)
				break
	if not needed.has(key): return
	var tile := Sprite2D.new()
	tile.centered=false
	tile.material=layer
	tile.texture=tex
	tile.position=needed[key]
	active[key]=tile
	add_child(tile)
	tile_loaded.emit()

func _process(_delta):
	for key in jobs.keys():
		var job: Decode=jobs[key]
		if not WorkerThreadPool.is_task_completed(job.task): continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		if job.image: display(key,ImageTexture.create_from_image(job.image))
		jobs.erase(key)
	while jobs.size()<3 and not pending.is_empty():
		var key: String=pending.pop_front()
		var job := Decode.new()
		jobs[key]=job
		job.task=WorkerThreadPool.add_task(job.read.bind(folder+"/"+key+".png"))
	if jobs.is_empty(): set_process(false)

func _exit_tree():
	# Reparenting a live map into the FSR viewport may occur mid-decode.
	for key in jobs:
		WorkerThreadPool.wait_for_task_completion(jobs[key].task)
		if needed.has(key): pending.append(key)
	jobs.clear()
