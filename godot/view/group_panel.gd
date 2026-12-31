extends RefCounted
const Commands=preload("res://sim/player_commands.gd")
const F=preload("res://sim/formation_policy.gd")
const Era=preload("res://sim/eras.gd")
const R=preload("res://sim/reinforcements.gd")
const HINTS:=["接敌时优先杀伤和保全，边打边进。","兼顾交火和推进，适时恢复行军。","优先抵达指定位置，缩短接敌停顿。"]
const SPACING:=["缩短间距，先头主动等候主力。","保持常规间距，兼顾互援和展开。","拉开间距，减少等待，扩大覆盖。"]
var choice:=0
var rect:=Rect2()
var notice:=""

# Compare values across the current friendly selection. Mixed switches
# enable the service for everyone on the first click.
static func common(c,key:String):
	var first:Dictionary=c.player()
	if first.is_empty(): return null
	var value=first[key]
	for id in c.selected:
		var other:Dictionary=c.group(id)
		if not other.is_empty() and not other.team and other[key]!=value: return null
	return value

static func state_name(v) -> String:
	if v==null: return "混合"
	return "开" if v else "关"

func handle(c,key:String,option:int) -> bool:
	var g:Dictionary=c.player()
	match key:
		"feed","replenish":
			var enabled:bool=not common(c,key)
			for id in c.selected: c.pending.append([key,id,enabled])
		"priority","tempo","density","release":
			if g.is_empty(): return true
			c.pending.append([key,c.selected.duplicate(),option])
			if key=="release": c.notify("立即放行，5 秒内增援直接出发")
		"formations":
			if c.air_mode: return true
			c.popup="formations"
			c.drag=-1
			c.mode=0
			c.card_drag=-1
			c.conditions.expanded=false
			notice=""
		"kit_select":
			choice=clampi(option,0,F.COUNT-1)
			notice=""
		"kit_era":
			c.era=clampi(option,0,2)
			notice=""
		"kit_add","kit_new":
			var kit:=F.pack(c.session.data,choice,c.era)
			var name:String=c.session.data.formations[choice/2].name
			var fee:=cost(c.session.data,kit)
			if fee>c.frame.money:
				notice="还需 $%d，可选早期装备或更轻编制"%ceili(fee-c.frame.money)
			elif key=="kit_add" and (g.is_empty() or g.cut):
				notice="请先选中可增编的己方战斗群"
			else:
				if key=="kit_new":
					c.pending.append(["fresh",kit,c.gate,name])
					c.new_after=0
					for existing in c.frame.groups:
						if not existing.team and not existing.get("ally",false): c.new_after=maxi(c.new_after,existing.id)
				else:
					c.pending.append(Commands.buy(g.id,kit,name if g.size==0 else g.label))
				c.popup=""
				c.notify("%s  已提交 %d 单位  $%d"%[name,kit.size(),fee])
		_: return false
	c.queue_redraw()
	return true

static func cost(data:Dictionary,ids:Array) -> int:
	var total:=0
	for id in ids: total+=data.units[id].price
	return total

func service(c,g:Dictionary):
	var x:=18
	var y:=mini(361,int(c.group_roster.area.position.y)-382) if c.group_roster.area.has_area() else 361
	rect=Rect2(x,y,410,371)
	c.skin.bevel(c,rect)
	c.box(rect.grow(-4),c.INK,c.CYAN)
	c.label(x+15,y+27,"%02d   %s    后勤与指挥"%( [g.number,g.label] ),c.CYAN)
	if c.selected.size()>1: c.label(x+248,y+27,"同时设置 %d 群"%c.selected.size(),c.GOLD)
	c.btn(x+369,y+9,28,24,"X","service")
	c.pixel_block(Rect2(x+15,y+38,379,1),Color("275164"))
	c.label(x+15,y+57,"储备 %d/%d  回程%d  前运%d  待命%d  场外车%d  集结%d"%[g.stock,g.stock_limit,g.freight.x,g.freight.y,g.freight.z,g.get("parked",0),g.staged],c.LIGHT)
	c.label(x+15,y+77,"阵亡 %d    已付 $%.1f    待修 $%.1f    待补 $%d"%[g.casualties,g.spent,g.quote,g.debt],c.GOLD)
	c.label(x+15,y+97,"实格  已归队 %d      虚格  在途 %d      空格  缺编 %d"%[g.front,g.incoming,g.losses],c.GREEN)
	var supply:String="断补 %d / %d  火力 -%d%%  生命 -%d%%"%[g.trapped,g.front,roundi(100*(1-c.Battle.ISOLATED_FIRE)),roundi(100*(1-c.Battle.ISOLATED_HEALTH))]
	c.label(x+15,y+117,supply if g.trapped else ("据点全毁，仅补弹药，不恢复生命或人员。" if c.frame.deathmatch else "卡车往返后方边线，前线就地补给。整班重建八折。"),c.RED if g.trapped else c.DIM)
	var feed=common(c,"feed")
	var fill=common(c,"replenish")
	var priority=common(c,"priority")
	var tempo=common(c,"tempo")
	var density=common(c,"density")
	c.btn(x+14,y+129,182,28,"自动补给 "+state_name(feed),"feed",0,feed==true)
	if c.frame.deathmatch:
		c.label(x+219,y+147,"维修与补员已停止",c.RED)
		c.label(x+15,y+182,"死斗期间可调整倾向与阵型。",c.LIGHT)
	else:
		c.btn(x+202,y+129,191,28,"付费补员 "+state_name(fill),"replenish",0,fill==true)
		c.label(x+15,y+182,"补员优先级",c.LIGHT)
	c.label(x+15,y+218,"进攻倾向",c.LIGHT)
	c.label(x+15,y+253,"阵型",c.LIGHT)
	for i in 3:
		if not c.frame.deathmatch: c.btn(x+104+97*i,y+164,93,27,["低","普通","高"][i],"priority",i,priority==i)
		c.btn(x+104+97*i,y+200,93,27,R.TEMPOS[i],"tempo",i,tempo==i)
		c.btn(x+104+97*i,y+235,93,27,R.DENSITIES[i],"density",i,density==i)
	var extra:String=HINTS[g.tempo]
	if tempo==null: extra="各群进攻倾向不同，点击统一设置。"
	elif g.deferred>=0: extra="撤退完成后执行"+c.MODES[g.deferred]+"，Z 可清除待执行命令。"
	elif g.retreat: extra="撤退到位后待命，期间可下达新命令。"
	elif g.staged: extra="本批集结 %d，最迟 %.1f 秒后放行。"%[g.staged,g.wave_eta*.2]
	elif g.gathering: extra="先头正在等候主力靠拢，可立即放行。"
	c.label(x+15,y+280,extra,c.GOLD if g.staged or g.retreat or g.gathering else c.CYAN)
	c.label(x+15,y+299,SPACING[g.density] if density!=null else "各群阵型不同，点击统一设置。",c.LIGHT)
	c.pixel_block(Rect2(x+15,y+311,379,1),Color("275164"))
	c.label(x+15,y+332,"编制运力 %d / %d 班  肩射防空 %d 组可用"%[g.lift.y,g.lift.x,g.aa_ready],c.RED if g.lift.y<g.lift.x else c.LIGHT)
	if c.frame.deathmatch: return
	c.label(x+15,y+352,"同级轮流获得补员，优先群先分配。",c.DIM)
	c.btn(x+274,y+323,119,32,"立即放行","release",0,g.staged>0 or g.gathering)

func catalogue(c):
	var g:Dictionary=c.player()
	var data:Dictionary=c.session.data
	c.label(520,181,"采购年代",c.DIM)
	for i in 3: c.btn(603+i*62,157,57,32,Era.LABELS[i],"kit_era",i,c.era==i)
	c.label(890,181,"可用     $%d"%floori(c.frame.money),c.GOLD)
	for heading in [[312,"编制"],[461,"甲案"],[561,"乙案"],[754,"型号"],[891,"职能"],[980,"数量"],[1052,"合价"]]:
		c.label(heading[0],226,heading[1],c.DIM)
	for row in data.formations.size():
		var y:int=238+row*46
		var item:Dictionary=data.formations[row]
		if choice/2==row: c.pixel_block(Rect2(306,y,334,39),Color("133747"))
		c.draw_texture(c.skin.signs[item.icon],Vector2(316,y+14),c.CYAN if choice/2==row else c.DIM)
		c.label(346,y+25,item.name,c.GOLD if choice/2==row else c.LIGHT)
		for v in 2:
			var idx:int=row*2+v
			var total:=cost(data,F.pack(data,idx,c.era))
			c.btn(432+100*v,y+3,94,33,("甲" if v==0 else "乙")+"  $%d"%total,"kit_select",idx,idx==choice)
	c.pixel_block(Rect2(651,211,1,458),Color("285368"))
	var ids:=F.pack(data,choice,c.era)
	var lift:=F.capacity(data,ids)
	var count:={}
	for id in ids: count[id]=count.get(id,0)+1
	var j:=0
	for id in count:
		var model:Dictionary=data.units[id]
		var y:=238+j*39
		if j%2==0: c.pixel_block(Rect2(671,y,447,37),Color("0e2836"))
		c.portrait(Rect2(676,y+2,65,34),model)
		c.label(754,y+23,model.name,c.LIGHT)
		c.label(891,y+23,model.role,c.CYAN)
		c.label(980,y+23,"×%d"%count[id],c.LIGHT)
		c.label(1052,y+23,"$%d"%(model.price*count[id]),c.GOLD)
		j+=1
	c.label(676,648,"共 %d 单位     步兵 %d 班     运力 %d 班     补给随行"%[ids.size(),lift.x,lift.y],c.GREEN)
	c.pixel_block(Rect2(306,670,810,1),Color("285368"))
	var total:=cost(data,ids)
	c.label(313,699,"%s   %s     $%d"%[data.formations[choice/2].name,["甲案","乙案"][choice%2],total],c.GOLD if total<=c.frame.money else c.RED)
	c.label(313,726,"同群载具自动接送步兵，接敌后下车。",c.DIM)
	if notice!="": c.label(650,732,notice,c.RED)
	else: c.label(650,732,"按所选年代采购。未满编时可在 L 调整补员。",c.DIM)
	if not g.is_empty(): c.btn(644,680,218,35,"增编至 %02d   %s"%[g.number,g.label],"kit_add")
	c.btn(873,680,235,35,"另建战斗群   入口 %d"%(c.gate+1),"kit_new")
