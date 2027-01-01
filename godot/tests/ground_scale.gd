extends SceneTree
## Compare every purchased land variant after the real scenario setup.
## Append -- --export <directory> to regenerate the two tables.
const Battle=preload("res://sim/battle.gd")
const Pace=Battle.Pace
const Guns=Battle.Ballistics
const Geo=Battle.Weapons.Geometry
const S=Battle.Stability
const Probe=preload("res://view/sight_probe.gd")
const Market=preload("res://view/market_panel.gd")
const FONT=preload("res://assets/field.fnt")
const Era=Battle.Eras
var checks:=0
var failed:=0
var units:Array=[]
var weapons:Array=[]
var launchers:=0
var unarmed:=0
var guns:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",label)

func csv(dir:String,name:String,rows:Array):
	var path:=dir.path_join(name+".csv")
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if not f:
		check(false,"无法保存 "+path)
		return
	for row in rows:
		var values:=PackedStringArray()
		for v in row: values.append(String.num(v,3) if v is float else str(v))
		f.store_csv_line(values)
	f.close()

func model(b:Battle,u:Battle.Squad):
	var m:Dictionary=u.model
	var label:String=Era.LABELS[m.era]+" "+m.name
	var speed:=Pace.kmh(m.speed)
	var sight:=Pace.metres(m.sight)
	var expected:float=Pace.SPEED_KMH[m.id]*(1. if m.k==0 else [.92,1.,1.07][m.era])
	var row:=[m.sku,Era.LABELS[m.era],m.name,m.role,m.seats,m.hp,m.armour[0],m.armour[1],m.armour[2],m.armour[3],m.reactive,
		Geo.height(u),sight,sight*sqrt(Geo.WOOD_SIGHT_SQ),Pace.metres(m.directRange),Pace.metres(m.range)]
	var peak:=0.
	for i in 7:
		if i==5 and not u.swim:
			row.append("禁行")
			continue
		var velocity:=speed*u.speed[i]
		check(velocity>0. and velocity<120.,label+" 地表 "+str(i))
		peak=maxf(peak,velocity)
		row.append(velocity)
	row.append_array([peak,peak*Pace.REGROUP if m.k==0 else "",rad_to_deg(m.hull_step)/b.DT,rad_to_deg(m.ring_step)/b.DT,
		m.at_capacity,m.cargo if m.k==5 else "",m.weapons.size(),"运输无武装" if m.weapons.is_empty() else ("地面视距与对空探测独立" if u.defence else ("可用共享目标" if m.range>m.sight else "视距覆盖主武器"))])
	units.append(row)
	if m.weapons.is_empty(): unarmed+=1
	check(is_equal_approx(expected,speed*(1. if m.k==0 else u.speed[1])),label+" 平地或道路标速")
	check(FONT.get_string_size(Market.speed_line(m,u.speed[1]),HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=170.,label+" 速度栏宽")
	check(is_equal_approx(m.step_speed,m.speed*b.DT),label+" 步进")
	check(m.era>=0 and m.sku==Era.sku(m.id,m.era,m.nato) and m.seats==u.people.health.size(),label+" 编制")
	check(sight>0. and m.hp>0. and m.weapons.is_empty()==(m.k==5),label+" 视野及武装")
	var longest:=0.
	var direct:=0.
	for i in m.weapons.size():
		var w:Dictionary=m.weapons[i]
		longest=maxf(longest,w.range)
		if not w.indirect and not w.get("air_only",false): direct=maxf(direct,w.range)
		weapon(b,u,i,w)
	check(is_equal_approx(longest,m.range) and is_equal_approx(direct,m.directRange),label+" 目录与索敌半径")
	if u.people.foot: weapon(b,u,-1,m.manpads)

func weapon(b:Battle,u:Battle.Squad,i:int,w:Dictionary):
	var m:Dictionary=u.model
	var portable:=i<0
	var aa:bool=portable or w.get("air_only",false)
	var shell:bool=not aa and w.indirect
	var label:String=Era.LABELS[m.era]+" "+m.name+" "+w.name
	var oper:=""
	if u.people.foot:
		for j in m.kits.size():
			if (portable and j==m.kits.size()-1) or (not portable and m.kits[j].has(float(i))):
				oper+=("/" if not oper.is_empty() else "")+str(j+1)
		check(not oper.is_empty(),label+" 活席配置")
	var minimum:=Pace.metres(w.min)
	var reach:=Pace.metres(w.range)
	var damage:float=w.damage
	var cycle:float=w.reload_ticks*b.DT if portable else w.cycle
	var kind:String="肩射防空" if portable else w.kind
	var row:=[m.sku,Era.LABELS[m.era],m.name,"AA" if portable else i,w.name,kind,oper,"斜距" if aa else "水平",
		minimum,reach,cycle,ceili(cycle/b.DT-.000001)*b.DT,1 if portable else w.trace[0],damage,
		"" if aa else w.pen, "" if aa else Battle.Weapons.Armour.penetration(w,w.range),
		(w.rounds if portable else m.at_capacity) if portable or w.anti_tank else int(100./w.cost)]
	check(minimum>=0. and reach>minimum and damage>0. and cycle>0.,label+" 射界与火力")
	if portable: launchers+=1
	else:
		guns+=1
		var text:=Market.weapon_line(m,w)
		check(FONT.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x<=316.,label+" 武器栏宽 "+text)
	if aa:
		var spec:Dictionary=w if portable else m.aa
		check(spec.range==w.range and spec.min==w.min and spec.sensor>=spec.range and spec.acquire>0.,label+" 对空外包络")
		check(spec.ceiling<=reach and spec.mps>0.,label+" 射高与斜距")
		if not portable:
			check(spec.cycle==w.cycle and spec.damage==w.damage,label+" 对空装填伤害")
			check(Vector2(spec.ceiling/spec.slope,spec.ceiling).length()<=reach,label+" 平地最大仰角")
		row.append_array([Pace.metres(spec.sensor),spec.ceiling,spec.acquire,0.,"","","","","","",spec.mps,Pace.metres(Battle.Airspace.Combat.BURST_RADIUS if m.id==19 else Battle.Airspace.Combat.HIT_RADIUS),"独立弹药，末位步兵操作" if portable else "斜距、射高与仰角共同限制"])
	elif shell:
		var radius:=Guns.scatter(w.range,w.range,m.spread,false)
		var mid:=Guns.scatter(w.range*.5,w.range,m.spread,false)
		var limit:=S.spread_factor(S.retention(w,Vector4(1,1,0,0),w.range*.5))
		check(mid<radius and mid>0. and limit>1. and w.blast>0. and minimum==600.,label+" 曲射散布和盲区")
		row.append_array(["","","",Pace.metres(w.blast),"","","",Pace.metres(mid),Pace.metres(radius),limit,"","","共享目标，按落点逐人衰减"])
	else:
		var accuracy:float=Guns.accuracy(w,w.range*.5)
		var edge:=Guns.accuracy(w,w.range)
		var r:=S.retention(w,Vector4(1,1,0,0),w.range*.5)
		var scale:float=(.20 if m.id==0 else (.48 if m.id==6 else .4)) if u.people.foot and w.kind in ["mg","rifle"] else 1.
		var margin:=Guns.deviation_limit(w,w.range,1.)
		check(edge<=accuracy and accuracy<=.97 and r>0. and r<=1. and margin>1.,label+" 命中与散布")
		row.append_array(["","","",Pace.metres(Guns.CANNON_RADIUS) if w.kind=="cannon" else 0.,
			accuracy,edge,Guns.power(w,w.range)*damage*scale,"",Pace.metres(1.35*margin),r,"","",
			"命中步兵才溅射" if w.kind=="cannon" else ("单兵点射" if scale<1. else ("专用弹药" if w.anti_tank else "单落点"))])
	check(row.size()==weapons[0].size(),label+" 列数")
	weapons.append(row)

func field() -> Battle:
	var t:=PackedByteArray()
	var h:=PackedInt32Array()
	t.resize(64*64)
	h.resize(t.size())
	var b:=Battle.new(512,{"extent":512,"grid":t,"elevation":h,"entries":[[[0,48],[0,120],[0,206]],[[512,48],[512,120],[512,206]]],"points":[[120,120,-1]]})
	b.pilot=[false,false]
	b.time=20
	return b

func launcher(native:bool,outside:bool):
	var b:=field()
	var gun:=b.weapons
	gun.native=native
	var u:=b.spawn(b.groups[0],7,Vector2(120,112))
	var v:=b.spawn(b.groups[1],2,u.pos+Vector2(23,0))
	# The squad anchor is 46 m away. The launcher is at 54 m or 38 m.
	for j in u.people.pos.size():
		var p:=u.pos+Vector2(-4 if outside else 4,6*j)
		u.people.pos[j]=p
		u.people.prev[j]=p
		u.people.before[j]=p
		u.people.facing[j]=0.
		u.people.old_face[j]=0.
	u.people.reload_at.fill(0)
	u.ammo=0.
	v.seen=b.time+4
	for j in 54:
		var truck:=b.spawn(b.groups[1],5,Vector2(300+j%9*10,300+j/9*10))
		truck.seen=v.seen
	gun.prepare(b)
	for enemy in b.groups[1].units: gun.add_contact(enemy)
	if native: gun.table.prepare(b,gun)
	if native: check(gun.table.active and b.traffic._packed,"原生密集接敌路径")
	var found:=gun.scan(b,u,u.model.directRange+16.)
	check(found and gun.targets[0]==v,"反坦克导弹的候选范围 "+str(native))
	if found: u.people.fire(b,u,gun)
	check(gun.shots.size()==int(outside),"按射手位置判断盲区 "+str([native,outside]))
	if gun.table.active: gun.table.finish()

func blast(native:bool):
	var b:=field()
	var gun:=b.weapons
	gun.native=native
	var u:=b.spawn(b.groups[0],2,Vector2(96,128))
	var v:=b.spawn(b.groups[1],0,Vector2(176,128))
	var far:=b.spawn(b.groups[1],0,Vector2(240,160))
	var aim:=v.people.pos[0]
	far.people.pos[0]=aim+Vector2(1,2)
	far.people.pos[1]=aim+Vector2(0,Guns.CANNON_RADIUS+.5)
	for j in 54: b.spawn(b.groups[1],5,Vector2(300+j%9*10,300+j/9*10))
	b.traffic.rebuild(b)
	if native: check(b.traffic._packed,"原生密集溅射路径")
	var w:Dictionary=u.model.weapons[0]
	u.gun_yaw=(aim-u.pos).angle()
	u.gun_from=u.gun_yaw
	var old:=far.people.health[0]
	b.rng.seed=17
	check(gun.shoot(b,u,v,0,-1,aim),"坦克开火")
	check(far.people.health[0]<old and far.people.health[1]==old,"脱离班中心的单兵溅射 "+str(native))

func boundaries():
	var b:=field()
	var w:Dictionary=b.data.units[4].weapons[0]
	var p:=Vector2(64,120)
	var a:=p+Vector2(w.min,0.)
	var u:=b.spawn(b.groups[0],4,p)
	b.zone=Vector3(a.x-3.,a.y,1.)
	u.mission_zone=b.zone
	u.mission=a-Vector2.RIGHT
	u.sight_tick=b.time
	u.sight_slot=0
	check(not b.weapons.barrage(b,u,w) and not u.mission.is_finite(),"移动后重新检查已选落点")
	check(Probe.channels(b.map,p,p,a,400.,w).y==Probe.Lane.INDIRECT,"最小射程边界")
	check(Probe.channels(b.map,p,p,a-Vector2.RIGHT,400.,w).y==Probe.Lane.CLOSE,"曲射盲区")
	check(Probe.ground_row({"states":[0],"special":{0:Vector3.ZERO}},0),"地面防空车可测距")
	check(not Probe.ground_row({"states":[0],"special":{0:Vector3(0,0,108)}},0),"空中直升机排除")
	var sam:=b.spawn(b.groups[0],20,Vector2(100,160))
	var helicopter:=b.spawn(b.groups[1],18,Vector2(324,160))
	helicopter.altitude=128.
	check(Battle.Defilade.danger(sam,helicopter,224.)>0.,"水平距离小于最小斜距时仍在威胁范围")
	check(Battle.Defilade.danger(sam,helicopter,sam.model.aa.range)==0.,"斜距超过上限，禁止错误预警")
	for id in [0,1,2,19,20]:
		var actor:=b.spawn(b.groups[0],id,Vector2(160,226+id*8))
		var row:={"squads":[actor.id],"indoor":{},"pos":[actor.pos],"prev":[actor.pos],"groups":[]}
		var ctx:=Probe.context(b.map,row,0,actor.model,a)
		check(Geo.height(actor)==ctx.height,"战斗和测距眼高 "+str(id))
		if actor.people.foot:
			row.indoor[actor.id]={"house":0}
			actor.garrison=0
			check(Geo.height(actor)==Probe.context(b.map,row,0,actor.model,a).height,"驻楼眼高")
	for id in [1,9]:
		check(b.data.units[Era.sku(id,0)].weapons[0].range==b.data.units[Era.sku(12,0)].weapons[0].range,"同代同型轻炮的基础射程")
	for native in [false,true]:
		if native and not b.map.native: continue
		launcher(native,true)
		launcher(native,false)
		blast(native)

func _init():
	units.append("SKU,年代,型号,兵种,人员,生命,正面,侧面,后部,顶部,附加板,眼高m,开阔视距m,林内目标视距m,最远对地直射m,主目录最远m,平地kmh,道路kmh,林地kmh,居民区kmh,山地kmh,水域kmh,桥面kmh,地面峰值kmh,单兵追队峰值kmh,车体或步兵转向度每秒,炮塔度每秒,专用弹,运输量,常规槽,判断".split(","))
	weapons.append("SKU,年代,型号,槽,武器,类型,射手席,量距,最小m,最大m,基础周期s,模拟取整s,每轮表现弹数,基础伤害,初始穿深,末端穿深,独占满弹轮数,探测m,射高m,锁定s,溅射半径m,半程基础精度,末端基础精度,末端基础威力,曲射半程静止散布半径m,末端静止散布上界m,半程平地运动倍率,防空投射速度m每s,对空碰撞半径m,判断".split(","))
	var b:=Battle.new()
	b.pilot=[false,false]
	for nato in [false,true]:
		for era in 3:
			for id in Era.COUNT:
				if id==Battle.Catalog.HIND: continue
				model(b,b.spawn(b.groups[0],Era.sku(id,era,nato),Vector2(160+era*52,140+id*25)))
	check(units.size()==121 and launchers==18 and unarmed==18 and guns==218,"地面目录覆盖")
	boundaries()
	var args:=OS.get_cmdline_user_args()
	var at:=args.find("--export")
	if at>=0 and not failed:
		if at+1>=args.size(): check(false,"请指定输出目录")
		else:
			csv(args[at+1],"地面装备尺度",units)
			csv(args[at+1],"地面武器尺度",weapons)
	print("GROUND SCALE models ",units.size()-1," unarmed ",unarmed," weapons ",guns," shoulders ",launchers," checks ",checks," failures ",failed)
	quit(1 if failed else 0)
