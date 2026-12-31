extends SceneTree
const Battle=preload("res://sim/battle.gd")
const V=preload("res://sim/terrain_vision.gd")
const O=preload("res://view/vision_mask.gd")
const Hex=V.Hex
var data:Battle
var eye:Vector2
var radius:=470.
var font:=SystemFont.new()
var masks:=[]
var chart:=Node2D.new()
var scale_px:=.61

func label(p:Vector2,s:String,n:int,c:=Color("ededdf")):
	chart.draw_string(font,p,s,HORIZONTAL_ALIGNMENT_LEFT,-1,n,c)

func draw_map(offset:Vector2,mode:int):
	var map:=data.map
	var buildings:=map.structures
	var mask:Image=masks[mode]
	var count:=0
	var steps:=0
	var center:=offset+Vector2(320,320)
	for y in map.hex.rows:
		for x in map.hex.width:
			var p:=Hex.center(x,y)
			var q:Vector2=(p-eye)*scale_px
			if q.abs().x>=320 or q.abs().y>=320: continue
			var lit:=mask.get_pixel(x,y).a>.5
			var tile:=map.tiles[map.index(p)]
			var ground:Color=[Color("42514a"),Color("858579"),Color("314c3a"),Color("62615b"),Color("68644b"),Color("284761"),Color("939083")][tile]
			var tint:=ground.lerp(Color("ccdeb3"),.38) if lit else ground.darkened(.56)
			var poly:=PackedVector2Array()
			for k in 6: poly.append(center+q+Vector2.from_angle(PI/6.+k*TAU/6.)*(Hex.R*scale_px+.38))
			chart.draw_colored_polygon(poly,tint)
			if lit: count+=1
			if p.distance_to(eye)<=radius: steps+=1
	for id:int in buildings.boxes:
		var box:Rect2=buildings.boxes[id]
		var q:Vector2=(box.get_center()-eye)*scale_px
		if q.abs().x>313 or q.abs().y>313: continue
		var poly:=PackedVector2Array()
		for p in [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]:
			poly.append(center+(buildings.world_point(id,p)-eye)*scale_px)
		chart.draw_colored_polygon(poly,Color("e8c597") if mask.get_pixelv(Hex.at(box.get_center())).a>.5 else Color("766a5a"))
		poly.append(poly[0])
		chart.draw_polyline(poly,Color("372e29"),1.1,true)
	chart.draw_arc(center,radius*scale_px,0,TAU,200,Color("b6d5bcaa"),1.4,true)
	chart.draw_circle(center,10.,Color("101f26"))
	chart.draw_circle(center,6.,Color("64eafa"))
	chart.draw_circle(center,14.,Color("74efff"),false,1.5,true)
	label(offset-Vector2(0,18),"旧版   圆形视距" if mode==0 else "新版   地形与建筑遮挡",23)
	label(offset+Vector2(456,-18),"照亮 %d 个六边格"%count,18,Color("a9cbbb"))
func draw():
	chart.draw_rect(Rect2(0,0,1400,842),Color("11191c"))
	label(Vector2(42,46),"SMOG    /    莫斯科街区视野对照",28)
	label(Vector2(937,44),"步兵观察高度 1.48 米     ·     视距 940 米",20,Color("b9c9c4"))
	draw_map(Vector2(42,120),0)
	draw_map(Vector2(718,120),1)
	var x:=48
	for item in [["64eafa","观察点"],["a6b394","当前可见"],["27312d","视野外或被遮挡"],["e8c597","建筑轮廓"]]:
		chart.draw_circle(Vector2(x,804),6.,Color(item[0]))
		label(Vector2(x+16,811),item[1],18)
		x+=185
	label(Vector2(1010,811),"同一位置、天气与朝向  /  俯视诊断图",18,Color("b9c9c4"))
func run():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1400,842)
	data=Battle.new(523,Battle.Maps.load_map(Battle.Maps.folder("moscow"),true,false))
	font.font_names=["Microsoft YaHei UI"]
	var map:=data.map
	var v:=V.new()
	var old:=O.new()
	var score:=-INF
	for i in range(56):
		var p:=map.safe_point(Hex.center(130+i%8*6,155+i/8*5),false)
		if map.structures.nearby(p,300.).size()<40: continue
		var f:={"pos":[p],"sprites":[0],"sight":[radius],"squads":[0],"observers":{0:p}}
		var img:=Image.create(map.hex.width,map.hex.rows,false,Image.FORMAT_RGBA8)
		v.paint(f,img,map)
		var area:=img.get_data().count(255)/4.
		var gain:=-absf(area-1150.)
		if gain>score:
			score=gain
			eye=p
			var prior:=img.duplicate() as Image
			old.paint(f,prior,img.duplicate())
			masks=[prior,img]
	print("eye ",eye," masks ",masks.size())
	if masks.is_empty():
		quit(1)
		return
	root.add_child(chart)
	chart.draw.connect(draw)
	chart.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var err:=root.get_texture().get_image().save_png("res://../outputs/SMOG-vision.png")
	quit(err)

func _init(): call_deferred("run")
