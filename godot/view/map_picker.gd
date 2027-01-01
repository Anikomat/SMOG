extends RefCounted
## The selector keeps only compact previews. Re-read and validate the actual map
## on launch, including after the same generation slot was used again.
const Print=preload("res://view/interface_style.gd")
const Overlay=preload("res://view/sector_overlay.gd")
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
	var shadow:=Color("524e3c")
	for group in ["roofs","tanks","decks"]:
		for bounds:Vector4 in info[group]:
			var center:=Vector2(bounds.x,bounds.y)*ratio
			var size:=(Vector2(bounds.z,bounds.w)*ratio).round().maxf(1. if group=="roofs" else 2.)
			var box:=Rect2i(Vector2i((center-size*.5).round()),Vector2i(size))
			if group=="roofs":
				# Building footprints at chart scale, without a per-building halo.
				var roof:=box.intersection(edge)
				if roof.has_area():image.fill_rect(roof,Color("827562"))
			elif group=="tanks":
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
				image.fill_rect(inset,Color("f3db9b"))
				if inset.size.y>=4: image.fill_rect(inset.grow_individual(0,-1,0,-1),Color("55535a"))

func load_image():
	if cards.is_empty(): return
	var info:=cards[selected]
	if info.has("texture"): return
	var image:=Image.new()
	if image.load(info.image)==OK:
		Print.lithograph(image,SIDE)
		landmarks(image,info)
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
		ui.label(310,250,"战场不可用   "+last_error,Print.RED)
		return
	var focus:=cards[selected]
	ui.label(310,224,"战场索引   %02d"%cards.size(),Print.SHADE)
	ui.label(578,224,"边长",Print.SHADE)
	ui.label(656,224,"据点",Print.SHADE)
	ui.pixel_block(Rect2(310,230,379,2),Print.INK)
	var pitch:=mini(46,floori(363.0/cards.size()))
	for i in cards.size():
		var card:=cards[i]
		var y:=235+i*pitch
		var baseline:=y+floori(pitch*.5)+3
		var area:=Rect2(310,y,382,pitch-3)
		var accent:Color=Print.RED if i==selected else Print.INK
		if area.has_point(ui.cursor):ui.pixel_block(area,Print.HOVER)
		ui.buttons.append([area,"map_choice",i])
		if i==selected:ui.skin.circle(ui,Vector2(326,baseline-4),Vector2(15,11),Print.RED)
		ui.label(320,baseline,"%02d"%(i+1),accent)
		ui.label(352,baseline,card.title,accent,12,164)
		if card.folder==ui.map_folder:ui.label(525,baseline,"当前",Print.BLUE)
		ui.label(583,baseline,"%d km"%card.km,accent)
		ui.label(665,baseline,str(card.points.size()),accent)
		ui.pixel_block(Rect2(310,y+pitch-3,379,1),Print.RULE)
	var origin:=Vector2(760,224)
	ui.pixel_block(Rect2(origin-Vector2.ONE*4,Vector2.ONE*(SIDE+8)),Print.INK,false,2)
	if focus.get("texture"):ui.draw_texture_rect(focus.texture,Rect2(origin,Vector2.ONE*SIDE),false)
	for i in range(1,8):
		var d:=floorf(i*SIDE/8.)
		ui.pixel_block(Rect2(origin+Vector2(d,0),Vector2(1,SIDE)),Color(Print.INK,.3))
		ui.pixel_block(Rect2(origin+Vector2(0,d),Vector2(SIDE,1)),Color(Print.INK,.3))
	var ratio:=float(SIDE-1)/float(focus.extent)
	for i in focus.points.size():
		var data:Dictionary=focus.rules[i]
		if not data.mask:continue
		var p:Array=focus.points[i]
		var at:Vector2=(origin+Vector2(p[0],p[1])*ratio).round()
		var color:Color=[Print.BLUE,Print.RED,Print.INK][int(p[2])]
		Overlay.chart(ui,focus.sectors.outlines[i],at,ratio,color,1.5)
		ui.label(at.x-2,at.y+5,data.id,Print.PAPER)
		ui.label(at.x-3,at.y+4,data.id,color)
	for team in 2:
		for p in focus.entries[team]:
			var edge:=Vector2(p[0],p[1])
			Overlay.chart(ui,focus.sectors.gates[edge],origin,ratio,Print.RED if team else Print.BLUE,1.5)
	for i in 4:
		ui.label(762+i*89,600,["■ 我方","■ 敌方","■ 中立","▌ 入口"][i],[Print.BLUE,Print.RED,Print.INK,Print.INK][i])
	ui.label(311,631,focus.title,Print.BLUE,24,374)
	ui.label(311,658,"开局 $%d    收入 %.2f×"%[ui.frame.opening,ui.frame.income],Print.INK)
	ui.label(759,632,"%s    %d × %d km    目标 %d 分"%["雪地" if focus.cold else "温带",focus.km,focus.km,focus.target],Print.INK)
	var duration:int=ui.frame.time_limit/300
	ui.label(759,658,"种子 %d     %d 个据点    "%[focus.seed,focus.points.size()]+("%d 分钟"%duration if duration else "不限时"),Print.SHADE)
	ui.pixel_block(Rect2(309,675,381,2),Print.INK)
	ui.pixel_block(Rect2(758,675,352,2),Print.INK)
	var hint:=last_error
	if confirming:hint="将替换当前对局，已购部队不会保留。再次点击确认。"
	ui.label(311,710,hint,Print.RED,12,379)
	ui.skin.stamp(ui,Rect2(873,689,247,39),"确认新局" if confirming else "开始新局","map_start",0,true)
