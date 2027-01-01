extends RefCounted
## Only this bootstrap tunes raw model definitions. Keep the sequence stable:
## era expansion precedes motion calibration and is never applied twice.
const Group=preload("res://sim/battlegroup.gd")
const Stability=preload("res://sim/stability.gd")
const Pace=preload("res://sim/pace.gd")
const Traverse=preload("res://sim/traverse.gd")
const Eras=preload("res://sim/eras.gd")
const Catalog=preload("res://sim/air_catalog.gd")
const Terrain = preload("res://sim/terrain.gd")
const Ballistics=preload("res://sim/ballistics.gd")
const Personnel = preload("res://sim/personnel.gd")

static func build(custom:Dictionary,rules:Dictionary,dt:float) -> Dictionary:
	var data:Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/scenario.json"))
	# A session passed back as a terrain source already has a tuned catalogue.
	# Rebuild from base stats so reloading cannot multiply pace modifiers.
	var raw:Array=data.units
	data.merge(custom,true)
	if data.has("environment_file") and not data.has("environment"):
		var filename:=str(data.environment_file).simplify_path()
		var cfg=null
		if filename.begins_with("res://assets/") and filename.ends_with(".json") and FileAccess.file_exists(filename):
			cfg=JSON.parse_string(FileAccess.get_file_as_string(filename))
		if cfg is Dictionary: data.environment=cfg
		else: push_warning("Environment unavailable, using map defaults: "+filename)
	if not custom.has("grid") and not custom.has("landscape"):
		var path:="res://assets/lod/landscape.json"
		if FileAccess.file_exists(path): data.landscape=JSON.parse_string(FileAccess.get_file_as_string(path))
	# A raw grid passed by an exercise keeps its authored dimensions.
	if custom.get("battlefield",not custom.has("grid") or custom.has("sourceStarts") or custom.has("scenery")):
		Terrain.expand(data)
	if data.units.size()>Catalog.BASE and data.units[0].has("sku"): data.units=raw
	configure_units(data,rules,dt)
	return data

# The briefing room needs the same prices, armour and calibrated weapon
# ranges as a live session, without loading a battlefield or starting AI.
static func catalogue(dt:float) -> Array:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/scenario.json"))
	var rules:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/personnel.json"))
	configure_units(data,rules,dt)
	return data.units

static func configure_units(data:Dictionary,rules:Dictionary,dt:float):
	data.units=data.units.slice(0,Catalog.BASE).duplicate(true)
	data.formations=data.formations.duplicate(true)
	for kit in data.formations:
		kit.kinds = kit.kinds.map(func(m):return int(m))
	for model in data.units:
		model.id = int(model.id)
		model.k = int(model.k)
	Ballistics.configure(data)
	Personnel.catalog(data,rules)
	Catalog.register(data)
	Eras.setup(data,Ballistics)
	Catalog.update_defence(data)
	Pace.configure(data.units,data.mobility)
	Traverse.configure(data.units,dt)
	Stability.configure(data.units,dt)
	assert(catalog_error(data).is_empty(),catalog_error(data))

static func catalog_error(data:Dictionary) -> String:
	var units:Array=data.units
	if units.size()!=Eras.TOTAL: return "Unexpected era catalogue size"
	for i in units.size():
		var m:Dictionary=units[i]
		if m.sku!=i or m.id!=i%Eras.COUNT or Eras.sku(m.id,m.era,m.nato)!=i: return "Invalid SKU at %d"%i
		if m.k<0 or m.k>=data.mobility.size() or m.k>=data.amphib.size(): return "Unknown role at %d"%i
		if m.price<=0 or m.hp<=0: return "Invalid cost or strength at %d"%i
	for kit in data.formations:
		if kit.kinds.size()!=Group.LIMIT: return "Invalid formation size"
		for sku in kit.kinds:
			if sku<0 or sku>=units.size(): return "Invalid formation SKU %d"%sku
	return ""
