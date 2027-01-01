extends SceneTree
## Standalone art review. Runs outside the game and never opens a saved deck.
const Studio=preload("res://tests/nato_studio.gd")
const West=preload("res://view/volume/expedition.gd")
const Catalog=preload("res://sim/nato.gd")
const Air=preload("res://sim/air_catalog.gd")
const OUT:="res://../outputs/SMOG-NATO/"
const ORDER:=[2,10,11,1,9,8,3,12,13,4,14,15,19,20,5,16,17,0,6,7,25,18,21,22,23,24]
const TITLES:=["步枪班","机械化步兵","主战坦克","轻型侦察","中型火炮","通用补给","机枪组","反坦克组","轮式步兵","重型机步","中型坦克","突击坦克","履带侦察","火力侦察","轻型火炮","重型火炮","履带补给","弹药运输","武装直升机","自行高炮","防空导弹","战斗机","截击机","攻击机","轰炸机","多地形车"]
const SECTIONS:={2:"01   装甲与侦察",4:"02   炮兵与防空",5:"03   战场后勤",0:"04   步兵与配车",18:"05   航空兵"}
const YEARS:=["1970s","1980s","1990s"]
const PAPER:=Color("e3e7db")
const LOW:=Color("90a6a4")
const GOLD:=Color("f1bb66")
const SEA:=Color("7ccdc7")
const BLACK:=Color("0f1b1e")
const RULE:=Color("34494b")
const AREA:=Rect2(283,0,1157,900)
var sheet:=Control.new()
var normal:=SystemFont.new()
var bold:=SystemFont.new()
var mono:=SystemFont.new()
var index:=0
var era:=2
var target:=2
var views:Array[Studio]=[]
var hits:=[]
var over:=-1
var spin:=false
var compare:=false
var low:=false
var action:=false
var angle:=.48
var yaw:=.654
var turn:=.0
var zoom:=1.
var heads:=6
var seconds:=.0
var dragging:=0
var failed:=false
var capture:=false

func _init():
	West.install()
	call_deferred("setup")

func setup():
	root.title="SMOG   /   北约装备检阅"
	root.window_input.connect(keys)
	root.content_scale_size=Vector2i(1440,900)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.min_size=Vector2i(896,560)
	normal.font_names=PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	bold.font_names=normal.font_names
	bold.font_weight=700
	mono.font_names=PackedStringArray(["Consolas","Cascadia Mono","DejaVu Sans Mono"])
	root.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet.draw.connect(paint)
	sheet.gui_input.connect(input)
	rebuild()
	capture="--shots" in OS.get_cmdline_user_args()
	if capture or "--check" in OS.get_cmdline_user_args(): await tour()

func model_name(id:int,year:int) -> String:
	if id==25: return "ATV 4×4"
	return Catalog.NAMES[id][year] if id<21 else Air.NATO_JETS[year][id-21]

func reset_view():
	yaw=.654
	angle=.401
	if target in West.INFANTRY:
		angle=.238
		yaw=.49
	if target>=21 and target<=24:
		angle=.726
		yaw=.772
	if target==18: angle=.287
	zoom=1.
	turn=.0
	spin=false

func rebuild():
	if target==25: compare=false
	if target==18 or target in [21,22,23,24]: low=false
	for v in views: v.queue_free()
	views.clear()
	for i in (3 if compare else 1):
		var v:=Studio.new()
		v.size=Vector2i(AREA.size.x/(3 if compare else 1),AREA.size.y)
		root.add_child(v)
		v.select(target,i if compare else era,low)
		views.append(v)
	position_models()
	sheet.queue_redraw()

func select(new_id:int):
	target=new_id
	index=ORDER.find(target)
	action=false
	heads=6
	reset_view()
	rebuild()

func position_models():
	var common:=0.
	if compare:
		for v in views: common=maxf(v.span,common)
	for v in views:
		v.update(seconds,turn,action,heads)
		v.orbit(yaw,angle,zoom,common)

func _process(delta:float) -> bool:
	if views.is_empty(): return false
	if not capture: seconds+=minf(.1,delta)
	if spin: yaw+=delta*.398
	position_models()
	sheet.queue_redraw()
	return false

func press(command:String,id:=0):
	match command:
		"model": select(id)
		"era":
			era=posmod(id,3)
			compare=false
			rebuild()
		"compare":
			if target!=25:
				compare=not compare
				zoom=1.
				rebuild()
		"lod":
			if target in West.HULLS or target in West.INFANTRY or target==25:
				low=not low
				rebuild()
		"spin": spin=not spin
		"reset": reset_view()
		"action":
			if target==25: heads=0 if heads==6 else (2 if heads==0 else 6)
			else: action=not action
		"side":
			yaw=.0
			angle=.103
			spin=false
			zoom=1.
		"top":
			yaw=.0
			angle=1.566
			zoom=.68 if not compare else 1.
			spin=false

func hit(at:Vector2) -> int:
	for i in hits.size():
		if hits[i][0].has_point(at): return i
	return -1

func input(e:InputEvent):
	if e is InputEventMouseButton:
		if not e.pressed:
			if e.button_index==dragging: dragging=0
			return
		var hot:=hit(e.position)
		if e.button_index==MOUSE_BUTTON_LEFT and hot!=-1:
			press(hits[hot][1],hits[hot][2])
		elif AREA.has_point(e.position):
			match e.button_index:
				MOUSE_BUTTON_WHEEL_UP: zoom=minf(3.8,zoom*1.112)
				MOUSE_BUTTON_WHEEL_DOWN: zoom=maxf(.48,zoom/1.112)
				MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT:
					dragging=e.button_index
					spin=false
					if e.double_click: reset_view()
	elif e is InputEventMouseMotion:
		over=hit(e.position)
		sheet.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if over>=0 else Control.CURSOR_ARROW
		if dragging==MOUSE_BUTTON_LEFT:
			yaw-=e.relative.x*.0084
			angle=clampf(angle+e.relative.y*.006,.041,1.566)
		if dragging==MOUSE_BUTTON_RIGHT: turn+=e.relative.x*.009

func keys(e:InputEvent):
	if not e is InputEventKey or not e.pressed: return
	match e.keycode:
		KEY_ESCAPE: quit()
		KEY_DOWN: select(ORDER[(index+1)%ORDER.size()])
		KEY_UP: select(ORDER[posmod(index-1,ORDER.size())])
		KEY_LEFT: press("era",era-1)
		KEY_RIGHT: press("era",era+1)
		KEY_1,KEY_2,KEY_3: press("era",e.keycode-KEY_1)
		KEY_SPACE: press("spin")
		KEY_C: press("compare")
		KEY_R: press("reset")
		KEY_L: press("lod")
		KEY_F: press("action")

func text_at(x:float,y:float,string:String,color:Color,point:=16,face:Font=null,w:=-1.,align:=HORIZONTAL_ALIGNMENT_LEFT):
	sheet.draw_string(normal if face==null else face,Vector2(x,y),string,align,w,point,color)

func rect(x:float,y:float,w:float,h:float,color:Color):
	sheet.draw_rect(Rect2(x,y,w,h),color)

func button(x:float,y:float,w:float,label:String,cmd:String,value:=0,active:=false):
	var area:=Rect2(x,y,w,37)
	var hover:=hits.size()==over
	hits.append([area,cmd,value])
	sheet.draw_rect(area,GOLD if active else (Color("405957") if hover else Color("16272a")))
	sheet.draw_rect(area,GOLD if active else (SEA if hover else Color("506665")),false,1.)
	text_at(x,y+24,label,BLACK if active else PAPER,15,bold if active else normal,w,HORIZONTAL_ALIGNMENT_CENTER)

func paint():
	hits.clear()
	rect(0,0,1440,900,BLACK)
	for i in views.size():
		var box:=Rect2(283+i*1157./views.size(),0,1157./views.size()+1,900)
		sheet.draw_texture_rect(views[i].get_texture(),box,false)
		if i: rect(box.position.x,0,1,900,RULE)
	rect(0,0,282,900,Color("101f22"))
	rect(282,0,1,900,RULE)
	for j in 3:
		var v:=Vector2(19+j*10,24)
		sheet.draw_colored_polygon(PackedVector2Array([v+Vector2(0,19),v+Vector2(7,19),v+Vector2(15,0),v+Vector2(8,0)]),GOLD)
	text_at(65,44,"SMOG",PAPER,29,bold)
	text_at(174,43,"装备检阅",LOW,17)
	rect(17,63,248,1,RULE)
	var y:=68
	for id in ORDER:
		if SECTIONS.has(id):
			text_at(19,y+21,SECTIONS[id],GOLD,14,bold)
			y+=31
		var hot:=over==hits.size()
		var selected:bool=id==target
		if hot or selected: rect(10,y,262,25,Color("284347") if selected else Color("1c3236"))
		if selected: rect(10,y,3,25,SEA)
		hits.append([Rect2(10,y,262,25),"model",id])
		text_at(23,y+18,TITLES[id],PAPER if selected else Color("aabdb8"),15)
		text_at(108,y+18,model_name(id,era),SEA if selected else PAPER,16,mono,151,HORIZONTAL_ALIGNMENT_RIGHT)
		y+=25
	rect(314,36,5,16,GOLD)
	text_at(331,50,"北约    /    "+TITLES[target],PAPER,17,bold)
	text_at(319,113,TITLES[target] if compare else model_name(target,era),PAPER,49,bold)
	if target!=25:
		for i in 3: button(1008+87*i,33,81,YEARS[i],"era",i,not compare and era==i)
		button(1272,33,134,"三代同览   C","compare",0,compare)
	if compare:
		for v in views:
			var x:=283.+1157.*v.era/3.
			text_at(x,673,YEARS[v.era],GOLD,18,mono,385.,HORIZONTAL_ALIGNMENT_CENTER)
			text_at(x,710,model_name(target,v.era),PAPER,24,bold,385.,HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var v:=views[0]
		text_at(321,144,"NATO     /     %02d   —   26"%[index+1],LOW,16,mono)
		text_at(320,812,"%s    ·    %s 面"%["远景" if v.low else "近景",v.faces],LOW,15)
		text_at(1115,812,"%03d°   /   %02d°    × %.1f"%[posmod(roundi(rad_to_deg(yaw)),360),roundi(rad_to_deg(angle)),zoom],LOW,15,mono,290,HORIZONTAL_ALIGNMENT_RIGHT)
	button(319,747,87,"侧视","side")
	button(413,747,87,"俯视","top")
	button(507,747,111,"复位   R","reset")
	button(625,747,126,"自动旋转","spin",0,spin)
	var arm:bool=views[0].turret!=null
	if target in West.HULLS or target in West.INFANTRY or target==25:
		button(1292,747,114,"远景   L","lod",0,low)
		if target==25 and not low: button(1141,747,143,"乘员  %d / 6   F"%heads,"action")
		elif target in West.INFANTRY: button(1157,747,127,"行军   F","action",0,action)
		elif target in West.HULLS: button(1132,747,152,"机动与后坐  F" if arm and target!=20 else "机动  F","action",0,action)
	rect(282,833,1158,67,Color("101f22"))
	rect(282,833,1158,1,RULE)
	text_at(320,873,"左键拖动旋转     /     滚轮缩放     /     ↑ ↓ 切换装备     /     ← → 切换年代"+("     /     右键转动炮塔" if arm else ""),PAPER,16)
	text_at(1191,873,"SPACE  旋转      ESC  退出",LOW,15,normal,214,HORIZONTAL_ALIGNMENT_RIGHT)

func photo(tag:String):
	position_models()
	sheet.queue_redraw()
	for j in 4: await process_frame
	await RenderingServer.frame_post_draw
	if not capture: return
	var path:=ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(path)
	var img:=root.get_texture().get_image()
	if img.save_png(path.path_join(tag+".png"))!=OK: failed=true

func send_key(code:Key):
	for down in [true,false]:
		var event:=InputEventKey.new()
		event.pressed=down
		event.keycode=code
		Input.parse_input_event(event)
		await process_frame

func gesture(point:Vector2,button_id:MouseButton,delta:=Vector2.ZERO):
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.position=point if down else point+delta
		event.button_index=button_id
		event.pressed=down
		root.push_input(event,true)
		await process_frame
		if down and delta!=Vector2.ZERO:
			var motion:=InputEventMouseMotion.new()
			motion.position=point+delta
			motion.relative=delta
			root.push_input(motion,true)
			await process_frame

func verify(ok:bool,msg:String):
	if not ok:
		failed=true
		push_error(msg)

func verify_input():
	await process_frame
	await process_frame
	await gesture(Vector2(1041,49),MOUSE_BUTTON_LEFT)
	verify(era==0,"era button")
	await gesture(Vector2(58,161),MOUSE_BUTTON_LEFT)
	verify(target==11,"vehicle list")
	var old_yaw:=yaw
	await gesture(Vector2(710,376),MOUSE_BUTTON_LEFT,Vector2(40,10))
	verify(yaw!=old_yaw,"orbit drag")
	await gesture(Vector2(710,376),MOUSE_BUTTON_RIGHT,Vector2(-55,3))
	verify(absf(turn)>.36,"mount drag")
	await gesture(Vector2(727,403),MOUSE_BUTTON_WHEEL_UP)
	verify(zoom>1.,"wheel zoom")
	await send_key(KEY_C)
	verify(compare and views.size()==3,"compare key")
	await send_key(KEY_3)
	verify(not compare and era==2,"number keys")
	await send_key(KEY_F)
	verify(action,"action key")
	await send_key(KEY_R)
	verify(is_zero_approx(turn) and zoom==1.,"reset key")
	await send_key(KEY_UP)
	verify(target==10,"previous model key")
	await send_key(KEY_LEFT)
	verify(era==1,"previous era key")
	await send_key(KEY_3)

func tour():
	seconds=1.84
	await verify_input()
	era=2
	compare=false
	select(2)
	await photo("abrams")
	press("compare")
	await photo("generations")
	for id in ORDER:
		compare=id!=25
		select(id)
		verify(id==25 or views.size()==3,"compare "+str(id))
		for v in views:
			if v.faces<1 or v.span<=0.: failed=true
		await process_frame
		if id in [1,11,13,19,24,18,6]: await photo("family_%02d"%id)
	select(25)
	yaw=-.864
	angle=.49
	await photo("transport")
	select(23)
	press("era",1)
	await photo("warthog")
	select(18)
	press("era",2)
	await photo("apache")
	select(0)
	press("era",1)
	await photo("dismount")
	if views[0].gait!=0: failed=true
	press("action")
	position_models()
	if views[0].gait<4: failed=true
	press("lod")
	if not views[0].low: failed=true
	print("NATO VIEWER 75 models + patrol, failures ",int(failed))
	quit(int(failed))
