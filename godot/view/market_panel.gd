extends RefCounted
## Purchase cards and static comparisons. Emit button hit areas only.
const Hud=preload("res://view/hud_layout.gd")
const Battle = preload("res://sim/battle.gd")
const Era=Battle.Eras
const FireReadout=preload("res://view/fire_readout.gd")
const PAGES := [[], [0,6,7,1,8,9], [2,10,11,3,12,13], [4,14,15,5,16,17],[18,19,20]]

static func draw_market(c,frame:Dictionary):
	for i in 5:
		var tx:=Hud.X+i*Hud.TAB_WIDTH
		c.btn(tx,Hud.HEAD,Hud.TAB_WIDTH,27,"AA" if i==4 else "","tab",i,c.page==i)
		if i<4: c.skin.icon(c,Vector2(tx+(Hud.TAB_WIDTH-18)/2,Hud.HEAD+5),i,c.page==i)
		if Rect2(tx,Hud.HEAD,Hud.TAB_WIDTH,27).has_point(c.cursor) and c.popup=="" and c.menu<0:
			c.box(Rect2(Hud.X-145,Hud.HEAD,133,27),c.INK,c.GOLD)
			c.label(Hud.X-136,Hud.HEAD+18,["常用  /  全部","步兵  /  机械化","装甲  /  侦察","炮兵  /  补给","武直  /  防空"][i],c.GOLD)
	var hover := -1
	var focus_group:Dictionary= c.player()
	var ids: Array = PAGES[c.page]
	if c.page==0:
		ids = c.deck.duplicate()
		for k in range(1,PAGES.size()):
			for id in PAGES[k]:
				if not id in c.deck: ids.append(id)
	var first:int = c.card_row*2
	for i in mini(16,ids.size()-first):
		var id: int = Era.sku(ids[first+i],c.era)
		var t: Dictionary = c.session.data.units[id]
		var r:=Hud.tile(i)
		var x:=int(r.position.x)
		var y:=int(r.position.y)
		var over := r.has_point(c.cursor)
		c.skin.bevel(c,r,false,over)
		var art:=Rect2(x+2,y+16,Hud.TILE-4,34)
		c.portrait(art,t)
		var have: int = 0 if focus_group.is_empty() else focus_group.deployed[id]
		var waiting: int = 0 if focus_group.is_empty() else focus_group.pending[id]
		if frame.money<t.price or focus_group.get("cut",false):
			c.pixel_block(art,Color(0.04,0.05,0.05,.49))
		var slot:bool=c.page==0 and first+i<6
		c.label(x+2,y+13,t.name,c.LIGHT,12,Hud.TILE-(10 if slot else 4))
		c.pixel_block(Rect2(x+2,y+51,Hud.TILE-4,1),Color("285368"))
		c.label(x+3,y+64,["武直","高炮","地空"][t.id-18] if t.id>=18 else ["步兵","机步","坦克","侦察","炮兵","补给"][t.k],c.CYAN)
		var cost:="$%d"%t.price
		c.label(x+Hud.TILE-4-c.font.get_string_size(cost,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x,y+64,cost,c.GOLD if frame.money>=t.price else c.RED)
		for j in mini(12,have+waiting):
			c.pixel_block(Rect2(x+2+5*j,y+48,4,2),c.GREEN if j<have else c.GOLD)
		if have or waiting:
			var txt := "%d"%have if have else ""
			if waiting: txt += "+%d"%waiting
			var w:=mini(Hud.TILE-4,txt.length()*6+5)
			var tag_x:=x+Hud.TILE-2-w
			c.pixel_block(Rect2(tag_x,y+35,w,13),Color(c.INK,.88))
			c.label(tag_x+2,y+46,txt,c.GOLD if waiting else c.GREEN,12,w-3)
		c.buttons.append([r,"card",id])
		if slot:
			# Transparent hit box preserves the name and stays off the portrait.
			var drop:=Rect2(x+Hud.TILE-17,y+1,16,14)
			c.buttons.append([drop,"drop",first+i])
			var color:Color=c.GOLD if drop.has_point(c.cursor) or c.menu==first+i else c.CYAN
			for dot in 3:
				c.pixel_block(Rect2(x+Hud.TILE-7+dot,y+7+dot,5-2*dot,1),color)
		if over and c.menu<0:
			c.pixel_block(r,c.GOLD,false,2)
			hover=id
	if c.page==0:
		c.btn(Hud.X,820,24,21,"-","cards_scroll",-1)
		c.btn(Hud.X+Hud.WIDTH-24,820,24,21,"+","cards_scroll",1)
		c.box(Rect2(Hud.X+25,820,Hud.WIDTH-50,21),c.INK)
		c.label(Hud.X+35,835,"%02d-%02d / %02d"%[first+1,mini(ids.size(),first+16),ids.size()],c.LIGHT)
	c.box(Rect2(Hud.X,845,Hud.WIDTH,50),c.INK)
	if not focus_group.is_empty():
		var n:="%d/%d"%[focus_group.count,focus_group.size]
		var span:float=c.font.get_string_size(n,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		c.label(Hud.X+5,861,"%02d %s"%[focus_group.number,focus_group.label],c.GOLD,12,int(Hud.WIDTH-span-14.))
		c.label(Hud.X+Hud.WIDTH-5-span,861,n,c.LIGHT)
		c.label(Hud.X+5,878,"人 %d/%d  轮换 %d"%[focus_group.people,focus_group.seats,focus_group.rotating],c.CYAN,12,Hud.TRACK)
		c.pixel_block(Rect2(Hud.X+5,884,Hud.TRACK,5),c.PANEL)
		c.pixel_block(Rect2(Hud.X+5,884,Hud.TRACK*focus_group.org if focus_group.count else 0,5),c.GREEN)
	if c.menu>=0:
		var mark:=Hud.tile(c.menu-first)
		var y:=int(mark.position.y)+16
		hover=-1
		for t in c.session.data.units:
			if t.k!=c.menu or t.era!=c.era: continue
			var row:=Rect2(Hud.X,y,Hud.WIDTH,40)
			var current:bool=c.deck[c.menu]==t.id
			var active:=row.has_point(c.cursor)
			c.skin.bevel(c,row,current,active)
			c.portrait(Rect2(Hud.X+3,y+3,60,34),t)
			c.label(Hud.X+67,y+16,t.name,c.GOLD if current else c.LIGHT,12,Hud.WIDTH-70)
			c.label(Hud.X+67,y+33,"$%d"%t.price,c.CYAN if frame.money>=t.price else c.RED)
			c.buttons.append([row,"choice",int(t.id)])
			if active:
				hover=Era.sku(t.id,c.era)
				c.pixel_block(row,c.GOLD,false,2)
			y+=40
	if hover>=0 and c.popup=="" and c.card_drag<0:
		var t: Dictionary = c.session.data.units[hover]
		var h:int=282+t.weapons.size()*35
		var y := mini(890-h,int(c.cursor.y))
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
		c.label(918,y+h-11,"点击更换型号    不会立即购买" if c.menu>=0 else "绿条在场   黄条部署中    点击增编或拖入群牌",c.GOLD)
		for i in t.weapons.size():
			var w: Dictionary = t.weapons[i]
			var prop:String="穿深 "+String.num(w.pen,1)
			if w.chemical: prop=("串联 " if w.tandem else "破甲 ")+String.num(w.pen,1)
			if w.get("air_only",false): prop="射高 %dm"%t.aa.ceiling
			FireReadout.card(c,918,y+186+i*35,w)
			c.label(918,y+171+i*35,"%s    %dm   %.2fs    %s"%[w.name+(" ×%d"%t.at_capacity if w.anti_tank else ""),w.range*Battle.Pace.METRES,w.cycle,prop],c.CYAN)
	if c.card_drag >= 0:
		c.portrait(Rect2(c.cursor.round()-Vector2(72,41),Vector2(144,82)),c.session.data.units[c.card_drag])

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
		if i==c.era: c.pixel_block(Rect2(915,at-13,320,17),Color("213b43"))
		for j in col.size(): c.label(col[j],at,values[j],c.GOLD if i==c.era else c.LIGHT)
