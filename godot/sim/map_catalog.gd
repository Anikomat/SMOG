extends RefCounted
const Pace=preload("res://sim/pace.gd")
## One contract for the picker, new sessions, headless simulations and training.
## The map owns terrain, POIs and climate. Purchases always use the game catalogue.
const Terrain=preload("res://sim/terrain.gd")
const DEFAULT_TARGET:=1000
const MINUTES:=[15,25,30,45,60,0]
const TIME_LIMIT:=30*300
const SLOTS:=["mapA","mapB"]
const IDS:="ABCDEFGHIJKLMNOPQRSTUVWXYZ"
const MAP_KEYS:=["extent","grid","elevation","entries","points","bases","amphib","landscape","seed","sourceStarts","scenery","environment_file","environment","generator","target_score","map_id","title"]
static var presets:Array=JSON.parse_string(FileAccess.get_file_as_string("res://assets/battlefields.json"))

static func folder(id:String) -> String:
	for row in presets:
		if row.id==id:
			if row.folder=="": return ""
			var resource:String="res://assets/"+row.folder
			return ProjectSettings.globalize_path(resource)
	return ""

static func at(path:String) -> Dictionary:
	for row in presets:
		if folder(row.id)==path: return row
	return {}

static func directory(path:String) -> String:
	return ProjectSettings.globalize_path("res://assets") if path=="" else path

static func read_json(path:String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var reader:=JSON.new()
	if reader.parse(FileAccess.get_file_as_string(path))!=OK or not reader.data is Dictionary: return {}
	return reader.data

static func number(v) -> bool:
	return (v is float or v is int) and is_finite(float(v))

static func coordinate(p,extent:int) -> bool:
	return p is Array and p.size()>=2 and number(p[0]) and number(p[1]) and p[0]>=0 and p[1]>=0 and p[0]<=extent and p[1]<=extent

# Coordinates live in the same row as the point's immutable identity. The mask
# says which sides may earn points (1 blue, 2 red). Ownership changes separately.
static func rule(row:Array,index:int) -> Dictionary:
	var owner:=int(row[2])
	var both:=3 if owner<0 else 1<<(1-owner)
	var spec:Dictionary=row[3] if row.size()>3 and row[3] is Dictionary else {}
	return {"id":str(spec.get("id",IDS[index%26])),"mask":int(spec.get("mask",both)) if spec.get("enabled",true) else 0}

static func validate(raw:Dictionary) -> String:
	if not number(raw.get("extent")): return "缺少地图尺寸"
	var n:=int(raw.extent)
	if raw.extent!=n or n<80 or n>4000 or n%Terrain.CELL!=0: return "地图尺寸无效"
	var count:=int(n/Terrain.CELL)**2
	for key in ["grid","elevation"]:
		if not raw.get(key) is Array or raw[key].size()!=count: return "地形数据不完整"
	for i in raw.grid.size():
		if not number(raw.grid[i]) or raw.grid[i]!=int(raw.grid[i]) or raw.grid[i]<0 or raw.grid[i]>6 or not number(raw.elevation[i]): return "地形数据无效"
	if not number(raw.get("seed",74219)) or not number(raw.get("target_score",DEFAULT_TARGET)): return "地图参数无效"
	if not raw.get("entries") is Array or raw.entries.size()!=2: return "缺少进场口"
	for side in raw.entries:
		if not side is Array or side.size()!=3: return "进场口数量无效"
		for p in side:
			if not coordinate(p,n): return "进场口位置无效"
	if not raw.get("points") is Array or raw.points.is_empty() or raw.points.size()>26: return "据点数量无效"
	var used:={}
	var active:=0
	for i in raw.points.size():
		var p=raw.points[i]
		if not coordinate(p,n) or p.size()<3 or not number(p[2]) or p[2]!=int(p[2]) or int(p[2]) not in [-1,0,1]: return "据点位置或归属无效"
		if p.size()>3:
			if not p[3] is Dictionary or not number(p[3].get("mask",3)): return "据点规则无效"
			if p[3].get("mask",3)!=int(p[3].get("mask",3)) or not p[3].get("enabled",true) is bool: return "据点规则无效"
		var spec:=rule(p,i)
		if spec.id.length()!=1 or not IDS.contains(spec.id) or used.has(spec.id) or spec.mask<0 or spec.mask>3: return "据点编号或计分无效"
		used[spec.id]=true
		if spec.mask: active+=1
	if active==0: return "没有可用据点"
	if raw.has("amphib") and (not raw.amphib is Array or raw.amphib.size()!=6): return "泅渡规则无效"
	if raw.has("bases"):
		if not raw.bases is Array or raw.bases.size()!=2: return "基地数量无效"
		for p in raw.bases:
			if not coordinate(p,n): return "基地位置无效"
	if not raw.get("environment",{}) is Dictionary or not raw.get("landscape",{}) is Dictionary: return "地物数据无效"
	if raw.get("landscape",{}).get("extent",n)!=n: return "地物与地图尺寸不符"
	var props=raw.get("landscape",{}).get("objects",[])
	if not props is Array: return "地物数据无效"
	for prop in props:
		if not prop is Array or prop.size()<7: return "地物数据不完整"
		for j in 7:
			if not number(prop[j]): return "地物数据无效"
		if prop.size()>7 and prop[2]==1 and (not number(prop[7]) or absf(prop[7])>TAU): return "建筑朝向无效"
		if prop[2]!=int(prop[2]) or prop[2]<0 or prop[2]>4 or minf(prop[4],minf(prop[5],prop[6]))<=0: return "地物尺寸或种类无效"
	var street=raw.get("landscape",{}).get("street",[])
	if not street is Array or street.size()>maxi(4096,ceili(n*n/2500.)): return "街道遗存数据无效"
	for item in street:
		if not coordinate(item,n) or item.size()!=5: return "街道遗存坐标无效"
		for j in range(2,5):
			if not number(item[j]): return "街道遗存数据不完整"
		if item[3]!=int(item[3]) or item[3]<0 or item[3]>8 or item[4]<0 or item[4]>65535:
			return "街道遗存类型无效"
	return ""

static func terrain_error(path:String,raw:Dictionary,spatial:bool) -> String:
	var dir:=directory(path)
	var lod:=dir+"/lod"
	for file in ["top.png","height.png","horizon.png","illumination.png","levels.json"]:
		if not FileAccess.file_exists(lod+"/"+file): return "缺少地形图层 "+file
	var levels:=read_json(lod+"/levels.json")
	if levels.get("extent")!=raw.extent or not number(levels.get("tile")) or levels.tile<=0 or not number(levels.get("scale")) or levels.scale<=0:
		return "地形层级与地图尺寸不符"
	if spatial:
		var layout:=read_json(lod+"/surface3d/layout.json")
		if not number(layout.get("count")) or layout.count<1 or layout.count>40 or layout.get("extent")!=raw.extent or not FileAccess.file_exists(lod+"/surface3d/region.png"):
			return "三维地表不完整"
		if layout.count!=int(layout.count) or layout.get("tile")!=levels.tile or layout.get("surface_build")!=levels.get("surface_build"):
			return "三维地表版本不匹配"
		for y in int(layout.count):
			for x in int(layout.count):
				if not FileAccess.file_exists(lod+"/surface3d/page_%d_%d.png"%[x,y]): return "三维瓦片不完整"
	else:
		if not FileAccess.file_exists(lod+"/iso.png") or not FileAccess.file_exists(dir+"/detail.png") or not FileAccess.file_exists(dir+"/depth.png"):
			return "缺少二维地表"
	return ""

static func load_map(path:String,spatial:=true,graphics:=true) -> Dictionary:
	var catalog:=at(path)
	var root:=directory(path)
	var file:=root+("/scenario.json" if path.is_empty() else "/map.json")
	var raw:=read_json(file)
	if raw.is_empty(): return {"error":"地图文件无法读取"}
	if path.is_empty():
		raw.extent=1600
		raw.landscape=read_json(root+"/lod/landscape.json")
	if catalog.is_empty() and not raw.has("landscape"):
		raw.landscape=read_json(root+"/lod/landscape.json")
	var trouble:=validate(raw)
	if trouble=="" and graphics: trouble=terrain_error(path,raw,spatial)
	if trouble!="": return {"error":trouble}
	var config:={}
	for k in MAP_KEYS:
		if raw.has(k): config[k]=raw[k]
	config.battlefield=true
	config.seed=int(config.get("seed",74219))
	config.map_id=catalog.get("id",path.get_file())
	config.title=catalog.get("title","自定义 %d"%config.seed)
	config.target_score=target(config)
	# Optional assets are always local to the map's own folder.
	if config.has("environment_file"):
		config.erase("environment_file")
		var env:=read_json(root+"/environment.json")
		if env.is_empty(): return {"error":"环境文件无法读取"}
		config.environment=env
	return config

static func target(data:Dictionary) -> int:
	# Exercise fixtures retain their historical score scale. A regular three-flag
	# map has only 900 possible ticks in 25 minutes, even with complete control.
	var base:=600 if data.points.size()<=3 and data.get("battlefield",false) else DEFAULT_TARGET
	return clampi(int(data.get("target_score",base)),1,9999)

const Sectors=preload("res://sim/sectors.gd")
const Radii=preload("res://sim/support_ranges.gd")

static func chart_geometry(raw:Dictionary) -> Sectors:
	var points:=PackedVector2Array()
	for p in raw.points: points.append(Vector2(p[0],p[1]))
	var ranges:=Radii.new(float(raw.get("extent",1600))*Terrain.FIELD_SCALE)
	return Sectors.new(raw,1.,points,ranges.point/Terrain.FIELD_SCALE)

static func preview(path:String,spatial:bool) -> Dictionary:
	var config:=load_map(path,spatial)
	if config.has("error"): return config
	var meta:=at(path)
	var keys:=[]
	for i in config.points.size(): keys.append(rule(config.points[i],i))
	# Small strategic outlines. The selector never needs the entire landscape
	# or a second version of a building's footprint.
	var roofs:=PackedVector4Array()
	var decks:=PackedVector4Array()
	var tanks:=PackedVector4Array()
	for item in config.get("landscape",{}).get("objects",[]):
		match int(item[2]):
			1: roofs.append(Vector4(item[0],item[1],item[4],item[5]))
			2: decks.append(Vector4(item[0],item[1],item[4],item[5]))
			3:
				if item[3]==0 and item[4]>=6.: tanks.append(Vector4(item[0],item[1],item[4],item[5]))
	var climate:String=config.get("environment",{}).get("climate",config.get("landscape",{}).get("climate","temperate"))
	return {"folder":path,"id":config.map_id,"title":config.title,"seed":config.seed,
		"brief":meta.get("brief","自定义地图，保存在本机。"),"cold":climate=="continental",
		"km":Pace.map_km(config.extent*Terrain.FIELD_SCALE),"extent":config.extent,"points":config.points,
		"sectors":chart_geometry(config),"rules":keys,"roofs":roofs,"decks":decks,"tanks":tanks,"entries":config.entries,"target":config.target_score,"image":directory(path)+"/lod/top.png"}
