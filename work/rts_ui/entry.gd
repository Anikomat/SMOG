extends SceneTree
# Optional native desktop study. The normal project scene remains unchanged.
const ROOT = "res://../work/rts_ui/"
const OUT = "res://../outputs/SMOG-Native/"
const Maps = preload("res://sim/battle.gd").Maps
const Era = preload("res://sim/eras.gd")
const FieldSkin = preload("res://view/console.gd")
const Router = preload("res://view/input_router.gd")

class Front extends "res://view/main.gd":
	# Reuse the complete session, fog, projected markers and map gestures.
	func _draw():
		if frame.is_empty(): return
		buttons.clear()
		group_boxes.clear()
		support.update(self)
		chart.haze(self)
		draw_battle()

	# main.gd places the numeral at this offset in each resolved badge.
	# Keep its picking, collision, strength bars and fog of war intact.
	var badge_ids = {}
	var typeface = SystemFont.new()
	func draw_badges():
		badge_ids.clear()
		super.draw_badges()
		badge_ids.clear()

	func badge_rect(p: Vector2,id: int,enemy: bool,taken: Array[Rect2],gap:=15.) -> Rect2:
		var r=super.badge_rect(p,id,enemy,taken,gap)
		if not enemy:
			var unit=group(id)
			if not unit.is_empty() and not unit.get("ally",false):
				badge_ids[r.position+Vector2(32,14)]=unit.number
		return r

	func label(x: float,y: float,caption: String,color := LIGHT,size := 15,width := -1):
		var pos=Vector2(x,y)
		if badge_ids.has(pos):caption="%02d"%badge_ids[pos]
		var factor=scale.x
		var pixels=roundi((22 if size>=20 else 13)*factor)
		var anchor=(pos*factor).round()
		if caption.length()==1:
			anchor.x=roundf((x+6)*factor-typeface.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,pixels).x*.5)
		draw_set_transform(Vector2.ZERO,0.,Vector2.ONE/factor)
		draw_string(typeface,anchor,caption,HORIZONTAL_ALIGNMENT_LEFT,roundi(width*factor) if width>0 else -1,pixels,color)
		draw_set_transform(Vector2.ZERO)

class Desk extends Control:
	const WHITE = Color("f2efdd")
	const AMBER = Color("ffc363")
	const CYAN = Color("7bdced")
	const RED = Color("ff8873")
	const MUTED = Color("b6c2bd")
	const INK = Color("101718")
	const PLATE = Color("10191bf5")
	const LINE = Color("506061")
	const LABELS = ["机械化合成","装甲突击","快速机动"]
	const KITS = [[0,1,2,7,11,3,4,19,20,5,8,18],[0,9,2,11,10,12,15,14,19,20,5,16],[0,6,8,3,12,13,16,7,14,19,5,18]]
	const MODES = ["待命","移动","推进","穿插","轰炸"]
	var ink = SystemFont.new()
	var bold = SystemFont.new()
	var mono = SystemFont.new()
	var logo:Texture2D
	var room=preload("res://../work/rts_ui/room.gd").new()
	var view=0
	var backdrop = TextureRect.new()
	var finish_pass = SubViewport.new()
	var resolve = TextureRect.new()
	var projection = ColorRect.new()
	var game:Front
	var page = "home":
		set(value):
			page=value
			projection.visible=value=="home"
	var kit = 0
	var era = 1
	var map_id = 7
	var choice = 0
	var user_scale = 1.0
	var rail = true
	var offset = 0
	var deck_page = 0
	var blocks = []
	var items = []
	var hover = ""
	var u = 1.0
	var w = 0.0
	var h = 0.0
	var map_rect = Rect2()
	var safe = 0.0
	var hits = []
	var overflow = {}
	var notice = ""
	var until = 0

	var testing = false
	var was_paused = true
	var scanlines = true
	var rosters = []
	var last_status = ""
	var last_frame = {}
	var chosen_ids = []
	var data_ready = true


	func _ready():
		for f in [ink,bold]:
			f.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC","SimHei"])
			f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		bold.font_weight = 700
		mono.font_names = PackedStringArray(["Consolas","Courier New"])
		mono.font_weight = 700
		finish_pass.disable_3d=true
		finish_pass.render_target_update_mode=SubViewport.UPDATE_DISABLED
		add_child(finish_pass)
		finish_pass.add_child(room)
		var built=room.build()
		assert(built)
		var svg = FileAccess.get_file_as_string(ProjectSettings.globalize_path(ROOT+"smog.svg").simplify_path())
		var mask = Image.new()
		mask.load_svg_from_string(svg,5.0)
		mask.generate_mipmaps()
		logo = ImageTexture.create_from_image(mask)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		# Cache the battlefield's pixel finish along with the static 3D view.
		resolve.texture=room.get_texture()
		resolve.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		resolve.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		resolve.material=ShaderMaterial.new()
		resolve.material.shader=preload("res://view/volume/finish.gdshader")
		resolve.material.set_shader_parameter("day_sun",Vector4(0.,.5,.78,0.))
		finish_pass.add_child(resolve)
		backdrop.texture = finish_pass.get_texture()
		backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		backdrop.show_behind_parent = true
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(backdrop)
		var optical=Shader.new()
		optical.code=FileAccess.get_file_as_string(ProjectSettings.globalize_path(ROOT+"projection.gdshader").simplify_path())
		projection.material=ShaderMaterial.new()
		projection.material.shader=optical
		projection.mouse_filter=Control.MOUSE_FILTER_IGNORE
		add_child(projection)
		sync_layout()
		resized.connect(sync_layout)

	func sync_layout():
		if size.x<1 or size.y<1:return
		u=minf(size.y/1080.,size.x/1728.)*user_scale
		w=size.x/u
		h=size.y/u
		safe=maxf(0.,(w-2190.)/2.)
		backdrop.size=size
		if not game:compose_view()
		if game:
			var ratio = maxf(size.x/1300.,size.y/900.)
			game.scale=Vector2.ONE*ratio
			game.position=(size-Vector2(1300,900)*ratio)*.5
			resize_world.call_deferred()
			if in_overview:overview()
		queue_redraw()

	var in_overview=false
	func overview_area():
		var x=(safe+32.)*u
		return Rect2(x,154.*u,size.x-2*x-(267.*u if rail else 0.),size.y-365.*u)

	func overview():
		var field=game.field
		var area=overview_area()
		var factor=minf(area.size.x*.5,area.size.y)/game.extent/game.scale.x
		field.scale_factor=factor
		field.center=field.project(Vector2.ONE*game.extent*.5)+(Vector2(650,450)-game.to_local(area.get_center()))/factor
		field.reframe()
		in_overview=true
		game.refresh()
		queue_redraw()

	func resize_world():
		if not game or not game.field.volume:return
		var native=Vector2i((Vector2(1300,900)*game.scale).ceil())
		var scaler=game.field.scaler
		if scaler.mode==0 and not scaler.paired and scaler.internal!=native:
			scaler.internal=native
			scaler.pixels=native
			game.field.volume.resize()
			game.field.present(game.frame,game.interp)

	func px(r:Rect2)->Rect2:
		var origin=(r.position*u).round()
		return Rect2(origin,(r.end*u).round()-origin)

	func rect(r:Rect2,c:Color,outline=false):
		draw_rect(px(r),c,not outline,maxf(1,round(u)) if outline else -1.)

	func text(r:Rect2,s:String,fs=23,color=WHITE,f=ink,align=HORIZONTAL_ALIGNMENT_LEFT):
		var area=px(r)
		var point=maxi(12,roundi(fs*u))
		var length=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,point).x
		if length>area.size.x+2:
			overflow[s]=[length,area.size.x]
		var y=area.get_center().y+(f.get_ascent(point)-f.get_descent(point))*.5
		draw_string(f,Vector2(area.position.x,roundf(y)),s,align,area.size.x,point,color)

	func center(r,s,fs=22,c=WHITE,f=bold):
		text(r,s,fs,c,f,HORIZONTAL_ALIGNMENT_CENTER)

	func zone(r:Rect2,id:String,title:String):
		items.append([px(r),id,title])
	func panel(r):
		blocks.append(r)
		rect(r,PLATE)
		rect(r,LINE,true)
	func key(r,id,s,on=false,fs=22):
		var hot = hover==id
		rect(r,(Color("ffdc93") if hot else AMBER) if on else (Color("374443") if hot else Color("212d2e")))
		rect(r,AMBER if on or hot else LINE,true)
		center(r,s,fs,INK if on else WHITE)
		zone(r,id,s)
	func message(s):
		notice=s
		until=Time.get_ticks_msec()+2350
		queue_redraw()
	func _process(_delta):
		if game and page=="battle":
			if not is_same(last_frame, game.frame) or last_status!=game.message or game.drag>=0 or game.field.scale_factor!=last_zoom:
				last_frame=game.frame
				last_status=game.message
				last_zoom=game.field.scale_factor
				queue_redraw()
		if until and Time.get_ticks_msec()>until:
			until=0
			notice=""
			queue_redraw()
	var last_zoom=0.
	func _draw():
		if not logo or w<=0:return
		items.clear()
		data_ready=true
		blocks.clear()
		if game:
			draw_hud()
		elif page=="home":
			draw_menu()
		if page not in ["home","battle"]:
			draw_modal()
		if notice!="" and page!="battle":
			center(Rect2(w*.5-310,h-76,620,50),notice,22)
	func wordmark(r):
		draw_texture_rect(logo,px(r),false,WHITE)

	func pointer(x,y):
		draw_colored_polygon(PackedVector2Array([Vector2(x,y-12)*u,Vector2(x+18,y)*u,Vector2(x,y+12)*u]),AMBER)

	func compose_view():
		room.compose(size,view)
		finish_pass.size=room.size/2
		resolve.size=Vector2(finish_pass.size)
		resolve.material.set_shader_parameter("pixel_profile",Vector4(1.,.18,.9 if view==1 else .58,1.))
		finish_pass.render_target_update_mode=SubViewport.UPDATE_ONCE
		projection.position=room.screen.position.round()
		projection.size=room.screen.size.round()
		projection.visible=page=="home" and view==0
		queue_redraw()

	func draw_menu():
		if view:
			var back=Rect2(w*.5-203,h-72,406,54)
			rect(back,Color("091113cb"))
			center(back,"F4   会议室全景      Esc   返回" if view==1 else "F4   返回主菜单      Esc   返回",22)
			if view==1:
				zone(Rect2(back.position,Vector2(224,54)),"inspect","会议室全景")
				zone(Rect2(w*.5+21,h-72,182,54),"homeview","返回")
			else:zone(back,"homeview","返回")
			return
		var area=Rect2(room.screen.position/u,room.screen.size/u)
		var k=area.size.y/615.
		var left=area.position.x+area.size.x*.185
		var scale_ui=minf(user_scale,1.18)
		var y=area.position.y+72*k
		var width=435*k
		draw_texture_rect(logo,px(Rect2(left,y,width,width*86./326.)),false,Color("e7eee2"))
		var titles=["单人遭遇战","局域网对战","出战编制","选项","退出游戏"]
		var shortcuts=["N","F2","B","F6","ESC"]
		for i in 5:
			var r=Rect2(left-45*k,y+(147+61*i+(19 if i>=3 else 0))*k,461*k,60*k)
			var active=choice==i
			if active:pointer(left-36*k,r.get_center().y)
			text(Rect2(left,r.position.y,280*k,r.size.y),titles[i],35*k*scale_ui,Color("ffb643") if active else Color("d5e0dd"),bold)
			if active:text(Rect2(left+245*k,r.position.y,140*k,r.size.y),"[ "+shortcuts[i]+" ]",22*k*scale_ui,Color("f1ad49"),mono)
			zone(r,"main"+str(i),titles[i])
		items.append([room.board,"board","查看资料"])

	var paper:Texture2D
	func sheet(r):
		if not paper:
			var rng=RandomNumberGenerator.new()
			rng.seed=1991
			var grain=Image.create(384,384,false,Image.FORMAT_L8)
			for iy in 384:
				for ix in 384:
					var v=clampf(rng.randfn(.924,.034),0.,1.)
					grain.set_pixel(ix,iy,Color(v,v,v))
			grain.generate_mipmaps()
			paper=ImageTexture.create_from_image(grain)
		for i in range(24,0,-2):
			rect(Rect2(r.position+Vector2(7,15),r.size).grow(i),Color("08060515"))
		draw_set_transform(r.get_center()*u,-.038)
		rect(Rect2(-r.size*.5-Vector2(18,9),r.size+Vector2(38,26)),Color("b7935d"))
		rect(Rect2(-r.size*.5-Vector2(18,34),Vector2(264,38)),Color("b7935d"))
		rect(Rect2(-r.size*.5+Vector2(5,2),r.size),Color("402e2199"))
		draw_set_transform(Vector2.ZERO)
		rect(Rect2(r.position+Vector2(5,8),r.size),Color("463521ab"))
		rect(Rect2(r.position+Vector2(2,3),r.size),Color("c4b692"))
		draw_texture_rect(paper,px(r),true,Color("fff4d8"))
		rect(Rect2(r.position.x,r.position.y,r.size.x,2),WHITE)
		for i in 2:
			var xx=r.position.x+35+19*i
			rect(Rect2(xx,r.position.y-4,4,29),Color("2d221bb2"))
			rect(Rect2(xx-1,r.position.y-5,2,28),Color("cbc9bc"))
		rect(Rect2(r.position.x+34,r.position.y+19,21,4),Color("514638"))
		rect(Rect2(r.position.x+34,r.position.y+18,21,2),Color("efebdf"))

	func dossier():
		var maps=page=="maps"
		var hh=minf(916,h-106)
		var ww=ww_for_legend()+84
		var left=maxf(safe+67,(w-1580)*.5)
		var top=(h-hh)*.5
		var x=minf(w-safe-ww-60,left+558+(w-2*safe-1620)*.17)
		var m=Maps.presets[map_id]
		var sep=Color("71624689")
		var stamp=Color("943526")
		var y=top+40
		sheet(Rect2(x,top,ww,hh))
		wordmark(Rect2(left,top+12,202,53))
		text(Rect2(left+232,top+10,225,58),"战前部署" if maps else "出战编制",32,WHITE,bold)
		rect(Rect2(left,top+87,425,2),Color("d3cfaf88"))
		var step=floor((hh-322.)/8.)
		for i in (8 if maps else 3):
			var id=("map" if maps else "kit")+str(i)
			var selected=(i==map_id if maps else i==kit)
			var title=Maps.presets[i].title if maps else LABELS[i]
			var r=Rect2(left,top+105+i*step,422,step-1)
			if selected:pointer(left+3,r.get_center().y)
			var tint=AMBER if selected else (CYAN if id==hover else WHITE)
			text(Rect2(left+42,r.position.y,58,r.size.y),"%02d"%(i+1),24,tint if selected else MUTED,mono)
			text(Rect2(left+109,r.position.y,300,r.size.y),title,30,tint,bold)
			zone(r,id,title)
		if not maps:
			text(Rect2(left,top+109+4*step,380,46),"装备年代",24,MUTED,bold)
			for i in 3:
				var id="era"+str(i)
				var r=Rect2(left+141*i,top+120+5*step,129,52)
				center(r,Era.LABELS[i],28,AMBER if era==i else (CYAN if id==hover else WHITE),mono)
				if era==i:rect(Rect2(r.position.x,r.end.y-3,129,3),AMBER)
				zone(r,id,Era.LABELS[i])
		var bot=top+hh
		rect(Rect2(left,bot-194,425,2),Color("d3cfaf88"))
		var swap=Rect2(left,bot-186,425,64)
		text(swap,("编制     "+LABELS[kit]) if maps else ("战场     "+m.title),25,CYAN if hover=="swap" else WHITE,bold)
		text(Rect2(left+345,swap.position.y,80,64),"更换",22,CYAN if hover=="swap" else MUTED)
		zone(swap,"swap","更换")
		key(Rect2(left,bot-91,144,65),"back","返回",false,25)
		key(Rect2(left+161,bot-91,264,65),"go","进入战场    ↵",true,27)
		text(Rect2(x+41,y-14,ww-282,66),m.title if maps else LABELS[kit],40,INK,bold)
		var num=map_id+1 if maps else kit+1
		text(Rect2(x+ww-287,y-9,244,60),("MAP  /  %02d" if maps else "TOE  /  %02d")%num,30,stamp,mono,HORIZONTAL_ALIGNMENT_RIGHT)
		rect(Rect2(x+42,y+62,ww-84,3),INK)
		text(Rect2(x+42,y+70,ww-84,48),m.brief if maps else "可调遣型号    /    "+Era.LABELS[era]+"    /    12 种",23,INK,bold)
		var area=Rect2(x+42,y+136,ww-84,hh-270)
		if maps:
			var side=minf(area.size.y,area.size.x)
			show_sheet(Rect2(area.get_center()-Vector2.ONE*side*.5,Vector2.ONE*side),m)
		else:
			var cell=(area.size+Vector2(8,10))/Vector2(4,3)
			for i in 12:
				var r=Rect2(area.position+Vector2(i%4,i/4)*cell,cell-Vector2(8,10))
				rect(r,INK)
				var role=KITS[kit][i]
				var photo=Vector2(r.size.x-8,minf(r.size.y-42,r.size.x*.66))
				portrait(Rect2(r.get_center()-photo*.5-Vector2(0,16),photo),role)
				center(Rect2(r.position.x,r.end.y-38,r.size.x,36),Era.NAMES[role][era],23,WHITE,mono)
		rect(Rect2(x+42,bot-73,ww-84,1),sep)
		text(Rect2(x+42,bot-69,ww-84,56),"控制区     /     30 分钟     /     $2160" if maps else m.title+"     /     控制区",22,INK,bold)
		text(Rect2(x+ww-270,bot-69,228,56),"电脑对手",22,INK,bold,HORIZONTAL_ALIGNMENT_RIGHT)

	func portrait(r,role):
		draw_texture_rect_region(FieldSkin.PORTRAITS,px(r),FieldSkin.portrait_source(era,role,true))

	var sheets={}
	func show_sheet(r,m):
		if not m.id in sheets:
			var folder="res://assets/"+(m.folder+"/" if m.folder else "")
			var src=ProjectSettings.globalize_path(folder+"lod/top.png")
			var img=Image.load_from_file(src)
			img.resize(960,960,Image.INTERPOLATE_LANCZOS)
			img.generate_mipmaps()
			var raw=JSON.parse_string(FileAccess.get_file_as_string(folder+("map.json" if m.folder else "scenario.json")))
			sheets[m.id]=[ImageTexture.create_from_image(img),raw.get("extent",1600),raw.points]
		var data=sheets[m.id]
		var dim=data[1]
		draw_texture_rect(data[0],px(r),false,Color(.77,.83,.76))
		rect(r,LINE,true)
		for i in data[2].size():
			var a=data[2][i]
			var spot=r.position+Vector2(a[0],a[1])/dim*r.size
			var tag=Rect2(spot.x-14,spot.y-16,28,32)
			var tint=[CYAN,RED,AMBER][int(a[2])]
			rect(tag,INK)
			rect(tag,tint,true)
			center(tag,String.chr(65+i),22,tint,mono)
		var margin=(ww_for_legend()-r.size.x)*.5
		if margin>=76:
			for i in 3:
				var xy=r.end+Vector2(14,-158+53*i)
				rect(Rect2(xy+Vector2(0,13),Vector2(12,12)),[Color("246281"),Color("a13524"),Color("a87617")][i])
				text(Rect2(xy+Vector2(20,0),Vector2(64,38)),["我方","敌方","中立"][i],21,INK,bold)
		rect(r.grow(6),Color("544b3e"),true)

	func ww_for_legend():
		return minf(912,w-safe*2-618)-84
	func draw_modal():
		items.clear()
		if page in ["maps","deck"]:
			rect(Rect2(0,0,w,h),Color("08080473"))
			dossier()
			return
		rect(Rect2(0,0,w,h),Color("050908bb"))
		var ww=760
		var hh=464
		var x=(w-ww)*.5
		var y=(h-hh)*.5
		panel(Rect2(x,y,ww,hh))
		rect(Rect2(x,y,ww,4),AMBER)
		text(Rect2(x+40,y+24,ww-80,55),{"settings":"选项","leave":"结束当前对局？","quit":"退出游戏？"}[page],34,WHITE,bold)
		key(Rect2(x+ww-152,y+25,112,48),"back","返回")
		rect(Rect2(x+36,y+96,ww-72,1),LINE)
		if page=="settings":
			for i in 3:
				text(Rect2(x+44,y+127+i*89,240,61),["界面缩放","显示模式","投影扫描纹"][i],25)
			for i in 3:
				var a=[1.,1.15,1.25][i]
				key(Rect2(x+316+137*i,y+127,126,61),"scale"+str(i),str(roundi(a*100))+"%",is_equal_approx(user_scale,a))
			key(Rect2(x+316,y+216,400,61),"full","窗口 / 全屏    F11")
			key(Rect2(x+316,y+305,400,61),"scan","开启" if scanlines else "关闭",scanlines)
			text(Rect2(x+44,y+388,680,40),"全图模式会为界面预留空间。",22,MUTED)
		else:
			center(Rect2(x+30,y+159,ww-60,60),"返回主菜单将丢失本局进度。" if game else "是否关闭 SMOG？",26)
			key(Rect2(x+122,y+302,240,66),"back","取消")
			key(Rect2(x+388,y+302,240,66),"confirm","确认",true)

	func camera(r):
		var F=game.frame
		var pos=r.position
		var side=r.size.x
		var ratio=side/float(game.extent)
		map_rect=px(r)
		draw_texture_rect(game.field.overhead,map_rect,false,Color(.62,.74,.73))
		for i in 4:
			var p=pos+Vector2.ONE*side*(i+1)/5.
			rect(Rect2(p.x,pos.y,1,side),Color("dee6d234"))
			rect(Rect2(pos.x,p.y,side,1),Color("dee6d234"))
		var outline=PackedVector2Array()
		for corner in [Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y)]:
			var q=(game.to_local(corner)-game.field.ground.position)/game.field.scale_factor
			var point=Vector2(q.y+.5*q.x,q.y-.5*q.x)*game.field.view_sign
			outline.append((pos+point*ratio)*u)
		var clip=PackedVector2Array([map_rect.position,Vector2(map_rect.end.x,map_rect.position.y),map_rect.end,Vector2(map_rect.position.x,map_rect.end.y)])
		for poly in Geometry2D.intersect_polygons(outline,clip):
			poly.append(poly[0])
			draw_polyline(poly,Color("fff6d4b3"),maxf(1,u*1.5),true)
		for i in F.points.size():
			if not F.point_masks[i]:continue
			var pt=pos+F.points[i]*ratio
			var box=Rect2(pt-Vector2(11,12),Vector2(22,24))
			rect(box,INK)
			center(box,F.point_ids[i],21,[CYAN,RED,AMBER][F.owner[i]],mono)
		for gp in F.groups:
			if gp.count:
				draw_circle((pos+(game.display_center(gp)*ratio).clamp(Vector2.ONE*4,r.size-Vector2.ONE*4))*u,4*u,RED if gp.team else CYAN)
		rect(r,LINE,true)
		zone(r,"radar","雷达")

	func draw_hud():
		var F=game.frame
		var g=game.player()
		var l=16.+safe
		var right=w-l
		var mid=w*.5
		var top=14.
		var start=mid-381
		var bot=h-16.
		# Real-time status stays separate from the order controls.
		panel(Rect2(l,top,406,60))
		key(Rect2(l+5,top+5,78,50),"leave","菜单")
		key(Rect2(l+87,top+5,120,50),"run",("继续" if game.live else "开战") if game.paused else "暂停",game.paused,23)
		for i in 3:
			var rate=[1,2,5][i]
			key(Rect2(l+211+63*i,top+5,59,50),str(rate),str(rate)+"×",game.speed==rate)
		panel(Rect2(mid-215,top,430,60))
		center(Rect2(mid-212,top,113,60),str(F.scores[0]),32,CYAN,mono)
		center(Rect2(mid-98,top,196,60),"%02d:%02d" % [F.tick/300,(F.tick/5)%60],30,WHITE,mono)
		center(Rect2(mid+99,top,113,60),str(F.scores[1]),32,RED,mono)
		for i in 2:
			var edge=mid-206+318*i
			rect(Rect2(edge,top+53,94,3),LINE)
			rect(Rect2(edge,top+53,94*clampf(float(F.scores[i])/maxf(F.target,1),0,1),3),[CYAN,RED][i])
		panel(Rect2(right-398,top,398,60))
		center(Rect2(right-395,top,146,60),"DEFCON "+str(F.defcon.level),23,AMBER,mono)
		center(Rect2(right-252,top,125,60),"$"+str(int(F.money)),26,WHITE,mono)
		key(Rect2(right-121,top+5,116,50),"rail","增援  B",rail)
		var d=clampf((w-902)*.5,182,251)
		panel(Rect2(l,bot-d-43,d+12,d+43))
		camera(Rect2(l+6,bot-d-6,d,d))
		center(Rect2(l+5,bot-d-44,d,38),Maps.presets[map_id].title,21)
		panel(Rect2(start,bot-174,762,174))
		var groups=F.groups.filter(func(a):return not a.team and not a.get("ally",false))
		rosters=groups.map(func(a):return a.id)
		var limit=5
		if chosen_ids!=game.selected:
			chosen_ids=game.selected.duplicate()
			if not chosen_ids.is_empty() and rosters.find(chosen_ids[0]) not in range(offset,offset+limit):
				offset=maxi(0,rosters.find(chosen_ids[0])-limit+1)
		offset=clampi(offset,0,maxi(0,groups.size()-limit))
		var title="选择战斗群" if g.is_empty() else "%02d   %s   /   %s"%[g.number,g.label,("撤退" if g.retreat else MODES[g.mode])]
		text(Rect2(start+15,bot-173,341,41),title,22,WHITE,bold)
		if not g.is_empty():
			var counts="归队 %d/%d   在途 %d   空缺 %d"%[g.front,g.size,g.incoming,g.losses]
			text(Rect2(start+356,bot-173,394,41),counts,21,AMBER if g.losses else MUTED,ink,HORIZONTAL_ALIGNMENT_RIGHT)
		var more=groups.size()>limit
		var n=mini(limit,groups.size()-offset)
		var width=(547. if more else 644.)/maxi(1,n)
		if more:
			key(Rect2(start+9,bot-127,43,60),"prev","‹")
			key(Rect2(start+608,bot-127,43,60),"next","›")
		for i in n:
			var gr=groups[offset+i]
			var slot=Rect2(start+(57 if more else 10)+i*width,bot-127,width-5,60)
			var active=gr.id in game.selected
			rect(slot,Color("453624") if active else Color("202d2e"))
			rect(slot,AMBER if active else LINE,true)
			var units="%d/%d"%[gr.front,gr.size] if gr.size else "空编"
			var status="断补" if gr.trapped else ("撤退" if gr.retreat else MODES[gr.mode])
			var tint=RED if gr.trapped else (AMBER if active else WHITE)
			var tx=slot.position.x
			if n<4:
				if gr.size and gr.roster.size():
					var first=game.session.data.units[gr.roster[0]]
					portrait(Rect2(tx+3,slot.position.y+3,78,50),first.id)
					tx+=76
				text(Rect2(tx+10,bot-125,109,55),"%02d  "%gr.number+status,21,tint,mono)
				if n<3:
					text(Rect2(slot.end.x-118,bot-125,106,55),units,22,WHITE,mono,HORIZONTAL_ALIGNMENT_RIGHT)
				if n==1:
					text(Rect2(tx+180,bot-125,235,55),"人员  %d / %d"%[gr.people,gr.seats] if gr.size else "点选兵牌编入本群",21,MUTED)
			else:
				center(Rect2(tx,bot-126,slot.size.x,27),"%02d "%gr.number+status,20,tint,mono)
				center(Rect2(tx,bot-100,slot.size.x,26),units,20,WHITE,mono)
			rect(Rect2(slot.position.x,slot.end.y-4,slot.size.x*gr.front/maxf(1.,gr.size),4),CYAN)
			zone(slot,"g"+str(gr.id),gr.label)
		key(Rect2(start+657,bot-127,96,60),"new","+ 新群")
		for i in 6:
			var action=["move","advance","flank","idle","retreat","undo"][i]
			key(Rect2(start+9+i*125,bot-59,120,50),action,["移动  M","推进  A","穿插  D","停止  S","撤退  R","撤销  Z"][i],game.mode==i+1,22)
		if rail: draw_supply(right,F,g)
		if not rail and page=="battle":
			rect(Rect2(right-235,bot-46,235,46),PLATE)
			center(Rect2(right-235,bot-46,235,46),"目标   %d 分"%F.target,21,MUTED)
		var msg=notice if notice else game.message
		if game.mode>0:msg=MODES[game.mode]+"    ·    右键指定目标    /    Esc 取消"
		if F.winner>=0:msg="对局结束   "+("胜利" if F.winner==0 else "失败")
		if msg=="" and game.paused:msg="已暂停    /    空格继续" if game.live else "战前部署    /    选择增援，再按空格开战"
		if msg!="":
			rect(Rect2(mid-287,88,574,44),PLATE)
			center(Rect2(mid-287,88,574,44),msg,22,AMBER)
	func draw_supply(right,F,g):
		var x=right-258
		var rows=6 if h>=1000 else 3
		var ids=KITS[kit]
		var pages=ceili(6./rows)
		deck_page=clampi(deck_page,0,pages-1)
		var y=89
		panel(Rect2(x,y,258,rows*112+62+(53 if pages>1 else 0)))
		text(Rect2(x+13,y+3,229,48),LABELS[kit]+"  /  "+Era.LABELS[era],22,WHITE,bold)
		if pages>1:key(Rect2(x+8,y+57+rows*112,242,48),"flip","切换  %d / %d"%( [deck_page+1,pages] ))
		for j in 2*rows:
			var idx=deck_page*rows*2+j
			if idx>=ids.size():break
			var role=ids[idx]
			var sku=Era.sku(role,era)
			var model=game.session.data.units[sku]
			var r=Rect2(x+9+122*(j%2),y+54+(j/2)*112,118,107)
			var id="buy"+str(sku)
			portrait(Rect2(r.position,Vector2(118,77)),role)
			rect(Rect2(r.position,Vector2(79,29)),Color("0c0f0fec"))
			center(Rect2(r.position,Vector2(79,29)),"$"+str(int(model.price)),21,RED if F.money<model.price else AMBER,mono)
			center(Rect2(r.position.x,r.end.y-30,118,30),model.name,21,WHITE,mono)
			rect(r,AMBER if hover==id else LINE,true)
			zone(r,id,model.name)
		if hover.begins_with("buy"):
			var info=game.session.data.units[int(hover.trim_prefix("buy"))]
			var info_x=x-342
			var info_y=149
			var tip=Rect2(info_x,info_y,330,172)
			rect(tip,PLATE)
			rect(tip,LINE,true)
			text(Rect2(info_x+15,info_y+9,301,37),info.name+"   /   "+info.role,22,AMBER,bold)
			text(Rect2(info_x+15,info_y+57,301,40),"满员 %d 人   /   $%d"%[info.seats,info.price],22)
			var target="先选择战斗群" if g.is_empty() else "编入 %02d 群"%g.number
			text(Rect2(info_x+15,info_y+104,301,42),target if F.money>=info.price else "资金不足",22,MUTED)



	func route(id):
		if id in ["inspect","board","homeview"]:
			if view==0:room.keep_slide(get_viewport())
			view=0 if id=="homeview" else (view+1)%3
			compose_view()
		elif id.begins_with("main"):
			choice=int(id.right(1))
			if choice==1:
				get_tree().open_lan()
				return
			page=["maps","home","deck","settings","quit"][choice]
		elif id=="back":
			page="battle" if game else "home"
			if game:game.paused=was_paused
		elif id=="swap":
			page="maps" if page=="deck" else "deck"
		elif id.begins_with("kit"):kit=int(id.right(1))
		elif id.begins_with("era"):era=int(id.right(1))
		elif id.begins_with("map"):map_id=int(id.right(1))
		elif id.begins_with("scale"):
			user_scale=[1.,1.15,1.25][int(id.right(1))]
			sync_layout()
		elif id=="scan":
			scanlines=not scanlines
			projection.material.set_shader_parameter("scan",1. if scanlines else 0.)
		elif id=="full":
			get_window().mode=Window.MODE_FULLSCREEN if get_window().mode!=Window.MODE_FULLSCREEN else Window.MODE_WINDOWED
		elif id=="confirm":
			if not game:get_tree().quit()
			else:
				game.queue_free()
				game=null
				backdrop.visible=true
				page="home"
				compose_view()
		elif id=="go":
			Front.map_folder=Maps.folder(Maps.presets[map_id].id)
			game=Front.new()
			game.typeface=mono
			game.initial_map=Maps.presets[map_id].id
			game.world_3d=true
			game.show_behind_parent=true
			add_child(game)
			game.set_process_input(false)
			game.set_process_unhandled_input(false)
			backdrop.visible=false
			page="battle"
			rail=true
			deck_page=0
			offset=0
			sync_layout()
			overview()
		elif game:
			if id=="leave":
				was_paused=game.paused
				game.paused=true
				page="leave"
			elif id=="fit":overview()
			elif id=="rail":
				rail=not rail
				if in_overview:overview()
			elif id=="flip":deck_page=1-deck_page
			elif id=="prev":offset-=1
			elif id=="next":offset+=1
			elif id.begins_with("buy"):
				var sku=int(id.trim_prefix("buy"))
				game.act("buy",sku)
				if game.player() and game.frame.money>=game.session.data.units[sku].price:
					message("申请增援   "+game.session.data.units[sku].name)
			elif id.begins_with("g"):
				var gid=int(id.trim_prefix("g"))
				if game.selected.has(gid) and game.group(gid).count>0:
					in_overview=false
					game.act("select",gid)
				else:game.selected=[gid]
			else:
				if id=="run" and not game.live and game.paused:
					rail=false
					if in_overview:overview()
				if id=="run":notice=""
				game.act(id)
			game.queue_redraw()
		items.clear()
		data_ready=false
		hover=""
		queue_redraw()

	func hit(at):
		for entry in items:
			if entry[0].has_point(at):return entry[1]
		return ""

	func _input(e):
		if testing:return
		route_event(e)
	func route_event(e):
		if e is InputEventKey and e.pressed and not e.echo:
			var code=e.keycode
			if page=="home" and code==KEY_F4 and not e.alt_pressed:
				route("inspect")
				return
			if page=="home" and view and code!=KEY_F11:
				if code==KEY_ESCAPE:route("homeview")
				return
			if e.ctrl_pressed and code in [KEY_EQUAL,KEY_MINUS,KEY_0]:
				var levels=[1.,1.15,1.25]
				user_scale=1. if code==KEY_0 else levels[clampi(levels.find(user_scale)+(1 if code==KEY_EQUAL else -1),0,2)]
				sync_layout()
				return
			if code==KEY_F11:route("full")
			elif code==KEY_ESCAPE:
				if page=="battle" and (game.mode or game.drag>=0):
					Router.cancel(game)
					game.queue_redraw()
					queue_redraw()
				else:route("main4" if page=="home" else ("leave" if page=="battle" else "back"))
			elif page=="home":
				var keys=[KEY_N,KEY_F2,KEY_B,KEY_F6]
				if keys.has(code):route("main"+str(keys.find(code)))
				if code in [KEY_UP,KEY_DOWN]:
					choice=posmod(choice+(1 if code==KEY_DOWN else -1),5)
					queue_redraw()
				if code in [KEY_ENTER,KEY_KP_ENTER]:route("main"+str(choice))
			elif page in ["maps","deck"]:
				if code in [KEY_ENTER,KEY_KP_ENTER]:route("go")
				elif code==KEY_TAB:route("swap")
				elif code in [KEY_UP,KEY_DOWN]:
					var delta=1 if code==KEY_DOWN else -1
					if page=="maps":route("map"+str(posmod(map_id+delta,8)))
					else:route("kit"+str(posmod(kit+delta,3)))
				elif page=="deck" and code in [KEY_LEFT,KEY_RIGHT]:
					route("era"+str(posmod(era+(1 if code==KEY_RIGHT else -1),3)))
			elif page=="battle":
				var bindings={KEY_SPACE:"run",KEY_P:"pilot",KEY_B:"rail",KEY_M:"move",KEY_A:"advance",KEY_D:"flank",KEY_S:"idle",KEY_R:"retreat",KEY_Z:"undo",KEY_F:"fit"}
				if code in bindings:route(bindings[code])
				elif code>=KEY_1 and code<=KEY_5 and code-KEY_1+offset<rosters.size():route("g"+str(rosters[offset+code-KEY_1]))
			return
		if not e is InputEventMouse:return
		if not data_ready and not (game and game.drag>=0):return
		var pos=e.position
		var id=hit(pos)
		var held=page=="battle" and game.drag>=0
		if e is InputEventMouseMotion and hover!=id and not held:
			hover=id
			if id.begins_with("main"):choice=int(id.right(1))
			queue_redraw()
		if e is InputEventMouseButton and e.pressed and not held and id!="" and e.button_index==MOUSE_BUTTON_LEFT:
			if id=="radar":
				in_overview=false
				game.field.focus_on((pos-map_rect.position)/map_rect.size*game.extent)
				game.refresh()
				queue_redraw()
			else:route(id)
			return
		if page!="battle":return
		if not held:
			for region in blocks:
				if px(region).has_point(pos):return
		var local=e.duplicate()
		local.position=game.to_local(pos)
		game.cursor=local.position
		if e is InputEventMouseMotion:
			if held:
				local.relative=e.relative/game.scale
				if game.drag==Router.Gesture.PAN:
					game.field.center-=local.relative/game.field.scale_factor
					game.field.reframe()
					game.field.present(game.frame,game.interp)
				elif game.drag in [Router.Gesture.ADVANCE,Router.Gesture.COLUMN]:
					var wp=game.field.world(local.position)
					if wp.distance_to(game.line[-1])>14:game.line.append(wp)
		elif e is InputEventMouseButton:
			if e.pressed:
				if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
					var field=game.field
					var cursor=local.position-Vector2(650,450)
					var before=cursor/field.scale_factor
					var step=1.22 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1./1.22
					var area=overview_area()
					if field.scale_factor*step<=minf(area.size.x*.5,area.size.y)/game.extent/game.scale.x:
						overview()
						return
					in_overview=false
					field.scale_factor=minf(field.MAX_ZOOM,field.scale_factor*step)
					field.center+=before-cursor/field.scale_factor
					field.reframe()
					game.refresh()
				else:
					if e.button_index==MOUSE_BUTTON_MIDDLE:in_overview=false
					game.router.press(game,local)
			elif held and game.drag_button==e.button_index:
				var was_order=game.drag in [1,2,3] and not game.selected.is_empty()
				game.router.release(game)
				if was_order:message("已提交指令    /    Z 撤销")
			queue_redraw()
		game.queue_redraw()

var desk:Desk
var surface
var args=OS.get_cmdline_user_args()
var original_mode
var original_size
func _initialize():
	call_deferred("boot")
func boot():
	original_mode=root.content_scale_mode
	original_size=root.content_scale_size
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.content_scale_size=Vector2i.ZERO
	root.title="SMOG   /   Native UI"
	surface=root
	if "--shots" in args:
		surface=SubViewport.new()
		surface.size=Vector2i(1920,1080)
		surface.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		root.add_child(surface)
	else:
		root.min_size=Vector2i(1152,720)
	desk=Desk.new()
	desk.testing="--shots" in args
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.add_child(desk)
	if desk.testing:run_checks()
	elif "--window-test" in args:window_check()

func window_check():
	await settle(4)
	check(desk.size==Vector2(root.size),"desktop viewport")
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=KEY_F4
	root.push_input(e)
	await settle()
	check(desk.view==1,"window F4 board")
	root.push_input(e)
	await settle()
	check(desk.view==2 and desk.room.imprint.visible,"window F4 full room")
	e.keycode=KEY_ESCAPE
	root.push_input(e)
	await settle()
	check(desk.view==0 and desk.page=="home","window Esc restore")
	e.keycode=KEY_F6
	root.push_input(e)
	await settle()
	check(desk.page=="settings","window F6")
	await click_id("scale2")
	check(desk.user_scale==1.25,"desktop scale")
	await click_id("back")
	await click_id("main0")
	await click_id("go")
	await settle(4)
	await click_id("buy2")
	await drain()
	check(desk.game.player().size==1,"desktop purchase")
	quit(1 if failed else 0)

func open_lan():
	desk.queue_free()
	root.content_scale_mode=original_mode
	root.content_scale_size=original_size
	root.min_size=Vector2i.ZERO
	change_scene_to_file("res://main.tscn")
	await scene_changed
	current_scene.act("lan")

func settle(n=3):
	for i in n:
		await process_frame
		await RenderingServer.frame_post_draw
func snap(name):
	await settle()
	var im=surface.get_texture().get_image()
	var file=ProjectSettings.globalize_path(OUT+name+".png").simplify_path()
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	print("SHOT ",name," ",im.get_size()," ",im.save_png(file)," overflow=",desk.overflow)

var failed=false
func check(ok,title):
	if not ok:
		failed=true
		push_error("FAILED  "+title)
	else:print("PASS  ",title)
func click_at(p,button=MOUSE_BUTTON_LEFT):
	for down in [true,false]:
		var e=InputEventMouseButton.new()
		e.position=p
		e.button_index=button
		e.pressed=down
		desk.route_event(e)
	await settle(2)
func click_id(id):
	for elem in desk.items:
		if elem[1]==id:
			await click_at(elem[0].get_center())
			return
	check(false,"missing button "+id)
func inspect_controls():
	var view=Rect2(Vector2.ZERO,surface.size)
	var bad=[]
	for a in desk.items:
		if not view.encloses(a[0]) or desk.hit(a[0].get_center())!=a[1]:
			bad.append(a[1])
	for i in desk.items.size():
		for j in range(i+1,desk.items.size()):
			if desk.items[i][0].intersects(desk.items[j][0]):bad.append([desk.items[i][1],desk.items[j][1]])
	var unit=0.
	for p in desk.blocks:unit+=p.get_area()
	print("METRICS  ",surface.size,"  ",desk.user_scale,"  controls ",desk.items.size(),"  panels ",snapped(100.*unit/(desk.w*desk.h),.1),"%  collisions ",bad)
	if not bad.is_empty():failed=true
func drain():
	for i in 100:
		await process_frame
		if desk.game.pending.is_empty() and not desk.game.session.busy:break
	await settle(2)
class Sample extends Control:
	var face:Font
	var points:int
	func _draw():
		draw_string(face,Vector2(2,points*1.5),"战斗群增援操作目标 Hfg",HORIZONTAL_ALIGNMENT_LEFT,-1,points,Color.WHITE)

func measure():
	var test=SubViewport.new()
	test.size=Vector2i(1120,160)
	test.transparent_bg=true
	test.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(test)
	var sample=Sample.new()
	sample.face=desk.ink
	sample.points=22
	test.add_child(sample)
	for count in [22,44]:
		sample.points=count
		sample.queue_redraw()
		await settle()
		var used=test.get_texture().get_image().get_used_rect()
		print("RASTER ",count," px mixed body ink height ",used.size.y)
	test.queue_free()

func run_checks():
	await snap("01-menu")
	check(desk.room.model!=null,"GLB model loaded")
	check(desk.finish_pass.size==Vector2i(960,540) and desk.room.size==desk.finish_pass.size*2,"paired room pixels at 1080p")
	check(desk.room.msaa_3d==Viewport.MSAA_DISABLED,"room MSAA disabled")
	# Verify actual cached pixels. The viewport property can still report
	# UPDATE_ONCE after the rendering server has consumed the request.
	var base=desk.room.get_texture().get_image().get_data()
	var painted=desk.finish_pass.get_texture().get_image().get_data()
	desk.room.model.hide()
	desk.resolve.hide()
	await settle(2)
	check(desk.room.get_texture().get_image().get_data()==base,"room cached between view changes")
	check(desk.finish_pass.get_texture().get_image().get_data()==painted,"pixel finish cached between view changes")
	desk.room.model.show()
	desk.resolve.show()
	check(desk.hit(desk.room.board.get_center())=="board","board uses native coordinates")
	check(desk.items.size()==6 and desk.hit(desk.room.screen.end-Vector2(115,56))=="","home footer has no controls")
	await click_id("board")
	await snap("room-board")
	check(desk.view==1 and not desk.projection.visible and desk.finish_pass.size==surface.size,"inspect board at native 1080p")
	await click_id("inspect")
	await snap("room-wide")
	check(desk.view==2 and desk.room.imprint.visible,"room overview and slide")
	await click_id("homeview")
	check(desk.view==0 and desk.projection.visible,"back from room")

	inspect_controls()
	await click_id("main3")
	await click_id("scan")
	await click_id("back")
	desk.choice=0
	desk.queue_redraw()
	await snap("menu-clean")
	await click_id("main3")
	await click_id("scan")
	await click_id("back")
	desk.choice=0
	check(desk.scanlines and desk.projection.visible,"home scan toggle and return")
	desk.user_scale=1.25
	desk.sync_layout()
	surface.size=Vector2i(1280,800)
	await snap("menu-large-1280")
	inspect_controls()
	desk.user_scale=1.
	desk.sync_layout()
	await measure()
	surface.size=Vector2i(3440,1440)
	await snap("menu-3440")
	inspect_controls()
	surface.size=Vector2i(3840,2160)
	await snap("menu-3840")
	check(desk.finish_pass.size==Vector2i(960,540) and desk.hit(desk.room.board.get_center())=="board","UHD grid and board coordinates")
	inspect_controls()
	if "--home-only" in args:
		quit(1 if failed or not desk.overflow.is_empty() else 0)
		return
	surface.size=Vector2i(1920,1080)
	await settle()
	await click_id("main0")
	await snap("02-deploy")
	check(not desk.projection.visible,"no projection outside main menu")
	for i in 8:
		await click_id("map"+str(i))
		inspect_controls()
	await click_id("swap")
	await snap("02-deck")
	await click_id("swap")
	for dim in [Vector2i(1280,800),Vector2i(1440,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3440,1440),Vector2i(3840,2160)]:
		surface.size=dim
		await settle(2)
		for zoom in [1.,1.15,1.25]:
			desk.user_scale=zoom
			desk.sync_layout()
			await settle(2)
			inspect_controls()
			if dim.x==3840 and zoom==1.25:await snap("deploy-3840-large")
			desk.route("swap")
			await settle(2)
			inspect_controls()
			desk.route("swap")
			await settle(1)
	desk.user_scale=1.
	surface.size=Vector2i(1920,1080)
	await settle()
	await click_id("go")
	await settle(12)
	await snap("03-live")
	var game=desk.game
	for dim in [Vector2i(3440,1440),Vector2i(3840,2160),Vector2i(1920,1080)]:
		surface.size=dim
		await settle()
		for zoom in [1.25,1.]:
			desk.user_scale=zoom
			desk.sync_layout()
			await settle()
			var safe_gates=true
			for team in game.session.data.entries:
				for a in team:
					var p=game.to_global(game.field.screen(Vector2(a[0],a[1])))
					var gate=Rect2(p-13*game.scale,26*game.scale)
					if not Rect2(Vector2.ZERO,Vector2(dim)).encloses(gate):safe_gates=false
					for panel in desk.blocks:
						if desk.px(panel).intersects(gate):safe_gates=false
					if desk.px(Rect2(desk.w*.5-287,88,574,44)).intersects(gate):safe_gates=false
			check(safe_gates,"all six gates clear "+str(dim)+" scale "+str(zoom))
			if dim.x==3440 and zoom==1.25:await snap("overview-3440")
	print("LIVE ",game.frame.tick," ",game.frame.money," ",desk.rosters," ",game.field.scaler.internal)
	await click_id("buy2")
	await drain()
	print("PURCHASE ",game.frame.money," ",game.player().size," ",game.message)
	check(game.frame.money<2160 and game.player().size>0,"real T72 order")
	await click_id("buy1")
	await drain()
	await click_id("advance")
	await click_at(Vector2(1025,506),MOUSE_BUTTON_RIGHT)
	await drain()
	check(game.player().mode==2 and not game.player().line.is_empty(),"paused advance through game router")
	await click_id("new")
	await drain()
	check(desk.rosters.size()>1,"second group")
	await click_id("buy0")
	await drain()
	await click_id("buy7")
	await drain()
	await click_id("g0")
	await click_id("run")
	for i in 190:
		await process_frame
		if game.frame.tick>=10:break
	await click_id("run")
	await drain()
	check(game.frame.tick>0 and game.paused,"simulation advances then pauses")
	print("STATE ",game.frame.tick," ",game.frame.money," ",game.player().center," ",game.player().line)
	desk.in_overview=false
	game.field.scale_factor=.62
	game.field.focus_on(game.player().center+Vector2(354,0))
	desk.notice=""
	game.refresh()
	await settle(10)
	await snap("04-command")
	inspect_controls()
	await click_id("rail")
	await snap("05-reinforce")
	for j in 4:
		await click_id("new")
		await drain()
	check(desk.rosters.size()==6,"six real groups")
	await click_id("prev")
	await click_id("next")
	await click_id("g5")
	check(game.selected.has(5),"paging and selection")
	await click_id("prev")
	await click_id("g0")
	for dim in [Vector2i(1280,800),Vector2i(1440,900),Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(3440,1440),Vector2i(3840,2160)]:
		surface.size=dim
		await settle()
		for zoom in [1.,1.15,1.25]:
			desk.user_scale=zoom
			desk.sync_layout()
			await settle()
			inspect_controls()
			if zoom==1. and dim.x>=2560:await snap("hud-"+str(dim.x))
			if dim.x==3840 and zoom>1.2:await snap("hud-3840-large")
	var pos=game.field.center
	await click_at(desk.map_rect.get_center())
	check(game.field.center.distance_to(pos)>1,"4k 125% radar recenter")
	await click_id("rail")
	await click_id("advance")
	var old_line=game.player().line.duplicate()
	await click_at(Vector2(2020,900),MOUSE_BUTTON_RIGHT)
	await drain()
	check(game.player().mode==2 and not game.player().line.is_empty() and game.player().line!=old_line,"4k 125% changed route")
	print("WIDTH FAILURES ",desk.overflow)
	check(desk.overflow.is_empty(),"type fits")
	await click_id("leave")
	await click_id("confirm")
	check(desk.page=="home","return")
	quit(1 if failed else 0)
