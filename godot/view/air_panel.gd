extends RefCounted
const C=preload("res://sim/air_catalog.gd")
const Jet=preload("res://sim/airframe.gd")
const Era=preload("res://sim/eras.gd")
const Cards=preload("res://assets/air_cards.png")
const Chips=preload("res://assets/air_chips.png")
const VISIBLE:=8
var selected:=-1
var offset:=0
var watch:=-1
var task:=0
var armed:=false
var period:=[]
var cached_era:=-1

func current(c) -> Dictionary:
	for f in c.frame.air.crews:
		if f.id==selected: return f
	return {}

func pick(c,f:Dictionary):
	selected=f.id
	task=f.task if f.task else C.JETS[f.kind].tasks[0]
	armed=f.alive>0 and task==C.CAS and f.task==C.NONE
	c.queue_redraw()

func refresh(c):
	var crews:Array=c.frame.air.crews
	if crews.is_empty(): return
	if watch>=0 and crews.size()>watch:
		watch=-1
		pick(c,crews[-1])
		offset=maxi(0,crews.size()-VISIBLE)
	elif selected<0: pick(c,crews[0])
	var f:=current(c)
	if f.is_empty() or not f.alive: armed=false
	offset=clampi(offset,0,maxi(0,crews.size()-VISIBLE))

func toggle(c,on:bool):
	c.air_mode=on
	c.big_map=false
	c.radar_drag=false
	c.menu=-1
	c.card_drag=-1
	c.drag=-1
	c.mode=0
	c.line.clear()
	c.group_boxes.clear()
	if on:
		refresh(c)
		var f:=current(c)
		if not f.is_empty(): pick(c,f)
	else: armed=false
	c.queue_redraw()

func act(c,key:String,value:int) -> bool:
	if key=="era":
		c.era=clampi(value,0,2)
		c.menu=-1
		c.queue_redraw()
		return true
	if key=="air":
		toggle(c,value==1)
		return true
	if not c.air_mode: return false
	var f:=current(c)
	match key:
		"jet_buy":
			var model:=C.jet(value,c.era)
			if c.frame.money<model.price:
				c.notify("部署资金不足")
				return true
			watch=c.frame.air.crews.size()
			c.pending.append(["air_buy",value,c.era])
		"jet_select":
			for row in c.frame.air.crews:
				if row.id==value: pick(c,row)
		"jet_task":
			if f.is_empty() or not f.alive or value not in C.JETS[f.kind].tasks: return true
			task=value
			armed=task==C.CAS
			if not armed: c.pending.append(["air_assign",selected,task,-1])
		"jet_recall":
			if f.is_empty(): return true
			c.pending.append(["air_assign",selected,C.NONE,-1])
			armed=false
		"jet_fill":
			if f.is_empty(): return true
			if c.frame.money<C.jet(f.kind,f.era).price/2:
				c.notify("补机资金不足")
				return true
			c.pending.append(["air_replace",selected])
		"jet_scroll": offset=clampi(offset+value,0,maxi(0,c.frame.air.crews.size()-VISIBLE))
		_: return false
	c.queue_redraw()
	return true

func address(c,at:Vector2) -> int:
	var a:Dictionary=c.frame.air
	var p:Vector2
	if c.radar.has_point(at): p=(at-c.radar.position)/c.radar.size*c.extent
	elif c.big_map or at.x>=1260 or at.y<41 or at.y>775: return -1
	else:
		p=c.field.world(at)
	if not C.is_inside(p,c.extent): return -1
	return clampi(floori(p.x/a.width),0,a.side-1)+a.side*clampi(floori(p.y/a.width),0,a.side-1)

func assign(c,idx:int):
	var f:=current(c)
	if f.is_empty():
		c.notify("先从右侧购入双机机组")
		return
	if not f.alive:
		c.notify("该机组需要补机")
		return
	if not armed or task!=C.CAS:
		c.notify("点击近地支援，再点选战区" if f.kind==C.STRIKER else "制空和拦截全场生效，点击任务即可启用")
		return
	c.pending.append(["air_assign",selected,task,idx])
	armed=false
	c.big_map=false
	c.queue_redraw()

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
	if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and c.cursor.x>=1260:
		act(c,"jet_scroll",1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
		return true
	if e.button_index!=MOUSE_BUTTON_LEFT: return false
	if c.big_map and not c.radar.has_point(c.cursor):
		c.big_map=false
		c.queue_redraw()
		return true
	for item in c.reversed_buttons():
		if item[0].has_point(c.cursor):
			c.act(item[1],item[2])
			return true
	if not c.live and c.RATE_RECT.has_point(c.cursor): return false
	var idx:=address(c,c.cursor)
	if idx>=0:
		if c.radar.has_point(c.cursor) and not armed:
			c.field.center=c.field.project(((c.cursor-c.radar.position)/c.radar.size*c.extent).clampf(0,c.extent))
			c.field.reframe()
			c.field.present(c.frame,c.interp)
			c.queue_redraw()
		elif armed: assign(c,idx)
	return true

func screen(c,p:Vector2) -> Vector2:
	return (Vector2(p.x-p.y,(p.x+p.y)*.5)*c.field.scale_factor+c.field.ground.position).round()

func draw_sectors(c):
	var a:Dictionary=c.frame.air
	var f:=current(c)
	var hover:=address(c,c.cursor)
	var chosen:int=f.get("sector",-1)
	var show_grid:bool=armed or f.get("kind",-1)==C.STRIKER
	var size:float=a.width
	for i in range(a.side+1 if show_grid else 0):
		var k:=i*size
		for axis in [Vector2(1,0),Vector2(0,1)]:
			var start:Vector2=axis*k
			var end:Vector2=start+Vector2(axis.y,axis.x)*c.extent
			var color:=Color(c.CYAN,.68 if i==0 or i==a.side else .52)
			c.pixel_trace(screen(c,start),screen(c,end),Color(c.INK,.67),3)
			c.pixel_trace(screen(c,start),screen(c,end),color,1,10)
	for idx in (a.side*a.side if show_grid else 0):
		var origin:=Vector2(idx%a.side,idx/a.side)*size
		var center:=screen(c,origin+Vector2.ONE*.5*size)-Vector2(0,minf(41.,size*c.field.scale_factor*.175))
		var lit:bool=idx==hover and armed
		var enemy:int=a.contacts[idx]
		var hot:int=a.calls[idx]
		var tint:Color=c.GOLD if lit else (c.CYAN if idx==chosen else c.DIM)
		if lit or idx==chosen:
			var ring:=PackedVector2Array()
			for corner in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN,Vector2.ZERO]:
				ring.append(screen(c,origin+corner*size))
			c.pixel_path(ring,tint,2)
		if center.x<0 or center.x>1260 or center.y<49 or center.y>765: continue
		var is_blue:bool=a.control[idx]>.22
		var tag:="交战" if hot else ("空情" if enemy else ("制空" if is_blue else ""))
		var box:=Rect2(center-Vector2(29,10),Vector2(58,20)) if tag else Rect2(center-Vector2(13,10),Vector2(26,20))
		c.box(box,Color(c.INK,.92),tint)
		c.label(box.position.x+6,box.position.y+14,C.sector_name(idx,a.side),tint)
		if tag: c.label(box.position.x+27,box.position.y+14,tag,c.GOLD if hot else (c.RED if enemy else c.GREEN))
		if absf(a.control[idx])>.06:
			c.pixel_block(Rect2(box.position.x,box.end.y,box.size.x*absf(a.control[idx]),2),c.GREEN if is_blue else c.RED)
		if enemy: c.pixel_block(Rect2(box.end.x-4,box.position.y+2,3,4),c.RED)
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

func radar(c):
	var a:Dictionary=c.frame.air
	var r:Rect2=c.radar
	if c.air_mode and (armed or current(c).get("kind",-1)==C.STRIKER):
		var pitch:float=r.size.x/a.side
		for k in range(1,a.side):
			for axis in [Vector2.RIGHT,Vector2.DOWN]:
				var start:Vector2=r.position+axis*k*pitch
				c.pixel_trace(start,start+Vector2(axis.y,axis.x)*r.size.x,Color(c.CYAN,.83),1,4)
		var selected_row:=current(c)
		for i in a.side*a.side:
			var corner:=r.position+Vector2(i%a.side,i/a.side)*pitch
			var label:=C.sector_name(i,a.side)
			var active:bool=selected_row.get("sector",-1)==i
			if active: c.pixel_block(Rect2(corner+Vector2.ONE,Vector2.ONE*(pitch-2)),c.GOLD,false)
			if pitch>=32.:
				c.pixel_block(Rect2(corner+Vector2(2,2),Vector2(17,13)),Color(c.INK,.81))
				c.label(corner.x+4,corner.y+13,label,c.GOLD if active else c.CYAN)
	for p in a.planes:
		var at:Vector2=r.position+p.pos*r.size/c.extent
		var tint:Color=c.RED if p.team else c.CYAN
		var dir:=Vector2.from_angle(p.heading)
		c.pixel_trace(at-dir*3.,at+dir*4.,c.INK,3)
		c.pixel_trace(at-dir*3.,at+dir*4.,tint,1)
		c.pixel_trace(at-dir.orthogonal()*2.,at+dir.orthogonal()*2.,tint,1)

func status(f:Dictionary) -> String:
	if f.queue: return "排队 %d"%f.queue
	if f.state==Jet.READY:
		# A wingman may be turning around or still returning after its
		# leader has landed. The runway waits for both surviving aircraft.
		for p in f.pair:
			if p[0]==Jet.RETURN or p[0]==Jet.SERVICE: return Jet.STATUS[p[0]]
		if f.task==C.CAP: return "就绪"
		if f.task==C.INTERCEPT: return "警戒"
		if f.task==C.CAS: return "待援"
	return Jet.STATUS[f.state]

func market(c):
	if cached_era!=c.era:
		cached_era=c.era
		period.clear()
		for kind in 3: period.append(C.jet(kind,c.era))
	var a:Dictionary=c.frame.air
	c.box(Rect2(1270,270,160,22),c.INK)
	c.label(1276,286,Era.LABELS[c.era]+"   固定翼     双机",c.CYAN)
	var hovered:=-1
	for kind in 3:
		var model:Dictionary=period[kind]
		var y:=295+kind*59
		var rect:=Rect2(1270,y,160,57)
		var hover:=rect.has_point(c.cursor)
		c.skin.bevel(c,rect,false,hover)
		c.skin.portrait(c,Rect2(1274,y+8,75,40),c.era*6+3+kind,Chips)
		c.label(1355,y+16,model.name,c.LIGHT)
		c.label(1355,y+32,model.role,c.CYAN)
		c.label(1355,y+48,"$%d"%model.price,c.GOLD if c.frame.money>=model.price else c.RED)
		c.label(1412,y+48,"+",c.GREEN)
		if hover: hovered=kind
		c.buttons.append([rect,"jet_buy",kind])
	c.box(Rect2(1270,475,160,26),c.INK)
	c.label(1276,493,"机组队列   %02d"%a.crews.size(),c.CYAN)
	c.btn(1380,477,23,22,"-","jet_scroll",-1)
	c.btn(1405,477,23,22,"+","jet_scroll",1)
	if not a.crews.size():
		c.box(Rect2(1270,506,160,69),c.INK)
		c.label(1276,526,"点击上方飞机购入机组",c.LIGHT)
		c.label(1276,545,"制空 / 拦截覆盖全场",c.DIM)
		c.label(1276,563,"近地支援点选战区",c.DIM)
	for j in mini(VISIBLE,a.crews.size()-offset):
		var f:Dictionary=a.crews[offset+j]
		var y:=505+j*40
		var chosen:bool=f.id==selected
		var rect:=Rect2(1270,y,160,38)
		c.skin.bevel(c,rect,chosen,rect.has_point(c.cursor))
		var color:Color=c.GOLD if chosen else c.LIGHT
		c.label(1276,y+15,"%02d  %s"%[f.number,C.JET_NAMES[f.era][f.kind]],color)
		c.label(1384,y+15,Era.LABELS[f.era],c.DIM)
		var task_name:String=["空闲","制空","拦截","近援"][f.task]
		c.label(1276,y+31,"%s  %s"%[C.area_name(f.task,f.sector,a.side),task_name],c.CYAN)
		c.label(1345,y+31,status(f),c.RED if f.alive<1 else (c.GREEN if f.state in [1,2,3,4,5] else c.LIGHT))
		for i in 2:
			c.pixel_block(Rect2(1400+i*11,y+24,8,5),c.RED if f.pair[i][0]==Jet.LOST else c.CYAN)
		c.buttons.append([rect,"jet_select",f.id])
	c.box(Rect2(1270,828,160,66),c.INK)
	c.label(1276,845,"出动 %d    损失 %d"%[a.stats.launched,a.stats.lost],c.LIGHT)
	c.label(1276,864,"命中支援 %d   击落 %d"%[a.stats.assist,a.stats.kills],c.CYAN)
	c.label(1276,884,"跑道 %.1fs"%(a.cooldown*.2) if a.cooldown else "跑道就绪",c.GOLD if a.cooldown else c.GREEN)
	if hovered>=0 and c.popup=="":
		var m:Dictionary=period[hovered]
		var y:=295+hovered*59
		c.box(Rect2(910,y,336,246),c.INK,c.CYAN)
		c.skin.portrait(c,Rect2(1092,y+7,144,82),c.era*6+3+hovered,Cards)
		c.label(921,y+23,m.name+"   "+m.role,c.GOLD)
		c.label(921,y+43,"巡航 %d km/h"%roundi(3.6*m.speed),c.LIGHT)
		c.label(921,y+63,"对空 %.1f  对地 %.1f km"%[m.sensor*.01,m.ground_sight*.01],c.LIGHT)
		c.label(921,y+83,"挂载 %d   整备 %ds"%[m.ordnance,m.service],c.LIGHT)
		c.pixel_block(Rect2(920,y+94,315,1),c.DIM)
		c.label(921,y+113,m.note,c.CYAN)
		c.label(921,y+132,"两架 $%d    损失补机 $%d / 架"%[m.price,m.price/2],c.GREEN)
		c.pixel_block(Rect2(920,y+141,315,1),c.DIM)
		var xvalues:=[921,965,1051,1129,1196]
		for k in 5: c.label(xvalues[k],y+158,["年代","型号","对空 km","挂载","价格"][k],c.DIM)
		for i in 3:
			var candidate:=C.jet(hovered,i)
			var ypos:=y+176+i*17
			var values:=[Era.LABELS[i],candidate.name,"%.1f"%(candidate.sensor*.01),str(candidate.ordnance),"$%d"%candidate.price]
			if c.era==i: c.pixel_block(Rect2(918,ypos-13,317,17),Color("213b43"))
			for k in 5: c.label(xvalues[k],ypos,values[k],c.GOLD if c.era==i else c.LIGHT)
		c.label(921,y+235,"沿途侦察地面，每架次最多攻击两次",c.DIM)

func meter(c,x:int,y:int,amount:float,color:Color):
	c.pixel_block(Rect2(x,y,53,6),Color("254555"))
	for j in 13:
		if j<ceilf(amount*13): c.pixel_block(Rect2(x+j*4+1,y+1,3,4),color)

func command(c):
	var f:=current(c)
	var a:Dictionary=c.frame.air
	if f.is_empty():
		c.box(Rect2(388,814,485,54),c.INK,c.CYAN)
		c.label(410,835,"从右侧购入双机机组，点击制空或拦截即可启用全场任务。",c.LIGHT)
		c.label(410,855,"制空主动巡场    拦截遇敌出动    近地支援点选战区",c.GOLD)
		return
	var model:Dictionary=C.JETS[f.kind]
	var title:String=C.JET_NAMES[f.era][f.kind]
	var selected_area:=C.area_name(f.task,f.sector,a.side)
	c.skin.bevel(c,Rect2(200,777,862,113))
	c.box(Rect2(205,782,852,103),c.INK)
	c.skin.portrait(c,Rect2(212,792,144,82),f.era*6+f.kind+3,Cards)
	c.label(370,805,"%02d   %s   %s"%[f.number,title,Era.LABELS[f.era]],c.GOLD)
	c.label(370,828,"%s  %s  %s"%[selected_area,C.TASKS[f.task] if f.task else "未派遣",status(f)],c.CYAN)
	c.label(370,849,"出动 %d   战损 %d"%[f.sorties,f.losses],c.LIGHT)
	c.label(370,870,"机组 %d / 2"%f.alive,c.GREEN if f.alive==2 else c.RED)
	c.pixel_block(Rect2(502,793,1,79),Color("285368"))
	c.label(519,804,"机位     攻击       燃油      弹药     状态",c.DIM)
	for j in 2:
		var plane:Array=f.pair[j]
		var y:=829+j*30
		c.label(519,y,"长机" if j==0 else "僚机",c.LIGHT)
		if plane[0]==Jet.LOST:
			c.label(566,y,"损失   等待补机",c.RED)
			continue
		if plane[0]==Jet.SERVICE:
			c.label(566,y,"地勤整备    %.1fs"%plane[4],c.GOLD)
			continue
		var loadout:int=C.LOADS[f.era][f.kind]
		var attacks:int=loadout-plane[3]
		c.label(566,y,"受损" if plane[1]<1. else "%d/%d"%[attacks,C.MAX_ATTACKS],c.GOLD if plane[1]<1. else c.CYAN)
		meter(c,631,y-8,plane[2],c.CYAN if plane[2]>.32 else c.GOLD)
		c.label(697,y,"%d/%d"%[plane[3],loadout],c.GOLD)
		c.label(738,y,Jet.STATUS[plane[0]],c.LIGHT)
	c.pixel_block(Rect2(784,793,1,79),Color("285368"))
	for j in 3:
		var x:=799+j*82
		if j+1 in model.tasks and f.alive:
			c.btn(x,794,78,25,["制空巡逻","拦截待命","近地支援"][j],"jet_task",j+1,f.task==j+1 or (task==j+1 and armed))
		else:
			c.box(Rect2(x,794,78,25),c.PANEL)
			c.label(x+15,811,C.TASKS[j+1],Color("587786"))
	if f.alive: c.btn(799,824,93,24,"取消并返航","jet_recall")
	if f.alive<2:
		c.btn(897,824,144,24,"补机 $%d"%(C.jet(f.kind,f.era).price/2),"jet_fill")
	else:
		c.label(905,841,"双机齐备",c.GREEN)
	var hint:="选择近地支援后点选战区" if f.kind==C.STRIKER else "点击任务启用全场搜索"
	if armed: hint="请点选战区  /  "+C.TASKS[task]
	elif f.task==C.CAS: hint="响应本区交火，攻击后脱离"
	elif f.task==C.INTERCEPT: hint="全场警戒，发现敌机后起飞"
	elif f.task==C.CAP: hint="主动巡场，侦察沿途地面"
	c.label(799,868,hint,c.GOLD if armed else c.CYAN)
	if a.events.size():
		var text:String=a.events[0]
		c.box(Rect2(502,748,255,22),Color(c.INK,.94))
		c.label(514,764,text,c.CYAN)
