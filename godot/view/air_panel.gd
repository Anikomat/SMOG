extends RefCounted
const Commands=preload("res://sim/player_commands.gd")
const C=preload("res://sim/air_catalog.gd")
const Combat=preload("res://sim/air_combat.gd")
const Hud=preload("res://view/hud_layout.gd")
const Jet=preload("res://sim/airframe.gd")
const Era=preload("res://sim/eras.gd")
const MISSIONS:=["未派遣","全场制空","全场拦截","全场近援","地毯轰炸"]
const CATALOG_END:=Hud.TOP+8*Hud.ROW
var selected:=-1
var offset:=0
var watch:=-1
var task:=0
var armed:=false
var previous_page:=0
var saved_scroll:=0

func visible_count(c) -> int:
	return 12 if c.frame.deathmatch else 3

func current(c) -> Dictionary:
	for f in c.frame.air.crews:
		if f.id==selected: return f
	return {}

func pick(c,f:Dictionary):
	selected=f.id
	task=f.task if f.task else C.JETS[f.kind].tasks[0]
	armed=f.alive>0 and task==C.CARPET and f.ready and f.task==C.NONE
	c.queue_redraw()

func refresh(c):
	var crews:Array=c.frame.air.crews
	if crews.is_empty(): return
	if watch>=0 and crews.size()>watch:
		watch=-1
		pick(c,crews[-1])
		offset=maxi(0,crews.size()-visible_count(c))
	elif selected<0: pick(c,crews[0])
	var f:=current(c)
	if f.is_empty() or not f.alive: armed=false
	offset=clampi(offset,0,maxi(0,crews.size()-visible_count(c)))

func toggle(c,on:bool,category:=-1):
	var was_air:bool=c.air_mode
	if on:
		if not was_air:
			previous_page=c.page
			saved_scroll=c.card_row
		c.page=c.Market.AIR
		c.card_row=0
	else:
		c.page=category if category>=0 else previous_page
		c.card_row=saved_scroll if was_air and c.page==previous_page else 0
	if was_air==on:
		c.queue_redraw()
		return
	c.message=""
	c.big_map=false
	c.router.cancel(c)
	c.group_boxes.clear()
	if on:
		refresh(c)
		var f:=current(c)
		if not f.is_empty(): pick(c,f)
	else: armed=false
	c.queue_redraw()

func act(c,key:String,value:int) -> bool:
	if not c.air_mode and key!="jet_buy": return false
	if c.frame.deathmatch and key in ["jet_buy","jet_auto","jet_priority","jet_fill"]:
		c.notify("死斗   停止购入与补机")
		return true
	var f:=current(c)
	match key:
		"jet_buy":
			if value<0 or value>=C.CARD_COUNT: return true
			if not c.match_slots.is_empty() and not c.match_slots.has(c.Battle.Loadout.JET+value):return true
			var model:=C.jet(C.card_kind(value),C.card_era(value),value>=C.SIDE_CARDS)
			if c.frame.money<model.price:
				c.notify("部署资金不足")
				return true
			watch=c.frame.air.crews.size()
			var request:=["air_buy",C.card_kind(value),C.card_era(value)]
			if value>=C.SIDE_CARDS: request.append(true)
			c.pending.append(request)
		"jet_select":
			for row in c.frame.air.crews:
				if row.id==value: pick(c,row)
		"jet_task":
			if f.is_empty() or not f.alive or value not in C.JETS[f.kind].tasks: return true
			task=value
			armed=task==C.CARPET
			if not armed: c.pending.append(Commands.assignment(selected,task))
		"jet_recall":
			if f.is_empty(): return true
			c.pending.append(Commands.assignment(selected,C.NONE))
			armed=false
		"jet_auto":
			if not f.is_empty(): c.pending.append(["air_auto",selected])
		"jet_priority":
			if not f.is_empty(): c.pending.append(["air_priority",selected,(f.priority+1)%3])
		"jet_fill":
			if f.is_empty(): return true
			if c.frame.money<f.spare:
				c.notify("补机资金不足")
				return true
			c.pending.append(["air_replace",selected])
		"jet_scroll": offset=clampi(offset+value,0,maxi(0,c.frame.air.crews.size()-visible_count(c)))
		_: return false
	c.queue_redraw()
	return true

func point_at(c,at:Vector2) -> Vector2:
	var p:Vector2
	if c.radar.has_point(at): p=c.field.chart_point((at-c.radar.position)/c.radar.size*c.extent)
	elif c.big_map or at.x>=Hud.FIELD.x or at.y<41 or at.y>775: return Vector2.INF
	else:
		p=c.field.world(at)
	return p if C.is_inside(p,c.extent) else Vector2.INF

func keypress(c,key:int) -> bool:
	if key==KEY_Y:
		toggle(c,not c.air_mode)
		return true
	if not c.air_mode: return false
	if key==KEY_ESCAPE and not c.big_map:
		toggle(c,false)
		return true
	if key in [KEY_A,KEY_D,KEY_Q,KEY_R,KEY_S,KEY_Z,KEY_L,KEY_M]: return true
	return false

func mouse(c,e) -> bool:
	if not c.air_mode or not e is InputEventMouseButton or not e.pressed: return false
	if e.button_index==MOUSE_BUTTON_RIGHT:
		if c.big_map:
			c.big_map=false
			c.queue_redraw()
		else: toggle(c,false)
		return true
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and c.cursor.x>=Hud.FIELD.x and c.cursor.y>=(Hud.TOP if c.frame.deathmatch else CATALOG_END):
		act(c,"jet_scroll",1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
		return true
	if e.button_index!=MOUSE_BUTTON_LEFT: return false
	if c.big_map and not c.radar.has_point(c.cursor):
		c.big_map=false
		c.queue_redraw()
		return true
	for item in c.reversed_buttons():
		if item[0].has_point(c.cursor):
			if item[1]=="card": return false
			c.act(item[1],item[2])
			return true
	if not c.live and c.cursor.x>=Hud.X and c.cursor.y<Hud.HEAD and not (armed and c.radar.has_point(c.cursor)): return false
	if armed and task==C.CARPET:
		var point:=point_at(c,c.cursor)
		if point.is_finite() and current(c).get("ready",false):
			c.pending.append(["air_bomb",selected,point])
			armed=false
			c.big_map=false
			c.queue_redraw()
	elif c.radar.has_point(c.cursor):
		c.field.focus_on(point_at(c,c.cursor))
		c.field.present(c.frame,c.interp)
		c.queue_redraw()
	return true

func screen(c,p:Vector2) -> Vector2:
	return (c.field.flat(p)*c.field.scale_factor+c.field.ground.position).round()

# Only the selected friendly flight shares its future entry points.
# Delayed aircraft do not appear in the radar or observation list.
func draw_entries(c,f:Dictionary):
	if f.get("waiting",0)<=0: return
	for j in f.aircraft.size():
		var element:Dictionary=f.aircraft[j]
		if element.get("delay",0)<=0 or not element.gate.is_finite(): continue
		var edge:=screen(c,element.gate)
		var axis:=edge.direction_to(screen(c,element.gate+element.approach*42.))
		if axis==Vector2.ZERO: continue
		var end:=edge+axis*21.
		if not Rect2(8,50,Hud.FIELD.x-16,675).has_point(end): continue
		for pair in [[edge,end],[end,end-axis.rotated(.56)*8.],[end,end-axis.rotated(-.56)*8.]]:
			c.pixel_trace(pair[0],pair[1],c.INK,4)
			c.pixel_trace(pair[0],pair[1],c.GOLD,2)
		var at:=(edge+Vector2(-31,-24 if axis.y>0 else 6)).round()
		at=at.clamp(Vector2(8,50),Vector2(Hud.FIELD.x-70,709))
		c.box(Rect2(at,Vector2(62,17)),Color(c.INK,.94),c.GOLD)
		c.label(at.x+5,at.y+13,"%02d +%.1fs"%[j+1,element.delay*c.Battle.DT],c.GOLD)

func ground(c):
	c.pixel_block(Rect2(0,40,Hud.FIELD.x,Hud.FIELD.y-40),Color(.015,.05,.085,.30))
	for g in c.frame.groups:
		if not g.count: continue
		var at:Vector2=c.badge_point(g)
		if not Rect2(16,56,Hud.FIELD.x-32,692).has_point(at): continue
		var tint:Color=c.CYAN if not g.team else c.RED
		c.draw_texture(c.skin.signs[g.role],at-Vector2(9,5),Color(tint,.52))

func draw_carpet(c,f:Dictionary,mini_map:=false):
	var point:Vector2=point_at(c,c.cursor) if armed else f.aim
	if not point.is_finite(): return
	var area:=C.footprint(point,c.extent)
	var tint:Color=c.GOLD if armed else c.CYAN
	var ring:=PackedVector2Array()
	for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN,Vector2.ZERO]:
		var mark:Vector2=area.position+corner*area.size
		ring.append(c.radar.position+c.field.chart_point(mark)*c.radar.size/c.extent if mini_map else c.field.screen(mark))
	if mini_map:
		c.pixel_path(ring,tint,2)
		return
	c.draw_colored_polygon(ring.slice(0,4),Color(tint,.12))
	c.pixel_path(ring,c.INK,4)
	c.pixel_path(ring,tint,2)
	for i in C.FORMATION:
		if f.aircraft[i].state==Jet.LOST: continue
		var start:Vector2=c.field.screen(C.drop_point(area,i,0))
		var end:Vector2=c.field.screen(C.drop_point(area,i,C.RACK-1))
		c.pixel_trace(start,end,Color(tint,.6),1,5)
		for j in C.RACK:
			var p:Vector2=c.field.screen(C.drop_point(area,i,j))
			c.pixel_block(Rect2(p-Vector2(2,2),Vector2(5,5)),c.INK)
			c.pixel_block(Rect2(p-Vector2.ONE,Vector2(3,3)),tint)
	if not armed: return
	var tag:=ring[0]
	for corner in ring:
		if corner.y<tag.y: tag=corner
	tag-=Vector2(72,29)
	if not Hud.VIEW.encloses(Rect2(tag,Vector2(145,21))):
		tag=c.field.screen(area.get_center())+Vector2(15,15)
	if Hud.VIEW.encloses(Rect2(tag,Vector2(145,21))):
		c.box(Rect2(tag,Vector2(145,21)),Color(c.INK,.95),tint)
		c.label(tag.x+7,tag.y+15,"落点区  %d × %d m"%[area.size.x*C.Pace.METRES,area.size.y*C.Pace.METRES],tint)

func draw_flights(c):
	var a:Dictionary=c.frame.air
	var f:=current(c)
	if f.get("kind",-1)==C.BOMBER: draw_carpet(c,f)
	draw_entries(c,f)
	var marked:={}
	for p in a.planes:
		var alpha:float=c.interp
		var t:=alpha if alpha>=0. else alpha+1.
		var pos:Vector2=p.prev.lerp(p.pos,t) if alpha>=0. else p.before.lerp(p.prev,t)
		var heading:=lerp_angle(p.from,p.heading,t) if alpha>=0. else lerp_angle(p.old,p.from,t)
		var altitude:=lerpf(p.old_alt,p.alt,t) if alpha>=0. else lerpf(p.last_alt,p.old_alt,t)
		var start:Vector2=screen(c,pos)
		var end:Vector2=screen(c,pos+Vector2.from_angle(heading)*minf(90.,48./c.field.scale_factor))
		c.pixel_trace(start,end,Color(c.RED if p.team else c.CYAN,.61),1,4)
		var high:Vector2=c.field.AirDisplay.position(c.field,pos,altitude,true)
		c.pixel_trace(start,high,Color(c.INK,.72),1,3)
		if p.team or p.flight!=selected or not p.has("strike"): continue
		var target:Vector2=c.field.screen(p.strike)
		var tint:Color=c.GOLD if p.flak else c.RED
		c.pixel_trace(high,target,Color(c.INK,.58),2,6)
		c.pixel_trace(high,target,Color(tint,.86),1,6)
		if marked.has(target) or not Rect2(12,72,Hud.FIELD.x-40,642).has_point(target): continue
		marked[target]=true
		c.pixel_mark(target,c.STRIKE_RADIUS,tint)
		if p.flak:
			c.box(Rect2(target+Vector2(-10,-28),Vector2(21,15)),Color(c.INK,.95),tint)
			c.label(target.x-6,target.y-16,"AA",tint)

func radar(c):
	var a:Dictionary=c.frame.air
	var r:Rect2=c.radar
	if c.air_mode and current(c).get("kind",-1)==C.BOMBER:
		draw_carpet(c,current(c),true)
	for p in a.planes:
		var at:Vector2=r.position+c.field.chart_point(p.pos)*r.size/c.extent
		if not r.has_point(at): continue
		at=at.clamp(r.position+Vector2(5,5),r.end-Vector2(5,5))
		var tint:Color=c.RED if p.team else c.CYAN
		var dir:Vector2=Vector2.from_angle(p.heading)*c.field.view_sign
		c.pixel_trace(at-dir*3.,at+dir*4.,c.INK,3)
		c.pixel_trace(at-dir*3.,at+dir*4.,tint,1)
		c.pixel_trace(at-dir.orthogonal()*2.,at+dir.orthogonal()*2.,tint,1)

func status(f:Dictionary) -> String:
	if f.queue: return "排队 %d"%f.queue
	if f.get("waiting",0)>0: return "待进场 %d"%f.waiting
	if f.state==Jet.READY:
		# A wingman may be turning around or still returning after its
		# leader has landed. The runway waits for all surviving aircraft.
		for p:Dictionary in f.aircraft:
			if p.state==Jet.RETURN or p.state==Jet.SERVICE: return Jet.STATUS[p.state]
		if f.task==C.CAP: return "就绪"
		if f.task==C.INTERCEPT: return "警戒"
		if f.task==C.CAS: return "待援"
	return Jet.STATUS[f.state]

func draw_crews(c):
	var a:Dictionary=c.frame.air
	var x:=Hud.X
	var r:=x+Hud.WIDTH
	var top:=Hud.TOP if c.frame.deathmatch else CATALOG_END
	c.box(Rect2(x,top,Hud.WIDTH,28),c.INK)
	c.label(x+5,top+19,"机组队列 %02d"%a.crews.size(),c.CYAN)
	c.btn(r-51,top+3,23,22,"-","jet_scroll",-1)
	c.btn(r-26,top+3,23,22,"+","jet_scroll",1)
	if not a.crews.size() and (c.frame.deathmatch or c.match_slots.is_empty() or c.match_slots.any(func(s):return s>=c.Battle.Loadout.JET)):
		c.box(Rect2(x,top+31,Hud.WIDTH,72),c.INK)
		c.label(x+5,top+51,"无可用机组" if c.frame.deathmatch else "点击上方飞机购入机组",c.LIGHT)
		c.label(x+5,top+71,"制空 / 拦截覆盖全场",c.DIM)
		c.label(x+5,top+91,"全场近援  轰炸选点",c.DIM)
	for j in mini(visible_count(c),a.crews.size()-offset):
		var f:Dictionary=a.crews[offset+j]
		var y:=top+30+j*32
		var chosen:bool=f.id==selected
		var rect:=Rect2(x,y,Hud.WIDTH,31)
		c.skin.bevel(c,rect,chosen,rect.has_point(c.cursor))
		var color:Color=c.GOLD if chosen else c.LIGHT
		c.label(x+5,y+15,"%02d %s"%[f.number,(C.NATO_JETS if f.get("nato",false) else C.JET_NAMES)[f.era][f.kind]],color,12,70)
		c.label(x+75,y+15,Era.LABELS[f.era],c.DIM)
		c.label(x+5,y+28,MISSIONS[f.task],c.CYAN)
		var state_text:=status(f)
		var span:float=c.font.get_string_size(state_text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		c.label(r-5-span,y+28,state_text,c.RED if f.alive<1 else (c.GREEN if f.state in [1,2,3,4,5] else c.LIGHT))
		for i in C.FORMATION:
			var state:int=f.aircraft[i].state
			c.pixel_block(Rect2(r-30+i*7,y+8,5,6),c.RED if state==Jet.LOST else (c.GOLD if state==Jet.SERVICE else c.CYAN))
		c.buttons.append([rect,"jet_select",f.id])
	c.box(Rect2(x,838,Hud.WIDTH,56),c.INK)
	c.label(x+5,852,"出动 %d  损失 %d"%[a.stats.launched,a.stats.lost],c.LIGHT)
	c.label(x+5,870,"命中 %d  击落 %d"%[a.stats.assist,a.stats.kills],c.CYAN)
	c.label(x+5,888,"跑道 %.1fs"%(a.cooldown*c.Battle.DT) if a.cooldown else "跑道就绪",c.GOLD if a.cooldown else c.GREEN)

func compare(c,hovered:int,m:Dictionary):
	var y:=mini(495,int(c.cursor.y))
	c.skin.housing(c,Rect2(906,y-4,344,254))
	c.box(Rect2(910,y,336,246),c.INK,c.Style.EDGE)
	c.pixel_block(Rect2(1090,y+5,148,86),c.Style.PAPER)
	c.skin.portrait(c,Rect2(1092,y+7,144,82),int(m.era),Era.COUNT+hovered,m.nato)
	c.label(921,y+23,m.name+"   "+m.role,c.GOLD)
	c.label(921,y+43,"巡航 %d km/h"%roundi(3.6*m.speed),c.LIGHT)
	c.label(921,y+63,"探测 空 %.1f 地 %.1f km"%[m.sensor/c.Battle.Pace.WORLD_PER_KM,m.ground_sight/c.Battle.Pace.WORLD_PER_KM],c.LIGHT)
	c.label(921,y+83,"热诱弹 %d   整备 %ds"%[m.flares,m.service],c.LIGHT)
	c.pixel_block(Rect2(920,y+94,315,1),c.DIM)
	c.label(921,y+113,m.note,c.CYAN)
	c.label(921,y+132,"四架 $%d    战损补机 $%d / 架"%[m.price,C.spare(m)],c.GREEN)
	c.pixel_block(Rect2(920,y+141,315,1),c.DIM)
	var xvalues:=[921,965,1051,1129,1196]
	for k in 5: c.label(xvalues[k],y+158,["年代","型号","空探 km","挂载","价格"][k],c.DIM)
	for i in 3:
		if not c.match_slots.is_empty() and not c.match_slots.has(c.Battle.Loadout.aircraft(hovered,i,m.nato)):continue
		var candidate:=C.jet(hovered,i,m.nato)
		var ypos:=y+176+i*17
		var loadout:=str(candidate.missiles+candidate.bombs)
		var values:=[Era.LABELS[i],candidate.name,"%.1f"%(candidate.sensor/c.Battle.Pace.WORLD_PER_KM),loadout,"$%d"%candidate.price]
		if int(m.era)==i: c.pixel_block(Rect2(918,ypos-13,317,17),Color("213b43"))
		for k in 5: c.label(xvalues[k],ypos,values[k],c.GOLD if int(m.era)==i else c.LIGHT)
	if hovered==C.BOMBER:
		c.label(921,y+235,"每架 %d 枚，爆炸半径 %d m，可波及框外友军"%[m.bombs,C.Pace.metres(Combat.BOMB.blast)],c.DIM)
		return
	var limit:="对地水平投放" if hovered==C.STRIKER else "对空最大斜距"
	var loadout:="导弹 %d  炸弹 %d"%[m.missiles,m.bombs] if hovered==C.STRIKER else "每架次最多攻击两次"
	c.label(921,y+235,"%s %d m    %s"%[limit,roundi(C.Pace.metres(m.reach)),loadout],c.DIM)

func meter(c,x:int,y:int,amount:float,color:Color):
	c.pixel_block(Rect2(x,y,53,6),Color("254555"))
	for j in 13:
		if j<ceilf(amount*13): c.pixel_block(Rect2(x+j*4+1,y+1,3,4),color)

func command(c):
	const left:=Hud.MID-431
	var f:=current(c)
	var a:Dictionary=c.frame.air
	if f.is_empty():
		c.box(Rect2(left+188,814,485,54),c.INK,c.CYAN)
		c.label(left+210,835,"死斗   停止购入与补机" if c.frame.deathmatch else "从右侧购入四机编队，点击制空、拦截或近地支援即可启用全场任务。",c.LIGHT)
		c.label(left+210,855,"制空主动巡场    拦截遇敌出动    全场近援  轰炸选点",c.GOLD)
		return
	var model:Dictionary=C.JETS[f.kind]
	var title:String=(C.NATO_JETS if f.get("nato",false) else C.JET_NAMES)[f.era][f.kind]
	c.skin.housing(c,Rect2(left,777,862,113))
	c.box(Rect2(left+5,782,852,103),c.INK)
	c.pixel_block(Rect2(left+10,790,148,86),c.Style.PAPER)
	c.skin.portrait(c,Rect2(left+12,792,144,82),f.era,Era.COUNT+f.kind,f.get("nato",false))
	c.label(left+170,805,"%02d   %s   %s"%[f.number,title,Era.LABELS[f.era]],c.GOLD)
	c.label(left+170,828,"%s  %s"%[MISSIONS[f.task],status(f)],c.CYAN)
	c.label(left+170,849,"出动 %d   战损 %d"%[f.sorties,f.losses],c.LIGHT)
	c.label(left+170,870,"在编 %d / %d   补 %d"%[f.alive,C.FORMATION,f.filled],c.GREEN if f.alive==C.FORMATION else c.RED)
	c.pixel_block(Rect2(left+302,793,1,79),Color("285368"))
	for column in [[319,"机位"],[359,"燃油"],[413,"导弹"],[453,"炸弹"],[490,"热诱弹"],[540,"状态"]]:
		c.label(left+int(column[0]),804,column[1],c.DIM)
	for j in C.FORMATION:
		var plane:Dictionary=f.aircraft[j]
		var y:=822+j*18
		c.label(left+319,y,"0%d"%(j+1),c.LIGHT)
		if plane.state==Jet.LOST:
			if c.frame.deathmatch:
				c.label(left+366,y,"战损   不再补机",c.RED)
				continue
			var wait:="等待资金" if c.frame.money<f.spare else "下轮补机"
			if f.due>0: wait="补机 %.1fs"%(f.due*.2)
			c.label(left+366,y,"战损   "+(wait if f.auto else "自动补机关"),c.RED)
			continue
		if plane.get("delay",0)>0:
			c.label(left+366,y,"进场倒计时   %.1fs"%(plane.delay*c.Battle.DT),c.CYAN)
			continue
		if plane.state==Jet.SERVICE:
			c.label(left+366,y,"地勤整备    %.1fs"%plane.service,c.GOLD)
			continue
		meter(c,left+354,y-8,plane.fuel,c.CYAN if plane.fuel>.32 else c.GOLD)
		c.label(left+423,y,str(plane.missiles),c.GOLD if plane.missiles else c.DIM)
		c.label(left+463,y,str(plane.bombs) if f.kind in [C.BOMBER,C.STRIKER] else "-",c.GOLD if plane.bombs else c.DIM)
		c.label(left+507,y,str(plane.flares),c.CYAN if plane.flares else c.DIM)
		c.label(left+538,y,"规避" if plane.evading else Jet.STATUS[plane.state],c.RED if plane.health<1. else (c.GOLD if plane.evading else c.LIGHT))
	c.pixel_block(Rect2(left+584,793,1,79),Color("285368"))
	if f.kind==C.BOMBER:
		if f.ready:
			c.btn(left+599,794,108,25,"地毯轰炸","jet_task",C.CARPET,armed)
		else: c.label(left+604,811,"等待机组就绪",c.DIM)
		c.label(left+721,811,"注意友军",c.GOLD)
	for j in (0 if f.kind==C.BOMBER else 3):
		var x:=left+599+j*82
		if j+1 in model.tasks and f.alive:
			c.btn(x,794,78,25,["制空巡逻","拦截待命","近地支援"][j],"jet_task",j+1,f.task==j+1)
		else:
			c.box(Rect2(x,794,78,25),c.PANEL)
			c.label(x+15,811,C.TASKS[j+1],Color("587786"))
	if f.alive or f.task: c.btn(left+599,824,93,24,"取消并返航","jet_recall")
	if c.frame.deathmatch:
		c.label(left+705,841,"死斗   停止补机",c.RED)
		c.label(left+604,870,"返航可补油补弹，战损不修复",c.GOLD)
	elif f.alive<C.FORMATION:
		c.btn(left+697,824,144,24,"立即补一架 $%d"%f.spare,"jet_fill")
	else:
		c.label(left+716,841,"四机齐备",c.GREEN)
	if not c.frame.deathmatch:
		c.btn(left+599,853,107,23,"自动补机 "+("开" if f.auto else "关"),"jet_auto",0,f.auto)
		c.btn(left+710,853,131,23,"补机优先级 "+["低","普通","高"][f.priority],"jet_priority",0,f.priority==2)
	var hint:="点击近地支援，响应全场交火" if f.kind==C.STRIKER else "点击任务启用全场搜索"
	if f.kind==C.BOMBER:
		hint="点选轰炸中心，范围内友军也会受伤" if armed else ("单次投弹后返航" if f.task else "机组就绪后可指定轰炸区")
	elif f.task==C.CAS: hint="全场支援，优先压制防空"
	elif f.task==C.INTERCEPT: hint="全场警戒，发现敌机后起飞"
	elif f.task==C.CAP: hint="主动巡场，侦察沿途地面"
	if armed or a.events.is_empty():
		c.box(Rect2(left+596,748,248,22),Color(c.INK,.94))
		c.label(left+606,764,hint,c.GOLD if armed else c.CYAN)
	if a.events.size():
		var text:String=a.events[0]
		c.box(Rect2(left+302,748,255,22),Color(c.INK,.94))
		c.label(left+314,764,text,c.CYAN)
