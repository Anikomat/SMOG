extends RefCounted
## The selector keeps only compact previews. Re-read and validate the actual map
## on launch, including after the same generation slot was used again.
const Maps=preload("res://sim/map_catalog.gd")
const SIDE:=348
var cards:Array[Dictionary]=[]
var selected:=0
var confirming:=false
var last_error:=""
var presets:={} # immutable only for this match, never cache user slots

func open(ui,focus:=""):
	var current:String=focus if not focus.is_empty() else ui.map_folder
	cards.clear()
	selected=0
	confirming=false
	last_error=""
	var dirs:=[]
	for row in Maps.presets: dirs.append(Maps.folder(row.id))
	for slot in Maps.SLOTS:
		var path:String=ui.profile_dir.path_join(slot)
		if FileAccess.file_exists(path+"/map.json"): dirs.append(path)
	for path:String in dirs:
		var baked:=not Maps.at(path).is_empty()
		var card:Dictionary
		if baked and presets.has(path): card=presets[path]
		else:
			card=Maps.preview(path,ui.field.volume!=null)
			if baked and not card.has("error"): presets[path]=card
		if card.has("error"):
			var key:String=Maps.at(path).get("title",path.get_file())
			last_error=key+" · "+str(card.error)
			continue
		if current==path: selected=cards.size()
		cards.append(card)
	load_image()

static func landmarks(image:Image,info:Dictionary):
	var edge:=Rect2i(Vector2i.ZERO,image.get_size())
	var ratio:=float(image.get_width())/float(info.extent)
	var shadow:=Color("1a282e")
	for group in ["roofs","tanks","decks"]:
		for bounds:Vector4 in info[group]:
			var center:=Vector2(bounds.x,bounds.y)*ratio
			var size:=(Vector2(bounds.z,bounds.w)*ratio).round().maxf(2.)
			var box:=Rect2i(Vector2i((center-size*.5).round()),Vector2i(size))
			if group=="tanks":
				var radius:=size.x*.5
				var clipped:=box.grow(1).intersection(edge)
				for y in range(clipped.position.y,clipped.end.y):
					for x in range(clipped.position.x,clipped.end.x):
						var d:=center.distance_to(Vector2(x+.5,y+.5))
						if d<=radius+1.: image.set_pixel(x,y,Color("efcd8a") if d<radius-.35 else shadow)
			else:
				var outer:=box.grow(1).intersection(edge)
				var inset:=box.intersection(edge)
				if not inset.has_area(): continue
				image.fill_rect(outer,shadow)
				image.fill_rect(inset,Color("a6caa9") if group=="roofs" else Color("f3db9b"))
				if group=="decks" and inset.size.y>=4: image.fill_rect(inset.grow_individual(0,-1,0,-1),Color("55535a"))

func load_image():
	if cards.is_empty(): return
	var info:=cards[selected]
	if info.has("texture"): return
	var image:=Image.new()
	if image.load(info.image)==OK:
		image.resize(SIDE*2,SIDE*2,Image.INTERPOLATE_LANCZOS)
		landmarks(image,info)
		image.resize(SIDE,SIDE,Image.INTERPOLATE_BILINEAR)
		info.texture=ImageTexture.create_from_image(image)
	else:
		last_error="无法读取地图预览"
		info.texture=null

func choose(i:int):
	if i<0 or i>=cards.size(): return
	selected=i
	confirming=false
	load_image()

func launch(ui):
	if cards.is_empty() or not cards[selected].get("texture"): return
	if not confirming and (ui.live or ui.frame.money<ui.frame.opening or ui.frame.groups.size()>2):
		confirming=true
		return
	ui.load_battle(cards[selected].folder)

func draw(ui):
	if cards.is_empty():
		ui.label(310,250,"战场不可用   "+last_error,ui.GOLD)
		return
	var focus:=cards[selected]
	ui.label(310,221,"战场列表   %02d"%cards.size(),ui.DIM)
	ui.label(578,221,"边长",ui.DIM)
	ui.label(656,221,"据点",ui.DIM)
	var pitch:=mini(46, floori(363.0/cards.size()))
	for i in cards.size():
		var card:=cards[i]
		var y:=233+i*pitch
		var baseline:=y+floori(pitch*.5)+2
		var area:=Rect2(310,y,382,pitch-5)
		var accent:Color=ui.GOLD if i==selected else (ui.CYAN if area.has_point(ui.cursor) else ui.DIM)
		ui.box(area,Color("163b49") if i==selected else ui.PANEL,accent)
		ui.buttons.append([area,"map_choice",i])
		ui.label(320,baseline,"%02d"%(i+1),accent)
		ui.label(348,baseline,card.title,ui.GOLD if i==selected else ui.LIGHT)
		if card.folder==ui.map_folder: ui.label(525,baseline,"当前",ui.GREEN)
		ui.label(592,baseline,"%d km"%card.km,accent)
		ui.label(663,baseline,str(card.points.size()),accent)
	var origin:=Vector2(750,232)
	ui.box(Rect2(origin-Vector2.ONE*3,Vector2.ONE*(SIDE+6)),ui.INK,ui.CYAN)
	if focus.get("texture"): ui.draw_texture_rect(focus.texture,Rect2(origin,Vector2.ONE*SIDE),false)
	var ratio:=float(SIDE-1)/float(focus.extent)
	for i in focus.points.size():
		var data:Dictionary=focus.rules[i]
		if not data.mask: continue
		var p:Array=focus.points[i]
		var at:=origin+Vector2(p[0],p[1])*ratio
		var color:Color=[ui.BLUE,ui.RED,ui.GOLD][int(p[2])]
		ui.box(Rect2(at-Vector2(8,9),Vector2(17,19)),ui.INK,color)
		ui.label(at.x-3,at.y+5,data.id,color)
	for team in 2:
		for p in focus.entries[team]:
			var at:=origin+Vector2(p[0],p[1])*ratio
			ui.pixel_block(Rect2(at-Vector2(6,9),Vector2(12,18)),ui.INK)
			ui.pixel_block(Rect2(at-Vector2(3,7),Vector2(6,14)),ui.RED if team else ui.CYAN)
	ui.label(749,607,"■  我方",ui.BLUE)
	ui.label(837,607,"■  敌方",ui.RED)
	ui.label(924,607,"■  中立",ui.GOLD)
	ui.label(1005,607,"▌  入口",ui.LIGHT)
	ui.label(311,622,focus.title,ui.CYAN,24)
	ui.label(311,650,focus.brief,ui.LIGHT)
	ui.label(749,642,"%s    %d × %d km    目标 %d 分"%["雪地" if focus.cold else "温带",focus.km,focus.km,focus.target],ui.LIGHT)
	var duration:int=ui.frame.time_limit/300
	ui.label(749,662,"种子 %d     %d 个据点    "%[focus.seed,focus.points.size()]+("%d 分钟"%duration if duration else "不限时"),ui.DIM)
	ui.pixel_block(Rect2(309,675,815,1),Color("2b5365"))
	var hint:="开局 $%d    收入 %.2f×    战场时间与天气可在 F6 调整"%[ui.frame.opening,ui.frame.income]
	if not last_error.is_empty(): hint=last_error
	if confirming: hint="将替换当前对局，已购部队不会保留。再次点击确认。"
	ui.label(311,713,hint,ui.GOLD if confirming or last_error!="" else ui.DIM)
	ui.btn(873,689,247,39,"确认新局" if confirming else "开始新局","map_start",0,true)
