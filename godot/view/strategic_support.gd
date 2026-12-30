extends RefCounted
const Rules=preload("res://sim/nuclear_strike.gd")
const Hud=preload("res://view/hud_layout.gd")
const COLORS:=[Color.WHITE,Color("ff6856"),Color("ffa653"),Color("ffda72"),Color("89e4c4"),Color("88daed")]
var aiming:=false
var lock:=Vector2.INF
const Plume=preload("res://view/volume/plume.gd")
var layer:Plume
var scar:=false

func panel(c) -> Rect2:
	return Rect2(9,159 if c.debug else 68,164,64)

func visible(c) -> bool:
	return not (c.big_map or c.conditions.expanded or c.generating or c.popup!="" or c.frame.winner>=0)

func cancel():
	aiming=false
	lock=Vector2.INF

func aimed(c) -> Vector2:
	if lock.is_finite(): return lock
	if not aiming or c.cursor.y<43 or c.cursor.y>=797 or c.cursor.x>=Hud.FIELD.x or panel(c).has_point(c.cursor): return Vector2.INF
	# A flag is raised above its point on the ground. Both are selectable.
	for i in c.frame.points.size():
		if not c.frame.point_masks[i]: continue
		var q:Vector2=c.field.screen(c.frame.points[i])
		if c.cursor.distance_to(q)<13. or c.cursor.distance_to(q-Vector2(0,30))<18.: return c.frame.points[i]
	var p:Vector2=c.field.world(c.cursor)
	if p.x<0. or p.y<0. or p.x>=c.extent or p.y>=c.extent: return Vector2.INF
	if c.field.screen(p).distance_to(c.cursor)>maxf(6.,c.field.scale_factor*2.): return Vector2.INF
	return p

func mouse(c,event:InputEventMouseButton) -> bool:
	if not visible(c) or c.router.captured(c) or c.menu>=0: return false
	if not event.pressed: return false
	var d:Dictionary=c.frame.defcon
	if aiming and event.button_index==MOUSE_BUTTON_RIGHT:
		cancel()
		c.queue_redraw()
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT: return false
	var r:=panel(c)
	if r.has_point(c.cursor):
		if d.due>=0:
			c.field.center=c.field.project(d.target)
			c.field.reframe()
			c.field.present(c.frame,c.interp)
		elif not d.ready:
			c.notify("首次交火进入 DEFCON 4" if d.level==5 else "交战烈度与战局进度推动升级")
		elif c.cursor.y<r.position.y+30: return true
		elif lock.is_finite():
			c.pending.append(["nuclear",lock])
			cancel()
		elif aiming: cancel()
		else:
			c.show_service=false
			c.router.cancel(c)
			c.air_panel.armed=false
			c.message=""
			aiming=true
		c.queue_redraw()
		return true
	if aiming:
		if c.cursor.x>=Hud.FIELD.x or c.cursor.y<43 or c.cursor.y>=797:
			cancel()
			return false
		lock=Vector2.INF
		lock=aimed(c)
		c.queue_redraw()
		return true
	return false

func update(c):
	var d:Dictionary=c.frame.defcon
	if not d.ready or not visible(c): cancel()
	var hit:bool=d.impact>=0
	if scar!=hit:
		scar=hit
		c.field.land.set_shader_parameter("blast_scar",Vector3(d.target.x,d.target.y,Rules.CORE if hit else 0.))
	if not hit: return
	if not layer:
		layer=Plume.new()
		layer.attach(c)
	var t:=maxf(0.,(c.frame.tick-d.impact+clampf(c.interp,0.,1.))*.2)
	if layer.visible or t<30.: layer.update(c,d.target,t)

func radar(c):
	var d:Dictionary=c.frame.defcon
	var p:Vector2=d.target if d.due>=0 else lock
	if not p.is_finite(): return
	var at:Vector2=c.radar.position+p*c.radar.size/c.extent
	var size:=maxf(4.,Rules.EDGE*c.radar.size.x/c.extent)
	c.draw_arc(at,size,0.,TAU,40,c.RED,2.)
	c.pixel_mark(at.round(),3,c.GOLD)

func ring(c,p:Vector2,r:float,ink:Color):
	var points:=PackedVector2Array()
	for i in 81:
		points.append(c.field.screen(p+Vector2.RIGHT.rotated(i*TAU/80.)*r))
	c.pixel_path(points,ink,2)

func designator(c):
	var d:Dictionary=c.frame.defcon
	if d.impact>=0 or c.big_map: return
	if d.due<0 and not aiming: return
	var p:Vector2=d.target if d.due>=0 else aimed(c)
	if not p.is_finite(): return
	var q:Vector2=c.field.screen(p)
	ring(c,p,Rules.EDGE,c.GOLD)
	ring(c,p,Rules.CORE,c.RED)
	for i in 4:
		var axis:=Vector2.RIGHT.rotated(PI*.5*i)
		c.pixel_trace(q+axis*5.,q+axis*16.,c.RED,3)
	var flags:=""
	for i in c.frame.points.size():
		if c.frame.point_masks[i] and p.distance_to(c.frame.points[i])<=Rules.CORE:
			flags+=c.frame.point_ids[i]
	if not flags.is_empty():
		c.box(Rect2(q+Vector2(-43,18),Vector2(86,20)),c.INK,c.RED)
		c.label(q.x-36,q.y+33,"影响据点 "+flags,c.RED)

func hazard(c,p:Vector2,ink:Color):
	c.draw_circle(p,2.,ink)
	for i in 3:
		var a:=TAU*i/3.
		c.draw_arc(p,6.,a,a+PI/3.,6,ink,5.)

func draw(c):
	if not visible(c): return
	var d:Dictionary=c.frame.defcon
	var level:int=d.level
	var ink:Color=COLORS[level]
	var r:=panel(c)
	var x:=int(r.position.x)
	var y:=int(r.position.y)
	var hover:=r.has_point(c.cursor)
	var incoming:bool=d.due>=0 and d.impact<0
	var active:bool=d.ready or incoming
	var remain:=maxf(0.,(d.due-c.frame.tick)*.2)
	c.box(r,c.INK,ink if active or hover else Color("356172"))
	c.label(x+8,y+17,"DEFCON  "+str(level),ink)
	for i in 5:
		c.pixel_block(Rect2(x+78+i*16,y+8,13,8),ink if i>=level-1 else Color("243943"))
	c.pixel_block(Rect2(x+7,y+23,150,3),Color("203a48"))
	c.pixel_block(Rect2(x+7,y+23,floori(150.*d.progress),3),ink)
	var tint:Color=ink if active else c.DIM
	var box:=Rect2(x+5,y+31,154,28)
	c.pixel_block(box,Color("48201f") if active else Color("112c37"))
	if active: c.pixel_block(box,tint,false,1)
	hazard(c,Vector2(x+20,y+45),tint)
	var title:="战术核打击   D1 解锁"
	if d.ready: title="战术核打击   可用 ×1"
	if aiming: title="确认打击   不可撤回" if lock.is_finite() else "选择目标   右键取消"
	if incoming: title="打击预警    %.1f 秒"%remain
	if d.impact>=0: title="战术核打击   已使用"
	c.label(x+35,y+50,title,tint)
	if hover and d.impact<0 and not incoming and not aiming:
		c.box(Rect2(x,y+66,233,38),c.INK,ink)
		c.label(x+7,y+81,"每局一次   8 秒预警" if d.ready else ("首次交火后开始升级" if level==5 else "下一级进度 %d%%   烈度 %d%%"%[int(d.progress*100),int(c.frame.heat*100)]),ink)
		c.label(x+7,y+97,"左键选点，再点左侧确认" if d.ready else "烈度越高、战局越深入，升级越快",c.LIGHT)
	var text:=""
	if aiming:
		text="左键选点，再点左侧确认   右键 / ESC 取消"
		if lock.is_finite(): text="目标已锁定   红圈摧毁据点，黄圈内有友伤   左侧确认"
	elif incoming: text="战术核打击   %.1f 秒   撤离警戒区   点击左侧定位"%remain
	elif d.impact>=0 and c.frame.tick-d.impact<26: text="战术核打击已落地"+("   据点 "+d.disabled+" 永久失效" if d.disabled!="" else "")
	elif hover and d.ready: text="每局一次   8 秒预警   红圈摧毁据点，黄圈内有友伤"
	elif d.changed>=0 and c.frame.tick-d.changed<15:
		text="DEFCON  %d    "%level+("战术核打击已授权" if level==1 else "战局升级")
	if text!="":
		var w:=int(c.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)+32
		var start:=Hud.MID-w/2
		c.box(Rect2(start,46,w,29),c.INK,ink)
		c.label(start+16,65,text,ink)
