extends Control
## Each prop has its own print surface, addressed in whole pixels.
const Main=preload("res://view/main.gd")
const Maps=Main.Maps
const Era=Main.Era
const Loadout=preload("res://sim/loadout.gd")
const FieldSkin=preload("res://view/console.gd")
const Style=preload("res://view/interface_style.gd")
const FACE=Style.FACE
const INK=Style.INK
const RULE=Style.RULE
const BLUE=Style.BLUE
const RED=Style.RED
const WHITE=Style.WHITE
const AMBER=Style.AMBER
const MUTED=Style.MUTED
const GREEN=Style.GREEN
const PAPER=Style.PAPER
const NAME_RECT:=Rect2(162,580,299,50)
const MID=HORIZONTAL_ALIGNMENT_CENTER
const RIGHT=HORIZONTAL_ALIGNMENT_RIGHT
var menu
var surface:String
var items:=[]
var hover:String
var sheets:={}

func _draw():
	items.clear()
	hover=menu.hover if surface==menu.focus() else ""
	match surface:
		"screen":
			rect(Rect2(Vector2.ZERO,size),Style.SCREEN)
			if menu.slide in ["settings","quit"]:project_options()
			else:draw_menu()
		"maps","deck":dossier()
		"terminal":terminal()

func rect(r:Rect2,c:Color,line:=0):
	draw_rect(Rect2(r.position.round(),r.size.round()),c,line==0,line if line else -1,false)

func stroke(a:Vector2,b:Vector2,color:Color,width:=2):
	draw_line(a.round(),b.round(),color,width,false)

func text(r:Rect2,s:String,scale:int,color:Color,align:=HORIZONTAL_ALIGNMENT_LEFT):
	# Scale the native one-bit strike by whole pixels, with no system fallback.
	var width=FACE.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
	while width*scale>r.size.x and scale>1:scale-=1
	if width*scale>r.size.x+1:menu.overflow[s]=[width*scale,r.size.x]
	var x=r.position.x
	if align==MID:x+=(r.size.x-width*scale)*.5
	if align==RIGHT:x+=r.size.x-width*scale
	var y=r.get_center().y+(FACE.get_ascent(12)-FACE.get_descent(12))*.5*scale
	draw_set_transform(Vector2(x,y).round(),0.,Vector2.ONE*scale)
	draw_string(FACE,Vector2.ZERO,s,HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)
	draw_set_transform(Vector2.ZERO)

func zone(r:Rect2,id:String,title:String):
	items.append([r,id,title])

func command(r:Rect2,id:String,s:String,on:=false):
	var tube:=surface=="terminal"
	var c:=GREEN if tube else WHITE
	if hover==id or on:
		c=AMBER if not tube else GREEN
		stroke(r.position+Vector2(7,7),Vector2(r.position.x+7,r.end.y-7),c,5)
	text(r,"["+s+"]",2,c,MID)
	zone(r,id,s)

func draw_menu():
	var x:=142
	var zoom:float=menu.user_scale
	draw_texture_rect(menu.logo,Rect2(x,69,489,129),false,WHITE)
	var titles=["单人遭遇战","局域网对战","出战编制","选项","退出游戏"]
	for i in titles.size():
		var r=Rect2(x-52,224+61*i+(18 if i>=3 else 0),355,60)
		var active:bool=menu.choice==i
		var color:=AMBER if active else WHITE
		if active:
			draw_texture_rect(menu.markers.symbols.run,Rect2(x-42,r.position.y+16,32,28),false,color)
		text(Rect2(x,r.position.y,301,60),titles[i],4 if zoom>1. else 3,color)
		zone(r,"main"+str(i),titles[i])

func project_options():
	var settings:bool=menu.slide=="settings"
	var x:=84
	draw_texture_rect(menu.logo,Rect2(x,72,326,86),false,WHITE)
	text(Rect2(435,78,320,74),"选项" if settings else "退出游戏",3,WHITE,RIGHT)
	stroke(Vector2(x,185),Vector2(756,185),MUTED,3)
	if not settings:
		text(Rect2(x,245,668,74),"确认退出游戏？",3,WHITE,MID)
		command(Rect2(168,412,215,71),"back","取消")
		command(Rect2(462,412,215,71),"confirm","退出",true)
		return
	for i in 3:
		text(Rect2(x,223+i*85,265,61),["菜单缩放","显示模式","扫描纹"][i],3,WHITE)
		var v:float=[1.,1.15,1.25][i]
		command(Rect2(358+138*i,223,129,61),"scale"+str(i),str(roundi(v*100))+"%",is_equal_approx(menu.user_scale,v))
	command(Rect2(365,308,390,61),"full","全屏" if menu.display.full(get_window()) else "窗口")
	command(Rect2(365,393,390,61),"scan","开" if menu.scanlines else "关",menu.scanlines)
	stroke(Vector2(x,487),Vector2(756,487),MUTED)
	command(Rect2(534,504,224,58),"back","返回")

func terminal():
	var lan=menu.lan
	rect(Rect2(Vector2.ZERO,size),Color("041411"))
	var faint:=Color("6aaf8f")
	text(Rect2(60,51,490,60),"局域网   "+("2 v 2" if lan.allies else "1 v 1"),3,GREEN)
	text(Rect2(570,52,244,60),"TCP "+str(lan.Link.PORT),2,faint,RIGHT)
	stroke(Vector2(60,128),Vector2(816,128),faint)
	text(Rect2(60,144,750,52),"战场       "+Maps.presets[menu.map_id].title,2,GREEN)
	text(Rect2(60,214,190,56),"本机地址",2,GREEN)
	if lan.ips.is_empty():text(Rect2(240,214,560,56),"未连接",2,faint)
	else:
		command(Rect2(218,214,348,56),"ip",lan.ips[0])
		if lan.ips.size()>1:command(Rect2(620,214,194,56),"next_ip","下一项")
	if not lan.link:
		text(Rect2(60,284,180,56),"房主地址",2,GREEN)
		text(Rect2(240,284,356,56),Main.LanRoom.address+"_",3,GREEN)
		command(Rect2(620,284,194,56),"clear","清空")
		command(Rect2(60,377,204,60),"host","创建房间")
		command(Rect2(288,377,282,60),"allies","AI 队友 "+("开" if lan.allies else "关"),lan.allies)
		command(Rect2(600,377,210,60),"join","加入房间")
	text(Rect2(60,459,758,60),lan.status,2,GREEN)
	stroke(Vector2(60,535),Vector2(816,535),faint)
	command(Rect2(557,554,259,62),"back","取消连接" if lan.link else "返回")

# The wax pencil circles and ticks are drawn as broken straight strokes.
func ring(at:Vector2,rad:Vector2,c:Color,thick:=5):
	var prev:=at+Vector2(rad.x,-3)
	for i in range(1,24):
		var t:=TAU*i/21.
		var pt:=at+Vector2(cos(t),sin(t))*rad+Vector2(sin(t*4.),cos(t*3.))*1.8
		pt.y-=.068*(pt.x-at.x)
		stroke(prev,pt,c,thick)
		prev=pt

func paper(r:Rect2,color:Color):
	rect(Rect2(r.position+Vector2(9,10),r.size),Color("252118"))
	rect(Rect2(r.position+Vector2(5,5),r.size),Color("ac9a70"))
	rect(r,color)
	rect(Rect2(r.position,Vector2(r.size.x,3)),Color("f1e2b6"))

func dossier():
	var maps:=surface=="maps"
	var m=Maps.presets[menu.map_id]
	var n:int=menu.map_id if maps else menu.faction
	var count:int=Maps.presets.size() if maps else 0
	var cloth:=Style.CLOTH if maps else Color("3b4a45")
	rect(Rect2(0,0,1600,1000),cloth)
	for i in range(10,1590,17):
		for y in [12,984]:rect(Rect2(i,y,10,2),Color("b3a47c"))
	for x in [11,523,582,1588]:
		for i in range(17,984,17):rect(Rect2(x,i,2,10),Color("ab9c74"))
	# The index rides underneath a steel spring clip.
	rect(Rect2(26,39,485,921),Color("a48452"))
	paper(Rect2(43,53,451,882),PAPER)
	for y in [132,344,562,771,893]:
		draw_circle(Vector2(63,y),9,Color("a98e5e"))
		draw_circle(Vector2(62,y),7,Color("53452f"))
	text(Rect2(91,110,228,62),"战场索引" if maps else "装备类型",3,INK)
	text(Rect2(316,114,150,54),"M-%02d"%(n+1) if maps else "",3,RED,RIGHT)
	rect(Rect2(88,179,377,5),INK)
	rect(Rect2(88,188,377,2),INK)
	var pitch:=64
	for i in count:
		var y:=197+pitch*i
		var r:=Rect2(79,y,395,pitch)
		var id:="map"+str(i)
		var title:String=Maps.presets[i].title
		var on:bool=n==i
		if hover==id:rect(Rect2(88,y+8,376,pitch-13),Color("d0b376"))
		text(Rect2(98,y,63,pitch),"%02d"%(i+1),2,INK,MID)
		text(Rect2(178,y,279,pitch),title,4 if menu.user_scale>1. else 3,RED if on else INK)
		rect(Rect2(89,y+pitch-1,375,2),RULE)
		if on:
			ring(Vector2(129,y+pitch/2),Vector2(38,22),RED)
			var edge:=178+title.length()*(48 if menu.user_scale>1. else 36)
			stroke(Vector2(174,y+pitch/2+27),Vector2(edge+12,y+pitch/2+24),RED,4)
		zone(r,id,title)
	if not maps:deck_index()
	rect(Rect2(87,720,377,4),INK)
	var swap_label:String=menu.deck.name() if maps else m.title
	text(Rect2(90,727,267,73),swap_label,3,RED if hover=="swap" else BLUE)
	zone(Rect2(81,724,389,79),"swap",swap_label)
	rect(Rect2(87,805,377,2),RULE)
	text(Rect2(86,833,116,75),"返回",3,RED if hover=="back" else INK)
	zone(Rect2(76,819,133,101),"back","返回")
	var stamp:=Rect2(224,830,233,76)
	rect(stamp,RED,6)
	rect(stamp.grow(-8),RED,2)
	if hover=="go":rect(stamp.grow(-8),RED)
	text(stamp,"进入战场",3,PAPER if hover=="go" else RED,MID)
	zone(stamp,"go","进入战场")
	if maps:chart(m)
	else:equipment()


func chart(m):
	if not m.id in sheets:
		var folder="res://assets/"+(m.folder+"/" if m.folder else "")
		var img=Image.load_from_file(folder+"lod/top.png")
		Style.lithograph(img)
		var raw=JSON.parse_string(FileAccess.get_file_as_string(folder+("map.json" if m.folder else "scenario.json")))
		sheets[m.id]=[ImageTexture.create_from_image(img),raw.get("extent",1600),raw.points,Maps.chart_geometry(raw)]
	var data=sheets[m.id]
	var dim:float=data[1]
	paper(Rect2(601,26,965,940),Color("ecdcb3"))
	var area:=Rect2(648,62,864,864)
	draw_texture_rect(data[0],area,false)
	rect(area.grow(2),INK,3)
	rect(area.grow(9),INK,2)
	for i in 9:
		var a:=int(area.position.x)+i*108
		var b:=int(area.position.y)+i*108
		var line:=Color("38433d85")
		rect(Rect2(a,54,2,880),line)
		rect(Rect2(639,b,882,2),line)
		if i<8:
			text(Rect2(a,26,108,26),"%02d"%(i+1),2,INK,MID)
			text(Rect2(605,b,33,108),String.chr(65+i),2,INK,MID)
		for j in (4 if i<8 else 0):
			rect(Rect2(a+j*27,912,3,13),INK)
			rect(Rect2(1497,b+j*27,14,3),INK)
	for i in data[2].size():
		var pt=data[2][i]
		var spot:Vector2=(area.position+Vector2(pt[0],pt[1])/dim*area.size).round()
		var tint:Color=[BLUE,RED,INK][int(pt[2])]
		var tag:=Rect2(spot-Vector2(24,24),Vector2(48,48))
		Main.SectorOverlay.chart(self,data[3].outlines[i],spot,area.size.x/dim,tint,3.)
		text(tag,String.chr(65+i),3,tint,MID)
	for entry in data[3].gates:
		Main.SectorOverlay.chart(self,data[3].gates[entry],area.position,area.size.x/dim,BLUE if entry.x<dim*.5 else RED,3.)
	# One kilometre or half a kilometre depending on the map extent.
	var km:=Maps.Pace.map_km(dim*Maps.Terrain.FIELD_SCALE)
	var step_m:=1000 if km>=4. else 500
	var span:=roundi(area.size.x*step_m/(km*1000.))
	var scale_rect:=Rect2(671,861,span+123,44)
	rect(scale_rect,PAPER)
	for j in 4:
		var r:=Rect2(684+floori(j*span/4.),876,ceili(span/4.),14)
		rect(r,INK,2 if j%2 else 0)
	text(Rect2(694+span,861,95,44),str(step_m)+"m",2,INK)
	rect(Rect2(674,86,53,91),PAPER)
	text(Rect2(674,89,53,30),"N",2,INK,MID)
	draw_colored_polygon(PackedVector2Array([Vector2(700,121),Vector2(718,170),Vector2(700,158),Vector2(683,170)]),INK)
	for i in 3:
		var x:=1051+i*148
		var color:Color=[BLUE,RED,INK][i]
		rect(Rect2(x,875,143,36),PAPER)
		ring(Vector2(x+22,893),Vector2(11,10),color,4)
		text(Rect2(x+45,875,98,36),["我方","敌方","中立"][i],2,color)
	text(Rect2(647,937,500,27),"%s x %s km"%[str(km),str(km)],2,INK)
	text(Rect2(995,937,520,27),"%d min    $%d"%[Maps.TIME_LIMIT/300,Main.Battle.OPENING_DEFAULT],2,INK,RIGHT)

func deck_index():
	var d=menu.deck
	for i in menu.Deck.FACTIONS.size():
		var id:="faction"+str(i)
		var r:=Rect2(89+i*126,202,119,60)
		var on:bool=menu.faction==i
		if hover==id:rect(r,Style.HOVER)
		text(r,menu.Deck.FACTIONS[i],3,RED if on else INK,MID)
		if on:ring(r.get_center(),Vector2(52,26),RED,4)
		zone(r,id,menu.Deck.FACTIONS[i])
	rect(Rect2(88,271,377,2),RULE)
	text(Rect2(92,276,115,62),"装备年代",2,INK)
	for i in 3:
		var id:="era"+str(i)
		var r:=Rect2(212+i*85,276,85,62)
		var on:bool=menu.era==i
		text(r,Era.LABELS[i],3,RED if on or hover==id else INK,MID)
		if on:ring(r.get_center(),Vector2(37,24),RED,4)
		zone(r,id,Era.LABELS[i])
	rect(Rect2(88,344,377,4),INK)
	text(Rect2(92,351,145,46),"配置档案",2,INK)
	text(Rect2(235,351,224,46),d.notice,2,RED,RIGHT)
	for i in menu.Deck.FILES:
		var id:="file"+str(i)
		var r:=Rect2(90,397+i*43,372,42)
		var on:bool=i==d.file_id
		if hover==id or on:rect(r,Style.HOVER if hover==id else Color("daca9e"))
		var tint:=RED if on else BLUE
		var label:String=d.saved[i].name if d.saved.has(i) else "空"
		var y:=int(r.position.y)
		text(Rect2(96,y,53,42),"%02d"%(i+1),2,tint,MID)
		if on:ring(Vector2(122,y+21),Vector2(24,17),RED,3)
		text(Rect2(164,y,241,42),label,2,tint if d.saved.has(i) else RULE)
		if d.saved.has(i):
			var count:int=menu.Deck.SIZE-d.saved[i].cards.count(-1)
			text(Rect2(406,y,47,42),"%02d"%count,2,tint,RIGHT)
		rect(Rect2(90,y+42,372,1),RULE)
		zone(r,id,label)
	text(Rect2(92,581,66,48),"名称",2,BLUE)
	rect(NAME_RECT,Color("f3e6c6"))
	rect(NAME_RECT,RED if menu.editing or hover=="name" else RULE,2)
	var label:String=menu.editor.text if menu.editing else d.title
	if menu.editing:
		var index:int=menu.editor.caret_column
		var x:=int(NAME_RECT.position.x)+10
		var caret:=x+roundi(FACE.get_string_size(label.left(index),HORIZONTAL_ALIGNMENT_LEFT,-1,12).x*2.)
		if menu.editor.has_selection():
			var begin:int=menu.editor.get_selection_from_column()
			var end:int=menu.editor.get_selection_to_column()
			var a:=roundi(FACE.get_string_size(label.left(begin),HORIZONTAL_ALIGNMENT_LEFT,-1,12).x*2.)
			var b:=roundi(FACE.get_string_size(label.left(end),HORIZONTAL_ALIGNMENT_LEFT,-1,12).x*2.)
			rect(Rect2(x+a,590,b-a,30),Style.HOVER)
		else:rect(Rect2(caret,590,3,29),RED)
	text(NAME_RECT.grow(-10),label if not label.is_empty() or menu.editing else "输入档案名",2,INK if label!="" else RULE)
	zone(NAME_RECT,"name","名称")
	for i in 2:
		var r:=Rect2(92+194*i,648,174,54)
		var id:String=["save","load"][i]
		var action:String=["保存","读取"][i]
		var tint:=BLUE if not i or d.saved.has(d.file_id) else RULE
		if hover==id:rect(r,Style.HOVER)
		rect(r,tint,3)
		text(r,action,3,tint,MID)
		zone(r,id,action)

func equipment():
	var d=menu.deck
	rect(Rect2(601,25,967,946),Color("222722"))
	text(Rect2(632,36,180,55),"出战槽位",3,PAPER)
	text(Rect2(806,38,150,54),"%02d / 24"%(24-d.cards.count(-1)),2,MUTED)
	var clear:=Rect2(1280,42,192,44)
	rect(clear,AMBER if hover=="remove" else PAPER,2)
	text(clear,"清空编制",2,AMBER if hover=="remove" else PAPER,MID)
	zone(clear,"remove","清空编制")
	var preview:=-1
	for i in menu.Deck.SIZE:
		var r:=Rect2(626+116*(i%8),104+107*(i/8),108,97)
		var id:="slot"+str(i)
		var lit:bool=hover==id or (i==d.selected and not d.dragging)
		var sku:int=d.cards[i]
		rect(r.grow(3),AMBER if lit else Color("625f50"),3 if lit else 1)
		if sku>=0 and not (d.dragging and d.source==id):
			equipment_card(r,sku)
		else:
			rect(r,Color("32382e"))
			text(r,"+",3,MUTED,MID)
		var tag:=Rect2(r.position,Vector2(32,25))
		rect(tag,AMBER if lit else INK)
		text(tag,"%02d"%(i+1),2,INK if lit else PAPER,MID)
		zone(r.grow(4),id,Loadout.model(menu.units,sku).name if sku>=0 else "空")
		if id==hover:preview=sku
	paper(Rect2(616,436,934,516),PAPER)
	text(Rect2(641,442,264,56),"装备目录",3,INK)
	text(Rect2(1139,442,385,56),menu.Deck.FACTIONS[menu.faction]+"   "+Era.LABELS[menu.era],3,BLUE,RIGHT)
	rect(Rect2(639,501,885,3),INK)
	for i in 2:
		var tab:=Rect2(836+120*i,450,108,40)
		var key:String=["land","air"][i]
		var active:bool=menu.air_catalogue==(i==1)
		var ink:=RED if active else BLUE
		if hover==key:rect(tab,Style.HOVER)
		rect(tab,ink,3 if active else 1)
		var label:String=["地面","航空"][i]
		text(tab,label,2,ink,MID)
		zone(tab,key,label)
	var entries:Array=menu.Deck.catalogue(menu.era,menu.faction,menu.air_catalogue)
	if entries.is_empty():
		text(Rect2(639,661,885,80),"暂无装备",3,RULE,MID)
	else:
		for i in entries.size():
			var sku:int=entries[i]
			var id:="unit"+str(sku)
			var r:=Rect2(637+128*(i%7),524+139*(i/7),120,113)
			var at:int=d.cards.find(sku)
			equipment_card(r,sku)
			if at>=0:
				var tag:=Rect2(r.position,Vector2(32,25))
				rect(tag,BLUE)
				text(tag,"%02d"%(at+1),2,WHITE,MID)
			if hover==id:
				rect(r.grow(2),RED,4)
				preview=sku
			zone(r,id,Loadout.model(menu.units,sku).name)
	if d.dragging:
		var r:=Rect2(d.pointer.round()-Vector2(60,56),Vector2(120,113))
		rect(r.grow(5),AMBER)
		equipment_card(r,d.held_sku())
	elif preview>=0 and d.source.is_empty() and not menu.editing:
		datasheet(Loadout.model(menu.units,preview))

func equipment_card(r:Rect2,sku:int):
	var model:Dictionary=Loadout.model(menu.units,sku)
	rect(Rect2(r.position+Vector2(2,3),r.size),Color("151712"))
	rect(r,Color("f2e8ce"))
	var image:=Rect2(r.position,Vector2(r.size.x,mini(82,int(r.size.y)-30)))
	if model.id==FieldSkin.PER_ERA and not model.nato:
		FieldSkin.Bomber.portrait(self,image,model.era)
	else:
		var src:=FieldSkin.portrait_source(model.era,model.id,true,model.nato)
		src.position+=((src.size-image.size)*.5).floor()
		src.size=image.size
		draw_texture_rect_region(FieldSkin.NATO if model.nato else FieldSkin.PORTRAITS,image,src,Color("eee3ca"))
	text(Rect2(r.position.x,image.end.y,r.size.x,r.end.y-image.end.y),model.name,2,INK,MID)
	var price:="$%d"%model.price
	var width:=price.length()*12+8
	var tag:=Rect2(r.end.x-width,r.position.y,width,25)
	rect(tag,INK)
	text(tag,price,2,AMBER,MID)

func datasheet(t:Dictionary):
	var pace=Main.Battle.Pace
	paper(Rect2(67,106,419,603),Color("f1e4bf"))
	rect(Rect2(77,116,399,583),RULE,2)
	text(Rect2(94,126,255,53),t.name,3,INK)
	text(Rect2(342,126,116,53),"$%d"%t.price,3,RED,RIGHT)
	rect(Rect2(93,182,365,3),INK)
	var fixed:bool=t.id>=Era.COUNT
	var size_text:="4 架" if fixed else "%d 人"%t.seats
	text(Rect2(94,190,360,37),Era.LABELS[t.era]+"    "+t.role+"    "+size_text,2,BLUE)
	var note:String=t.note
	for i in 2:
		text(Rect2(94,232+30*i,366,30),note.substr(i*15,15),2,INK)
	rect(Rect2(93,303,365,2),RULE)
	if fixed:
		var specs:=[
			"巡航 %d km/h"%roundi(t.speed*3.6),
			"飞行高度 %d m"%t.alt,
			"对空探测 %d m"%roundi(pace.metres(t.sensor)),
			"对地探测 %d m"%roundi(pace.metres(t.ground_sight)),
			"导弹 %d    炸弹 %d"%[t.missiles,t.bombs],
			"热诱弹 %d    整备 %d s"%[t.flares,t.service],
			"补机 $%d / 架"%Loadout.Air.spare(t)]
		for i in specs.size():text(Rect2(94,318+51*i,365,41),specs[i],2,BLUE if i==6 else INK)
		return
	var info:=[
		"生命 %d    视野 %d m"%[t.hp,roundi(pace.metres(t.sight))],
		"速度 %.1f km/h"%pace.kmh(t.speed),
		"装甲 前%d 侧%d 后%d 顶%d"%[t.armour[0],t.armour[1],t.armour[2],t.armour[3]]]
	if t.k==5:info[1]+="   载量 %d"%t.cargo
	if t.k==0:info[2]="肩射 %s   射高 %d m"%[t.manpads.name,t.manpads.ceiling]
	for i in info.size():text(Rect2(94,315+35*i,365,35),info[i],2,INK)
	rect(Rect2(93,428,365,2),RULE)
	var pitch:=mini(82,252/maxi(1,t.weapons.size()))
	for i in t.weapons.size():
		var w:Dictionary=t.weapons[i]
		var y:int=437+pitch*i
		text(Rect2(94,y,365,30),w.name,2,BLUE)
		var span:="%d m"%roundi(pace.metres(w.range))
		if w.min>0:span="%d-"%roundi(pace.metres(w.min))+span
		text(Rect2(94,y+30,365,30),"射程 "+span+"  周期 %.2f s"%w.cycle,2,INK)
	if t.weapons.is_empty():text(Rect2(94,448,365,38),"无武装",2,RULE)
