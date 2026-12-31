extends RefCounted
## Four persistent commands. Effects and warnings are driven only from the
## two authorised, immutable timelines in the currently displayed frame.
const Support=preload("res://sim/tactical_support.gd")
const Hud=preload("res://view/hud_layout.gd")
const Plume=preload("res://view/volume/plume.gd")
const BlizzardEffect=preload("res://view/blizzard_effect.gd")
const Clock=preload("res://sim/escalation.gd")
const KEYS:=["artillery","stand","blizzard","nuclear"]
const STATES:=["batteries","stands","blizzards","nukes"]
const LABELS:=["远程炮击","增援加急","局部暴雪","战术核打击"]
const Pace=preload("res://sim/pace.gd")
const COLORS:=[Color.WHITE,Color("ff775f"),Color("ffa95c"),Color("ffda72"),Color("84e9ae"),Color("84ddec")]
const COOLDOWN:=[Support.Artillery.COOLDOWN,Support.STAND_COOLDOWN,Support.Blizzard.COOLDOWN,Support.Nuclear.COOLDOWN]
const TINT:=[Color("ffc67c"),Color("98ebac"),Color("a8e6ff"),Color("ff8e75")]
const HEIGHT:=26
const WIDTH:=164
const HEADER:=30
var choice:=-1
var aiming:bool:
	get: return choice>=0
var lock:=Vector2.INF
var clouds:Array[Plume]=[null,null]
var storms:=[BlizzardEffect.new(),BlizzardEffect.new()]
var flight:=preload("res://view/nuclear_flight.gd").new()
var salvo:=preload("res://view/artillery_salvo.gd").new()
var layer:Plume:
	get: return clouds[0]
var scar:=false

func panel(c) -> Rect2:
	return Rect2(9,187 if c.debug else 68,WIDTH,HEADER+HEIGHT*4+4)

func row(c,i:int) -> Rect2:
	return Rect2(panel(c).position+Vector2(5,HEADER+HEIGHT*i),Vector2(WIDTH-10,HEIGHT-2))

func visible(c) -> bool:
	return not (c.big_map or c.conditions.expanded or c.generating or c.popup!="" or c.frame.winner>=0)

func cancel():
	choice=-1
	lock=Vector2.INF

func active(s:Dictionary,i:int,tick:int) -> bool:
	if i==3: return s.due>=0 and s.impact<0
	return s.end>tick

# Clicking a warning locates its source of danger without changing orders.
func alerts(c) -> Array:
	var rows:=[]
	for i in [3,2,0,1]:
		for s in c.frame.defcon[STATES[i]]:
			if not s.team or not active(s,i,c.frame.tick): continue
			rows.append([i,Rect2(panel(c).position+Vector2(0,panel(c).size.y+4+22*rows.size()),Vector2(WIDTH,20)),s])
	return rows

func aimed(c) -> Vector2:
	if lock.is_finite(): return lock
	if not aiming or c.cursor.y<43 or c.cursor.y>=797 or c.cursor.x>=Hud.FIELD.x or panel(c).has_point(c.cursor): return Vector2.INF
	for warning in alerts(c):
		if warning[1].has_point(c.cursor): return Vector2.INF
	var size:=Hud.flag_radius(c.frame.ranges)
	for i in c.frame.points.size():
		if not c.frame.point_masks[i]: continue
		var q:Vector2=c.field.screen(c.frame.points[i])
		if c.cursor.distance_to(q)<13.: return c.frame.points[i]
		if not c.air_mode and Hud.on_flag(c.cursor,q,size,c.frame.point_masks[i]): return c.frame.points[i]
	var p:Vector2=c.field.world(c.cursor)
	if p.x<0. or p.y<0. or p.x>=c.extent or p.y>=c.extent: return Vector2.INF
	if c.field.screen(p).distance_to(c.cursor)>maxf(6.,c.field.scale_factor*2.): return Vector2.INF
	if choice==3 and Support.Nuclear.objective(c.frame.points,c.frame.point_masks,p,c.frame.ranges.point)<0: return Vector2.INF
	return p

func locate(c,p:Vector2):
	c.field.center=c.field.project(p)
	c.field.reframe()
	c.field.present(c.frame,c.interp)
	c.queue_redraw()

func select(c,i:int):
	var d:Dictionary=c.frame.defcon
	var s:Dictionary=d[STATES[i]][0]
	if not s.ready:
		if i==3 and c.frame.deathmatch and not active(s,i,c.frame.tick):
			c.notify("死斗中   核打击已停用")
			return
		if i!=1 and (active(s,i,c.frame.tick) or i==3 and s.impact>=0): locate(c,s.target)
		elif d.level>Clock.GATES[KEYS[i]]: c.notify("DEFCON %d 解锁   交火后积累升级进度"%Clock.GATES[KEYS[i]])
		else: c.notify("技能生效中" if active(s,i,c.frame.tick) else "技能冷却中")
		return
	if choice==i:
		if i==3 and lock.is_finite() and Support.Nuclear.objective(c.frame.points,c.frame.point_masks,lock,c.frame.ranges.point)<0:
			lock=Vector2.INF
			c.notify("据点已失效，请重新选择")
			return
		if lock.is_finite(): c.pending.append([KEYS[i],lock])
		cancel()
		return
	c.show_service=false
	c.router.cancel(c)
	c.air_panel.armed=false
	c.message=""
	if i==1: c.pending.append(["stand",true])
	else: choice=i

func mouse(c,event:InputEventMouseButton) -> bool:
	if not visible(c) or c.router.captured(c) or not event.pressed: return false
	if aiming and event.button_index==MOUSE_BUTTON_RIGHT:
		cancel()
		c.queue_redraw()
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT: return false
	if panel(c).has_point(c.cursor):
		for i in 4:
			if row(c,i).has_point(c.cursor):
				select(c,i)
				c.queue_redraw()
				break
		return true
	for warning in alerts(c):
		if not warning[1].has_point(c.cursor): continue
		var i:int=warning[0]
		if i!=1: locate(c,warning[2].target)
		return true
	if aiming:
		if c.cursor.x>=Hud.FIELD.x or c.cursor.y<43 or c.cursor.y>=797:
			cancel()
			return false
		lock=Vector2.INF
		lock=aimed(c)
		if choice==3 and not lock.is_finite(): c.notify("仅能瞄准有效据点内的地面")
		c.queue_redraw()
		return true
	return false

func update(c):
	var d:Dictionary=c.frame.defcon
	if aiming and (not visible(c) or not d[STATES[choice]][0].ready): cancel()
	if choice==3 and lock.is_finite() and Support.Nuclear.objective(c.frame.points,c.frame.point_masks,lock,c.frame.ranges.point)<0: lock=Vector2.INF
	scar=not c.frame.environment.craters.is_empty()
	while storms.size()<d.nukes.size():
		storms.append(BlizzardEffect.new())
		clouds.append(null)
	for team in d.nukes.size():
		storms[team].update(c,d.blizzards[team])
		var n:Dictionary=d.nukes[team]
		var cloud:Plume=clouds[team]
		if n.impact<0:
			if cloud and cloud.visible: cloud.update(c,n.target,Plume.LIFETIME)
			continue
		var t:=maxf(0.,(c.frame.tick-n.impact+clampf(c.interp,0.,1.))*.2)
		if not cloud:
			if t>=Plume.LIFETIME: continue
			cloud=Plume.new()
			cloud.attach(c)
			clouds[team]=cloud
		if cloud.visible or t<Plume.LIFETIME: cloud.update(c,n.target,t)

static func radius(ranges:Dictionary,index:int) -> float:
	match index:
		0: return ranges.artillery
		2: return ranges.snow
		3: return ranges.edge
	return 0.

func marker(c,p:Vector2,i:int,ink:Color):
	var at:Vector2=c.radar.position+c.field.chart_point(p)*c.radar.size/c.extent
	var size:=maxf(2.,radius(c.frame.ranges,i)*c.radar.size.x/c.extent)
	c.chart.circle(c,at,size,ink,2)
	c.pixel_mark(at.round(),2,ink)

func radar(c):
	if lock.is_finite(): marker(c,lock,choice,c.GOLD)
	for i in [0,2,3]:
		for s in c.frame.defcon[STATES[i]]:
			if active(s,i,c.frame.tick): marker(c,s.target,i,c.RED if s.team else TINT[i])

func ring(c,p:Vector2,r:float,ink:Color,thickness:int):
	var points:=PackedVector2Array()
	for i in 65:
		points.append(c.field.screen(p+Vector2.RIGHT.rotated(i*TAU/64.)*r))
	c.pixel_path(points,ink,thickness)

func zone(c,p:Vector2,index:int,ink:Color,preview:bool):
	var q:Vector2=c.field.screen(p)
	if not Rect2(Vector2.ZERO,Hud.FIELD).grow((float(c.frame.ranges.limit) if index==2 else radius(c.frame.ranges,index))*1.55*c.field.scale_factor+45.).has_point(q): return
	ring(c,p,radius(c.frame.ranges,index),ink,2 if preview or index==3 else 1)
	if index==3: ring(c,p,c.frame.ranges.core,c.RED,2)
	if index==2: ring(c,p,c.frame.ranges.limit,Color(ink,.40),1)
	if not preview and index!=3: return
	for i in 4:
		var axis:=Vector2.RIGHT.rotated(PI*.5*i)
		c.pixel_trace(q+axis*5.,q+axis*16.,ink,2)
	if index!=3: return
	var flags:=""
	for i in c.frame.points.size():
		if c.frame.point_masks[i] and p.distance_to(c.frame.points[i])<=c.frame.ranges.core:
			flags+=c.frame.point_ids[i]
	if not flags.is_empty():
		c.box(Rect2(q+Vector2(-46,18),Vector2(92,20)),c.INK,c.RED)
		c.label(q.x-39,q.y+33,"影响据点 "+flags,c.RED)

func designator(c):
	if c.big_map: return
	for i in [0,2,3]:
		for s in c.frame.defcon[STATES[i]]:
			if not active(s,i,c.frame.tick): continue
			var color:Color=c.RED if s.team else TINT[i]
			if i!=2 or s.impact<0: zone(c,s.target,i,Color(color,1. if s.impact<0 else .57),false)
			if i==0: salvo.draw(c,s)
			if i==3: flight.draw(c,s)
	if aiming:
		if choice==3:
			for j in c.frame.points.size():
				if c.frame.point_masks[j]: ring(c,c.frame.points[j],c.frame.ranges.point,Color(c.GOLD,.95),2)
		var p:=aimed(c)
		if p.is_finite(): zone(c,p,choice,c.GOLD,true)

func icon(c,p:Vector2,i:int,ink:Color):
	match i:
		0:
			for j in 3:
				var q:=p+Vector2((j-1)*5,0)
				c.pixel_trace(q+Vector2(2,-5),q+Vector2(-2,2),ink,2)
				c.pixel_block(Rect2(q+Vector2(-4,4),Vector2(3,2)),ink)
		1:
			c.pixel_path(PackedVector2Array([p+Vector2(-6,-5),p+Vector2(0,-7),p+Vector2(6,-5),
				p+Vector2(5,3),p+Vector2(0,7),p+Vector2(-5,3),p+Vector2(-6,-5)]),ink,2)
			c.pixel_trace(p+Vector2(0,-3),p+Vector2(0,3),ink,2)
		2:
			for j in 6:
				var d:=Vector2.UP.rotated(j*PI/3.)
				c.pixel_trace(p,p+d*7.,ink,1)
				for side:float in [-1.,1.]: c.pixel_trace(p+d*4.,p+d*5.+d.orthogonal()*side*2.,ink)
		3:
			c.draw_circle(p,2.,ink)
			for j in 3:
				var a:=TAU*j/3.
				c.draw_arc(p,6.,a,a+PI/3.,6,ink,5.)

func remaining(s:Dictionary,i:int,tick:int) -> String:
	if i!=1 and s.impact<0: return "%.1f 秒"%maxf(0.,(s.due-tick)*.2)
	return "%d 秒"%ceili((s.end-tick)*.2)

func status(c,i:int,s:Dictionary) -> String:
	if choice==i: return "确认" if lock.is_finite() else "选点"
	if c.frame.defcon.level>Clock.GATES[KEYS[i]]: return "D%d 解锁"%Clock.GATES[KEYS[i]]
	if s.ready: return "可用"
	if active(s,i,c.frame.tick): return remaining(s,i,c.frame.tick)
	if i==3 and c.frame.deathmatch: return "停用"
	return "%d:%02d"%[ceili((s.available-c.frame.tick)*.2)/60,ceili((s.available-c.frame.tick)*.2)%60]

func tip(c,i:int,r:Rect2):
	var details:=[
		"半径 %d 米   3 秒预警   25 秒散布 38 发"%roundi(c.frame.ranges.artillery*Pace.METRES),
		"60 秒内增援免集结，直接出发   费用照常",
		"持续 75 秒   随风与地势蔓延至 %d 米"%roundi(c.frame.ranges.limit*Pace.METRES),
		"限据点内   8 秒预警   内外圈 %d / %d 米"%[roundi(c.frame.ranges.core*Pace.METRES),roundi(c.frame.ranges.edge*Pace.METRES)]]
	var action:="直接生效   手动命令仍可执行" if i==1 else "左键选点，再点本行确认   范围内有友伤"
	if c.frame.defcon.level>Clock.GATES[KEYS[i]]: action="DEFCON %d 解锁   交火后积累升级进度"%Clock.GATES[KEYS[i]]
	elif not c.frame.defcon[STATES[i]][0].ready:
		action="冷却 %d 秒   从启动时开始计算"%(COOLDOWN[i]/5)
		if i==0 and c.frame.defcon.batteries[0].due<0: action="开局准备 90 秒   后续冷却 150 秒"
		if i==3: action="据点已全部摧毁   死斗中停用" if c.frame.deathmatch else "冷却后可再次发射   点击定位上次打击"
	var left:=r.end.x+11.
	c.box(Rect2(left,r.position.y-7,272,41),c.INK,TINT[i])
	c.label(left+8,r.position.y+9,details[i],c.LIGHT)
	c.label(left+8,r.position.y+26,action,TINT[i])

# Warn before confirmation, including maps where one core covers two flags.
static func last_target(frame:Dictionary,p:Vector2) -> bool:
	var any:=false
	for i in frame.points.size():
		if not frame.point_masks[i]: continue
		if p.distance_to(frame.points[i])>frame.ranges.core: return false
		any=true
	return any

func banner(c,text:String,ink:Color):
	if text=="": return
	var w:=int(c.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)+32
	var start:=Hud.MID-w/2
	c.box(Rect2(start,46,w,29),c.INK,ink)
	c.label(start+16,65,text,ink)

func draw(c):
	if not visible(c): return
	var d:Dictionary=c.frame.defcon
	var level:int=d.level
	var ink:Color=COLORS[level]
	var r:=panel(c)
	var x:=int(r.position.x)
	var y:=int(r.position.y)
	var hover:=-1
	c.box(r,c.INK,ink)
	c.label(x+8,y+17,"DEFCON  "+str(level),ink)
	for i in 5:
		c.pixel_block(Rect2(x+82+i*15,y+9,12,7),ink if i<=5-level else Color("243943"))
	c.pixel_block(Rect2(x+7,y+23,150,3),Color("203a48"))
	c.pixel_block(Rect2(x+7,y+23,floori(150.*d.progress),3),ink)
	for i in 4:
		var s:Dictionary=d[STATES[i]][0]
		var slot:=row(c,i)
		var focus:=slot.has_point(c.cursor)
		if focus: hover=i
		var ongoing:=active(s,i,c.frame.tick)
		var tint:Color=TINT[i] if s.ready or ongoing else c.DIM
		var bg:=Color("0d2733") if s.ready else Color("0a202b")
		if ongoing: bg=Color("24363d")
		if focus or choice==i: bg=Color("254355") if i!=3 else Color("492922")
		c.pixel_block(slot,bg)
		if focus or choice==i or ongoing: c.pixel_block(slot,tint,false,1)
		icon(c,slot.position+Vector2(13,12),i,tint)
		var baseline:=slot.position.y+17
		c.label(x+31,baseline,LABELS[i],c.LIGHT if s.ready else tint)
		var text:=status(c,i,s)
		var w:float=c.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		c.label(x+WIDTH-11-w,baseline,text,tint)
	for warning in alerts(c):
		var i:int=warning[0]
		var s:Dictionary=warning[2]
		var area:Rect2=warning[1]
		c.box(area,Color("321b20"),c.RED)
		c.label(x+7,area.position.y+15,"敌方 "+LABELS[i],c.RED)
		c.label(x+112,area.position.y+15,remaining(s,i,c.frame.tick),c.LIGHT)
	if hover>=0 and not aiming: tip(c,hover,row(c,hover))
	elif r.has_point(c.cursor) and c.cursor.y<y+HEADER and level>1:
		var info:="首次交火后开始升级" if d.contact<0 else "升级 %d%%   烈度 %d%%"%[int(d.progress*100),int(c.frame.heat*100)]
		c.box(Rect2(r.end.x+6,y,161,24),c.INK,ink)
		c.label(r.end.x+13,y+17,info,ink)
	for team in ([1,3,0,2] if d.nukes.size()==4 else [1,0]):
		var n:Dictionary=d.nukes[team]
		if active(n,3,c.frame.tick):
			var side:="敌方" if n.team else ("友军" if team==2 else "我方")
			banner(c,side+"核打击   "+remaining(n,3,c.frame.tick)+"   撤离警戒区   点击左侧定位",c.RED)
			return
	if aiming:
		var instruction:="金色据点圈内选点   再点左侧确认" if choice==3 else "左键选点   再点左侧确认   右键 / ESC 取消"
		if lock.is_finite():
			instruction="目标已锁定   范围内有友伤   再点左侧确认"
			if choice==3 and last_target(c.frame,lock):
				instruction="命中后进入死斗   双方停止补员   有友伤   再点左侧确认"
		banner(c,LABELS[choice]+"    "+instruction,TINT[choice])
		return
	for n in d.nukes:
		if n.impact>=0 and c.frame.tick-n.impact<26:
			banner(c,"核打击已落地"+("   据点 "+n.disabled+" 永久失效" if n.disabled!="" else ""),c.RED)
			return
	if c.frame.deathmatch and c.frame.tick-c.frame.deathmatch_at<60:
		banner(c,"核打击已停用   未入场订单已退款   仅补弹药",c.GOLD)
	elif d.changed>=0 and c.frame.tick-d.changed<15:
		var info:String="首次交火" if level==Clock.CONTACT else LABELS[4-level]+" 已授权"
		banner(c,"DEFCON  %d    "%level+info,ink)
