extends "res://view/raster.gd"
const Market=preload("res://view/market_panel.gd")
const Inspector=preload("res://view/unit_inspector.gd")
const Session = preload("res://sim/session.gd")
const Props=preload("res://sim/field_objects.gd")
const Hud=preload("res://view/hud_layout.gd")
const Field = preload("res://view/field.gd")
const Battle = preload("res://sim/battle.gd")
const AirPanel=preload("res://view/air_panel.gd")
const Era=Battle.Eras
const FireReadout=preload("res://view/fire_readout.gd")
var era:=Era.MID
var router:=preload("res://view/input_router.gd").new()
var air_panel:=AirPanel.new()
var conditions:=preload("res://view/conditions.gd").new()
const SectorOverlay=preload("res://view/sector_overlay.gd")
var sector_overlay:=SectorOverlay.new()
var chart:=preload("res://view/map_frame.gd").new()
var support:=preload("res://view/strategic_support.gd").new()
var signals:=preload("res://view/group_signals.gd").new()
var group_panel:=preload("res://view/group_panel.gd").new()
var group_roster:=preload("res://view/group_roster.gd").new()
# Air tasks and the purchase tab share one state, including replay tools.
var air_mode:bool:
	get: return page==Market.AIR
	set(value):
		if value!=(page==Market.AIR): air_panel.toggle(self,value)
const Style=preload("res://view/interface_style.gd")
const INK := Style.SCREEN
const PANEL := Style.PANEL
const CYAN := Style.BLUE_LIGHT
const BLUE := Color("5bb5fa")
const RED := Style.WARNING
const GOLD := Style.AMBER
const DIM := Style.MUTED
const LIGHT := Style.WHITE
const GREEN := Style.GREEN
const MODES := ["待命","移动","推进","穿插","轰炸"]
const LanRoom=preload("res://view/lan_room.gd")
var lan:=LanRoom.new()
var session: Session
# Keep existing display preferences and generated maps in place.
static func profile_path() -> String:
	var current:=OS.get_user_data_dir()
	var legacy:=current.get_base_dir().path_join("河谷前线")
	return legacy if DirAccess.dir_exists_absolute(legacy) else current

static var profile_dir:=profile_path()
const Maps=Battle.Maps
static var map_folder := ""
@export var initial_map:=""
# Older headless tools address the winter theatres by index.
static var WINTER:Array=Maps.presets.filter(func(m):return m.folder.begins_with("winter/")).map(func(m):return [m.id,m.title,m.brief])
var picker:=preload("res://view/map_picker.gd").new()
static var match_options:={}
static var cli_applied:=false
static var open_room:=false
static var quick_skus:Array=[]
var match_slots:Array=[]
var quick_page:=false
var nato_market:=false
var custom_tab := false
var winter_index := 0
static var size_km := 16
static var style := 3
static var map_seed := "74219"
static var no_bridge := false
static var swim := 9
var generating := false
var seed_input := false
var extent := 1600
var builder := Thread.new()
var pending_map := ""
var map_status := ""
@export var world_3d:=false
var field := Field.new()
var frame: Dictionary
var font: Font = Style.FACE
var glass:ColorRect
var skin = preload("res://view/console.gd").new()
const TOOLS := {"run":"开始对局","pilot":"AI 托管","1":"1×","2":"2×","5":"5×","help":"简报","again":"重开","control":"控制区","move":"移动","advance":"推进","flank":"穿插","idle":"停止","retreat":"撤退","undo":"撤销"}
var controls: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/controls.json"))
var control := false
var show_service:=false
const Coordination=preload("res://view/coordination.gd")
const SightProbe=preload("res://view/sight_probe.gd")
var inspect_actions:=false
var inspection_key:=SightProbe.NONE
const SERVICE_TEXT:=["在列","后撤","排队","维护","归队"]
var popup := ""
const RADAR_RECT:=Hud.RADAR
const RATE_RECT:=Hud.RATE
const OPENING_RECT:=Hud.OPENING
const CARD_LIST:=Hud.MARKET
var radar := RADAR_RECT
var card_row := 0
var big_map := false
var slider := ""
const STRIP_Y:=827
var group_boxes := {}
var badge_offsets := {}
var radar_drag := false
var live := false
var ghosts := {}
var last_seen := {}
var select_add := false
var paused := true
var speed := 1
var selected := [0]
var gate := 1
var mode := 0
var drag := -1
var drag_button := 0
var start := Vector2.ZERO
var cursor := Vector2.ZERO
var line := PackedVector2Array()
var buttons: Array = []
var pending: Array = []
var credit := 0.0
const PresentationClock=preload("res://view/presentation_clock.gd")
const BUFFER_TICKS:=PresentationClock.BUFFER
var presentation:=PresentationClock.new()
var interp := 1.0
var effects = preload("res://view/effects.gd").new()
var combat_audio:=preload("res://view/combat_audio.gd").new()
var page := 0
var income := 1.0
var offset := 0
var message := ""
var disbanded_count:=0
var expires := 0
var debug := false
var new_after := -1
var sim_ms := 0.0

static func crossing_folder() -> String:
	return Maps.folder("crossing")

func prepare_field():
	field.setup(session.terrain,map_folder,session.scenery,world_3d,lan.active and lan.guest)

func _ready():
	if LanRoom.transfer:
		lan=LanRoom.transfer
		LanRoom.transfer=null
	if not cli_applied:
		cli_applied=true
		if not initial_map.is_empty() and map_folder.is_empty(): map_folder=Maps.folder(initial_map)
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--map="): map_folder=Maps.folder(arg.trim_prefix("--map="))
	var three:="--world3d" in OS.get_cmdline_user_args() or (world_3d and "--world2d" not in OS.get_cmdline_user_args())
	var config:=Maps.load_map(map_folder,three)
	if config.has("error"):
		map_folder=""
		notify(config.error+"，回到旷野平原")
		config={}
	match_slots=quick_skus.duplicate()
	session = Session.new(config)
	session.set_loadouts(match_slots,lan.peer_slots)
	session.apply_options(match_options)
	get_window().title=ProjectSettings.get_setting("application/config/name")
	# The editor binary can append a debug suffix during startup.
	get_tree().process_frame.connect(_restore_caption,CONNECT_ONE_SHOT)
	extent = session.terrain.extent
	add_child(field)
	add_child(combat_audio)
	glass=ColorRect.new()
	glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
	glass.size=Hud.WINDOW
	glass.material=ShaderMaterial.new()
	glass.material.shader=preload("res://view/glass.gdshader")
	glass.material.set_shader_parameter("rail_start",Hud.FIELD.x/Hud.WINDOW.x)
	add_child(glass)
	field.show_behind_parent = true
	prepare_field()
	if not session.tactics_available:
		notify("战术 DNN 加载失败")
	elif not session.rotation_available:
		notify("DNN 加载失败，武直自动轮换已停用")
	if field.volume:
		print("FIELD3D active  ",field.volume.districts.props," scenery  ortho  ",extent)
	elif field.spatial_requested:
		push_warning("FIELD3D missing geometry or height data, using the 2D battlefield.")
		notify("3D 地形加载失败，使用 2D 战场")
	if lan.active: lan.enter(self)
	else: frame = session.start()
	quick_page=not match_slots.is_empty()
	if open_room:
		open_room=false
		lan.from_menu=true
		lan.open(self)
	income=frame.income
	conditions.setup(self)
	if conditions.screen.persistent:
		skin.set_scans(conditions.screen.configuration().get_value("display","projector_scan",true)==true)
	glass.material.set_shader_parameter("scan_enabled",skin.scans)
	refresh()
	if "--siting-trial" in OS.get_cmdline_user_args():
		var active:bool=session.spacing_enabled
		notify("选位试验" if active else "选位模型加载失败")

func _restore_caption():
	DisplayServer.window_set_title(get_window().title)

func _exit_tree():
	if lan.link and not lan.loading: lan.link.fail("")
	session.finish()
	if builder.is_started(): builder.wait_to_finish()

func refresh(present_now := true):
	signals.update(frame)
	group_roster.dirty=true
	if frame.deathmatch:
		new_after=-1
		if popup=="formations": popup=""
	air_panel.refresh(self)
	record_events()
	var active := []
	for g in frame.groups:
		if not g.team and not g.get("ally",false):
			active.append(g.id)
	if new_after >= 0 and not active.is_empty() and active[-1] > new_after:
		selected = [active[-1]]
		offset = maxi(0,active.size()-9)
		new_after = -1
	selected = selected.filter(func(id): return id in active)
	if popup=="disband" and (frame.deathmatch or selected!=[group_panel.confirm_id] or player().get("disbanding",false)): popup=""
	if selected.is_empty(): show_service=false
	offset = clampi(offset,0,maxi(0,active.size()-9))
	if inspection_key!=SightProbe.NONE and SightProbe.find_row(frame,inspection_key,selected)<0:
		inspection_key=SightProbe.NONE
	if present_now:
		field.present(frame,interp)
		queue_redraw()

func _process(dt):
	if generating:
		check_generation()
		return
	if lan.update(self): return
	var modal:=not popup.is_empty() and not lan.active
	var elapsed:=0. if modal else Battle.Pace.elapsed(dt,speed)
	var changed := false
	var old_time:float=frame.tick+interp
	var advanced:=false
	var client:=lan.active and lan.guest
	if client or session.busy:
		var result:=lan.snapshot if client else session.poll()
		if not result.is_empty():
			if client: lan.snapshot={}
			elif lan.active: lan.publish(result)
			advanced=result.tick!=frame.tick
			if advanced: sim_ms=result.ms
			frame=result
			refresh(false)
			changed=true
	if frame.winner>=0: paused=true
	if not paused and not modal:
		live=true
		credit=minf(credit+elapsed,.6)
		if interp<1.: changed=true
		interp=presentation.advance(interp,elapsed/Battle.DT,advanced)
		# Age old effects by displayed battle time. The new volley is
		# inserted afterwards, even when two requests are in flight.
		if not effects.events.is_empty():
			effects.advance(maxf(0.,frame.tick+interp-old_time)*Battle.DT)
			changed=true
	elif advanced:
		interp=1.
	var monitoring:bool=debug or (conditions.expanded and not big_map)
	if monitoring or presentation.requested:
		presentation.measure(speed if monitoring and not paused and not modal else 0,advanced,sim_ms,Battle.DT,frame.get("stage_ms",Vector4.ZERO))
	if advanced: effects.queue_shots(frame,(1.-interp)*Battle.DT)
	if changed and not paused and not modal:
		combat_audio.update(field,big_map,effects.events,frame)
	if modal or frame.winner>=0:
		if changed:
			field.present(frame,interp)
			queue_redraw()
		return
	var step:=not paused and credit+1.e-9>=Battle.DT
	if not client and ((step and session.has_room()) or (not session.busy and (not pending.is_empty() or not lan.remote.is_empty()))):
		if step: credit=maxf(0.,credit-Battle.DT)
		session.request(pending,step,lan.remote)
		lan.remote=[]
		pending=[]
	if changed:
		field.present(frame,interp)
		queue_redraw()
	if message != "" and Time.get_ticks_msec() > expires:
		message = ""
		queue_redraw()

func notify(text: String):
	message = text
	expires = Time.get_ticks_msec()+2200
	queue_redraw()

func group(id: int) -> Dictionary:
	for g in frame.groups:
		if g.id == id:
			return g
	return {}

func player() -> Dictionary:
	return group(selected[0]) if not selected.is_empty() else {}

func free_slots(g:Dictionary) -> int:
	if g.get("disbanding",false): return 0
	var remaining:int=Battle.Group.LIMIT-g.size
	for cmd in pending:
		if cmd[0]=="buy" and cmd[1]==g.id: remaining-=cmd[2].size()
		elif cmd[0]=="roster" and cmd[1]==g.id and cmd[3]>0 and not g.retiring.has(cmd[2]): remaining-=1
	return maxi(0,remaining)

func act(a: String, value := 0):
	if a=="lan" or (lan.active and a in ["again","newMap"]):
		lan.open(self)
		return
	if lan.active and a in ["reset","speed","pilot","ai","1","2","5","startDefault","map_start","launch_map","generate"]: return
	if frame.deathmatch and a in ["new","create","formations","kit_add","kit_new","buy","replenish","priority","release","gate","income","startDefault"]:
		notify("死斗中   新编、维修与补员均已停止")
		return
	if conditions.handle(self,a,value): return
	if air_panel.act(self,a,value): return
	if group_panel.handle(self,a,value): return
	var g := player()
	if selected.size()==1 and g.get("disbanding",false) and (a in ["buy","gate","move","advance","flank","retreat","idle","undo","columns"] or (a=="mode" and value!=4)):
		notify("裁撤中，可在指挥面板停止裁撤并保留余部")
		return
	if selected.is_empty() and (a in ["move","advance","flank","retreat","idle","undo","service","columns"] or (a=="mode" and value!=4)):
		return
	if tool_action(a,value):
		return
	match a:
		"pause": toggle_pause()
		"speed": speed = 1 if speed == 4 else speed*2
		"ai": pending.append(["pilot",not frame.pilot])
		"new":
			mode=0
			show_service=false
			group_roster.folded=false
			pending.append(["new",gate])
			new_after = 0
			for entry in frame.groups:
				if not entry.team and not entry.get("ally",false):
					new_after = maxi(new_after,entry.id)
		"gate":
			gate = value
			for id in selected:
				pending.append(["gate",id,gate])
		"select":
			if group(value).get("ally",false): return
			if Input.is_key_pressed(KEY_SHIFT):
				if value not in selected: selected.append(value)
				queue_redraw()
				return
			selected = [value]
			group_roster.folded=false
			field.center = field.project(player().center)
			field.reframe()
		"mode": mode = value
		"zone": pending.append(["zone",Vector3.ZERO])
		"income":
			income = fposmod(income + 0.5, 5.5)
			pending.append(["rate",income])
		"prev": offset = maxi(0,offset-1)
		"next":
			var active: Array = frame.groups.filter(func(a):return not a.team and not a.get("ally",false))
			offset = mini(maxi(0,active.size()-9),offset+1)
		"faction":
			if match_slots.is_empty():nato_market=not nato_market
		"tab":
			if value<0 or value>=Market.PAGES.size(): return
			quick_page=false
			air_panel.toggle(self,value==Market.AIR,value)
		"quick":
			if not match_slots.is_empty() and not frame.deathmatch:
				air_panel.toggle(self,false,0)
				card_row=0
				quick_page=true
		"cards_scroll":
			if not quick_page or air_mode:card_row=clampi(card_row+value,0,Market.scroll_limit(self))
		"buy":
			if not Battle.Loadout.permits(match_slots,[value]):return
			if g.is_empty():
				notify("请先选择或新建战斗群")
				return
			if free_slots(g)==0:
				notify("本群已满编（%d 单位），请另建战斗群"%Battle.Group.LIMIT)
			elif session.data.units[value].price>frame.money:
				notify("部署资金不足")
			else:
				pending.append(Session.Commands.buy(g.id,[value]))
	field.present(frame,interp)
	queue_redraw()

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and conditions.inspect:
		conditions.inspect=false
		queue_redraw()
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and inspect_actions:
		inspect_actions=false
		inspection_key=SightProbe.NONE
		queue_redraw()

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F10:
		notify("战斗音效关闭" if combat_audio.toggle() else "战斗音效开启")
		return
	if lan.input(self,event): return
	router.handle(self,event)

func row_screen(j:int) -> Vector2:
	var inside=frame.indoor.get(frame.squads[j])
	if inside: return roof_point(inside)
	var t:=interp+1. if interp<0. else interp
	var p:Vector2
	if field.frames.intermediate:
		t=field.frames.phase(j,field.frames.current_alpha)
		p=field.frames.position(j,field.frames.current_alpha)
	else:
		var tick:int=frame.tick-int(interp<0.)
		if frame.starts.get(j,-100)==tick:
			var key:int=frame.squads[j]*8+frame.members[j]+1
			t=Field.Rhythm.phase(t,Field.Rhythm.delay(key,tick))
		var a:Vector2=frame.prev[j]
		if interp<0.:
			var h:Vector3=frame.history[j]
			p=Vector2(h.x,h.y).lerp(a,t)
		else: p=a.lerp(frame.pos[j],t)
	if frame.special.has(j) and frame.equipment[j]/8%21==18:
		var alt:Vector3=frame.special[j]
		var height:=lerpf(alt.x,alt.y,t) if interp<0. else lerpf(alt.y,alt.z,t)
		return Field.AirDisplay.position(field,p,height,false).round()
	return field.screen(p)

func badge_point(g:Dictionary) -> Vector2:
	var j:int=g.get("anchor_row",-1)
	return row_screen(j) if j>=0 else field.screen(display_center(g))

# Soldiers in a house stay off the sprite layer. The visible roof is their
# selection surface. Read only the friendly rows of the published snapshot.
func unit_at_cursor() -> int:
	var hit:=field.person_at(cursor)
	if hit>=0 or frame.indoor.is_empty(): return hit
	var id:int=field.landscape.pick(cursor)
	if id<0: return -1
	for room in frame.indoor.values():
		if room.team!=0 or room.house!=id: continue
		var first:int=room.row
		# Prefer a living anti-armour gunner when the player measures a lane.
		# Never change the weapon, target or seat in the simulation.
		for j in range(first,mini(first+room.heads,frame.squads.size())):
			var gear:int=frame.equipment[j]
			var model:Dictionary=session.data.units[gear/8]
			if gear%8<model.weapons.size() and model.weapons[gear%8].anti_tank: return j
		return first
	return -1

func pick_on_map():
	var ids:=[]
	var click:=cursor.distance_squared_to(start)<=25.
	var rect:=Rect2(start,cursor-start).abs().grow(2.)
	var hit:=unit_at_cursor() if click else -1
	var best:=maxf(6.,minf(12.,field.scale_factor*1.6))
	for g in frame.groups:
		if g.team or g.get("ally",false) or g.first==g.end: continue
		if hit>=0:
			if hit>=g.first and hit<g.end:
				ids=[g.id]
				break
			continue
		for j in range(g.first,g.end):
			var at:=row_screen(j)
			if click:
				var d:=cursor.distance_to(at)
				if d<best:
					ids=[g.id]
					best=d
			elif rect.has_point(at):
				ids.append(g.id)
				break
	if select_add:
		for id in ids:
			if id not in selected: selected.append(id)
	else:
		selected=ids
		if ids.size()==1: group_roster.folded=false
		if ids.is_empty():
			new_after=-1
			show_service=false
			inspection_key=SightProbe.NONE
			inspect_actions=false
	group_roster.prepare(self)

func label(x: float,y: float,text: String,color := LIGHT,size := 15,width := -1):
	draw_string(font,Vector2(roundf(x),roundf(y)),text,HORIZONTAL_ALIGNMENT_LEFT,width,12 if size < 20 else 24,color)

func box(rect: Rect2,fill: Color,stroke := Style.EDGE):
	pixel_block(rect,fill)
	if rect.size.x>=60 and rect.size.y>=22 and fill.a>.95:
		skin.inset(self,rect)
	pixel_block(rect,stroke,false,1)

func btn(x:int,y:int,w:int,h:int,text:String,key:String,val:=0,active:=false):
	var r := Rect2(x,y,w,h)
	var hover := r.has_point(cursor)
	skin.bevel(self,r,active,hover)
	buttons.append([r,key,val])
	var symbol := "pause" if key=="run" and not paused else key
	if skin.symbols.has(symbol) and w>=50:
		var col := GOLD if active or hover else (RED if key=="retreat" else LIGHT)
		draw_texture_rect(skin.symbols[symbol],Rect2(x+6,y+h/2-7,16,14),false,col)
		x+=19
		w-=19
	var at := Vector2(x,y+h/2+5)
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_CENTER,w,12,GOLD if active or hover else LIGHT)

func _draw():
	if frame.is_empty():
		return
	support.update(self)
	buttons.clear()
	group_roster.prepare(self)
	chart.haze(self)
	if conditions.trim: chart.perimeter(self)
	draw_battle()
	support.designator(self)
	draw_panel()
	if air_mode: air_panel.command(self)
	else:
		draw_groups()
		signals.tip(self)
	if popup != "":
		draw_window()
	elif not big_map and Hud.BALANCE.has_point(cursor):
		draw_ledger()
	support.draw(self)
	conditions.draw(self)
	conditions.inspect_site(self)
	if debug and not conditions.expanded:
		var stats_y:=106+(21 if field.frames.enabled else 0)+(21 if field.volume else 0)
		box(Rect2(16,65,458,stats_y+32-65),INK)
		var status:=conditions.meter_status(self)
		var runtime:="%s   %s"%["MT" if Battle.Compute.parallel else "ST","NATIVE" if Battle.Compute.enabled else "SCRIPT"]
		if status.is_empty():
			var avg:=presentation.average
			label(25,stats_y+21,"AVG ms   MOVE %.1f   FRONT %.1f   FIRE %.1f   SNAP %.1f"%[avg.x,avg.y,avg.z,avg.w],CYAN,14)
			label(25,stats_y,"SIM %.2fx / %dx   P95 %.1f ms   %s"%[presentation.actual,speed,presentation.p95,runtime],CYAN,14)
		else:
			label(25,stats_y,"SIM   %s   %s"%[status,runtime],CYAN,14)
			label(25,stats_y+21,"运行时每 2 秒统计一次模拟耗时",DIM,14)
		if field.volume:
			label(25,127 if field.frames.enabled else 106,field.volume.statistics(),CYAN,14)
		if field.frames.enabled:
			label(25,106,"累计   完整帧 %d   插帧 %d   %s"%[field.frames.prepared,field.frames.filled,field.scaler.NAMES[field.scaler.mode]],CYAN,14)
		label(25,86,"%s   FPS %d   SIM %.1f ms   可见 %d   实例 %d" % [RenderingServer.get_current_rendering_driver_name().to_upper(),Engine.get_frames_per_second(),sim_ms,frame.pos.size(),field.visible_count],GOLD,14)
	if (message != "" or mode > 0) and not big_map and popup=="":
		box(Rect2(420,665,350,38),INK,CYAN)
		draw_string(font,Vector2(420,690),message if message != "" else MODES[mode],HORIZONTAL_ALIGNMENT_CENTER,350,12,CYAN)
	if frame.winner >= 0 and popup.is_empty():
		box(Rect2(428,405,330,80),INK,GOLD)
		label(473,456,["我方胜利","敌方胜利","平局"][frame.winner],GOLD,30)

	lan.draw(self)

func draw_fire():
	if field.volume: field.volume.particles.begin(effects.atlas)
	effects.draw(self,field)
	Field.AirDisplay.draw(self)
	if field.volume: field.volume.particles.finish()

# Leave a small opening over a single vehicle at inspection zoom. This
# only clips the overlay, including a segment that crosses the vehicle
# with both ends outside it. The world-space order is left intact.
func order_stroke(a:Vector2,b:Vector2,ink:Color,width:int,step:int,center:Vector2,radius:float):
	var span:=a.distance_to(b)
	if radius<=0. or span<=.01:
		if radius<=0. or a.distance_to(center)>radius: pixel_trace(a,b,ink,width,step)
		return
	var axis:=(b-a)/span
	var along:=(center-a).dot(axis)
	var d:=absf((center-a).cross(axis))
	if d>=radius:
		pixel_trace(a,b,ink,width,step)
		return
	var half:=sqrt(radius*radius-d*d)
	if along-half>0.: pixel_trace(a,a+axis*minf(along-half,span),ink,width,step)
	if along+half<span: pixel_trace(a+axis*maxf(along+half,0.),b,ink,width,step)

func draw_battle():
	if air_mode: air_panel.ground(self)
	field.landscape.reveal_friendly(self)
	sector_overlay.draw(self)
	if air_mode:
		air_panel.draw_flights(self)
		draw_fire()
		return
	var axes:={}
	for g in frame.groups:
		if not g.team and g.id in selected and g.has("spear"):
			if not axes.has(g.spear): axes[g.spear]=[]
			axes[g.spear].append(g)
			continue
		if not g.team and g.id in selected and g.line.size() and g.mode != 0:
			var path := PackedVector2Array()
			for p in g.line:
				path.append(field.screen(p))
			var pin:=badge_point(g)
			var gap:=field.scale_factor*5.1 if g.count==1 and g.role!=0 and field.scale_factor>=3. else 0.
			var center:=pin-Vector2(0,gap*.28)
			order_stroke(pin,path[0],LIGHT,1,6,center,gap)
			for i in range(1,path.size()):
				order_stroke(path[i-1],path[i],CYAN if g.mode == 2 else GOLD,3,0,center,gap)
			if gap==0. or center.distance_to(path[-1])>gap: pixel_mark(path[-1],6,GOLD)
	for formation in axes.values():
		var origin:=Vector2.ZERO
		var points:=PackedVector2Array()
		for g in formation: origin+=badge_point(g)
		origin/=formation.size()
		points.append(origin)
		var lead:Dictionary=formation[0]
		for g in formation:
			if g.tip: lead=g
		for j in range(lead.leg,lead.line.size()): points.append(field.screen(lead.line[j]))
		for g in formation:
			if formation.size()>1 and badge_point(g).distance_to(origin)>12.:
				pixel_trace(badge_point(g),origin,Color(GOLD,.52),1,6)
		signals.axis(self,points)
	if drag == 0:
		box(Rect2(start,cursor-start).abs(), Color(0.3,1,1,0.08), CYAN)
	elif drag in [2,3]:
		var path := PackedVector2Array()
		for p in line:
			path.append(field.screen(p))
		path.append(cursor)
		if drag==3: signals.axis(self,path)
		else: pixel_path(path,CYAN,3)
	var z: Vector3 = frame.zone
	if drag == 4:
		z = Vector3(line[0].x,line[0].y,clampf(line[0].distance_to(field.world(cursor)),18,200))
	if z.z > 0:
		var ring := PackedVector2Array()
		for i in 49:
			ring.append(field.screen(Vector2(z.x,z.y)+Vector2.RIGHT.rotated(TAU*i/48)*z.z))
		pixel_path(ring,RED,2)
	draw_fire()
	if show_service and field.scale_factor>=1.5: draw_service_marks()
	signals.draw(self)
	draw_badges()
	var probing:=false
	if inspect_actions and drag<0 and not mode and popup=="" and not big_map and not show_service and not air_mode:
		Coordination.draw(self)
		probing=SightProbe.draw(self,inspection_key)
	if not probing: Inspector.draw_person(self,frame)

func draw_service_marks():
	var g:=player()
	if g.is_empty(): return
	var used:Array[Rect2]=[]
	for entry in g.service_marks:
		var p:=field.screen(Vector2(entry.x,entry.y))
		if not Rect2(0,70,Field.SIZE.x-10,710).has_point(p): continue
		var state:=int(entry.z)
		var tint:Color=[CYAN,GOLD,GOLD,GREEN,CYAN][state]
		var text:String=SERVICE_TEXT[state] if state else "库存 %d"%entry.w
		if entry.w>=0: text=["库存","回程","装货","待命","前运"][state]+" %d"%entry.w
		var rect:=Rect2(p.x+12,p.y-34,68 if entry.w>=0 else 42,19)
		var clear:=false
		for row in 4:
			clear=true
			for area in used:
				if rect.intersects(area):
					clear=false
					break
			if clear: break
			rect.position.y-=21
		if not clear: continue
		used.append(rect)
		pixel_trace(p,rect.position+Vector2(0,15),Color(tint,.8))
		box(rect,INK,tint.darkened(.35))
		label(rect.position.x+7,rect.position.y+14,text,tint)

func record_events():
	var completed:int=frame.ledger.get("disbanded",0)
	if completed>disbanded_count:
		notify("已裁撤 %d 个战斗群，本局返场累计 +$%d"%[completed-disbanded_count,frame.ledger.get("returned",0)])
	disbanded_count=completed
	ghosts = last_seen.duplicate()
	for item in frame.groups:
		if item.team:
			last_seen[item.id] = [frame.tick,item.center,item.count]
			ghosts.erase(item.id)
	for id in ghosts.keys():
		if frame.tick-ghosts[id][0]>325:
			ghosts.erase(id)
			last_seen.erase(id)

func toggle_pause():
	if lan.active:
		lan.toggle_ready(self)
		return
	if frame.winner>=0: return
	if paused and not live and not frame.deathmatch and not frame.opening and is_zero_approx(frame.income):
		notify("初始资金与收入均为零，请先调整")
		return
	paused=not paused

func tool_action(a: String, v: int) -> bool:
	match a:
		"run": toggle_pause()
		"pilot": pending.append(["pilot",not frame.pilot])
		"1","2","5": speed = int(a)
		"create": act("new")
		"move","advance","flank": mode = ["","move","advance","flank"].find(a)
		"idle","retreat","undo":
			pending.append([{"idle":"halt","retreat":"back","undo":"undo"}[a],selected.duplicate()])
			mode = 0
		"fit":
			field.fit_map()
		"service": show_service=not show_service
		"control":
			control=not control
			field.land.set_shader_parameter("control",control)
		"expand": big_map = not big_map
		"startDefault":
			if live: return true
			pending.append(["opening",Battle.OPENING_DEFAULT])
			pending.append(["duration",Maps.TIME_LIMIT/300])
			income = 1
			pending.append(["rate",income])
		"help","again","leave":
			router.cancel(self)
			popup=a
		"newMap":
			conditions.expanded=false
			router.cancel(self)
			popup=a
			seed_input=false
			custom_tab=false
			picker.open(self)
		"map_tab":
			seed_input=false
			custom_tab=bool(v)
		"map_choice": picker.choose(v)
		"map_start": picker.launch(self)
		"winter": winter_index=v
		"launch_map":
			load_battle(crossing_folder() if v==-2 else ("" if v<0 else winter_folder(v)))
		"columns":
			pending.append(["columns",selected.duplicate(),v])
		"style":
			style=v
			if style==4: size_km=8
		"size": size_km=8 if style==4 else v
		"water": no_bridge = not no_bridge
		"swim": swim ^= 1 << v
		"roll": map_seed = str(randi_range(10000,999999999))
		"seed": seed_input = true; map_seed = ""
		"generate": start_generation()
		"close": popup = ""; seed_input=false
		"home":
			if not lan.active and popup=="leave":
				get_tree().call_deferred("change_scene_to_file","res://view/briefing/menu.tscn")
		"reset": load_battle(map_folder)
		_: return false
	field.present(frame,interp)
	queue_redraw()
	return true

func display_center(g: Dictionary) -> Vector2:
	return g.before.lerp(g.prior,interp+1) if interp<0 else g.prior.lerp(g.center,interp)

# One cell per permanent slot. Wrap once before using narrow ticks.
# Only rosters wider than two pixel rows use a proportional summary.
func strength_bar(at:Vector2,width:int,g:Dictionary):
	var slots:PackedByteArray=g.strength
	var n:=slots.size()
	if n==0: return
	var rows:=2 if n*4>width else 1
	var columns:=ceili(float(n)/rows)
	var height:=9 if rows==1 else 4
	var condensed:=columns>width
	columns=mini(columns,width)
	var cells:=columns*rows if condensed else n
	for i in cells:
		var col:=i%columns
		var x:=floori(float(col)*width/columns)
		var step:=floori(float(col+1)*width/columns)-x
		var rect:=Rect2(at.x+x,at.y+floori(float(i)/columns)*5,step-int(step>1),height)
		var state:=slots[i]
		if condensed:
			var rank:=floori((i+.5)*n/cells)
			state=Battle.Group.Strength.FIELD if rank<g.front else (Battle.Group.Strength.INBOUND if rank<g.front+g.incoming else Battle.Group.Strength.EMPTY)
		match state:
			Battle.Group.Strength.FIELD: pixel_block(rect,GREEN)
			Battle.Group.Strength.INBOUND:
				pixel_block(rect,GOLD)
				if rect.size.x>=3: pixel_block(rect.grow(-1),INK)
				else: pixel_block(Rect2(rect.position+Vector2.DOWN,Vector2(rect.size.x,height-2)),INK)
			_: pixel_block(rect,Color("314956"))

func badge_rect(p: Vector2,id: int,enemy: bool,taken: Array[Rect2],gap:=15.) -> Rect2:
	var size := Vector2(54,19 if enemy else 28)
	var origin := p-Vector2(27,size.y+gap)
	# Prefer the previous slot while neighbors move together.
	var saved: Vector2=badge_offsets.get(id,Vector2.ZERO)
	if saved!=Vector2.ZERO:
		var reset := true
		for other in taken:
			if Rect2(origin,size).grow(10).intersects(other):
				reset=false
				break
		if reset: saved=Vector2.ZERO
	for i in range(-1,32):
		var shift := saved if i<0 else Vector2([0,-56,56][i%3],-(31 if enemy else 53)*(i/3))
		var rect := Rect2(origin+shift,size)
		rect.position=rect.position.clamp(Vector2(3,43 if enemy else 65),Field.SIZE-size-Vector2(3,5))
		var clear := true
		for other in taken:
			if rect.grow_individual(0,0 if enemy else 20,0,0).intersects(other):
				clear=false
				break
		if clear:
			badge_offsets[id]=shift
			return rect
	return Rect2(origin,size)

func roof_point(room:Dictionary) -> Vector2:
	var size:Vector3=field.landscape.data.dimensions[room.house]
	return field.screen(room.pos)-Vector2(0.,roundf(size.z*field.scale_factor*.91))

func draw_badges():
	# One small house glyph per occupied building. Do not draw soldiers on roofs.
	for room in frame.indoor.values():
		var at:=roof_point(room)
		if not Rect2(Vector2.ZERO,Field.SIZE).has_point(at): continue
		var tint:=RED if room.team else CYAN
		if room.group in selected or field.scale_factor>=1.15:
			pixel_block(Rect2(at+Vector2(-5,-2),Vector2(11,8)),INK)
			for j in 4:
				var half:=1+j*2
				pixel_block(Rect2(at+Vector2(-half,-6+j),Vector2(half*2+1,3)),INK)
			for j in 4:
				var half:=j*2
				pixel_block(Rect2(at+Vector2(-half,-5+j),Vector2(half*2+1,1)),tint)
			pixel_block(Rect2(at+Vector2(-4,-1),Vector2(9,6)),tint)
			pixel_block(Rect2(at+Vector2(-1,1),Vector2(3,4)),INK)
	var visible_badges := {}
	var taken: Array[Rect2]=[]
	var draw_list := []
	for id in ghosts:
		var at := field.screen(ghosts[id][1])-Vector2(19,40)
		pixel_block(Rect2(at,Vector2(38,20)),Color(INK,.72))
		for edge in [0,20]:
			pixel_trace(at+Vector2(0,edge),at+Vector2(38,edge),RED,1,4)
		label(at.x+4,at.y+15,"?  %d"%ghosts[id][2],RED)
	for g in frame.groups:
		if not g.count: continue
		var p := badge_point(g)
		if not Rect2(Vector2.ZERO,Field.SIZE).has_point(p): continue
		var foot:bool=g.anchor_row>=0 and frame.members[g.anchor_row]>=0
		var gap:=maxf(12.,roundf(field.scale_factor*(2.7 if foot else 4.9)))
		var r := badge_rect(p,g.id,bool(g.team),taken,gap)
		visible_badges[g.id]=badge_offsets.get(g.id,Vector2.ZERO)
		taken.append(r.grow_individual(3,3 if g.team else 22,3,3))
		var tint := RED if g.team else (GREEN if g.get("ally",false) else CYAN)
		var anchor := p.clamp(r.position,r.end)
		var tip:=p.move_toward(anchor,gap*.78) if gap>=22. else p
		if tip!=anchor:
			pixel_trace(tip,anchor,Color(INK,.86),3)
			pixel_trace(tip,anchor,tint,1)
			pixel_mark(tip,2,tint)
		draw_list.append([g,r,tint])
	badge_offsets=visible_badges
	for entry in draw_list:
		var g: Dictionary=entry[0]
		var r: Rect2=entry[1]
		var tint: Color=entry[2]
		var at := r.position
		var picked: bool = g.id in selected
		var rim := GOLD if picked else tint
		pixel_block(r.grow(1),Color("020a12"))
		box(r,Color("24141b") if g.team else INK,rim.darkened(.28))
		skin.inset(self,r)
		for x in [at.x,r.end.x-6]:
			for y in [at.y,r.end.y-1]: pixel_block(Rect2(x,y,6,1),rim)
		draw_texture(skin.signs[g.role],at+Vector2(5,5),tint)
		pixel_block(Rect2(at.x+27,at.y+4,1,10),rim.darkened(.45))
		label(at.x+32,at.y+14,"%02d"%(g.count if g.team else g.front),tint)
		if g.get("ally",false):
			label(at.x+5,at.y+27,"AI 友军",GREEN,12)
		elif not g.team:
			signals.badge(self,g,at+Vector2(18,-20),false)
			strength_bar(at+Vector2(5,16),44,g)
			if mode==0: buttons.append([r,"select",g.id])

func draw_panel():
	skin.rail(self)
	if not air_mode and not selected.is_empty():
		skin.housing(self,Rect2(431,774,439,34))
	for item in controls:
		var key: String = item[0]
		if not TOOLS.has(key) or (frame.deathmatch and key=="create") or ((air_mode or selected.is_empty()) and key in ["move","advance","flank","idle","retreat","undo"]): continue
		if lan.active and key in ["pilot","1","2","5","again"]: continue
		var title: String = TOOLS[key]
		if key=="run" and (live or not paused):
			title="继续对局" if paused else "暂停对局"
		if lan.active and key=="run":
			title="作战中" if lan.started else ("已准备" if lan.ready_local else "准备")
		var active: bool = key==str(speed) or (key=="control" and control) or (key=="pilot" and frame.pilot) or key==["","move","advance","flank",""][mode] or (key=="run" and paused)
		var width:int=104 if lan.active and key=="help" else item[3]
		btn(item[1],item[2],width,item[4],title,key,0,active)
	if lan.active:
		box(Rect2(155,9,175,30),INK)
		var peer:="对手已准备" if lan.ready_peer else "等待对手"
		if not lan.synced: peer="同步中"
		elif lan.started: peer="1×"
		if lan.allies: peer+="  AI D%d"%frame.defcon.ally_level
		label(163,29,("客机" if lan.guest else "房主")+"   /   "+peer,GREEN,12)
	btn(1242,9,50,30,"设置","atmosphere",0,conditions.expanded)
	support.draw_level(self)
	box(Rect2(1032,9,96,30),INK)
	if not frame.deathmatch:
		var dust:float=frame.environment.climate.get("dust",0.)
		draw_string(font,Vector2(1032,29),"目视 %3d%%"%roundi(100.*frame.environment.climate.vision),HORIZONTAL_ALIGNMENT_CENTER,96,12,GOLD if dust>0. else CYAN)
	else:
		var seconds:=int((frame.tick-frame.deathmatch_at)/5)
		draw_string(font,Vector2(1032,29),"死斗  %02d:%02d"%[seconds/60,seconds%60],HORIZONTAL_ALIGNMENT_CENTER,96,12,GOLD)
	box(Rect2(9,9,55,30),INK)
	label(16,29,"%02d:%02d"%[frame.tick/300,(frame.tick/5)%60],GOLD)
	box(Rect2(446,9,408,30),INK)
	if frame.deathmatch:
		label(501,29,"死斗",RED)
		label(548,29,"据点全毁    双方停止补员    歼灭敌军",GOLD)
	else:
		draw_string(font,Vector2(446,29),str(frame.scores[0]),HORIZONTAL_ALIGNMENT_CENTER,44,12,CYAN)
		draw_string(font,Vector2(630,29),str(frame.target),HORIZONTAL_ALIGNMENT_CENTER,40,12,GOLD)
		draw_string(font,Vector2(810,29),str(frame.scores[1]),HORIZONTAL_ALIGNMENT_CENTER,44,12,RED)
		for s in 2:
			for j in 12:
				pixel_block(Rect2(495+j*11+s*180,21,9,6),(RED if s else CYAN) if frame.scores[s]*12>frame.target*j else Color("234250"))
	# At constant elevation screen X runs along the ground diagonal (1,-1).
	var meters:=2000
	for step in [2000,1000,500,250,100,50,25,10,5]:
		meters=step
		if meters*sqrt(2.)*field.scale_factor/Battle.Pace.METRES<=165.: break
	var ruler:=meters*sqrt(2.)*field.scale_factor/Battle.Pace.METRES
	var left_tick:=Vector2(1140-ruler,62)
	for at in [left_tick,Vector2(1140,62)]:
		pixel_trace(at-Vector2(0,3),at+Vector2(0,3),LIGHT,2)
	pixel_trace(left_tick,Vector2(1140,62),LIGHT,2)
	label(1020,54,"距离 "+(("%d km"%(meters/1000)) if meters>=1000 else ("%d m"%meters)),LIGHT)
	var north:=Vector2(18,-11)*field.view_sign
	var compass:=Vector2(1173,76)
	pixel_trace(compass-north,compass+north,GOLD,3)
	var tip:=compass+north*1.55
	label(tip.x-4,tip.y+5,"N",LIGHT)
	box(Hud.BALANCE,INK)
	var left:=Hud.X+5
	var right:=Hud.X+Hud.WIDTH-5
	label(left,162,"$%d"%frame.money,GOLD,12,61)
	var rate_text:="收入停止" if frame.deathmatch else "+$%d/min"%((180+1080*frame.heat)*income)
	label(right-font.get_string_size(rate_text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x,162,rate_text,RED if frame.deathmatch else GREEN)
	box(Rect2(Hud.X,171,Hud.WIDTH,88),INK)
	if not live and not frame.deathmatch:
		label(left,185,"收入倍率 %.2f×"%income,LIGHT)
		btn(right-32,171,35,18,"默认","startDefault")
		box(Rect2(left,192,Hud.TRACK,6),PANEL)
		skin.bevel(self,Rect2(Hud.X+roundi(income*Hud.TRACK/5.),189,10,12),true)
		label(left,215,"初始资金  $%d"%frame.opening,GOLD)
		box(Rect2(left,222,Hud.TRACK,6),PANEL)
		var floor_x:=roundi((frame.opening-frame.money)*Hud.TRACK/Battle.OPENING_LIMIT)
		if floor_x>0: pixel_block(Rect2(left,223,floor_x,4),DIM)
		skin.bevel(self,Rect2(Hud.X+roundi(float(Hud.TRACK)*frame.opening/Battle.OPENING_LIMIT),219,10,12),true)
	else:
		label(left,190,"仅补充弹药和燃料" if frame.deathmatch else "收入倍率 %.2f×"%income,DIM)
		label(left,216,"战场烈度",LIGHT)
		label(left+60,216,("平静" if frame.heat<.2 else "交战")+" %d%%"%(100*frame.heat),GOLD)
		for i in 20:
			pixel_block(Rect2(left+i*6,221,5,6),(RED if i>=14 else GOLD) if i<20*frame.heat else Color("204152"))
	var duration:int=frame.time_limit/300
	if not live and not frame.deathmatch:
		label(left,243,"时长    "+("%d 分钟"%duration if duration else "不限"),CYAN)
		for i in Maps.MINUTES.size():
			var tx:=left+roundi(i*Hud.TRACK/float(Maps.MINUTES.size()-1))
			if i: pixel_block(Rect2(tx-21,251,19,1),Color("285368"))
			pixel_block(Rect2(tx-2,249,5,5),CYAN if duration==Maps.MINUTES[i] else DIM)
			if duration==Maps.MINUTES[i]: skin.bevel(self,Rect2(tx-5,246,10,11),true)
	else:
		label(left,247,Hud.round_clock(frame),CYAN)
	Market.draw_market(self,frame)
	draw_radar()

func draw_ledger():
	var l:Dictionary=frame.ledger
	var x:=Hud.X-322
	var y:=int(Hud.BALANCE.position.y)
	var h:=238 if l.policy else 155
	if l.get("returned",0)>0: h+=21
	var d:Dictionary=l.discipline
	if live: h+=42
	box(Rect2(x,y,307,h),INK,CYAN)
	label(x+12,y+21,"我方支出     余额 $%d"%frame.money,GOLD)
	pixel_block(Rect2(x+12,y+30,283,1),Color("285368"))
	var total:=maxf(1.,l.land+l.air+l.rebuild+l.service)
	var costs:=[l.land,l.air,l.rebuild,l.service]
	var colors:=[CYAN,LIGHT,GOLD,GREEN]
	for i in 4:
		var top:=y+49+i*22
		label(x+12,top,["陆军采购","空军与补机","整班重建","维修补员"][i],colors[i])
		pixel_block(Rect2(x+96,top-9,115,7),PANEL)
		pixel_block(Rect2(x+96,top-9,roundi(115.*costs[i]/total),7),colors[i])
		label(x+220,top,"$%.1f"%costs[i],LIGHT)
	pixel_block(Rect2(x+12,y+126,283,1),Color("285368"))
	if l.get("returned",0)>0: label(x+12,y+(248 if l.policy else 165),"裁撤返款   +$%d"%l.returned,GREEN)
	if live:
		label(x+12,y+h-27,"误伤 %d HP    误杀 %d 人    损失 %d 班组"%[roundi(d.damage),d.people,d.destroyed],RED if d.damage>0. else DIM)
		label(x+12,y+h-8,"枪线受阻 %d    碰撞 %d    碾压 %d"%[d.withheld,d.crashes,d.run_over],DIM)
	if not l.policy:
		label(x+12,y+144,"局域网对战   双方自行编制" if lan.active else "手动采购与补员" if not frame.pilot else "正在等待经济决策",DIM)
		return
	label(x+12,y+146,"AI 预算    "+("攒钱扩编" if l.waiting else "按需调配"),GOLD)
	label(x+12,y+166,"空军支出上限 %d%%    保留 $%d"%[roundi(l.share*100),l.floor],CYAN)
	label(x+12,y+186,"维护预留上限 $%d    储备目标 +$%d"%[l.reserve,l.save],CYAN)
	label(x+12,y+206,"装备偏好    "+("重视数量" if l.quality<.36 else ("倾向新式" if l.quality>.64 else "混合编制")),LIGHT)
	label(x+12,y+226,"每 4 秒更新    手动下令接回指挥",DIM)

func armour_line(m:Dictionary,panels:int) -> String:
	if m.k==0: return "步兵班   独立武器与装填"
	var a:PackedFloat32Array=m.armour
	var line_text:="装甲  正 %d   侧 %d   后 %d   顶 %d"%[a[0],a[1],a[2],a[3]]
	if m.reactive: line_text+="   反应 %d"%panels
	return line_text

func portrait(area:Rect2,m:Dictionary):
	skin.portrait(self,area,m.era,m.id,m.get("nato",false))

func draw_radar():
	radar = Rect2(Hud.MID-325,90,650,650) if big_map else RADAR_RECT
	skin.bevel(self,radar.grow(6 if big_map else 4))
	box(radar.grow(2),INK,Color.BLACK)
	var background:=radar if field.view_sign>0. else Rect2(radar.end,-radar.size)
	draw_texture_rect(field.overhead,background,false,Color(.39,.61,.67,1))
	chart.inset(self)
	if not air_mode:
		for i in range(1,8):
			var p := radar.position+radar.size*i/8
			pixel_trace(Vector2(p.x,radar.position.y),Vector2(p.x,radar.end.y),Color(CYAN,.19))
			pixel_trace(Vector2(radar.position.x,p.y),Vector2(radar.end.x,p.y),Color(GREEN,.14))
	for y in range(0,int(radar.size.y) if skin.scans else 0,3):
		pixel_trace(radar.position+Vector2(0,y),radar.position+Vector2(radar.size.x,y),Color(0,.03,.06,.25))
	for i in frame.points.size():
		if not frame.point_masks[i]: continue
		var p: Vector2 = radar.position+field.chart_point(frame.points[i])*radar.size/extent
		var ink:Color=[BLUE,RED,GOLD][frame.owner[i]]
		if big_map:
			SectorOverlay.chart(self,session.sectors.outlines[i],p,radar.size.x*field.view_sign/extent,ink,1.5)
		label(p.x-2,p.y+5,frame.point_ids[i],INK)
		label(p.x-3,p.y+4,frame.point_ids[i],ink)
	for g in frame.groups:
		if g.count: pixel_mark(radar.position+field.chart_point(display_center(g))*radar.size/extent,3,RED if g.team else (GREEN if g.get("ally",false) else CYAN))
	for s in 2:
		for a in session.data.entries[s]:
			var source:=Vector2(a[0],a[1])
			var gate_pos:=field.chart_point(source)
			if big_map:
				SectorOverlay.chart(self,session.sectors.gates[source],radar.position if field.view_sign>0 else radar.end,radar.size.x*field.view_sign/extent,RED if s else CYAN)
			var entry:Vector2=radar.position+gate_pos*radar.size/extent
			entry=entry.clamp(radar.position+Vector2(5,7),radar.end-Vector2(5,7))
			label(entry.x-3,entry.y+5,">" if gate_pos.x<extent*.5 else "<",RED if s else CYAN)
	air_panel.radar(self)
	support.radar(self)
	if frame.zone.z>0:
		chart.circle(self,radar.position+field.chart_point(Vector2(frame.zone.x,frame.zone.y))*radar.size/extent,frame.zone.z*radar.size.x/extent,GOLD)
	chart.foreground(self)

func draw_service(g:Dictionary):
	group_panel.service(self,g)

func draw_groups():
	group_boxes.clear()
	var groups: Array = frame.groups.filter(func(g):return not g.team and not g.get("ally",false))
	var title := "" if selected.is_empty() or frame.deathmatch else "空群"
	var g := player()
	if not g.is_empty() and g.size:
		title = "%02d  %s   %s   已归队 %d/%d   在途 %d   空缺 %d"%[g.number,g.label,"撤退" if g.retreat else MODES[g.mode],g.front,g.size,g.incoming,g.losses]
	if mode==3 and not g.is_empty() and not g.get("disbanding",false):
		for i in 3: btn(493+i*80,706,75,27,["单列","窄阵","宽阵"][i],"columns",i+1,g.columns==i+1)
	if not g.is_empty() and g.size:
		title+="   人员 %d/%d   后勤 %d"%[g.people,g.seats,g.rotating]
		if g.progress.y: title+="   到位 %d/%d"%[g.progress.x,g.progress.y]
		if g.objective>=0:
			title+="  "+("守" if frame.owner[g.objective]==0 else "夺")+frame.point_ids[g.objective]
		if g.trapped: title+="  断补 %d/%d"%[g.trapped,g.front]
		if g.deferred>=0: title+="   待执行"+MODES[g.deferred]
		elif g.staged: title+="   集结 %d"%g.staged
		else: title+="   "+Battle.Reinforcements.TEMPOS[g.tempo]+" · "+Battle.Reinforcements.DENSITIES[g.density]
	if g.get("disbanding",false):
		title="%02d  %s   裁撤中   余部 %d   已返还 $%d   预计再返还 $%d"%[g.number,g.label,g.size,g.refund,g.estimate]
	var width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x + 22
	if not title.is_empty():
		box(Rect2(Hud.MID-width*.5,748,width,24),INK)
		label(Hud.MID+11-width*.5,765,title,CYAN)
	group_panel.rect=Rect2()
	if not g.is_empty():
		btn(roundi(Hud.MID+5+width*.5),748,71,24,"指挥","service",0,show_service)
		if show_service: draw_service(g)
	var n := mini(9,groups.size())
	var left := maxi(group_roster.GROUP_LEFT if group_roster.area.has_area() else 38,Hud.MID - n*46-19)
	if groups.size()>9:
		btn(left-35,STRIP_Y,29,69,"<","prev")
		btn(left+n*92+46,STRIP_Y,29,69,">","next")
	if not frame.deathmatch:
		var add_x:=left+n*92
		btn(add_x,STRIP_Y,40,69,"","create")
		var tint:=GOLD if Rect2(add_x,STRIP_Y,40,69).has_point(cursor) else LIGHT
		pixel_block(Rect2(add_x+12,STRIP_Y+33,16,3),tint)
		pixel_block(Rect2(add_x+19,STRIP_Y+26,3,17),tint)
	for i in n:
		var item: Dictionary = groups[i+offset]
		var x := left+i*92
		var col := GOLD if item.id in selected else LIGHT
		btn(x,STRIP_Y,86,69,"","select",item.id,item.id in selected)
		group_boxes[item.id]=Rect2(x,STRIP_Y,86,69)
		pixel_block(group_boxes[item.id],GOLD if item.id in selected else Style.EDGE,false)
		pixel_block(Rect2(x+5,STRIP_Y+23,76,32),INK)
		pixel_block(Rect2(x+5,STRIP_Y+4,76,17),Color("41311e") if item.id in selected else PANEL)
		draw_texture(skin.signs[item.role],Vector2(x+10,STRIP_Y+8),col)
		label(x+56,STRIP_Y+17,"%02d"%(item.number),col)
		label(x+6,STRIP_Y+35,item.label,col,12,77)
		label(x+6,STRIP_Y+51,("裁撤" if item.get("disbanding",false) else ("空群" if item.size==0 else MODES[item.mode]))+"   %d/%d"%[item.front,item.size],col)
		if item.size:
			signals.badge(self,item,Vector2(x+16,STRIP_Y-20),true)
			strength_bar(Vector2(x+6,STRIP_Y+56),74,item)
	group_roster.draw(self)

func draw_window():
	buttons.clear()
	pixel_block(Rect2(Vector2.ZERO,Hud.WINDOW),Color(INK,.73))
	if popup=="disband":
		group_panel.confirm(self)
		return
	if popup=="leave":
		skin.housing(self,Rect2(495,347,450,206))
		box(Rect2(501,353,438,194),INK,Style.EDGE)
		label(537,405,"返回简报室",LIGHT,24)
		label(537,445,"离开将结束当前对局。",GOLD)
		btn(537,473,174,40,"继续对局","close")
		btn(729,473,174,40,"返回简报室","home")
		return
	var folder:=popup=="formations" or (popup=="newMap" and not custom_tab)
	if folder:
		skin.folio(self,popup=="formations")
	else:
		skin.housing(self,Rect2(279,136,882,628))
		box(Rect2(285,142,870,616),INK,Style.EDGE)
	var titles := {"formations":"整编战斗群","help":"作战简报","again":"重新开始","newMap":"选择战场"}
	label(313,183,titles[popup],Style.INK if folder else LIGHT,24)
	if folder:skin.stamp(self,Rect2(1090,156,45,34),"X","close")
	else:btn(1090,156,45,34,"X","close")
	if popup=="formations":
		group_panel.catalogue(self)
	elif popup=="newMap":
		if not generating:
			for i in 3:
				var title:String=["预设战场","自定义地图","局域网"][i]
				var action:="lan" if i==2 else "map_tab"
				var r:=Rect2(551+170*i,156,164,34)
				if folder:skin.stamp(self,r,title,action,i%2,i==0)
				else:btn(int(r.position.x),156,164,34,title,action,i%2,i==1)
		if custom_tab: draw_generation()
		else: picker.draw(self)
	elif popup=="help":
		var notes:=[
			["01   指挥与行军",[
				"可点选或框选战斗群，点空地取消选择。",
				"移动目标为房屋时，可指定一个步兵班驻楼。",
				"推进可点目标或画线。装甲会掩护，步兵会借地形接近。",
				"多群穿插共用进攻方向，装甲在前。",
				"圈定炮击区后，炮兵向区域内开火。",
				"撤退期间下达的新命令在撤退完成后执行。",
				"协同视图可查看各部状态和友军距离。"]],
			["02   部署与补给",[
				"联机时由房主在开房前设置时长、资金和收入。" if lan.active else "开战前可调整时长、双方起始资金和收入倍率。",
				"每群上限 %d，步兵每班占 1 位。点加号新建群。"%Battle.Group.LIMIT,
				"编制表可按型号增减，已上场的单位战损后减编。",
				"按 L 调整倾向、阵型和补员。单选可裁撤，回入口折价退款。",
				"随班车按威胁和射程安排下车，可在指挥中关闭接送。",
				"卡车可顺路载兵。缺少储备时，班车回入口接补充兵。",
				"归队后保持绿格，金色虚格在途，暗色空格缺编。"]],
			["03   接敌与占领",[
				"房屋能掩护步兵，驻楼可减少伤害。",
				"选中后，青箭头为行进方向，橙虚线为当前目标。",
				"无法穿甲时寻找掩护，载具可推倒树木。",
				"友军会避让枪线，流弹、爆炸和撞车仍可能误伤。",
				"装甲分正、侧、后和顶面，动能弹随距离损失穿深。",
				"群牌落点入圈后占领需 10 秒，争夺暂停，每 5 秒计分。",
				"先到 %d 分获胜，限时结束时领先方获胜。"%frame.target]],
			["04   空军与视图",[
				"四机编队可自动补机或手动补机。",
				"近援响应全场交火。轰炸机点选区域，注意友军。",
				"雷达显示据点、入口和已发现的敌军。",
				"悬停资金可查看预算和友伤损失。",
				"首次交火后，战备等级随战况提升。",
				"支援武器单击地面预览，双击释放，右键取消。",
				"D5 炮击、D3 增援加急、D2 暴雪、D1 核打击。"]]]
		for i in notes.size():
			var x:=313+416*(i%2)
			var y:=228+261*(i/2)
			label(x,y,notes[i][0],GOLD)
			pixel_block(Rect2(x,y+9,390,1),Color("245260"))
			for n in notes[i][1].size(): label(x,y+33+n*28,notes[i][1][n],LIGHT)
	else:
		label(320,264,"重新开始会清空当前对局。",GOLD)
		btn(320,326,162,40,"确认重新开始","reset")
		btn(496,326,162,40,"返回主菜单","leave")

func reversed_buttons() -> Array:
	var copy := buttons.duplicate()
	copy.reverse()
	return copy

static func winter_folder(index: int) -> String:
	return Maps.folder(WINTER[index][0])

func load_battle(folder:String):
	var checked:=Maps.load_map(folder,field.volume!=null)
	if checked.has("error"):
		picker.last_error=checked.error
		notify(checked.error)
		return
	match_options={"opening":frame.opening,"rate":frame.income,"duration":frame.time_limit/300}
	if folder==map_folder:
		match_options.weather=frame.start_weather
		match_options.hour=frame.start_hour
	map_folder=folder
	get_tree().call_deferred("reload_current_scene")

func draw_generation():
	if generating:
		label(332,300,"正在生成地图和地形遮挡，请稍候……",CYAN)
		return
	for i in 5:
		var n := (i+1)*8
		var km:=Battle.Pace.map_km(n*100.*Battle.Terrain.FIELD_SCALE)
		if style==4 and i>0: continue
		btn(320+130*i,221,120,32,"%d × %d km"%[km,km],"size",n,n==size_km)
	for i in 5:
		btn(320+151*i,270,140,33,["双湖谷","双湖密林","双湖田野","旷野平原","原始雾川"][i],"style",i,i==style)
	btn(320,323,225,31,"种子    "+map_seed+("_" if seed_input else ""),"seed")
	btn(555,323,90,31,"换一个","roll")
	if style<3: btn(660,323,130,31,"无桥地图","water",0,no_bridge)
	label(320,396,"兵种        平地      道路      森林      城镇      山地      桥梁       泅渡",CYAN)
	for i in 6:
		var y := 414+i*35
		label(320,y+21,session.data.units[i].role)
		for j in 6:
			label(392+j*60,y+21,"%d%%"%roundi(100*session.data.mobility[i][6 if j==5 else j]))
		if style!=3: btn(772,y,100,30,"允许" if swim&(1<<i) else "禁行","swim",i,bool(swim&(1<<i)))
		else: label(780,y+21,"禁行",DIM)
	label(320,656,"原始雾川固定为 2 km。自定义地图由本机 Node 与 Edge 离线生成。",DIM)
	label(320,690,map_status,GOLD)
	btn(899,690,217,37,"生成并预览","generate")

func start_generation():
	if not map_seed.is_valid_int() or map_seed.length()>9:
		map_status = "请输入 1 至 9 位数字"
		return
	var node := OS.get_environment("SMOG_NODE")
	if node.is_empty(): node=OS.get_environment("USERPROFILE")+"/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node.exe"
	if not FileAccess.file_exists(node):
		node=OS.get_environment("ProgramFiles").path_join("nodejs/node.exe")
	var script := ProjectSettings.globalize_path("res://../work/migration/art.cjs").simplify_path()
	if not FileAccess.file_exists(node) or not FileAccess.file_exists(script):
		map_status = "找不到本机地图生成工具"
		return
	pending_map=next_map_path()
	var args := PackedStringArray([script,"--custom",pending_map,str(size_km),map_seed,str(style),str(int(no_bridge and style<3)),str(swim if style!=3 else 0)])
	# Both views share these slots. A map generated in the 2D renderer
	# must be playable after the next launch in the default 3D renderer.
	args.append("--with-3d")
	generating=builder.start(generate_map.bind(node,args))==OK
	if not generating: map_status="地图生成失败，已保留原对局"

func next_map_path() -> String:
	var a:=profile_dir.path_join(Maps.SLOTS[0])
	var b:=profile_dir.path_join(Maps.SLOTS[1])
	if map_folder==a: return b
	if map_folder==b: return a
	return a if FileAccess.get_modified_time(a+"/map.json")<=FileAccess.get_modified_time(b+"/map.json") else b

func generate_map(node: String,args: PackedStringArray) -> int:
	return OS.execute(node,args)

func check_generation():
	if builder.is_alive(): return
	generating = false
	map_status="地图生成失败，已保留原对局"
	if builder.wait_to_finish()==0:
		var config:=Maps.load_map(pending_map,field.volume!=null)
		if not config.has("error"):
			map_status=""
			custom_tab=false
			picker.open(self,pending_map)
		else: map_status=config.error
	queue_redraw()




