extends RefCounted
# A small weather readout opens the graphics controls without covering the deck.
const Crater=preload("res://sim/crater.gd")
const Garrison=preload("res://sim/garrison.gd")
const Props=preload("res://sim/field_objects.gd")
const Climate=preload("res://sim/climate.gd")
const STRIP:=Rect2(9,43,194,20)
const AREA:=Rect2(9,65,540,361)
static var trim:=true
const CUSTOM_TIMES:=[6.5,10.,14.,17.6,20.]
const ICONS:=[
	["...#...","..###..",".#####.","#######",".#####.","..###..","...#..."],
	[".......","...##..","..####.",".######","#######",".#####.","......."],
	[".......",".#####.",".......","#######",".......","..#####","......."],
	["..###..",".#####.","#######",".......",".#.#.#.","#.#.#..","......."],
	["..###..",".#####.","#######","...##..","..##...",".###...","..#...."],
	["#..#..#",".#.#.#.","..###..","#######","..###..",".#.#.#.","#..#..#"]]
var screen:=preload("res://view/display_options.gd").new()
var expanded:=false
static var scale_mode:=0
static var rich:=true
static var paired:=false
static var startup_limit:=-1
var limits:=PackedInt32Array()

# The limiter belongs to this process. Keep the initial engine value, including
# any limit applied by the launcher. Never change the driver or monitor mode.
static func limit_choices(hz:float) -> PackedInt32Array:
	var choices:=PackedInt32Array([-1,30,60])
	var half:=floori(hz*.5+.05)
	if half>=24 and not choices.has(half): choices.append(half)
	return choices

func setup(ui):
	screen.restore(ui)
	if startup_limit<0: startup_limit=Engine.max_fps
	if screen.persistent:
		var options:=screen.configuration()
		var mode=options.get_value("display","upscale",0)
		scale_mode=mode if mode is int and mode>=0 and mode<ui.field.scaler.NAMES.size() else 0
		rich=options.get_value("display","lighting",true)==true
		trim=options.get_value("display","trim",true)==true
		paired=options.get_value("display","interpolate",false)==true
		var cap=options.get_value("display","limit",-1)
		limits=limit_choices(DisplayServer.screen_get_refresh_rate(ui.get_window().current_screen))
		Engine.max_fps=cap if cap is int and cap>0 and limits.has(cap) else startup_limit
	ui.field.scaler.set_mode(scale_mode)
	ui.field.frames.configure(ui.field,paired)
	ui.field.landscape.set_quality(rich)

func editable(ui) -> bool:
	return not ui.live and ui.frame.tick==0

func handle(ui,key:String,value:int) -> bool:
	match key:
		"atmosphere":
			expanded=not expanded
			if expanded:
				limits=limit_choices(DisplayServer.screen_get_refresh_rate(ui.get_window().current_screen))
				if Engine.max_fps!=startup_limit and not limits.has(Engine.max_fps): limits.append(Engine.max_fps)
		"diagnostics": ui.debug=not ui.debug
		"scans":
			ui.skin.set_scans(not ui.skin.scans)
			ui.glass.material.set_shader_parameter("scan_enabled",ui.skin.scans)
			screen.save({"projector_scan":ui.skin.scans})
		"trim": trim=not trim
		"zones":
			ui.control=not ui.control
			ui.field.land.set_shader_parameter("control",ui.control)
		"match_time":
			if editable(ui): ui.pending.append(["duration",value])
		"funds":
			if editable(ui): ui.pending.append(["opening",clampi(ui.frame.opening+value,0,ui.Battle.OPENING_LIMIT)])
		"multiplier":
			if editable(ui):
				ui.income=clampf(ui.income+value*.25,0.,5.)
				ui.pending.append(["rate",ui.income])
		"display":
			screen.select(ui.get_window(),value==1)
		"frame_limit":
			if limits.has(value):
				Engine.max_fps=startup_limit if value<0 else value
		"graphics":
			scale_mode=value%ui.field.scaler.NAMES.size()
			ui.field.scaler.set_mode(scale_mode)
			ui.field.reframe()
			var scaler=ui.field.scaler
			ui.notify("%s   %d x %d  >  %d x %d"%[scaler.NAMES[scale_mode],scaler.internal.x,scaler.internal.y,scaler.pixels.x,scaler.pixels.y])
		"interpolate":
			paired=not paired
			ui.field.frames.configure(ui.field,paired)
			ui.field.reframe()
			ui.notify("战场插帧   开" if paired else "战场插帧   关")
		"lighting":
			rich=not rich
			ui.field.landscape.set_quality(rich)
		"sky":
			if not editable(ui): return true
			ui.pending.append(["weather","auto" if value<0 else Climate.MODES[value]])
		"hour":
			if not editable(ui): return true
			ui.pending.append(["hour",CUSTOM_TIMES[value]])
		_: return false
	if key in ["graphics","interpolate","lighting","frame_limit","trim"]:
		screen.save({"trim":trim,"upscale":scale_mode,"lighting":rich,"interpolate":paired,"limit":-1 if Engine.max_fps==startup_limit else Engine.max_fps})
	ui.field.present(ui.frame,ui.interp)
	ui.queue_redraw()
	return true

func keypress(ui,code:int) -> bool:
	if code==KEY_F6: return handle(ui,"atmosphere",0)
	if code==KEY_F7: return handle(ui,"interpolate",0)
	if code==KEY_F8: return handle(ui,"graphics",scale_mode+1)
	if code==KEY_F9: return handle(ui,"lighting",0)
	if code==KEY_ESCAPE and expanded: return handle(ui,"atmosphere",0)
	return false

func mouse(ui,event:InputEvent) -> bool:
	if ui.big_map or ui.router.captured(ui): return false
	if not event is InputEventMouseButton or not event.pressed: return false
	var inside:=STRIP.has_point(event.position) or (expanded and AREA.has_point(event.position))
	if not inside:
		if expanded and event.button_index==MOUSE_BUTTON_LEFT:
			for button in ui.reversed_buttons():
				if button[1] in ["atmosphere","diagnostics"] and button[0].has_point(event.position): return handle(ui,button[1],button[2])
		if expanded and event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			expanded=false
			ui.queue_redraw()
			return true
		return false
	if event.button_index==MOUSE_BUTTON_LEFT:
		if STRIP.has_point(event.position): return handle(ui,"atmosphere",0)
		for b in ui.reversed_buttons():
			if b[1] in ["graphics","interpolate","lighting","frame_limit","display","sky","hour","diagnostics","zones","trim","scans","match_time","funds","multiplier","atmosphere"] and b[0].has_point(event.position): return handle(ui,b[1],b[2])
	return true

func draw(ui):
	if ui.big_map or not ui.popup.is_empty(): return
	var game:Dictionary=ui.frame.environment
	var c:Dictionary=game.climate
	var hour:float=game.hour
	var clock:="%02d:%02d"%[floori(hour),floori(hour*60.)%60]
	var v:int=c.weather
	var label:String="风雪" if c.cold and c.target==Climate.SQUALL and c.snow>.45 else Climate.NAMES[v]
	var active:bool=expanded or STRIP.has_point(ui.cursor)
	var col:Color=ui.GOLD if v in [0,4] else ui.CYAN
	ui.box(STRIP,ui.INK,ui.CYAN if active else Color("2c5563"))
	for j in 7:
		for i in 7:
			if ICONS[v][j][i]=="#": ui.pixel_block(Rect2(15+i*2,46+j*2,2,2),col)
	ui.label(35,57,"%s  %s  %d°C  %.1f m/s"%[clock,label,roundi(c.temp),c.wind.length()],ui.LIGHT)
	if not expanded: return
	ui.skin.housing(ui,AREA.grow(4))
	ui.box(AREA,ui.INK,ui.Style.EDGE)
	var wind_deg:=fposmod(rad_to_deg(c.wind.angle())+45.,360.)
	var cardinal:String=["东","东南","南","西南","西","西北","北","东北"][roundi(wind_deg/45.)%8]
	ui.label(19,83,"风向 %s   目视 %d%%   湿地 %d%%   积雪 %d%%"%[cardinal,roundi(c.vision*100),roundi(c.wet*100),roundi(c.pack*100)],ui.CYAN)
	var changeable:=editable(ui)
	if changeable:
		var codes:Array=[-1,0,1,2,5,4] if c.cold else [-1,0,1,2,3,4,5]
		var step:=int(250./codes.size())
		for j in codes.size():
			var id:int=codes[j]
			var text:String="自动" if id<0 else ("风雪" if c.cold and id==4 else Climate.NAMES[id])
			ui.btn(18+j*step,94,step-1,23,text,"sky",id,(id<0 and c.auto) or (not c.auto and id==c.target))
		for j in 5:
			ui.btn(18+50*j,121,49,23,["拂晓","上午","午后","黄昏","夜间"][j],"hour",j,absf(hour-CUSTOM_TIMES[j])<.34)
	else:
		ui.label(19,107,"自动气候" if c.auto else "固定气候",ui.GOLD)
		ui.label(19,132,"降水影响地表和视距，路面干燥需要时间。",ui.LIGHT)
	ui.pixel_block(Rect2(17,152,252,1),Color("2b5365"))
	ui.label(19,171,"战场分辨率" if ui.field.volume else "地形分辨率",ui.CYAN)
	var pixels:Vector2i=ui.field.scaler.internal
	ui.label(175,171,"%d x %d"%[pixels.x,pixels.y],ui.DIM)
	ui.btn(18,181,51,80,"原生","graphics",0,scale_mode==0)
	ui.btn(70,181,98,25,"FSR 1 质量","graphics",1,scale_mode==1)
	ui.btn(169,181,98,25,"FSR 1 性能","graphics",2,scale_mode==2)
	ui.btn(70,209,98,24,"SGSR 1 质量","graphics",3,scale_mode==3)
	ui.btn(169,209,98,24,"SGSR 1 性能","graphics",4,scale_mode==4)
	ui.btn(70,237,98,24,"NIS 质量","graphics",5,scale_mode==5)
	ui.btn(169,237,98,24,"NIS 性能","graphics",6,scale_mode==6)
	ui.btn(18,265,249,24,"战场插帧    "+("开" if paired else "关"),"interpolate",0,paired)
	ui.btn(18,293,249,24,"精细地表、光影与降水    "+("开" if rich else "关"),"lighting",0,rich)
	ui.label(19,337,"帧率上限",ui.CYAN)
	var selected:int=-1 if Engine.max_fps==startup_limit else Engine.max_fps
	var width:=int(196./maxi(1,limits.size()))
	for i in limits.size():
		var cap:=limits[i]
		ui.btn(71+i*width,321,width-1,24,"默认" if cap<0 else str(cap),"frame_limit",cap,selected==cap)
	var fullscreen:=screen.full(ui.get_window())
	ui.label(19,366,"显示",ui.CYAN)
	ui.btn(96,349,85,24,"窗口化","display",0,not fullscreen)
	ui.btn(182,349,85,24,"全屏","display",1,fullscreen)
	ui.btn(18,377,249,23,"界面扫描纹    "+("开" if ui.skin.scans else "关"),"scans",0,ui.skin.scans)
	ui.pixel_block(Rect2(279,76,1,338),Color("2b5365"))
	match_panel(ui,c,changeable)

func meter_status(ui) -> String:
	if not ui.live: return "等待开战"
	if ui.frame.winner>=0: return "战局结束"
	if ui.paused: return "暂停"
	if ui.presentation.requested!=ui.speed or ui.presentation.p95<=0.: return "采样中"
	return ""

func match_panel(ui,c:Dictionary,editable_now:bool):
	var f:Dictionary=ui.frame
	ui.label(292,85,"战局设置",ui.GOLD)
	ui.label(378,85,"开战后锁定" if editable_now else "已锁定",ui.DIM)
	ui.btn(511,71,27,20,"X","atmosphere")
	var minutes:int=f.time_limit/300
	ui.label(292,108,"时长   %s"%("%d 分钟"%minutes if minutes else "不限"),ui.LIGHT)
	if editable_now:
		for j in ui.Maps.MINUTES.size():
			var value:int=ui.Maps.MINUTES[j]
			ui.btn(291+j*42,115,40,23,str(value) if value else "不限","match_time",value,value==minutes)
	else:
		ui.label(292,132,"据点全毁后按歼灭结算" if not f.deathmatch else "死斗中，无收入与补员",ui.CYAN)
	for i in 2:
		var y:=145+i*29
		var step:int=ui.Battle.OPENING_STEP if i else 1
		ui.label(292,y+16,("初始资金    $%d"%f.opening) if i else ("收入倍率    %.2f×"%f.income),ui.LIGHT)
		if editable_now:
			ui.btn(465,y,34,22,"-","funds" if i else "multiplier",-step)
			ui.btn(503,y,34,22,"+","funds" if i else "multiplier",step)
	ui.pixel_block(Rect2(291,203,246,1),Color("2b5365"))
	ui.label(292,223,"沙盘与调试",ui.GOLD)
	ui.btn(291,231,122,24,"地图标尺    "+("开" if trim else "关"),"trim",0,trim)
	ui.btn(416,231,121,24,"控制区    "+("开" if ui.control else "关"),"zones",0,ui.control)
	ui.btn(291,260,246,24,"性能监控    "+("开" if ui.debug else "关"),"diagnostics",0,ui.debug)
	ui.label(292,305,"核爆 %02d 次     核尘遮蔽 %d%%"%[f.environment.craters.size(),roundi(c.get("dust",0.)*100)],ui.LIGHT)
	var meter=ui.presentation
	var status:=meter_status(ui)
	var ready:=status.is_empty()
	if ready or status=="采样中":
		var detail:="P95 %.1f ms"%meter.p95 if ready else status
		ui.label(292,329,"FPS %d   模拟 %.1f ms   %s"%[Engine.get_frames_per_second(),ui.sim_ms,detail],ui.CYAN)
	else:
		ui.label(292,329,"%s    %s"%[RenderingServer.get_current_rendering_driver_name().to_upper(),status],ui.CYAN)
	ui.label(292,352,"可见 %d    实例 %d    %s"%[f.pos.size(),ui.field.visible_count,"多线程" if ui.Battle.Compute.parallel else "串行"],ui.CYAN)
	if ready:
		var stats:Vector4=meter.average
		ui.label(292,375,"移动 %.1f   前线 %.1f   火控 %.1f ms"%[stats.x,stats.y,stats.z],ui.DIM)
	else:
		ui.label(292,375,"运行时每 2 秒统计一次模拟耗时",ui.DIM)
	ui.label(292,409,"开局参数与右栏同步",ui.DIM)

const SOIL:=["旷野","道路","林地","居民区","山地","水域","桥面"]
const BUILDINGS:=[
	"原木小屋","林场木屋","木作坊",
	"瓦顶民居","山墙排屋","庭院住宅",
	"供销社","街角商店","集市大厅",
	"砖楼公寓","板式公寓","钟楼会堂",
	"双门谷仓","青贮仓","农机棚",
	"农家院","乡间学校","小站站房",
	"货运仓库","拱顶大库","双跨厂房",
	"锯齿车间","装配车间","维修车库",
	"锅炉房","动力站","筒仓塔",
]
const SERVICES:=["油罐","储水塔","干草垛","岗亭","围墙","电线杆"]
const DAMAGE:=[
	["完好","树冠受损","断干","倒伏"],
	["完好","屋面破损","局部坍塌","废墟"],
	["通行","桥面受损","桥梁重损","断桥"],
	["完好","受损","重损","毁坏"],
	["岩体","破损","崩裂","碎石"]]
var inspect:=false

const Sites=preload("res://view/volume/city_sites.gd")
const Apartments=preload("res://view/volume/apartments.gd")
func object_name(k:int,style:int,profile:=0) -> String:
	match k:
		0:
			if style<12: return "针叶树"
			if style<17: return "杨树"
			return "桦树" if style<21 else "阔叶树"
		1:
			if profile>0: return Apartments.title(profile)
			return BUILDINGS[style] if style>=0 and style<BUILDINGS.size() else "住宅"
		2: return "公路桥"
		3: return SERVICES[style]
	return "岩石"

func inspect_site(ui):
	if not inspect or ui.cursor.x>=ui.field.SIZE.x or ui.cursor.y<43 or ui.big_map or ui.popup!="": return
	if expanded and AREA.has_point(ui.cursor): return
	var view=ui.field.landscape
	var row:int=view.pick(ui.cursor)
	var p:Vector2=view.data.positions[row] if row>=0 else ui.field.world(ui.cursor)
	var map=ui.field.map
	var idx:int=map.index(p)
	var env:Dictionary=ui.frame.environment
	var visible:bool=view.visible_here(p)
	var craters:PackedVector4Array=env.craters
	var swept:=not craters.is_empty() and Crater.swept(p,craters)
	var base:int=env.ground.soil[idx] if swept else map.ground_type[idx]
	var title:String=SOIL[base]
	var state:=""
	if row>=0:
		var k:int=view.data.kind[row]
		var style:int=view.data.style[row]
		var profile:=0
		if k==1 and view.data.get("city_blocks",false) and style in [9,10]:
			profile=Apartments.profile(view.data.dimensions[row],style,row)
		title=object_name(k,style,profile)
		if k==1 and ui.field.volume:
			var sites:PackedInt32Array=ui.field.volume.districts.sites
			if row<sites.size() and sites[row]: title=Sites.title(sites[row])
		state=DAMAGE[k][view.known[row]]
		if view.data.flags[row]&1: state+="  固定"
		elif view.known[row]==3 and k==2: state+="  不通行"
	elif visible:
		for m in view.traces.known_hulks.values():
			if m.p.distance_squared_to(p)<15.:
				title="残骸"
				state="车辆通行受阻"
				break
		if state.is_empty():
			for m in view.traces.remembered.values():
				if m.type in [0,1,5] and m.p.distance_to(p)<m.size_m*.42:
					state="弹坑"
					break
	if row<0 and swept and title==SOIL[base]:
		var displacement:=Crater.displacement(p,craters)*3.
		if displacement<-.5:
			title="核爆弹坑"
			state="深约 %d m"%roundi(-displacement)
		elif displacement>.5:
			title="弹坑边缘"
			state="高约 %d m"%roundi(displacement)
	var x:int=clampi(int(ui.cursor.x)+18,8,1012)
	var housing:bool=visible and row>=0 and view.data.kind[row]==Props.HOUSE and view.known[row]<3 and env.ground.soil[idx]!=5
	var y:int=clampi(int(ui.cursor.y)-74,64,775 if housing else 797)
	ui.box(Rect2(x,y,239,88 if housing else 66),ui.INK,ui.CYAN)
	ui.label(x+9,y+17,title,ui.CYAN)
	ui.label(x+86,y+17,state,ui.GOLD)
	if housing:
		var stage:int=view.known[row]
		var caption:="驻楼容量   1 班"
		for fire in env.burning:
			if fire.key==row: caption="建筑起火    无法驻扎"
		for squad in ui.frame.indoor.values():
			if squad.house!=row: continue
			caption="敌军驻楼" if squad.team else "%s  %d 人    反坦克弹 %d"%["临时掩护" if squad.temporary else "我方驻楼",squad.heads,squad.at]
		ui.label(x+9,y+37,caption,ui.LIGHT)
		var tank:=roundi((1.-Garrison.reduction(stage,"cannon"))*100.)
		var shell:=roundi((1.-Garrison.reduction(stage,"shell"))*100.)
		ui.label(x+9,y+76,"楼体减伤  坦克炮 %d%%  炮击 %d%%"%[tank,shell],ui.GOLD)
	elif not visible:
		ui.label(x+9,y+37,"当前无观测    仅显示已知地貌",ui.DIM)
	else:
		var rate:float=env.ground.cover[idx]
		if rate<0.: rate=1. if base in [2,3] else 0.
		var obstacle:float=env.ground.cost[idx]
		if env.ground.soil[idx]==5:
			ui.label(x+9,y+37,"水面    需要两栖能力",ui.LIGHT)
		else:
			ui.label(x+9,y+37,"掩护减伤 %d%%   碎片减速 %d%%"%[roundi(rate*22.),roundi(obstacle*100.)],ui.LIGHT)
	var smoke:bool=visible and not env.smoke.is_empty() and env.smoke[idx]>0
	ui.label(x+9,y+56,"地表  "+SOIL[base]+("     烟雾遮挡" if smoke else ""),ui.DIM)
