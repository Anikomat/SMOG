extends RefCounted
const Print=preload("res://view/interface_style.gd")
const Commands=preload("res://sim/player_commands.gd")
const F=preload("res://sim/formation_policy.gd")
const Era=preload("res://sim/eras.gd")
const R=preload("res://sim/reinforcements.gd")
const Demobilization=preload("res://sim/demobilization.gd")
const HINTS:=["接敌时优先杀伤和保全，边打边进。","兼顾交火和推进，适时恢复行军。","优先抵达指定位置，缩短接敌停顿。"]
const SPACING:=["缩短间距，先头主动等候主力。","保持常规间距，兼顾互援和展开。","拉开间距，减少等待，扩大覆盖。"]
var choice:=0
var rect:=Rect2()
var notice:=""
var confirm_id:=-1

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
		"disband":
			if c.frame.deathmatch or g.is_empty() or c.selected.size()!=1 or g.id!=option or g.get("disbanding",false): return true
			confirm_id=g.id
			c.router.cancel(c)
			c.popup="disband"
		"confirm_disband":
			if c.popup!="disband" or option!=confirm_id: return true
			if not c.frame.deathmatch and not g.is_empty() and g.id==option and c.selected.size()==1 and not g.get("disbanding",false):
				c.pending.append(["disband",option])
				c.notify("%02d 群已提交裁撤，按实际返场战力结算"%g.number)
			c.popup=""
			confirm_id=-1
		"keep_group":
			if c.frame.deathmatch or g.is_empty() or g.id!=option or not g.get("disbanding",false): return true
			c.pending.append(["keep_group",option])
			c.notify("停止裁撤，保留尚未离场的部队")
		"feed","replenish","car_lift":
			var enabled:bool=not common(c,key)
			for id in c.selected: c.pending.append([key,id,enabled])
		"priority","tempo","density","release":
			if g.is_empty(): return true
			c.pending.append([key,c.selected.duplicate(),option])
			if key=="release": c.notify("立即放行，5 秒内暂停协同机动，增援直接出发")
		"formations":
			if c.air_mode: return true
			c.popup="formations"
			c.drag=-1
			c.mode=0
			c.conditions.expanded=false
			notice=""
		"kit_select":
			choice=clampi(option,0,F.COUNT-1)
			notice=""
		"kit_era":
			if c.match_slots.is_empty():c.era=clampi(option,0,2)
			notice=""
		"kit_add","kit_new":
			var kit:=pack(c,choice)
			var name:String=c.session.data.formations[choice/2].name
			var fee:=cost(c.session.data,kit)
			if kit.is_empty():
				notice="出战编制缺少所需兵种"
			elif key=="kit_add" and (g.is_empty() or g.cut or g.get("disbanding",false)):
				notice="请先选中可增编的己方战斗群"
			elif key=="kit_add" and c.free_slots(g)<kit.size():
				notice="剩余 %d 位，本案需 %d 位，可另建群"%[c.free_slots(g),kit.size()]
			elif fee>c.frame.money:
				notice="还需 $%d，可选择更轻的编制"%ceili(fee-c.frame.money)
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

func confirm(c):
	var g:Dictionary=c.group(confirm_id)
	if g.is_empty() or g.get("disbanding",false) or c.frame.deathmatch:
		c.popup=""
		return
	c.skin.housing(c,Rect2(465,300,510,255))
	c.box(Rect2(471,306,498,243),c.INK,c.Style.EDGE)
	c.label(498,349,"裁撤 %02d 群   %s"%[g.number,g.label],c.LIGHT,24,450)
	c.label(498,384,"取消未进场订单，立即退回实付款 $%d。"%g.cancel_paid,c.CYAN)
	c.label(498,411,"按原价的 %d%% 乘剩余战力结算，当前估算 $%d。"%[roundi(100*Demobilization.REFUND),g.estimate],c.GOLD)
	c.label(498,435,"场外车辆立即结算。在场部队撤到本群入口才退款，途中阵亡不退。",c.LIGHT)
	c.label(498,458,"裁撤期间停止占点和补员。已离场单位无法召回。",c.RED)
	c.btn(498,484,205,40,"取消","close")
	c.btn(724,484,214,40,"确认裁撤","confirm_disband",g.id)

func service(c,g:Dictionary):
	var x:=18
	var y:=mini(361,int(c.group_roster.area.position.y)-382) if c.group_roster.area.has_area() else 361
	rect=Rect2(x,y,410,371)
	c.skin.housing(c,rect)
	c.box(rect.grow(-4),c.INK,c.Style.EDGE)
	c.label(x+15,y+27,"%02d   %s    后勤与指挥"%( [g.number,g.label] ),c.CYAN)
	if c.selected.size()>1: c.label(x+248,y+27,"同时设置 %d 群"%c.selected.size(),c.GOLD)
	c.btn(x+369,y+9,28,24,"X","service")
	c.pixel_block(Rect2(x+15,y+38,379,1),Color("275164"))
	c.label(x+15,y+57,"储备 %d/%d  回程%d  前运%d  待命%d  场外车%d  集结%d"%[g.stock,g.stock_limit,g.freight.x,g.freight.y,g.freight.z,g.get("parked",0),g.staged],c.LIGHT)
	c.label(x+15,y+77,"阵亡 %d    已付 $%.1f    待修 $%.1f    待补 $%d"%[g.casualties,g.spent,g.quote,g.debt],c.GOLD)
	c.label(x+15,y+97,"实格  已归队 %d      虚格  在途 %d      空格  缺编 %d"%[g.front,g.incoming,g.losses],c.GREEN)
	if g.get("disbanding",false) and c.selected.size()==1:
		c.label(x+15,y+140,"正在裁撤    余部 %d    已返还 $%d"%[g.size,g.refund],c.GOLD)
		c.label(x+15,y+169,"撤回入口后预计再返还 $%d，按抵达时的战力结算。"%g.estimate,c.LIGHT)
		c.label(x+15,y+197,"途中仍会受损，停止占点、增编与补员。",c.LIGHT)
		c.label(x+15,y+225,"可保留尚未离场的余部，已结算单位和原空缺不恢复。",c.DIM)
		c.btn(x+14,y+311,379,38,"停止裁撤，保留余部","keep_group",g.id)
		return
	var supply:String="断补 %d / %d  火力 -%d%%  生命 -%d%%"%[g.trapped,g.front,roundi(100*(1-c.Battle.ISOLATED_FIRE)),roundi(100*(1-c.Battle.ISOLATED_HEALTH))]
	c.label(x+15,y+117,supply if g.trapped else ("据点全毁，仅补弹药，不恢复生命或人员。" if c.frame.deathmatch else "卡车往返后方边线，前线就地补给。整班重建八折。"),c.RED if g.trapped else c.DIM)
	var feed=common(c,"feed")
	var fill=common(c,"replenish")
	var priority=common(c,"priority")
	var tempo=common(c,"tempo")
	var density=common(c,"density")
	var lift=common(c,"car_lift")
	c.btn(x+14,y+129,123,28,"自动补给 "+state_name(feed),"feed",0,feed==true)
	c.btn(x+270,y+129,123,28,"班车接送 "+state_name(lift),"car_lift",0,lift==true)
	if c.frame.deathmatch:
		c.label(x+150,y+147,"停止维修补员",c.RED)
		c.label(x+15,y+182,"死斗期间可调整倾向与阵型。",c.LIGHT)
	else:
		c.btn(x+142,y+129,123,28,"付费补员 "+state_name(fill),"replenish",0,fill==true)
		c.label(x+15,y+182,"补员优先级",c.LIGHT)
	c.label(x+15,y+218,"进攻倾向",c.LIGHT)
	c.label(x+15,y+253,"阵型",c.LIGHT)
	for i in 3:
		if not c.frame.deathmatch: c.btn(x+104+97*i,y+164,93,27,["低","普通","高"][i],"priority",i,priority==i)
		c.btn(x+104+97*i,y+200,93,27,R.TEMPOS[i],"tempo",i,tempo==i)
		c.btn(x+104+97*i,y+235,93,27,R.DENSITIES[i],"density",i,density==i)
	var extra:String=HINTS[g.tempo]
	if tempo==null: extra="各群进攻倾向不同，点击统一设置。"
	elif g.deferred>=0: extra="撤退完成后执行"+c.MODES[g.deferred]+"。"
	elif g.retreat: extra="撤退到位后待命，期间可下达新命令。"
	elif g.staged: extra="本批集结 %d，最迟 %.1f 秒后放行。"%[g.staged,g.wave_eta*.2]
	elif g.gathering: extra="先头正在减速等候主力，可立即放行。"
	c.label(x+15,y+280,extra,c.GOLD if g.staged or g.retreat or g.gathering else c.CYAN)
	c.label(x+15,y+299,SPACING[g.density] if density!=null else "各群阵型不同，点击统一设置。",c.LIGHT)
	c.pixel_block(Rect2(x+15,y+311,379,1),Color("275164"))
	c.label(x+15,y+332,"配车%d  接兵%d  乘车%d  肩射防空%d"%[g.assigned_cars,g.shuttles,g.mounted,g.aa_ready],c.LIGHT)
	if c.frame.deathmatch: return
	var funding:="含在途满编率 %d%%"%roundi(100*g.get("funded",0.)) if g.size else "未编入单位"
	var tint:Color=c.DIM
	if g.get("disband_review",-1)>=0:
		funding+="  AI 裁撤评估 %d秒"%g.disband_review
		tint=c.RED
	elif g.size and g.get("readiness",1.)<1.:
		funding+="  AI 任务权重 -%d%%"%roundi((1.-g.readiness)*100)
		tint=c.GOLD
	c.label(x+15,y+352,funding,tint)
	c.btn(x+246,y+319,147,22,"立即放行","release",0,g.staged>0 or g.gathering)
	if c.selected.size()==1 and g.has("disbanding"): c.btn(x+246,y+344,147,22,"裁撤战斗群","disband",g.id)

static func pack(c,index:int) -> Array:
	var source:=F.pack(c.session.data,index,c.era)
	return c.Battle.Loadout.fit(c.session.data.units,c.match_slots,source)

func catalogue(c):
	var g:Dictionary=c.player()
	var data:Dictionary=c.session.data
	if c.match_slots.is_empty():
		c.label(510,179,"采购年代",Print.SHADE)
		for i in 3:c.skin.stamp(c,Rect2(584+i*66,158,60,31),Era.LABELS[i],"kit_era",i,c.era==i)
	else:
		c.label(545,179,"出战编制   %02d / 24"%(24-c.match_slots.count(-1)),Print.BLUE)
	c.label(842,179,"可用资金    $%d"%floori(c.frame.money),Print.RED)
	for heading in [[312,"编制"],[461,"甲案"],[561,"乙案"],[754,"型号"],[891,"职能"],[980,"数量"],[1052,"合价"]]:
		c.label(heading[0],226,heading[1],Print.SHADE)
	c.pixel_block(Rect2(307,233,321,2),Print.INK)
	c.pixel_block(Rect2(674,233,448,2),Print.INK)
	for row in data.formations.size():
		var y:int=238+row*46
		var item:Dictionary=data.formations[row]
		var on:bool=choice/2==row
		if on:c.skin.circle(c,Vector2(325,y+19),Vector2(16,13),Print.RED)
		c.draw_texture(c.skin.signs[item.icon],Vector2(316,y+14),Print.RED if on else Print.INK)
		c.label(346,y+24,item.name,Print.RED if on else Print.INK)
		for v in 2:
			var idx:int=row*2+v
			var models:=pack(c,idx)
			var price:="缺编" if models.is_empty() else "$%d"%cost(data,models)
			c.skin.stamp(c,Rect2(432+100*v,y+3,94,33),("甲" if v==0 else "乙")+"  "+price,"kit_select",idx,idx==choice)
		c.pixel_block(Rect2(307,y+41,322,1),Print.RULE)
	var ids:=pack(c,choice)
	if ids.is_empty():
		c.label(780,435,"出战编制缺少所需兵种",Print.RED)
		return
	var lift:=F.capacity(data,ids)
	var count:={}
	for id in ids:count[id]=count.get(id,0)+1
	var j:=0
	for id in count:
		var model:Dictionary=data.units[id]
		var y:=238+j*39
		c.pixel_block(Rect2(680,y+1,62,36),Print.INK)
		c.portrait(Rect2(681,y+2,60,34),model)
		c.label(754,y+23,model.name,Print.INK)
		c.label(891,y+23,model.role,Print.BLUE)
		c.label(980,y+23,"×%d"%count[id],Print.INK)
		c.label(1052,y+23,"$%d"%(model.price*count[id]),Print.RED)
		c.pixel_block(Rect2(751,y+37,371,1),Print.RULE)
		j+=1
	c.label(681,650,"本案 %d 单位   配车步兵 %d 班   装甲运力 %d 班   每群上限 %d"%[ids.size(),lift.x,lift.y,F.Group.LIMIT],Print.INK)
	c.pixel_block(Rect2(306,665,319,2),Print.INK)
	c.pixel_block(Rect2(675,665,448,2),Print.INK)
	var total:=cost(data,ids)
	c.label(313,702,"%s    %s     $%d"%[data.formations[choice/2].name,["甲案","乙案"][choice%2],total],Print.BLUE if total<=c.frame.money else Print.RED)
	if notice!="":c.label(313,728,notice,Print.RED,12,315)
	if not g.is_empty() and not g.get("disbanding",false):
		var free:int=c.free_slots(g)
		var caption:="增编至 %02d   剩 %d 位"%[g.number,free] if free>=ids.size() else "%02d 群仅剩 %d 位"%[g.number,free]
		c.skin.stamp(c,Rect2(676,682,211,39),caption,"kit_add")
	c.skin.stamp(c,Rect2(899,682,221,39),"另建战斗群   入口 %d"%(c.gate+1),"kit_new",0,true)
