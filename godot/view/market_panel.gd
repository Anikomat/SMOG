extends RefCounted
## Purchase cards and static comparisons. Emit button hit areas only.
const Hud=preload("res://view/hud_layout.gd")
const Battle = preload("res://sim/battle.gd")
const Era=Battle.Eras
const FireReadout=preload("res://view/fire_readout.gd")
const Catalog=Battle.Catalog
const AIR:=3
const NAMES:=["步兵","装甲","支援","空军"]
const PAGES:=[[0,6,7,1,8,9],[2,10,11,3,12,13],[19,20,4,14,15,5,16,17],[21,22,23,18,24]]
const TYPES:=3

static func limit(page:int) -> int:
	return maxi(0,(PAGES[page].size()*TYPES+1)/2-Hud.ROWS)

static func tabs(c):
	for i in NAMES.size():
		var x:=Hud.X+1+i*Hud.TAB_WIDTH
		var rect:=Rect2(x,Hud.HEAD,Hud.TAB_WIDTH,29)
		var lit:bool=c.page==i
		var over:bool=rect.has_point(c.cursor)
		c.skin.bevel(c,rect,lit,over)
		c.skin.icon(c,Vector2(x+3,Hud.HEAD+4),i,lit)
		if over and c.popup=="" and c.card_drag<0:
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

static func paint(c,r:Rect2,era:int,role:int,name:String,price:int,dim:bool,have:int,waiting:int,over:bool):
	var x:=int(r.position.x)
	var y:=int(r.position.y)
	var trim:Color=c.GOLD if over else Color("708088")
	c.pixel_block(r,trim)
	c.pixel_block(r.grow(-1),Color("141719"))
	c.skin.plate(c,r.position+Vector2(2,2),era,role)
	if dim: c.pixel_block(r.grow(-2),Color(.02,.04,.06,.37))
	# The lower strip keeps type out of the dithered art.
	c.pixel_block(Rect2(x+2,y+37,60,11),Color(.02,.035,.055,.78))
	# Short machined corners; hover is the only full-width amber trim.
	for side in 2:
		var dx:=x+side*63
		c.pixel_block(Rect2(dx-5*side,y,6,1),Color("d7d9c9"))
		c.pixel_block(Rect2(dx,y+1,1,4),Color("d7d9c9"))
		c.pixel_block(Rect2(dx-3*side,y+49,4,1),Color("a1b0b3"))
	if over: c.pixel_block(r,c.GOLD,false,2)
	var label_width:=int(c.font.get_string_size(name,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)
	var tx:=x+maxi(2,(Hud.TILE-label_width)/2)
	c.label(tx+1,y+48,name,Color.BLACK,12,60)
	c.label(tx,y+47,name,Color("f1f2e8"),12,60)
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
			c.pixel_block(Rect2(x+2+i*5,y+34,4,2),c.GREEN if i<have else c.GOLD)

static func draw_market(c,frame:Dictionary):
	tabs(c)
	if frame.deathmatch:
		if c.air_mode: c.air_panel.draw_crews(c)
		else: draw_survivors(c,frame)
		return
	var hover:Dictionary={}
	var focus_group:Dictionary=c.player()
	var fielded:={}
	if not focus_group.is_empty():
		for index in focus_group.roster.size():
			if focus_group.strength[index]==Battle.Group.Strength.FIELD:
				var sku:int=focus_group.roster[index]
				fielded[sku]=fielded.get(sku,0)+1
	var roles:Array=PAGES[c.page]
	var first:int=c.card_row*2
	var count:=roles.size()*TYPES
	for i in mini(Hud.ROWS*2,count-first):
		var slot:=first+i
		var role:int=roles[slot/TYPES]
		var era:=slot%TYPES
		var r:=Hud.tile(i)
		var over:bool=r.has_point(c.cursor) and c.popup=="" and c.card_drag<0
		var fixed:=role>=Era.COUNT
		var id:=Catalog.card(role-Era.COUNT,era) if fixed else Era.sku(role,era)
		var t:Dictionary=Catalog.jet(role-Era.COUNT,era) if fixed else c.session.data.units[id]
		var have:=0
		var waiting:=0
		if fixed:
			for f in frame.air.crews:
				if f.era==era and f.kind==role-Era.COUNT: have+=f.alive
		elif not focus_group.is_empty():
			have=fielded.get(id,0)
			waiting=focus_group.deployed[id]+focus_group.pending[id]-have
		paint(c,r,era,role,t.name,t.price,frame.money<t.price or (not fixed and focus_group.get("cut",false)),have,waiting,over)
		c.buttons.append([r,"jet_buy" if fixed else "card",id])
		if over: hover={"fixed":fixed,"id":id,"model":t}
	if c.air_mode: c.air_panel.draw_crews(c)
	else: footer(c,focus_group,count,first)
	if not hover.is_empty():
		if hover.fixed: c.air_panel.compare(c,Catalog.card_kind(hover.id),hover.model)
		else: details(c,frame,hover.model)
	if c.card_drag>=0:
		c.portrait(Rect2(c.cursor.round()-Vector2(72,41),Vector2(144,82)),c.session.data.units[c.card_drag])

static func footer(c,focus_group:Dictionary,count:int,first:int):
	if count>Hud.ROWS*2:
		c.btn(Hud.X,820,24,21,"-","cards_scroll",-1)
		c.btn(Hud.X+Hud.WIDTH-24,820,24,21,"+","cards_scroll",1)
		c.box(Rect2(Hud.X+25,820,Hud.WIDTH-50,21),c.INK)
		c.label(Hud.X+32,835,"%02d-%02d / %02d"%[first+1,mini(count,first+Hud.ROWS*2),count],c.LIGHT)
	else:
		c.box(Rect2(Hud.X,820,Hud.WIDTH,21),c.INK)
		c.label(Hud.X+5,835,"归队",c.GREEN)
		c.label(Hud.X+35,835,"在途",c.GOLD)
		c.label(Hud.X+66,835,"%02d 型号"%count,c.LIGHT)
	c.box(Rect2(Hud.X,845,Hud.WIDTH,50),c.INK)
	if not focus_group.is_empty():
		var n:="%d/%d"%[focus_group.front,focus_group.size]
		var span:float=c.font.get_string_size(n,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		c.label(Hud.X+5,861,"%02d %s"%[focus_group.number,focus_group.label],c.GOLD,12,int(Hud.WIDTH-span-14.))
		c.label(Hud.X+Hud.WIDTH-5-span,861,n,c.LIGHT)
		c.label(Hud.X+5,878,"实 %d  虚 %d  空 %d"%[focus_group.front,focus_group.incoming,focus_group.losses],c.CYAN,12,Hud.TRACK)
		c.strength_bar(Vector2(Hud.X+5,882),Hud.TRACK,focus_group)

# Leave room below the popover for ground orders and flight controls.
static func detail_top(c,t:Dictionary) -> int:
	return mini(741-282-t.weapons.size()*35,int(c.cursor.y))

static func details(c,frame:Dictionary,t:Dictionary):
	var h:int=282+t.weapons.size()*35
	var y:=detail_top(c,t)
	c.box(Rect2(905,y,342,h),c.INK,c.CYAN)
	c.portrait(Rect2(1092,y+7,144,82),t)
	c.label(918,y+23,Era.LABELS[t.era]+"  "+t.name+"   "+t.role,c.GOLD)
	c.label(918,y+44,"生命 %d"%t.hp,c.LIGHT)
	c.label(918,y+63,"视野 %dm"%(t.sight*Battle.Pace.METRES),c.DIM)
	c.label(918,y+82,("巡航 %d km/h" if t.id==18 else "平地 %d km/h")%roundi(Battle.Pace.kmh(t.speed)),c.DIM)
	c.pixel_block(Rect2(918,y+95,316,1),Color("285368"))
	c.label(918,y+112,("肩射 AA    %s    %dm    射高 %dm"%[t.manpads.name,t.manpads.range*Battle.Pace.METRES,t.manpads.ceiling]) if t.k==0 else t.note,c.LIGHT)
	c.label(918,y+132,"人员 %d × $%d    装备 $%d    合计 $%d"%[t.seats,t.wage,t.equipment,t.price],c.GREEN)
	c.label(918,y+151,c.armour_line(t,t.reactive),c.LIGHT)
	compare_models(c,frame,t,y+h-102)
	c.label(918,y+h-11,"点击增编至当前群    切回地面分类指挥武直" if t.id==18 else "绿色已归队   金色在途    点击增编或拖入群牌",c.GOLD)
	for i in t.weapons.size():
		var w: Dictionary = t.weapons[i]
		var prop:String="穿深 "+String.num(w.pen,1)
		if w.chemical: prop=("串联 " if w.tandem else "破甲 ")+String.num(w.pen,1)
		if w.get("air_only",false): prop="射高 %dm"%t.aa.ceiling
		FireReadout.card(c,918,y+186+i*35,w)
		c.label(918,y+171+i*35,"%s    %dm   %.2fs    %s"%[w.name+(" ×%d"%t.at_capacity if w.anti_tank else ""),w.range*Battle.Pace.METRES,w.cycle,prop],c.CYAN)

static func compare_models(c,frame:Dictionary,t:Dictionary,y:int):
	var anti_air:bool=t.id in [19,20]
	var headers:=["年代","型号","正 / 侧","最高穿深","价格"]
	if anti_air: headers=["年代","型号","雷达 km","弹数","价格"]
	elif t.k==0: headers=["年代","型号","视野 m","最高穿深","价格"]
	elif t.k==5: headers=["年代","型号","运载","km/h","价格"]
	var col:=[918,960,1047,1130,1190]
	c.pixel_block(Rect2(918,y-1,316,1),Color("285368"))
	for j in col.size(): c.label(col[j],y+14,headers[j],c.DIM)
	for i in 3:
		var m:Dictionary=c.session.data.units[Era.sku(t.id,i)]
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
			values[3]=str(roundi(Battle.Pace.kmh(m.speed)))
		var at:=y+32+i*18
		if i==t.era: c.pixel_block(Rect2(915,at-13,320,17),Color("213b43"))
		for j in col.size(): c.label(col[j],at,values[j],c.GOLD if i==t.era else c.LIGHT)
