extends RefCounted
## Purchase cards and static comparisons. Emit button hit areas only.
const Hud=preload("res://view/hud_layout.gd")
const Battle = preload("res://sim/battle.gd")
const Era=Battle.Eras
const Loadout=Battle.Loadout
const FireReadout=preload("res://view/fire_readout.gd")
const Catalog=Battle.Catalog
const AIR:=3
const NAMES:=["步兵","装甲","支援","空军"]
const PAGES:=[[0,6,7,1,8,9],[2,10,11,3,12,13],[19,20,4,14,15,5,16,17],[21,22,23,18,24]]
const TYPES:=3

static func limit(page:int) -> int:
	return maxi(0,(PAGES[page].size()*TYPES+1)/2-Hud.ROWS)

static func entries(c) -> Array:
	if c.quick_page and not c.air_mode:return c.match_slots
	var result:=[]
	if not c.match_slots.is_empty():
		for sku in c.match_slots:
			if sku==Loadout.EMPTY:continue
			if sku>=Loadout.JET:
				if c.air_mode:result.append(sku)
			elif c.session.data.units[sku].id in PAGES[c.page]:
				result.append(sku)
	else:
		# Standalone scenario viewers have no briefing sheet.
		for role in PAGES[c.page]:
			for era in TYPES:
				result.append(Loadout.aircraft(role-Era.COUNT,era,c.nato_market) if role>=Era.COUNT else Era.sku(role,era,c.nato_market))
	return result

static func scroll_limit(c) -> int:
	if c.match_slots.is_empty():return limit(c.page)
	return maxi(0,(entries(c).size()+1)/2-9) if c.air_mode else 0

static func tabs(c):
	var deck:bool=not c.match_slots.is_empty() and not c.frame.deathmatch
	var width:=26 if deck else Hud.TAB_WIDTH
	if deck:c.btn(Hud.X,Hud.HEAD,width,29,"编","quick",0,c.quick_page and not c.air_mode)
	for i in NAMES.size():
		var x:=Hud.X+(width if deck else 1)+i*width
		var rect:=Rect2(x,Hud.HEAD,width,29)
		var lit:bool=c.page==i and (not c.quick_page or c.air_mode)
		var over:bool=rect.has_point(c.cursor)
		c.skin.bevel(c,rect,lit,over)
		c.skin.icon(c,Vector2(x+(width-26)/2,Hud.HEAD+4),i,lit)
		if over and c.popup=="":
			c.box(Rect2(Hud.X-48,Hud.HEAD,42,26),c.INK,c.CYAN)
			c.label(Hud.X-39,Hud.HEAD+18,NAMES[i],c.LIGHT)
		c.buttons.append([rect,"tab",i])

# Keep the remaining force visible where the purchase cards used to be.
# The breakdown uses friendly projections only, never hidden enemy totals.
static func draw_survivors(c,frame:Dictionary):
	var survivors:Dictionary=frame.survivors
	var counts:PackedInt32Array=survivors.counts
	var x:=Hud.X
	var y:=Hud.TOP
	c.box(Rect2(x,y,Hud.WIDTH,30),c.INK,c.RED)
	c.label(x+9,y+20,"死斗    我方余部",c.GOLD)
	c.box(Rect2(x,y+32,Hud.WIDTH,294),c.INK)
	c.label(x+9,y+52,"作战单位   %d"%survivors.fighting,c.CYAN)
	c.label(x+9,y+72,"%d 群    %d 人"%[survivors.groups,survivors.people],c.LIGHT)
	var peak:=1
	for n in counts: peak=maxi(peak,n)
	for i in 8:
		var at:=y+96+28*i
		var ink:Color=c.CYAN if counts[i] else c.DIM
		c.label(x+9,at,["步兵","机步","坦克","侦察","炮兵","补给","武直","防空"][i],ink)
		c.label(x+84,at,"%3d"%counts[i],ink)
		c.pixel_block(Rect2(x+9,at+6,111,3),Color("204152"))
		if counts[i]: c.pixel_block(Rect2(x+9,at+6,maxi(2,roundi(111.*counts[i]/peak)),3),ink)
	c.box(Rect2(x,y+330,Hud.WIDTH,151),c.INK)
	c.label(x+9,y+351,"胜利条件",c.GOLD)
	c.label(x+9,y+372,"消灭敌方作战单位",c.LIGHT)
	c.label(x+9,y+391,"补给车和固定翼",c.DIM)
	c.label(x+9,y+408,"不计入胜负",c.DIM)
	c.label(x+9,y+437,"积分和时限失效",c.LIGHT)
	c.label(x+9,y+457,"未入场订单已退",c.DIM)

static func paint(c,r:Rect2,era:int,role:int,name:String,price:int,dim:bool,have:int,waiting:int,over:bool,nato:=false):
	var x:=int(r.position.x)
	var y:=int(r.position.y)
	var trim:Color=c.GOLD if over else c.Style.SHADE
	c.pixel_block(r,trim)
	c.pixel_block(r.grow(-1),Color("141719"))
	var bottom:=int(r.end.y)
	var caption:=bottom-14
	if role==c.skin.PER_ERA and not nato:
		c.skin.Bomber.portrait(c,Rect2(x+2,y+2,60,caption-y-2),era)
	elif r.size.y<Hud.ROW-2:
		var src:Rect2=c.skin.portrait_source(era,role,false,nato)
		src.size.y=caption-y-2
		src.position.y+=4
		c.draw_texture_rect_region(c.skin.NATO if nato else c.skin.CHIPS,Rect2(x+2,y+2,60,src.size.y),src)
	else:
		c.skin.plate(c,r.position+Vector2(2,2),era,role,nato)
	if dim: c.pixel_block(r.grow(-2),Color(.02,.04,.06,.37))
	# The lower strip keeps type out of the dithered art.
	c.pixel_block(Rect2(x+2,caption,60,12),c.GOLD if over else (Color("a89f85") if dim else c.Style.PAPER))
	# Short machined corners; hover is the only full-width amber trim.
	for side in 2:
		var dx:=x+side*63
		c.pixel_block(Rect2(dx-5*side,y,6,1),Color("d7d9c9"))
		c.pixel_block(Rect2(dx,y+1,1,4),Color("d7d9c9"))
		c.pixel_block(Rect2(dx-3*side,bottom-1,4,1),Color("a1b0b3"))
	if over: c.pixel_block(r,c.GOLD,false,2)
	var label_width:=int(c.font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)
	var tx:=x+maxi(2,(Hud.TILE-label_width)/2)
	c.label(tx,caption+10,name,c.Style.INK,12,60)
	var cost:="$%d"%price
	var w:=6*cost.length()+4
	c.pixel_block(Rect2(x+2,y+2,w,12),Color(.01,.03,.05,.84))
	c.label(x+4,y+13,cost,c.GOLD if c.frame.money>=price else c.RED)
	if have or waiting:
		var text:=str(have) if have else ""
		if waiting: text+="+%d"%waiting
		if text.length()>5: text=str(have+waiting)
		w=mini(32,text.length()*6+2)
		c.pixel_block(Rect2(x+62-w,y+2,w,12),Color(c.INK,.90))
		c.label(x+63-w,y+13,text,c.GOLD if waiting else c.GREEN,12,w-2)
		for i in mini(have+waiting,12):
			c.pixel_block(Rect2(x+2+i*5,caption-2,4,2),c.GREEN if i<have else c.GOLD)

static func draw_market(c,frame:Dictionary):
	tabs(c)
	if frame.deathmatch:
		if c.air_mode: c.air_panel.draw_crews(c)
		else: draw_survivors(c,frame)
		return
	var hover:Dictionary={}
	var focus_group:Dictionary=c.player()
	var blocked:bool=not focus_group.is_empty() and (focus_group.cut or c.free_slots(focus_group)==0)
	var fielded:={}
	if not focus_group.is_empty():
		for index in focus_group.roster.size():
			if focus_group.strength[index]==Battle.Group.Strength.FIELD:
				var sku:int=focus_group.roster[index]
				fielded[sku]=fielded.get(sku,0)+1
	var quick:bool=c.quick_page and not c.air_mode
	var roles:=entries(c)
	var count:=roles.size()
	var compact:bool=quick or (not c.match_slots.is_empty() and not c.air_mode and count>Hud.ROWS*2)
	var dense_air:bool=c.air_mode and count>16
	var first:int=0 if compact else c.card_row*2
	var capacity:=Loadout.SIZE if compact else (18 if dense_air else Hud.ROWS*2)
	if count==0:
		c.box(Rect2(Hud.X,Hud.TOP,Hud.WIDTH,37),c.INK)
		c.label(Hud.X+17,Hud.TOP+24,"未编入"+NAMES[c.page]+"装备",c.DIM)
	for i in mini(capacity,count-first):
		var slot:=first+i
		var r:=Hud.deck_tile(i) if compact or dense_air else Hud.tile(i)
		var entry:int=roles[slot]
		if entry<0:
			c.pixel_block(r,c.Style.PANEL,false)
			c.label(r.position.x+26,r.position.y+25,"%02d"%(slot+1),c.Style.EDGE)
			continue
		var t:=Loadout.model(c.session.data.units,entry)
		var role:int=t.id
		var era:int=t.era
		var over:bool=r.has_point(c.cursor) and c.popup==""
		var fixed:=entry>=Loadout.JET
		var id:=entry-Loadout.JET if fixed else entry
		var have:=0
		var waiting:=0
		if fixed:
			for f in frame.air.crews:
				if f.era==era and f.kind==role-Era.COUNT and f.get("nato",false)==t.nato: have+=f.alive
		elif not focus_group.is_empty():
			have=fielded.get(id,0)
			waiting=focus_group.deployed[id]+focus_group.pending[id]-have
		paint(c,r,era,role,t.name,t.price,frame.money<t.price or (not fixed and blocked),have,waiting,over,t.nato)
		c.buttons.append([r,"jet_buy" if fixed else "card",id])
		if over: hover={"fixed":fixed,"id":id,"model":t}
	if dense_air and count>capacity:
		var y:=Hud.TOP+9*(int(Hud.MARKET.size.y)/12)
		c.btn(Hud.X,y,25,24,"<","cards_scroll",-1)
		c.btn(Hud.X+Hud.WIDTH-25,y,25,24,">","cards_scroll",1)
		c.label(Hud.X+32,y+17,"%02d-%02d / %02d"%[first+1,mini(count,first+capacity),count],c.LIGHT)
	if c.air_mode: c.air_panel.draw_crews(c)
	else: footer(c,focus_group,count-roles.count(-1) if quick else count)
	if not hover.is_empty():
		if hover.fixed: c.air_panel.compare(c,Catalog.card_kind(hover.id),hover.model)
		else: details(c,frame,hover.model)

static func footer(c,focus_group:Dictionary,count:int):
	if c.match_slots.is_empty():
		c.btn(Hud.X+25,820,Hud.WIDTH-50,21,"切换华约" if c.nato_market else "切换北约","faction",0)
		if count>Hud.ROWS*2:
			c.btn(Hud.X,820,24,21,"-","cards_scroll",-1)
			c.btn(Hud.X+Hud.WIDTH-24,820,24,21,"+","cards_scroll",1)
	else:
		c.box(Rect2(Hud.X,820,Hud.WIDTH,21),c.INK)
		c.label(Hud.X+5,835,"归队",c.GREEN)
		c.label(Hud.X+35,835,"在途",c.GOLD)
		c.label(Hud.X+66,835,"%02d 张"%count,c.LIGHT)
	c.box(Rect2(Hud.X,845,Hud.WIDTH,50),c.INK)
	if not focus_group.is_empty():
		var n:="编%d/%d"%[focus_group.size,Battle.Group.LIMIT]
		var span:float=c.font.get_string_size(n,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		c.label(Hud.X+5,861,"%02d %s"%[focus_group.number,focus_group.label],c.GOLD,12,int(Hud.WIDTH-span-14.))
		c.label(Hud.X+Hud.WIDTH-5-span,861,n,c.LIGHT)
		c.label(Hud.X+5,878,"实 %d  虚 %d  空 %d"%[focus_group.front,focus_group.incoming,focus_group.losses],c.CYAN,12,Hud.TRACK)
		c.strength_bar(Vector2(Hud.X+5,882),Hud.TRACK,focus_group)

# Leave room below the popover for ground orders and flight controls.
static func detail_top(c,t:Dictionary) -> int:
	return mini(741-282-t.weapons.size()*35,int(c.cursor.y))

static func speed_line(t:Dictionary,road:float) -> String:
	var level:=Battle.Pace.kmh(t.speed)
	if t.id==Catalog.HIND: return "巡航 %d km/h"%roundi(level)
	return "平地 %.1f  道路 %.1f km/h"%[level,level*road]

static func weapon_line(t:Dictionary,w:Dictionary) -> String:
	var name:String=w.name+(" ×%d"%t.at_capacity if w.anti_tank else "")
	var span:=("%d–"%roundi(Battle.Pace.metres(w.min)) if w.min>0. else "")+"%dm"%roundi(Battle.Pace.metres(w.range))
	var prop:String="穿深 "+String.num(w.pen,1)
	if w.chemical: prop=("串联 " if w.tandem else "破甲 ")+String.num(w.pen,1)
	if w.indirect: prop="半径 %dm"%roundi(Battle.Pace.metres(w.blast))
	if w.get("air_only",false):
		return "%s 斜距%s %.2fs 平地射高%dm"%[name,span,w.cycle,roundi(t.aa.ceiling)]
	return "%s  %s  %.2fs  %s"%[name,span,w.cycle,prop]

static func details(c,frame:Dictionary,t:Dictionary):
	var h:int=282+t.weapons.size()*35
	var y:=detail_top(c,t)
	c.skin.housing(c,Rect2(901,y-4,350,h+8))
	c.box(Rect2(905,y,342,h),c.INK,c.Style.EDGE)
	c.pixel_block(Rect2(1090,y+5,148,86),c.Style.PAPER)
	c.portrait(Rect2(1092,y+7,144,82),t)
	c.label(918,y+23,Era.LABELS[t.era]+"  "+t.name+"   "+t.role,c.GOLD)
	c.label(918,y+44,"生命 %d"%t.hp,c.LIGHT)
	c.label(918,y+63,"视野 %dm"%(t.sight*Battle.Pace.METRES),c.DIM)
	c.label(918,y+82,speed_line(t,c.session.data.mobility[t.k][1]),c.DIM,12,170)
	c.pixel_block(Rect2(918,y+95,316,1),Color("285368"))
	c.label(918,y+112,("肩射 %s  斜距 %d–%dm  射高 %dm"%[t.manpads.name,Battle.Pace.metres(t.manpads.min),Battle.Pace.metres(t.manpads.range),t.manpads.ceiling]) if t.k==0 else t.note,c.LIGHT)
	c.label(918,y+132,"人员 %d × $%d    装备 $%d    合计 $%d"%[t.seats,t.wage,t.equipment,t.price],c.GREEN)
	c.label(918,y+151,c.armour_line(t,t.reactive),c.LIGHT)
	compare_models(c,frame,t,y+h-102)
	c.label(918,y+h-11,"随班赠多地形车 · 远行接送 / 自动补员" if t.k==0 else "点击增编至当前群    切回地面分类指挥武直" if t.id==18 else "绿色已归队   金色在途    点击增编至当前群",c.GOLD)
	for i in t.weapons.size():
		var w: Dictionary = t.weapons[i]
		FireReadout.card(c,918,y+186+i*35,w)
		c.label(918,y+171+i*35,weapon_line(t,w),c.CYAN,12,316)

static func compare_models(c,frame:Dictionary,t:Dictionary,y:int):
	var anti_air:bool=t.id in [19,20]
	var headers:=["年代","型号","正 / 侧","最高穿深","价格"]
	if anti_air: headers=["年代","型号","平距探测 km","弹数","价格"]
	elif t.k==0: headers=["年代","型号","视野 m","最高穿深","价格"]
	elif t.k==5: headers=["年代","型号","运载","道路km/h","价格"]
	var col:=[918,960,1047,1130,1190]
	c.pixel_block(Rect2(918,y-1,316,1),Color("285368"))
	for j in col.size(): c.label(col[j],y+14,headers[j],c.DIM)
	for i in 3:
		if not c.match_slots.is_empty() and not c.match_slots.has(Era.sku(t.sku,i)):continue
		var m:Dictionary=c.session.data.units[Era.sku(t.sku,i)]
		var values:=[Era.LABELS[i],m.name,"%d / %d"%[m.armour[0],m.armour[1]],"","$%d"%m.price]
		var pen:=0.
		for w in m.weapons: pen=maxf(pen,w.pen)
		values[3]=String.num(pen,1)
		if anti_air:
			values[2]="%.1f"%(m.aa.sensor/Battle.Pace.WORLD_PER_KM)
			values[3]=str(m.at_capacity) if m.at_capacity else "%d 轮"%int(100./m.min_cost)
		elif m.k==0: values[2]=str(int(m.sight*Battle.Pace.METRES))
		elif m.k==5:
			values[2]=str(int(m.cargo))
			values[3]=str(roundi(Battle.Pace.kmh(m.speed)*c.session.data.mobility[m.k][1]))
		var at:=y+32+i*18
		if i==t.era: c.pixel_block(Rect2(915,at-13,320,17),Color("213b43"))
		for j in col.size(): c.label(col[j],at,values[j],c.GOLD if i==t.era else c.LIGHT)
