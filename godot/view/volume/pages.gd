extends "res://view/levels.gd"
# Unwarped world-aligned colour tiles. The small address table is committed
# after texture uploads so late workers can never paint a different valley.
const CAPACITY:=40
const SQ:=1.41421356237
var count:=1
var span:=0.
var lookup:Image
var slots:ImageTexture
var pages:Texture2DArray
var live:={}
var keys:=PackedInt32Array()
var latest:=Vector2.ZERO
var revision:=0
var resident:=false

func setup(path:String,extent:int,mat:ShaderMaterial):
	set_process(false)
	folder=ProjectSettings.globalize_path(path+"/surface3d")
	layer=mat
	var layout:=folder+"/layout.json"
	var src:=folder+"/region.png"
	var info:Dictionary={}
	if FileAccess.file_exists(layout) and FileAccess.file_exists(src):
		var contents=JSON.parse_string(FileAccess.get_file_as_string(layout))
		if contents is Dictionary: info=contents
	var manifest:=path+"/levels.json"
	if not info.is_empty() and FileAccess.file_exists(manifest):
		var version=JSON.parse_string(FileAccess.get_file_as_string(manifest))
		if version is Dictionary:
			if version.get("surface_build")!=info.get("surface_build"): info.clear()
			elif version.get("ground") is Dictionary: alignments=version.ground
	if int(info.get("count",0))<=0 or int(info.get("tile",0))<=0:
		src=ProjectSettings.globalize_path(path+"/top.png")
		if not FileAccess.file_exists(src): return
	else:
		count=int(info.count)
		span=float(extent)/count
		side=int(info.tile)
		scale_px=side/span
	var region:=Image.load_from_file(src)
	region.convert(Image.FORMAT_RGBA8)
	region.generate_mipmaps()
	overview=ImageTexture.create_from_image(region)
	mat.set_shader_parameter("soil",overview)

func allocate():
	if resident or span<=0.: return
	pages=Texture2DArray.new()
	lookup=Image.create(count,count,false,Image.FORMAT_R8)
	lookup.fill(Color.BLACK)
	slots=ImageTexture.create_from_image(lookup)
	var blank:=Image.create(side,side,false,Image.FORMAT_RGBA8)
	var images:Array[Image]=[]
	keys.resize(mini(CAPACITY,count*count))
	keys.fill(-1)
	for i in keys.size(): images.append(blank)
	if pages.create_from_images(images)!=OK:
		scale_px=0.
		return
	layer.set_shader_parameter("pages",pages)
	layer.set_shader_parameter("slots",slots)
	layer.set_shader_parameter("page_count",float(count))
	resident=true

func update_view(origin:Vector2,zoom:float,size:Vector2,extent:int):
	if not scale_px: return
	var active_now:=zoom>=minf(2.75,scale_px*.67)
	needed.clear()
	pending.clear()
	if active_now:
		allocate()
		if not resident: return
		var focus:=(size*.5-origin)/zoom
		latest=focus
		var half:=(size*.5)/zoom
		var bounds:=Vector2(half.x+span,half.y+span*.5+64.)
		var ordered:=[]
		for y in count:
			for x in count:
				var p:=Vector2(x-y,(x+y+1)*.5)*span
				if absf(p.x-focus.x)>bounds.x or absf(p.y-focus.y)>bounds.y: continue
				ordered.append(Vector2(p.distance_squared_to(focus),x+y*count))
		ordered.sort()
		for i in mini(ordered.size(),keys.size()):
			var key:=int(ordered[i].y)
			needed[key]=true
			if not live.has(key) and not jobs.has(key): pending.push_front(key)
	layer.set_shader_parameter("detailed",active_now)
	set_process(not jobs.is_empty() or not pending.is_empty())

func place(key:int,im:Image) -> bool:
	if not needed.has(key) or live.has(key) or not im: return false
	var slot:=keys.find(-1)
	if slot<0:
		var worst:=-1.
		for i in keys.size():
			var prev:=keys[i]
			if needed.has(prev): continue
			var x:=prev%count
			var y:=prev/count
			var d:=(Vector2(x-y,(x+y+1)*.5)*span).distance_squared_to(latest)
			if d>worst:
				slot=i
				worst=d
	if slot<0: return false
	var old:=keys[slot]
	if old>=0:
		live.erase(old)
		lookup.set_pixel(old%count,old/count,Color.BLACK)
	im.convert(Image.FORMAT_RGBA8)
	pages.update_layer(im,slot)
	lookup.set_pixel(key%count,key/count,Color((slot+1)/255.,0.,0.))
	live[key]=slot
	keys[slot]=key
	return true

func _process(_delta):
	var dirty:=false
	for key:int in jobs.keys():
		var job:Decode=jobs[key]
		if not WorkerThreadPool.is_task_completed(job.task): continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		if place(key,job.image): dirty=true
		jobs.erase(key)
	while jobs.size()<3 and not pending.is_empty():
		var key:int=pending.pop_back()
		if live.has(key) or jobs.has(key): continue
		var job:=Decode.new()
		jobs[key]=job
		job.task=WorkerThreadPool.add_task(job.read.bind(folder+"/page_%d_%d.png"%[key%count,key/count]))
	if dirty:
		revision+=1
		slots.update(lookup)
		tile_loaded.emit()
	if jobs.is_empty() and pending.is_empty(): set_process(false)
