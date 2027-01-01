extends RefCounted
## Each slot owns a catalogue SKU. Neither the browser filters nor the
## selected file are part of the order sent to the battlefield.
const Era=preload("res://sim/eras.gd")
const Loadout=preload("res://sim/loadout.gd")
const SIZE:=Loadout.SIZE
const FILES:=4
const EMPTY:=-1
const MAX_NAME:=10
const FACTIONS:=["北约","华约","其它"]
const NATO:=0
const WARSAW:=1
const CATALOGUE:=[0,6,7,1,8,9,2,10,11,3,12,13,16,4,14,15,19,20,5,17]

static func catalogue(era:int,faction:int,air:bool) -> Array:
	var out:=[]
	if faction not in [WARSAW,NATO]:return out
	for role in ([Loadout.Air.HIND] if air else CATALOGUE):
		out.append(Era.sku(role,era,faction==NATO))
	if air:
		for kind in Loadout.Air.JETS.size():out.append(Loadout.aircraft(kind,era,faction==NATO))
	return out
const STARTER:=[0,1,2,7,11,3,4,19,20,5,8,18]
var cards:Array=[]
var selected:=0
var file_id:=0
var saved:={}
var title:=""
var notice:=""
var path:String
var source:=""
var origin:=Vector2.ZERO
var pointer:=Vector2.ZERO
var dragging:=false

static func initial() -> Array:
	var result:=STARTER.duplicate()
	while result.size()<SIZE: result.append(EMPTY)
	return result

static func valid(slots:Variant) -> bool:
	return Loadout.valid(slots)

func _init():
	cards=initial()

func open(folder:String):
	path=folder.path_join("decks.cfg")
	saved.clear()
	var cfg:=ConfigFile.new()
	if cfg.load(path)!=OK: return
	for i in FILES:
		var section:=str(i)
		var slots=cfg.get_value(section,"skus",[])
		# Legacy files held twelve role IDs and one shared era.
		if not cfg.has_section_key(section,"skus"):
			var old=cfg.get_value(section,"cards",[])
			var era=cfg.get_value(section,"era",-1)
			if not old is Array or old.size()!=12 or not era is int or era not in [0,1,2]: continue
			for role in old:
				if not role is int or role<EMPTY or role>=Era.COUNT: break
				slots.append(EMPTY if role==EMPTY else Era.sku(role,era))
			if slots.size()!=12: continue
			while slots.size()<SIZE: slots.append(EMPTY)
		if valid(slots):
			var label=str(cfg.get_value(section,"name","档案 %02d"%(i+1))).left(MAX_NAME)
			saved[i]={"cards":slots,"name":label}
	var draft=cfg.get_value("working","skus",[])
	if valid(draft): cards=draft
	var last=cfg.get_value("working","file",0)
	select_file(last if last is int and last>=0 and last<FILES else 0)

func select_file(index:int):
	file_id=index
	title=saved[index].name if saved.has(index) else ""
	notice=""

func write(store_file:=false) -> bool:
	# The working sheet is separate from all four explicit snapshots.
	var cfg:=ConfigFile.new()
	if FileAccess.file_exists(path) and cfg.load(path)!=OK:
		notice="档案损坏"
		return false
	cfg.set_value("working","skus",cards)
	cfg.set_value("working","file",file_id)
	var label:=title.strip_edges().left(MAX_NAME)
	if store_file:
		if label.is_empty(): label="档案 %02d"%(file_id+1)
		var section:=str(file_id)
		if cfg.has_section(section): cfg.erase_section(section)
		cfg.set_value(section,"skus",cards)
		cfg.set_value(section,"name",label)
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir())!=OK or cfg.save(path+".tmp")!=OK or DirAccess.rename_absolute(path+".tmp",path)!=OK:
		notice="保存失败"
		return false
	if store_file:
		title=label
		saved[file_id]={"cards":cards.duplicate(),"name":title}
		notice="已保存 %02d"%(file_id+1)
	return true

func save():
	write(true)

func restore():
	if not saved.has(file_id):
		notice="空档"
		return
	cards=saved[file_id].cards.duplicate()
	title=saved[file_id].name
	selected=0
	notice="已读取 %02d"%(file_id+1)
	write()

func name() -> String:
	if saved.has(file_id) and saved[file_id].cards==cards: return saved[file_id].name
	for i in saved:
		if saved[i].cards==cards: return saved[i].name
	return "出战编制"

func edited():
	notice="未保存"
	write()

func clear_all():
	cancel()
	cards.fill(EMPTY)
	selected=0
	edited()

func clear_slot(index:int):
	selected=index
	if cards[index]==EMPTY:return
	cards[index]=EMPTY
	edited()

func cancel():
	source=""
	dragging=false

func held_sku() -> int:
	if source.begins_with("slot"): return cards[int(source.trim_prefix("slot"))]
	return int(source.trim_prefix("unit"))

func release(target:String):
	var index:=-1
	if target.begins_with("slot"):
		index=int(target.trim_prefix("slot"))
	elif target==source and source.begins_with("unit") and not dragging:
		index=selected
	if index>=0:
		selected=index
		if dragging or source.begins_with("unit"):
			var sku:=held_sku()
			if source.begins_with("slot"):
				cards[int(source.trim_prefix("slot"))]=cards[index]
			cards[index]=sku
			edited()
	cancel()
