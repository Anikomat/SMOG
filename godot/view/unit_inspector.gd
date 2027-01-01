extends RefCounted
## Read friendly rows of a single frame. No live squad or worker access.
const Field = preload("res://view/field.gd")
const Battle = preload("res://sim/battle.gd")
const Era=Battle.Eras
const FireReadout=preload("res://view/fire_readout.gd")
const Armor=Battle.Weapons.Armour
const Coordination=preload("res://view/coordination.gd")

static func draw_ammo(c,frame:Dictionary,j:int,m:Dictionary,x:int,y:int):
	var ammo:Vector3i=frame.ammunition[frame.squads[j]]
	c.label(x+9,y,"弹药 %d%%"%ammo.x,c.RED if ammo.x<10 else c.GOLD)
	if m.k==0:
		var aa:Vector3i=frame.launchers[frame.squads[j]]
		c.label(x+206,y,"AA "+("伤亡" if not aa.y else ("%d/1"%aa.x)),c.GREEN if aa.x and aa.y else c.RED)
	if ammo.z: c.label(x+(256 if m.k==0 else 209),y,"断补",c.RED)
	if m.at_capacity>0:
		var tag:String=(m.weapons[1].name.get_slice(" ",0) if m.nato else "RPG") if m.id==0 else ("SAM" if m.id==20 else "ATGM")
		c.label(x+113,y,"%s  %d/%d"%[tag,ammo.y,m.at_capacity],c.RED if ammo.y==0 else c.CYAN)

static func draw_person(c,frame:Dictionary):
	if c.field.scale_factor<2.6 or c.drag!=-1 or c.mode or c.popup!="" or c.cursor.x>Field.SIZE.x-20 or c.cursor.y>740: return
	if c.group_roster.area.has_point(c.cursor) or (c.show_service and c.group_panel.rect.has_point(c.cursor)): return
	if c.conditions.inspect: return
	var j:int=c.unit_at_cursor()
	if j<0 or j>=frame.pos.size(): return
	var m:Dictionary=c.session.data.units[frame.equipment[j]/8]
	var slot:int=frame.equipment[j]%8
	var member:int=frame.members[j]
	var x:=int(c.cursor.x)+84 if c.cursor.x<872 else int(c.cursor.x)-330
	var y:=clampi(int(c.cursor.y)-96,50,546 if c.inspect_actions else 580)
	if member>=0:
		y=mini(y,(614 if c.inspect_actions else 647)-18*m.seats)
		if c.inspect_actions:
			var panel:=Coordination.roster_origin(c,j,Vector2(x,y),92+18*m.seats)
			x=roundi(panel.x)
			y=roundi(panel.y)
		if c.group_roster.area.has_area() and x<c.group_roster.area.end.x:
			y=mini(y,int(c.group_roster.area.position.y)-100-18*m.seats)
		draw_squad_roster(c,frame,j,m,x,y)
		return
	# Keep the hover card clear of a traversing gun on either side.
	var clearance:=maxi(84,ceili(7.4*c.field.scale_factor))
	x=int(c.cursor.x)+clearance if c.cursor.x+clearance+274<Field.SIZE.x-4. else int(c.cursor.x)-clearance-274
	var height:=175 if not m.weapons.is_empty() else 157
	y=mini(y,(703 if c.inspect_actions else 737)-height)
	if c.group_roster.area.has_area() and x<c.group_roster.area.end.x:
		y=mini(y,int(c.group_roster.area.position.y)-height-8)
	c.box(Rect2(x,y,274,height),c.INK,c.CYAN)
	if m.weapons.size(): FireReadout.live(c,j,m,x+8,y+159)
	var tag:="乘员 %d/%d"%[frame.headcounts[j],m.seats]
	if m.weapons.is_empty() and frame.ammunition[frame.squads[j]].z: tag+=" 断补"
	if frame.passengers.has(frame.squads[j]):
		var loadout:Vector2i=frame.passengers[frame.squads[j]]
		tag+=" 载%d人"%loadout.y
	c.label(x+8,y+17,"#%03d  %s   HP %d%%"%[frame.squads[j]+1,tag,roundi(frame.hp[j]*100)],c.LIGHT)
	var weapon:String=m.weapons[slot].name if m.weapons.size() else m.name
	var reload_time:float=frame.reloads[j]
	var aiming:bool=frame.sights.has(frame.squads[j])
	var sight:Vector3i=frame.sights[frame.squads[j]] if aiming else Vector3i.ZERO
	var preparing:=aiming and (sight.y!=0 or sight.z!=0)
	var status:="缺弹" if reload_time<0 else ("装填 %.1fs"%reload_time if reload_time>0 else "就绪")
	if reload_time==0. and preparing: status="已装填"
	var pending:=FireReadout.pending(frame,j)
	if reload_time==0. and pending!="": status=pending
	c.label(x+8,y+34,weapon+"   "+status,c.RED if reload_time<0 else (c.GOLD if preparing or pending!="" else c.GREEN))
	if m.weapons.size(): draw_ammo(c,frame,j,m,x,y+104)
	var duty:=Coordination.stance(frame,j)
	var task:String=Coordination.NAMES[duty] if duty else c.SERVICE_TEXT[frame.states[j]]
	if frame.site_marks.has(j): task=FireReadout.site_weapon(frame,j,m)+" "+FireReadout.placement(frame,j)
	if frame.hiding.has(frame.squads[j]): task=Battle.Defilade.NAMES[frame.hiding[frame.squads[j]]]
	elif frame.staging.has(frame.squads[j]): task="集结待发"
	c.label(x+8,y+51,Era.LABELS[m.era]+"   "+m.name+"    "+task,c.GOLD if frame.site_marks.has(j) else Coordination.TONES[duty])
	var seats:=["驾驶","武器"] if m.id==18 else ["车长","驾驶","炮手","装填","助手","助手"]
	for i in m.seats:
		var alive:bool=bool(frame.crews[frame.squads[j]]&(1<<i))
		c.label(x+8+39*i,y+68,seats[i],c.GREEN if alive else c.RED)
	if aiming:
		var head:="机头" if m.id==18 else ("炮架" if m.id==15 else "炮塔")
		if m.id==Battle.Catalog.SAM: head="发射架"
		var aim:="跟踪"
		if sight.y<0 and sight.x>0: aim="转向 余 %d°"%sight.x
		elif sight.z<0: aim="待停车"
		elif sight.z>0: aim="锁定 %.1fs"%(sight.z*Battle.DT)
		elif sight.y!=0: aim="瞄准中"
		else:
			var yaw:=roundi(rad_to_deg(angle_difference(frame.motion[j].y,frame.actions[j].z)))
			if yaw: aim+=(" 左" if yaw<0 else " 右")+"%d°"%absi(yaw)
		c.label(x+8,y+86,head+aim,c.GOLD if preparing else c.CYAN)
		c.label(x+143,y+86,"修补 $%.1f"%frame.prices[j],c.GOLD)
	else: c.label(x+8,y+86,"红色为缺员    修补 $%.1f"%frame.prices[j],c.GOLD)
	var state:Array=frame.protection[frame.squads[j]]
	c.label(x+8,y+122,c.armour_line(m,state[0]),c.LIGHT)
	if state[1]>=0 and frame.tick-state[4]<40:
		c.label(x+8,y+141,"%s受击    穿深 %.1f / 防护 %.1f"%[Armor.FACES[state[1]],state[2],state[3]],c.RED if state[2]>=state[3] else c.GREEN)
	elif m.weapons.size():
		var w:Dictionary=m.weapons[slot]
		var summary:="初始穿深 %.1f"%w.pen
		if w.get("air_only",false):
			summary="平距探测 %dm  斜距 %dm  射高 %dm"%[roundi(Battle.Pace.metres(m.aa.sensor)),roundi(Battle.Pace.metres(m.aa.range)),roundi(m.aa.ceiling)]
		elif w.indirect:
			summary="近界 %dm  溅射半径 %dm"%[Battle.Pace.metres(w.min),Battle.Pace.metres(w.blast)]
		c.label(x+8,y+141,summary,c.CYAN,12,258)

static func draw_squad_roster(c,frame:Dictionary,j:int,m:Dictionary,x:int,y:int):
	# The snapshot is contiguous per squad. Empty seats retain their loadout.
	var at:=j
	while at>0 and frame.squads[at-1]==frame.squads[j]: at-=1
	c.box(Rect2(x,y,292,92+18*m.seats),c.INK,c.CYAN)
	draw_ammo(c,frame,j,m,x,y+62+18*m.seats)
	FireReadout.live(c,j,m,x+9,y+80+18*m.seats)
	var id:int=frame.squads[j]
	var task:String="驻楼" if frame.indoor.has(id) else c.SERVICE_TEXT[frame.states[j]]
	if frame.get("approach",{}).has(id):
		var plan:Vector2i=frame.approach[id]
		if plan.x==Battle.Squad.Engagement.FIRE: task="短停瞄准"
		elif plan.x==Battle.Squad.Engagement.CLOSE: task="射程还差约 %d 米"%plan.y if plan.y else "调整射位"
	if frame.get("cars",{}).has(id):
		var car:Array=frame.cars[id]
		var mode:int=car[Battle.SquadCar.Row.MODE]
		if mode!=Battle.SquadCar.ESCORT or not frame.get("approach",{}).has(id):
			task+=" · "+["随行","登车","乘车","接兵","送兵%d"%car[Battle.SquadCar.Row.CARGO]][mode]
	c.label(x+9,y+18,"#%03d  %s班  %d/%d  %s"%[frame.squads[j]+1,m.name,frame.headcounts[j],m.seats,task],c.CYAN,12,275)
	for seat in m.seats:
		var row:int=y+37+18*seat
		var alive:bool=at<frame.pos.size() and frame.squads[at]==frame.squads[j] and frame.members[at]==seat
		var slot:int=frame.equipment[at]%8 if alive else int(m.kits[seat][0])
		var weapon:String=m.weapons[slot].name.get_slice(" ",0)
		var tint:Color=c.LIGHT if alive else c.DIM
		if j==at and alive:
			c.pixel_block(Rect2(x+5,row-13,282,17),Color("184152"))
			tint=c.GOLD
		c.label(x+10,row,"%02d"%(seat+1),tint)
		c.label(x+108,row,weapon,tint)
		if not alive:
			c.label(x+32,row,"阵亡",c.RED)
			continue
		var hp:float=frame.hp[at]
		c.label(x+32,row,"HP %d%%"%roundi(100*hp),c.GOLD if hp<=.5 else tint)
		var wait_time:float=frame.reloads[at]
		var status:="装填 %.1fs"%wait_time if wait_time>0 else ("缺弹" if wait_time<0 else "就绪")
		var pending:=FireReadout.pending(frame,at)
		if wait_time==0. and pending!="": status=pending
		c.label(x+179,row,status,c.GOLD if wait_time>0 or pending!="" else c.DIM)
		var duty:=Coordination.stance(frame,at)
		var activity:String="观察" if duty==0 and frame.actions[at].y>.5 else Coordination.NAMES[duty]
		if frame.site_marks.has(at): activity=FireReadout.placement(frame,at)
		if duty!=3 and Coordination.firing(frame,at):
			Coordination.mark(c,Vector2(x+247,row-4),3,Vector2.ZERO)
		c.label(x+253,row,activity if frame.states[at]==0 else c.SERVICE_TEXT[frame.states[at]],c.GOLD if frame.site_marks.has(at) else Coordination.TONES[duty])
		at+=1
	var alternate:="无副武器"
	for other in m.kits[frame.members[j]]:
		if int(other)!=frame.equipment[j]%8: alternate="备用 "+m.weapons[int(other)].name
	if frame.members[j]==m.seats-1: alternate="肩射 "+m.manpads.name
	if frame.hiding.has(frame.squads[j]): alternate=Battle.Defilade.NAMES[frame.hiding[frame.squads[j]]]
	var preparing:bool=frame.site_marks.has(j) and frame.site_slots[j]!=frame.equipment[j]%8
	if preparing: alternate=alternate+"  "+FireReadout.placement(frame,j)
	c.label(x+9,y+44+18*m.seats,alternate,c.GOLD if preparing else c.DIM)
	c.label(x+158,y+44+18*m.seats,"修补 $%.1f"%frame.prices[j],c.GOLD)
