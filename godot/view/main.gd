extends "res://view/raster.gd"
const Session = preload("res://sim/session.gd")
const Props=preload("res://sim/field_objects.gd")
const Field = preload("res://view/field.gd")
const Battle = preload("res://sim/battle.gd")
const AirPanel=preload("res://view/air_panel.gd")
const Era=Battle.Eras
const FireReadout=preload("res://view/fire_readout.gd")
const Armor=Battle.Weapons.Armour
var era:=Era.MID
var air_panel:=AirPanel.new()
var conditions:=preload("res://view/conditions.gd").new()
var group_roster:=preload("res://view/group_roster.gd").new()
var air_mode:=false
const ERA_CHIPS=preload("res://assets/era_chips.png")
const ERA_CARDS=preload("res://assets/era_cards.png")
const CHIPS = preload("res://assets/chips.png")
const CARDS = preload("res://assets/portraits.png")
const INK := Color("071823")
const PANEL := Color("0b2432")
const CYAN := Color("85e7ff")
const BLUE := Color("5bb5fa")
const RED := Color("f17661")
const GOLD := Color("ffca71")
const DIM := Color("82acb7")
const LIGHT := Color("b6e9ed")
const GREEN := Color("79e7b2")
const MODES := ["待命","移动","推进","穿插","轰炸"]
var session: Session
# Keep existing display preferences and generated maps in place.
static func profile_path() -> String:
	var current:=OS.get_user_data_dir()
	var legacy:=current.get_base_dir().path_join("河谷前线")
	return legacy if DirAccess.dir_exists_absolute(legacy) else current

static var profile_dir:=profile_path()
static var map_folder := ""
const WINTER := [
	["basin","霜脊盆地","中部高地隔开两翼，南侧可绕湖。"],
	["west","西城街垒","沿斜街突进，穿过街区争夺路口。"],
	["lake","东湖林线","北岸有密林，南岸通往后方城镇。"]
]
var custom_tab := false
var winter_index := 0
var winter_cards := []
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
var font: Font = preload("res://assets/field.fnt")
var skin = preload("res://view/console.gd").new()
const PAGES := [[], [0,6,7,1,8,9], [2,10,11,3,12,13], [4,14,15,5,16,17],[18,19,20]]
const TOOLS := {"newMap":"选择战场","run":"开始对局","pilot":"AI 托管","1":"1×","2":"2×","5":"5×","help":"?","again":"重开","control":"控制区","move":"移动","advance":"推进 A","flank":"穿插 D","idle":"停止","retreat":"撤退","undo":"Z"}
var controls: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/controls.json"))
var control := false
var show_service:=false
const Coordination=preload("res://view/coordination.gd")
const SightProbe=preload("res://view/sight_probe.gd")
var inspect_actions:=false
var inspection_key:=SightProbe.NONE
const SERVICE_TEXT:=["在列","后撤","排队","维护","归队"]
var deck := [0,1,2,3,4,5]
var menu := -1
var popup := ""
const RADAR_RECT := Rect2(1270,9,160,160)
const RATE_RECT := Rect2(1270,219,160,16)
const OPENING_RECT := Rect2(1270,249,160,17)
const CARD_LIST := Rect2(1270,299,160,520)
var radar := RADAR_RECT
var card_row := 0
var big_map := false
var slider := ""
var card_drag := -1
var card_start := Vector2.ZERO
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
var start := Vector2.ZERO
var cursor := Vector2.ZERO
var line := PackedVector2Array()
var buttons: Array = []
var pending: Array = []
var credit := 0.0
# Keep part of the previous segment available during worker / frame jitter.
const BUFFER_TICKS := .45
var interp := 1.0
var effects = preload("res://view/effects.gd").new()
var page := 0
var income := 1.0
var offset := 0
var message := ""
var expires := 0
var debug := false
var new_after := -1
var sim_ms := 0.0

static func crossing_folder() -> String:
	return ProjectSettings.globalize_path("res://assets/crossing")

func prepare_field():
	field.setup(session.terrain,map_folder,session.scenery,world_3d)

func _ready():
	var config := {}
	if map_folder != "":
		config = JSON.parse_string(FileAccess.get_file_as_string(map_folder+"/map.json"))
		config.battlefield=true
	session = Session.new(config)
	get_window().title=ProjectSettings.get_setting("application/config/name")
	# The editor binary can append a debug suffix during startup.
	get_tree().process_frame.connect(_restore_caption,CONNECT_ONE_SHOT)
	extent = session.terrain.extent
	add_child(field)
	var glass := ColorRect.new()
	glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
	glass.size=Vector2(1440,900)
	glass.material=ShaderMaterial.new()
	glass.material.shader=preload("res://view/glass.gdshader")
	add_child(glass)
	field.show_behind_parent = true
	prepare_field()
	if not session._battle.tactics:
		notify("战术 DNN 加载失败")
	elif not session._battle.rotation.available:
		notify("DNN 加载失败，自动轮换已停用")
	if field.volume:
		print("FIELD3D active  ",field.volume.districts.props," scenery  ortho  ",extent)
	elif field.spatial_requested:
		push_warning("FIELD3D missing geometry or height data, using the 2D battlefield.")
		notify("3D 地形加载失败，使用 2D 战场")
	frame = session.start()
	conditions.setup(self)
	refresh()
	if "--siting-trial" in OS.get_cmdline_user_args():
		var active:bool=session._battle.tactics!=null and session._battle.tactics.siting.guard_spacing
		notify("选位试验" if active else "选位模型加载失败")

func _restore_caption():
	DisplayServer.window_set_title(get_window().title)

func _exit_tree():
	session.finish()
	if builder.is_started(): builder.wait_to_finish()

func refresh(present_now := true):
	group_roster.dirty=true
	air_panel.refresh(self)
	record_events()
	var active := []
	for g in frame.groups:
		if not g.team:
			active.append(g.id)
	if new_after >= 0 and not active.is_empty() and active[-1] > new_after:
		selected = [active[-1]]
		offset = maxi(0,active.size()-9)
		new_after = -1
	selected = selected.filter(func(id): return id in active)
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
	var elapsed:=Battle.Pace.elapsed(dt,speed)
	var changed := false
	# Age existing effects before inserting fresh volleys so the first muzzle
	# flash is shown at time zero even on a slow or accelerated frame.
	if not paused and not effects.events.is_empty():
		effects.advance(elapsed)
		changed=true
	if session.busy:
		var result := session.poll()
		if not result.is_empty():
			if result.tick != frame.tick:
				# Keep fractional time when a worker result arrives between frames.
				interp = clampf(credit/Battle.DT-BUFFER_TICKS,-BUFFER_TICKS,1)
				sim_ms = result.ms
				effects.queue_shots(result,(1.-interp)*Battle.DT-(0. if paused else elapsed))
			frame = result
			refresh(false)
			changed = true
	if frame.winner >= 0:
		paused = true
		if changed:
			field.present(frame,1)
			queue_redraw()
		return
	if not paused:
		live = true
		credit = minf(credit + elapsed, 0.6)
		if interp < 1:
			changed = true
		interp = minf(1, interp + elapsed / Battle.DT)
	var step := not paused and credit + 1.e-9 >= Battle.DT
	if not session.busy and (step or not pending.is_empty()):
		if step:
			credit = maxf(0.,credit - Battle.DT)
		session.request(pending, step)
		pending = []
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

func act(a: String, value := 0):
	if conditions.handle(self,a,value): return
	if air_panel.act(self,a,value): return
	var g := player()
	if selected.is_empty() and (a in ["move","advance","flank","retreat","idle","undo","service","columns"] or (a=="mode" and value!=4)):
		return
	if tool_action(a,value):
		return
	match a:
		"pause": paused = not paused
		"speed": speed = 1 if speed == 4 else speed*2
		"ai": pending.append(["pilot",not frame.pilot])
		"new":
			pending.append(["new",gate])
			new_after = 0
			for entry in frame.groups:
				if not entry.team:
					new_after = maxi(new_after,entry.id)
		"gate":
			gate = value
			for id in selected:
				pending.append(["gate",id,gate])
		"select":
			if Input.is_key_pressed(KEY_SHIFT):
				if value not in selected: selected.append(value)
				queue_redraw()
				return
			selected = [value]
			field.center = field.project(player().center)
			field.reframe()
		"mode": mode = value
		"zone": pending.append(["zone",Vector3.ZERO])
		"income":
			income = fposmod(income + 0.5, 5.5)
			pending.append(["rate",income])
		"prev": offset = maxi(0,offset-1)
		"next":
			var active: Array = frame.groups.filter(func(a):return not a.team)
			offset = mini(maxi(0,active.size()-9),offset+1)
		"tab": page = value; menu = -1; card_row = 0
		"cards_scroll": card_row = clampi(card_row+value,0,3); menu = -1
		"buy":
			if g.is_empty():
				notify("请先选择或新建战斗群")
				return
			if session.data.units[value].price>frame.money:
				notify("部署资金不足")
			else:
				pending.append(["buy",g.id,[value]])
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
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode==KEY_F11 or (event.alt_pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER])):
		conditions.inspect=false
		conditions.handle(self,"display",int(not conditions.screen.full(get_window())))
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode==KEY_ALT and not event.echo:
		conditions.inspect=event.pressed
		queue_redraw()
		return
	if event is InputEventKey and event.keycode==KEY_C and not event.echo:
		inspect_actions=event.pressed and popup=="" and not air_mode and not big_map
		inspection_key=SightProbe.pick(self) if inspect_actions else SightProbe.NONE
		queue_redraw()
		return
	if intercept(event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: act("pause")
			KEY_P: act("ai")
			KEY_A: act("mode",2)
			KEY_D: act("mode",3)
			KEY_Q:
				if event.shift_pressed: act("zone")
				else: act("mode",4)
			KEY_F3: debug = not debug
			KEY_ESCAPE: drag = -1; mode = 0; line.clear()
		queue_redraw()
	if event is InputEventMouseMotion:
		cursor = event.position
		if drag == 5:
			field.center -= event.relative / field.scale_factor
			field.reframe()
			field.present(frame,interp)
		elif drag in [2,3] and field.world(cursor).distance_to(line[-1]) > 14:
			line.append(field.world(cursor))
		queue_redraw()
	if not event is InputEventMouseButton:
		return
	cursor = event.position
	if event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			for b in reversed_buttons():
				if b[0].has_point(cursor):
					if b[1] == "card":
						card_drag = b[2]
						card_start = cursor
					else:
						act(b[1],b[2])
					return
		if cursor.x >= Field.SIZE.x:
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			field.zoom_at(cursor,1.22 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.22)
			refresh()
			return
		select_add = event.shift_pressed
		start = cursor
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			drag = 5
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if selected.is_empty(): return
			drag = 1
		elif event.button_index==MOUSE_BUTTON_LEFT:
			drag = mode
		else: return
		line = PackedVector2Array([field.world(cursor)])
	elif drag != -1:
		if drag == 0:
			pick_on_map()
		elif drag == 4:
			var r := clampf(line[0].distance_to(field.world(cursor)),18,200)
			pending.append(["zone",Vector3(line[0].x,line[0].y,r)])
		elif drag in [1,2,3]:
			var goal:=field.world(cursor)
			if drag == 1:
				line.clear()
				# A roof projects behind its footprint. Pick the actual 3D
				# structure and let the group assign its own infantry.
				var view=field.landscape
				var house:int=view.pick(cursor)
				if house>=0 and view.data.kind[house]==Props.HOUSE and view.known[house]<3:
					goal=view.data.positions[house]
			line.append(goal)
			if drag == 1 or line[0].distance_to(line[-1]) > 4:
				pending.append(["order",selected.duplicate(),drag,line.duplicate()])
		if drag != 5:
			mode = 0
		drag = -1
		queue_redraw()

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
		if g.team or g.first==g.end: continue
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
		if ids.is_empty():
			new_after=-1
			show_service=false
			inspection_key=SightProbe.NONE
			inspect_actions=false
	group_roster.prepare(self)

func label(x: float,y: float,text: String,color := LIGHT,size := 15,width := -1):
	draw_string(font,Vector2(roundf(x),roundf(y)),text,HORIZONTAL_ALIGNMENT_LEFT,width,12 if size < 20 else 24,color)

func box(rect: Rect2,fill: Color,stroke := Color("285368")):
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
	draw_string(font,at+Vector2(1,1),text,HORIZONTAL_ALIGNMENT_CENTER,w,12,Color.BLACK)
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_CENTER,w,12,GOLD if active or hover else LIGHT)

func _draw():
	if frame.is_empty():
		return
	buttons.clear()
	group_roster.prepare(self)
	draw_battle()
	draw_panel()
	if air_mode: air_panel.command(self)
	else: draw_groups()
	if popup != "":
		draw_window()
	elif not big_map and Rect2(1270,177,160,24).has_point(cursor):
		draw_ledger()
	conditions.draw(self)
	conditions.inspect_site(self)
	if debug and not conditions.expanded:
		box(Rect2(16,65,458,(52 if field.frames.enabled else 31)+(21 if field.volume else 0)),INK)
		if field.volume:
			label(25,127 if field.frames.enabled else 106,field.volume.statistics(),CYAN,14)
		if field.frames.enabled:
			label(25,106,"累计   完整帧 %d   插帧 %d   %s"%[field.frames.prepared,field.frames.filled,field.scaler.NAMES[field.scaler.mode]],CYAN,14)
		label(25,86,"%s   FPS %d   SIM %.1f ms   可见 %d   实例 %d" % [RenderingServer.get_current_rendering_driver_name().to_upper(),Engine.get_frames_per_second(),sim_ms,frame.pos.size(),field.visible_count],GOLD,14)
	if (message != "" or mode > 0) and not big_map and popup=="":
		box(Rect2(420,665,350,38),INK,CYAN)
		label(435,690,message if message != "" else "左键拖绘 · "+MODES[mode]+"     ESC 取消",CYAN)
	if frame.winner >= 0:
		box(Rect2(428,405,330,80),INK,GOLD)
		label(473,456,"我方胜利" if frame.winner == 0 else "敌方胜利",GOLD,30)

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
	draw_points()
	if air_mode:
		air_panel.draw_sectors(self)
		draw_fire()
		return
	for g in frame.groups:
		if g.id in selected and g.line.size() and g.mode != 0:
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
	if drag == 0:
		box(Rect2(start,cursor-start).abs(), Color(0.3,1,1,0.08), CYAN)
	elif drag in [2,3]:
		var path := PackedVector2Array()
		for p in line:
			path.append(field.screen(p))
		path.append(cursor)
		pixel_path(path,CYAN if drag == 2 else GOLD,3)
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
	draw_badges()
	var probing:=false
	if inspect_actions and drag<0 and not mode and popup=="" and not big_map and not show_service and not air_mode:
		Coordination.draw(self)
		probing=SightProbe.draw(self,inspection_key)
	if not probing: draw_person()

func draw_service_marks():
	var g:=player()
	if g.is_empty(): return
	var used:Array[Rect2]=[]
	for entry in g.service_marks:
		var p:=field.screen(Vector2(entry.x,entry.y))
		if not Rect2(0,70,1250,710).has_point(p): continue
		var state:=int(entry.z)
		var tint:Color=[CYAN,GOLD,GOLD,GREEN,CYAN][state]
		var text:String=SERVICE_TEXT[state] if state else "库存 %d"%entry.w
		var rect:=Rect2(p.x+12,p.y-34,42 if state else 68,19)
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
	ghosts = last_seen.duplicate()
	for item in frame.groups:
		if item.team:
			last_seen[item.id] = [frame.tick,item.center,item.count]
			ghosts.erase(item.id)
	for id in ghosts.keys():
		if frame.tick-ghosts[id][0]>325:
			ghosts.erase(id)
			last_seen.erase(id)

func intercept(event) -> bool:
	if generating: return true
	if event is InputEventKey and event.pressed and not event.echo:
		if popup == "newMap" and seed_input:
			if event.keycode == KEY_BACKSPACE: map_seed = map_seed.left(-1)
			elif event.keycode in [KEY_ENTER,KEY_ESCAPE]: seed_input=false
			elif event.unicode>=48 and event.unicode<=57 and map_seed.length()<9: map_seed += char(event.unicode)
			queue_redraw()
			return true
		if popup != "":
			if event.keycode == KEY_ESCAPE:
				popup = ""
				queue_redraw()
			return true
		if conditions.keypress(self,event.keycode): return true
		if air_panel.keypress(self,event.keycode): return true
		var hot := {KEY_L:"service",KEY_N:"newMap",KEY_V:"control",KEY_M:"move",KEY_R:"retreat",KEY_S:"idle",KEY_Z:"undo",KEY_H:"help",KEY_F:"fit",KEY_TAB:"expand"}
		if event.keycode == KEY_ESCAPE and (big_map or menu>=0):
			big_map = false
			menu = -1
			queue_redraw()
			return true
		if hot.has(event.keycode):
			act(hot[event.keycode])
			return true
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return false
	cursor = event.position
	if popup != "":
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for b in buttons:
				if b[0].has_point(cursor):
					act(b[1],b[2])
					break
		queue_redraw()
		return true
	if conditions.mouse(self,event): return true
	if air_panel.mouse(self,event): return true
	if event is InputEventMouseButton and group_roster.handle(self,event): return true
	if event is InputEventMouseButton and event.pressed and CARD_LIST.has_point(cursor) and page==0 and menu<0 and card_drag<0 and not big_map:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			act("cards_scroll",1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			return true
	if card_drag >= 0:
		if event is InputEventMouseButton and not event.pressed:
			for id in group_boxes:
				if group_boxes[id].has_point(cursor):
					selected = [id]
			if card_start.distance_to(cursor)<8 or (cursor.y>=800 and not group_roster.area.has_point(cursor)):
				act("buy",card_drag)
			card_drag = -1
		queue_redraw()
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if menu >= 0:
			for b in buttons:
				if b[1]=="choice" and b[0].has_point(cursor):
					act("choice",b[2])
					return true
			menu = -1
			queue_redraw()
			return true
		if radar.has_point(cursor):
			radar_drag = true
		elif not live and OPENING_RECT.has_point(cursor):
			slider = "opening"
		elif not live and RATE_RECT.has_point(cursor):
			slider = "rate"
		elif big_map:
			big_map = false
			queue_redraw()
			return true
	if radar_drag or slider != "":
		if radar_drag:
			field.center = field.project(((cursor-radar.position)/radar.size*extent).clampf(0,extent))
			field.reframe()
			field.present(frame,interp)
		elif not live and slider == "opening":
			var amount:=roundi(clampf((cursor.x-OPENING_RECT.position.x-5)/150.,0.,1.)*Battle.OPENING_LIMIT)
			pending.append(["opening",amount])
		elif not live and slider == "rate":
			income = clampf(roundf((cursor.x-RATE_RECT.position.x-5)*20/150.0)*0.25,0,5)
			pending.append(["rate",income])
		if event is InputEventMouseButton and not event.pressed:
			radar_drag = false
			slider = ""
		queue_redraw()
		return true
	return false

func tool_action(a: String, v: int) -> bool:
	match a:
		"run": paused = not paused
		"pilot": pending.append(["pilot",not frame.pilot])
		"1","2","5": speed = int(a)
		"create": act("new")
		"move","advance","flank": mode = ["","move","advance","flank"].find(a)
		"idle","retreat","undo":
			pending.append([{"idle":"halt","retreat":"back","undo":"undo"}[a],selected.duplicate()])
			mode = 0
		"fit":
			field.center = field.project(Vector2.ONE*extent*.5)
			field.scale_factor = 601.0/extent
			field.reframe()
		"service": show_service=not show_service
		"feed","replenish":
			for id in selected:
				pending.append([a,id])
		"control":
			control=not control
			field.land.set_shader_parameter("control",control)
		"expand": big_map = not big_map
		"startDefault":
			if live: return true
			pending.append(["opening",Battle.OPENING_DEFAULT])
			income = 1
			pending.append(["rate",income])
		"drop": menu = v
		"choice":
			deck[menu] = v
			menu = -1
		"help","again": popup=a
		"newMap":
			popup=a
			seed_input=false
			custom_tab=false
			load_winter_cards()
		"map_tab":
			seed_input=false
			custom_tab=bool(v)
		"winter": winter_index=v
		"launch_map":
			load_battle(crossing_folder() if v==-2 else ("" if v<0 else winter_folder(v)))
		"columns":
			pending.append(["columns",selected.duplicate(),v])
		"style": style = v
		"size": size_km = v
		"water": no_bridge = not no_bridge
		"swim": swim ^= 1 << v
		"roll": map_seed = str(randi_range(10000,999999999))
		"seed": seed_input = true; map_seed = ""
		"generate": start_generation()
		"close": popup = ""; seed_input=false
		"reset": get_tree().call_deferred("reload_current_scene")
		_: return false
	field.present(frame,interp)
	queue_redraw()
	return true

func draw_points():
	for i in frame.points.size():
		var at := field.screen(frame.points[i])
		var color: Color = [BLUE,RED,GOLD][frame.owner[i]]
		if air_mode:
			pixel_mark(at,6,color)
			label(at.x+9,at.y+4,"ABCDEFGHI"[i],color)
			continue
		pixel_zone(at,Vector2(1.414,.707)*field.scale_factor*Battle.CAPTURE_RADIUS,color)
		var p := at-Vector2(0,30)
		if i<5:
			pixel_mark(p,19,color)
		else:
			box(Rect2(p-Vector2(15,18),Vector2(30,36)),INK,color)
		label(p.x-6,p.y+9,"ABCDEFGHI"[i],color,24)
		var amount:int=frame.occupation[i]
		if amount or frame.presence[i]==3:
			var edge:=GOLD if frame.presence[i]==3 else INK
			box(Rect2(p.x-21,p.y+21,42,7),INK,edge)
			if amount:
				var length:=roundi(38.*absf(amount)/Battle.CAPTURE_SECONDS)
				pixel_block(Rect2(p.x-19,p.y+23,length,3),BLUE if amount>0 else RED)
	if air_mode: return
	for s in 2:
		for j in 3:
			var a: Array = session.data.entries[s][j]
			var p := field.screen(Vector2(a[0],a[1]))
			var col := RED if s else CYAN
			if not s and not player().is_empty() and player().entry.y==a[1]: col=GOLD
			box(Rect2(p-Vector2(12,12),Vector2(24,24)),INK,col)
			label(p.x-6,p.y+5,"北中南"[j],col)
			if not s: buttons.append([Rect2(p-Vector2(13,13),Vector2(26,26)),"gate",j])

func display_center(g: Dictionary) -> Vector2:
	return g.before.lerp(g.prior,interp+1) if interp<0 else g.prior.lerp(g.center,interp)

func meter(p: Vector2,segments: int,ratio: float,tint: Color):
	var value := clampi(ceili(ratio*segments),0,segments)
	pixel_block(Rect2(p,Vector2(segments*5-1,3)),Color("1c3b47"))
	if value>0:
		pixel_block(Rect2(p,Vector2(value*5-1,3)),tint)
		pixel_block(Rect2(p,Vector2(value*5-1,1)),tint.lightened(.24))
	for i in range(1,segments):
		pixel_block(Rect2(p.x+i*5-1,p.y,1,3),INK)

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
		var shift := saved if i<0 else Vector2([0,-56,56][i%3],-31*(i/3))
		var rect := Rect2(origin+shift,size)
		rect.position=rect.position.clamp(Vector2(3,43),Field.SIZE-size-Vector2(3,5))
		var clear := true
		for other in taken:
			if rect.intersects(other):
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
		taken.append(r.grow(3))
		var tint := RED if g.team else CYAN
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
		draw_texture_rect(skin.grain,r.grow(-1),true)
		for x in [at.x,r.end.x-6]:
			for y in [at.y,r.end.y-1]: pixel_block(Rect2(x,y,6,1),rim)
		draw_texture(skin.signs[g.role],at+Vector2(5,5),tint)
		pixel_block(Rect2(at.x+27,at.y+4,1,10),rim.darkened(.45))
		label(at.x+32,at.y+14,"%02d"%g.count,tint)
		if not g.team:
			meter(at+Vector2(5,17),9,float(g.front)/maxi(1,g.size),GOLD)
			meter(at+Vector2(5,22),9,g.org,GREEN)
			if mode==0: buttons.append([r,"select",g.id])

func draw_panel():
	draw_texture_rect(skin.back,Rect2(Field.SIZE.x,0,180,900),false)
	for item in controls:
		var key: String = item[0]
		if not TOOLS.has(key) or ((air_mode or selected.is_empty()) and key in ["move","advance","flank","idle","retreat","undo"]): continue
		var title: String = TOOLS[key]
		if key=="run" and (live or not paused):
			title="继续对局" if paused else "暂停对局"
		var active: bool = key==str(speed) or (key=="control" and control) or (key=="pilot" and frame.pilot) or key==["","move","advance","flank",""][mode] or (key=="run" and paused)
		btn(item[1],item[2],item[3],item[4],title,key,0,active)
	btn(786,9,54,30,"陆军","air",0,not air_mode)
	btn(842,9,68,30,"空军 Y","air",1,air_mode)
	for i in 3:
		btn(920+i*42,9,40,30,Era.LABELS[i],"era",i,era==i)
	box(Rect2(9,9,55,30),INK)
	label(16,29,"%02d:%02d"%[frame.tick/300,(frame.tick/5)%60],GOLD)
	box(Rect2(446,9,326,30),INK)
	label(458,29,str(frame.scores[0]),CYAN)
	label(598,29,str(Battle.VICTORY_POINTS),GOLD)
	label(733,29,str(frame.scores[1]),RED)
	for s in 2:
		for j in 12:
			pixel_block(Rect2(498+j*8+s*137,21,6,6),(RED if s else CYAN) if frame.scores[s]*12>Battle.VICTORY_POINTS*j else Color("234250"))
	var ruler := 200*field.scale_factor
	while ruler>165: ruler*=.5
	pixel_trace(Vector2(1140-ruler,62),Vector2(1140,62),LIGHT,2)
	var meters := roundi(ruler/field.scale_factor*10)
	label(1050,54,("%d km"%(meters/1000)) if meters>=1000 else ("%d m"%meters),LIGHT)
	pixel_trace(Vector2(1155,87),Vector2(1191,65),GOLD,3)
	label(1192,66,"N",LIGHT)
	box(Rect2(1270,177,160,24),Color("071823"))
	label(1275,194,"$%d"%frame.money,GOLD)
	label(1353,194,"+$%d/min"%((180+1080*frame.heat)*income),GREEN)
	box(Rect2(1270,203,160,63),INK)
	if not live:
		label(1275,217,"收入倍率 %.2f×"%income,LIGHT)
		btn(1389,203,40,18,"默认","startDefault")
		box(Rect2(1275,224,150,6),PANEL)
		skin.bevel(self,Rect2(1270+income*30,221,10,12),true)
		label(1275,247,"初始资金  $%d"%frame.opening,GOLD)
		box(Rect2(1275,254,150,6),PANEL)
		var floor_x:=roundi((frame.opening-frame.money)*150./Battle.OPENING_LIMIT)
		if floor_x>0: pixel_block(Rect2(1275,255,floor_x,4),DIM)
		skin.bevel(self,Rect2(1270+roundi(150.*frame.opening/Battle.OPENING_LIMIT),251,10,12),true)
	else:
		label(1275,222,"收入倍率 %.2f×"%income,DIM)
		label(1275,248,"战场烈度",LIGHT)
		label(1363,248,("平静" if frame.heat<.2 else "交战")+" %d%%"%(100*frame.heat),GOLD)
		for i in 25:
			pixel_block(Rect2(1275+i*6,253,5,6),(RED if i>=18 else GOLD) if i<25*frame.heat else Color("204152"))
	if air_mode: air_panel.market(self)
	else: draw_market()
	draw_radar()

func draw_ledger():
	var l:Dictionary=frame.ledger
	var x:=943
	var y:=177
	var h:=238 if l.policy else 155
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
	if live:
		label(x+12,y+h-27,"误伤 %d HP    误杀 %d 人    损失 %d 班组"%[roundi(d.damage),d.people,d.destroyed],RED if d.damage>0. else DIM)
		label(x+12,y+h-8,"枪线受阻 %d    碰撞 %d    碾压 %d"%[d.withheld,d.crashes,d.run_over],DIM)
	if not l.policy:
		label(x+12,y+144,"P 可托管出兵、补损和采购年代" if not frame.pilot else "正在等待经济决策",DIM)
		return
	label(x+12,y+146,"AI 预算    "+("攒钱扩编" if l.waiting else "按需调配"),GOLD)
	label(x+12,y+166,"空军支出上限 %d%%    保留 $%d"%[roundi(l.share*100),l.floor],CYAN)
	label(x+12,y+186,"维护预留上限 $%d    储备目标 +$%d"%[l.reserve,l.save],CYAN)
	label(x+12,y+206,"装备偏好    "+("重视数量" if l.quality<.36 else ("倾向新式" if l.quality>.64 else "混合编制")),LIGHT)
	label(x+12,y+226,"每 4 秒更新    手动下令接回指挥",DIM)

func draw_market():
	for i in 5:
		var tx := 1270+i*32
		btn(tx,269,32,27,"AA" if i==4 else "","tab",i,page==i)
		if i<4: skin.icon(self,Vector2(tx+7,274),i,page==i)
		if Rect2(tx,269,32,27).has_point(cursor) and popup=="" and menu<0:
			box(Rect2(1121,269,133,27),INK,GOLD)
			label(1130,287,["常用  /  全部","步兵  /  机械化","装甲  /  侦察","炮兵  /  补给","武直  /  防空"][i],GOLD)
	var hover := -1
	var focus_group := player()
	var ids: Array = PAGES[page]
	if page==0:
		ids = deck.duplicate()
		for k in range(1,PAGES.size()):
			for id in PAGES[k]:
				if not id in deck: ids.append(id)
	var first := card_row*2
	for i in mini(16,ids.size()-first):
		var id: int = Era.sku(ids[first+i],era)
		var t: Dictionary = session.data.units[id]
		var x := 1270+81*(i%2)
		var y := 299+65*(i/2)
		var r := Rect2(x,y,79,64)
		var over := r.has_point(cursor)
		skin.bevel(self,r,false,over)
		var art := Rect2(x+2,y+10,75,39)
		portrait(art,t,true)
		var have: int = 0 if focus_group.is_empty() else focus_group.deployed[id]
		var waiting: int = 0 if focus_group.is_empty() else focus_group.pending[id]
		if frame.money<t.price or focus_group.get("cut",false):
			pixel_block(art,Color(0.04,0.05,0.05,.49))
		label(x+5,y+12,t.name,LIGHT,12,56 if page==0 and first+i<6 else 73)
		pixel_block(Rect2(x+2,y+48,75,1),Color("285368"))
		label(x+4,y+60,["武直","高炮","地空"][t.id-18] if t.id>=18 else ["步兵","机步","坦克","侦察","炮兵","补给"][t.k],CYAN)
		label(x+50,y+60,"$%d"%t.price,GOLD if frame.money>=t.price else RED)
		for j in mini(12,have+waiting):
			pixel_block(Rect2(x+4+6*j,y+45,5,2),GREEN if j<have else GOLD)
		if have or waiting:
			var txt := "%d"%have
			if waiting: txt += "+%d"%waiting
			var w := txt.length()*6+5
			pixel_block(Rect2(x+76-w,y+16,w,13),INK)
			label(x+78-w,y+27,txt,GOLD if waiting else GREEN)
		buttons.append([r,"card",id])
		if page==0 and first+i<6:
			btn(x+60,y+1,17,14,"v","drop",first+i)
		if over:
			pixel_block(r,GOLD,false,2)
			hover=id
	if page==0:
		btn(1270,820,28,21,"-","cards_scroll",-1)
		btn(1402,820,28,21,"+","cards_scroll",1)
		box(Rect2(1299,820,102,21),INK)
		label(1310,835,"%02d - %02d / %02d"%[first+1,mini(ids.size(),first+16),ids.size()],LIGHT)
	box(Rect2(1270,845,160,50),INK)
	if not focus_group.is_empty():
		label(1275,861,"%02d  %s"%[focus_group.id+1,focus_group.label],GOLD,12,99)
		label(1375,861,"%d/%d"%[focus_group.count,focus_group.size],LIGHT)
		label(1275,878,"人 %d/%d  轮换 %d"%[focus_group.people,focus_group.seats,focus_group.count-focus_group.front],CYAN)
		pixel_block(Rect2(1275,884,150,5),PANEL)
		pixel_block(Rect2(1275,884,150*focus_group.org if focus_group.count else 0,5),GREEN)
	if menu>=0:
		var x := 1270+81*(menu%2)
		var y := 299+65*(menu/2-card_row)+17
		for t in session.data.units:
			if t.k==menu and t.era==era:
				btn(x,y,79,25,t.name,"choice",int(t.id))
				y+=25
	elif hover>=0 and popup=="" and card_drag<0:
		var t: Dictionary = session.data.units[hover]
		var h:int=282+t.weapons.size()*35
		var y := mini(890-h,int(cursor.y))
		box(Rect2(905,y,342,h),INK,CYAN)
		portrait(Rect2(1092,y+7,144,82),t,false)
		label(918,y+23,Era.LABELS[t.era]+"  "+t.name+"   "+t.role,GOLD)
		label(918,y+44,"生命 %d"%t.hp,LIGHT)
		label(918,y+63,"视野 %dm"%(t.sight*10),DIM)
		label(918,y+82,("巡航 %d km/h" if t.id==18 else "平地 %d km/h")%roundi(Battle.Pace.kmh(t.speed)),DIM)
		pixel_block(Rect2(918,y+95,316,1),Color("285368"))
		label(918,y+112,t.note,LIGHT)
		label(918,y+132,"人员 %d × $%d    装备 $%d    合计 $%d"%[t.seats,t.wage,t.equipment,t.price],GREEN)
		label(918,y+151,armour_line(t,t.reactive),LIGHT)
		compare_models(t,y+h-102)
		label(918,y+h-11,"绿条在场   黄条部署中    点击增编或拖入群牌",GOLD)
		for i in t.weapons.size():
			var w: Dictionary = t.weapons[i]
			var prop:String="穿深 "+String.num(w.pen,1)
			if w.chemical: prop=("串联 " if w.tandem else "破甲 ")+String.num(w.pen,1)
			if w.get("air_only",false): prop="射高 %dm"%t.aa.ceiling
			FireReadout.card(self,918,y+186+i*35,w)
			label(918,y+171+i*35,"%s    %dm   %.2fs    %s"%[w.name+(" ×%d"%t.at_capacity if w.anti_tank else ""),w.range*10,w.cycle,prop],CYAN)
	if card_drag >= 0:
		portrait(Rect2(cursor.round()-Vector2(72,41),Vector2(144,82)),session.data.units[card_drag],false)

func compare_models(t:Dictionary,y:int):
	var anti_air:bool=t.id in [19,20]
	var headers:=["年代","型号","正 / 侧","最高穿深","价格"]
	if anti_air: headers=["年代","型号","雷达 km","弹数","价格"]
	elif t.k==0: headers=["年代","型号","视野 m","最高穿深","价格"]
	elif t.k==5: headers=["年代","型号","运载","km/h","价格"]
	var col:=[918,960,1047,1130,1190]
	pixel_block(Rect2(918,y-1,316,1),Color("285368"))
	for j in col.size(): label(col[j],y+14,headers[j],DIM)
	for i in 3:
		var m:Dictionary=session.data.units[Era.sku(t.id,i)]
		var values:=[Era.LABELS[i],m.name,"%d / %d"%[m.armour[0],m.armour[1]],"","$%d"%m.price]
		var pen:=0.
		for w in m.weapons: pen=maxf(pen,w.pen)
		values[3]=String.num(pen,1)
		if anti_air:
			values[2]="%.1f"%(m.aa.sensor*.01)
			values[3]=str(m.at_capacity) if m.at_capacity else "%d 轮"%int(100./m.min_cost)
		elif m.k==0: values[2]=str(int(m.sight*10))
		elif m.k==5:
			values[2]=str(int(m.cargo))
			values[3]=str(roundi(Battle.Pace.kmh(m.speed)))
		var at:=y+32+i*18
		if i==era: pixel_block(Rect2(915,at-13,320,17),Color("213b43"))
		for j in col.size(): label(col[j],at,values[j],GOLD if i==era else LIGHT)

func armour_line(m:Dictionary,panels:int) -> String:
	if m.k==0: return "步兵班   独立武器与装填"
	var a:PackedFloat32Array=m.armour
	var line_text:="装甲  正 %d   侧 %d   后 %d   顶 %d"%[a[0],a[1],a[2],a[3]]
	if m.reactive: line_text+="   反应 %d"%panels
	return line_text

func portrait(area:Rect2,m:Dictionary,small:bool):
	if m.id>=18:
		skin.portrait(self,area,6*m.era+m.id-18,AirPanel.Chips if small else AirPanel.Cards)
	elif m.era!=Era.MID and m.k!=0:
		skin.portrait(self,area,m.id+(18 if m.era==Era.LATE else 0),ERA_CHIPS if small else ERA_CARDS)
	else:
		skin.portrait(self,area,m.id,CHIPS if small else CARDS)

func draw_radar():
	radar = Rect2(275,90,650,650) if big_map else RADAR_RECT
	skin.bevel(self,radar.grow(6))
	box(radar.grow(2),INK,Color.BLACK)
	draw_texture_rect(field.overhead,radar,false,Color(.14,.31,.45,1))
	for i in range(1,8):
		var p := radar.position+radar.size*i/8
		pixel_trace(Vector2(p.x,radar.position.y),Vector2(p.x,radar.end.y),Color(CYAN,.19))
		pixel_trace(Vector2(radar.position.x,p.y),Vector2(radar.end.x,p.y),Color(GREEN,.14))
	for y in range(0,int(radar.size.y),3):
		pixel_trace(radar.position+Vector2(0,y),radar.position+Vector2(radar.size.x,y),Color(0,.03,.06,.25))
	for i in frame.points.size():
		var p: Vector2 = radar.position+frame.points[i]*radar.size/extent
		box(Rect2(p-Vector2(7,9),Vector2(14,17)),INK,INK)
		label(p.x-3,p.y+4,"ABCDEFGHI"[i],[BLUE,RED,GOLD][frame.owner[i]])
	for g in frame.groups:
		if g.count: pixel_mark(radar.position+display_center(g)*radar.size/extent,3,RED if g.team else CYAN)
	for s in 2:
		for a in session.data.entries[s]:
			label(radar.position.x+s*(radar.size.x-9),radar.position.y+a[1]*radar.size.y/extent,">" if s==0 else "<",RED if s else CYAN)
	air_panel.radar(self)
	var corners := PackedVector2Array()
	for p in [Vector2.ZERO,Vector2(Field.SIZE.x,0),Field.SIZE,Vector2(0,900),Vector2.ZERO]:
		corners.append(radar.position+field.world(p)*radar.size/extent)
	pixel_path(corners,LIGHT,1)
	if frame.zone.z>0:
		pixel_zone(radar.position+Vector2(frame.zone.x,frame.zone.y)*radar.size/extent,Vector2.ONE*frame.zone.z*radar.size.x/extent,GOLD,false)

func draw_ammo(j:int,m:Dictionary,x:int,y:int):
	var ammo:Vector3i=frame.ammunition[frame.squads[j]]
	label(x+9,y,"弹药 %d%%"%ammo.x,RED if ammo.x<10 else GOLD)
	if ammo.z: label(x+209,y,"断补",RED)
	if m.at_capacity>0:
		var tag:="RPG" if m.id==0 else ("SAM" if m.id==20 else "ATGM")
		label(x+113,y,"%s  %d/%d"%[tag,ammo.y,m.at_capacity],RED if ammo.y==0 else CYAN)

func draw_person():
	if field.scale_factor<2.6 or drag!=-1 or mode or popup!="" or cursor.x>1240 or cursor.y>740: return
	if group_roster.area.has_point(cursor): return
	if conditions.inspect: return
	var j:=unit_at_cursor()
	if j<0 or j>=frame.pos.size(): return
	var m:Dictionary=session.data.units[frame.equipment[j]/8]
	var slot:int=frame.equipment[j]%8
	var member:int=frame.members[j]
	var x:=int(cursor.x)+84 if cursor.x<872 else int(cursor.x)-330
	var y:=clampi(int(cursor.y)-96,50,546 if inspect_actions else 580)
	if member>=0:
		y=mini(y,(614 if inspect_actions else 647)-18*m.seats)
		if inspect_actions:
			var panel:=Coordination.roster_origin(self,j,Vector2(x,y),92+18*m.seats)
			x=roundi(panel.x)
			y=roundi(panel.y)
		if group_roster.area.has_area() and x<group_roster.area.end.x:
			y=mini(y,int(group_roster.area.position.y)-100-18*m.seats)
		draw_squad_roster(j,m,x,y)
		return
	# Keep the hover card clear of a traversing gun on either side.
	var clearance:=maxi(84,ceili(7.4*field.scale_factor))
	x=int(cursor.x)+clearance if cursor.x+clearance+274<1256 else int(cursor.x)-clearance-274
	var height:=175 if not m.weapons.is_empty() else 157
	y=mini(y,(703 if inspect_actions else 737)-height)
	if group_roster.area.has_area() and x<group_roster.area.end.x:
		y=mini(y,int(group_roster.area.position.y)-height-8)
	box(Rect2(x,y,274,height),INK,CYAN)
	if m.weapons.size(): FireReadout.live(self,j,m,x+8,y+159)
	var tag:="乘员 %d/%d"%[frame.headcounts[j],m.seats]
	if m.weapons.is_empty() and frame.ammunition[frame.squads[j]].z: tag+=" 断补"
	if frame.passengers.has(frame.squads[j]):
		var loadout:Vector2i=frame.passengers[frame.squads[j]]
		tag+=" 载%d人"%loadout.y
	label(x+8,y+17,"#%03d  %s   HP %d%%"%[frame.squads[j]+1,tag,roundi(frame.hp[j]*100)],LIGHT)
	var weapon:String=m.weapons[slot].name if m.weapons.size() else m.name
	var reload_time:float=frame.reloads[j]
	var aiming:bool=frame.sights.has(frame.squads[j])
	var sight:Vector3i=frame.sights[frame.squads[j]] if aiming else Vector3i.ZERO
	var preparing:=aiming and (sight.y!=0 or sight.z!=0)
	var status:="缺弹" if reload_time<0 else ("装填 %.1fs"%reload_time if reload_time>0 else "就绪")
	if reload_time==0. and preparing: status="已装填"
	var pending:=FireReadout.pending(frame,j)
	if reload_time==0. and pending!="": status=pending
	label(x+8,y+34,weapon+"   "+status,RED if reload_time<0 else (GOLD if preparing or pending!="" else GREEN))
	if m.weapons.size(): draw_ammo(j,m,x,y+104)
	var duty:=Coordination.stance(frame,j)
	var task:String=Coordination.NAMES[duty] if duty else SERVICE_TEXT[frame.states[j]]
	if frame.site_marks.has(j): task=FireReadout.site_weapon(frame,j,m)+" "+FireReadout.placement(frame,j)
	label(x+8,y+51,Era.LABELS[m.era]+"   "+m.name+"    "+task,GOLD if frame.site_marks.has(j) else Coordination.TONES[duty])
	var seats:=["驾驶","武器"] if m.id==18 else ["车长","驾驶","炮手","装填","助手","助手"]
	for i in m.seats:
		var alive:bool=bool(frame.crews[frame.squads[j]]&(1<<i))
		label(x+8+39*i,y+68,seats[i],GREEN if alive else RED)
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
		label(x+8,y+86,head+aim,GOLD if preparing else CYAN)
		label(x+143,y+86,"修补 $%.1f"%frame.prices[j],GOLD)
	else: label(x+8,y+86,"红色为缺员    修补 $%.1f"%frame.prices[j],GOLD)
	var state:Array=frame.protection[frame.squads[j]]
	label(x+8,y+122,armour_line(m,state[0]),LIGHT)
	if state[1]>=0 and frame.tick-state[4]<40:
		label(x+8,y+141,"%s受击    穿深 %.1f / 防护 %.1f"%[Armor.FACES[state[1]],state[2],state[3]],RED if state[2]>=state[3] else GREEN)
	elif m.weapons.size():
		label(x+8,y+141,"初始穿深 %.1f"%m.weapons[slot].pen if not m.weapons[slot].get("air_only",false) else "对空探测 %dm    射高 %dm"%[m.aa.sensor*10,m.aa.ceiling],CYAN)

func draw_squad_roster(j:int,m:Dictionary,x:int,y:int):
	# The snapshot is contiguous per squad. Empty seats retain their loadout.
	var at:=j
	while at>0 and frame.squads[at-1]==frame.squads[j]: at-=1
	box(Rect2(x,y,292,92+18*m.seats),INK,CYAN)
	draw_ammo(j,m,x,y+62+18*m.seats)
	FireReadout.live(self,j,m,x+9,y+80+18*m.seats)
	label(x+9,y+18,"#%03d  %s班    %d/%d   %s"%[frame.squads[j]+1,m.name,frame.headcounts[j],m.seats,"驻楼" if frame.indoor.has(frame.squads[j]) else SERVICE_TEXT[frame.states[j]]],CYAN)
	for seat in m.seats:
		var row:int=y+37+18*seat
		var alive:bool=at<frame.pos.size() and frame.squads[at]==frame.squads[j] and frame.members[at]==seat
		var slot:int=frame.equipment[at]%8 if alive else int(m.kits[seat][0])
		var weapon:String=m.weapons[slot].name.get_slice(" ",0)
		var tint:=LIGHT if alive else DIM
		if j==at and alive:
			pixel_block(Rect2(x+5,row-13,282,17),Color("184152"))
			tint=GOLD
		label(x+10,row,"%02d"%(seat+1),tint)
		label(x+108,row,weapon,tint)
		if not alive:
			label(x+32,row,"阵亡",RED)
			continue
		var hp:float=frame.hp[at]
		label(x+32,row,"HP %d%%"%roundi(100*hp),GOLD if hp<=.5 else tint)
		var wait_time:float=frame.reloads[at]
		var status:="装填 %.1fs"%wait_time if wait_time>0 else ("缺弹" if wait_time<0 else "就绪")
		var pending:=FireReadout.pending(frame,at)
		if wait_time==0. and pending!="": status=pending
		label(x+179,row,status,GOLD if wait_time>0 or pending!="" else DIM)
		var duty:=Coordination.stance(frame,at)
		var activity:String="观察" if duty==0 and frame.actions[at].y>.5 else Coordination.NAMES[duty]
		if frame.site_marks.has(at): activity=FireReadout.placement(frame,at)
		if duty!=3 and Coordination.firing(frame,at):
			Coordination.mark(self,Vector2(x+247,row-4),3,Vector2.ZERO)
		label(x+253,row,activity if frame.states[at]==0 else SERVICE_TEXT[frame.states[at]],GOLD if frame.site_marks.has(at) else Coordination.TONES[duty])
		at+=1
	var alternate:="无副武器"
	for other in m.kits[frame.members[j]]:
		if int(other)!=frame.equipment[j]%8: alternate="备用 "+m.weapons[int(other)].name
	var preparing:bool=frame.site_marks.has(j) and frame.site_slots[j]!=frame.equipment[j]%8
	if preparing: alternate=alternate+"  "+FireReadout.placement(frame,j)
	label(x+9,y+44+18*m.seats,alternate,GOLD if preparing else DIM)
	label(x+158,y+44+18*m.seats,"修补 $%.1f"%frame.prices[j],GOLD)

func draw_service(g:Dictionary):
	var x:=22
	var y:=mini(564,int(group_roster.area.position.y)-170) if group_roster.area.has_area() else 564
	box(Rect2(x,y,390,164),INK,CYAN)
	label(x+12,y+20,"%02d  %s   后勤与轮换"%[g.id+1,g.label],CYAN)
	btn(x+353,y+5,29,22,"X","service")
	label(x+12,y+43,"后撤 %d    排队 %d    维护 %d    归队 %d"%[g.backlog[1],g.backlog[2],g.backlog[3],g.backlog[4]],LIGHT)
	label(x+12,y+63,"累计阵亡 %d     已付 $%.1f     待修补 $%.1f"%[g.casualties,g.spent,g.quote],GOLD)
	var ratio:="无损失" if g.regen<0 else "%.2f"%g.regen
	label(x+12,y+83,"有效班组 %.1f / %d     近 60 秒再生率 %s"%[g.power,g.size,ratio],GREEN)
	var isolation:="断补 %d/%d   火力 -%d%%   生命 -%d%%"%[g.trapped,g.front,roundi(100*(1-Battle.ISOLATED_FIRE)),roundi(100*(1-Battle.ISOLATED_HEALTH))]
	label(x+12,y+103,isolation if g.trapped else "就近补给车或进场口   同群自动归队",RED if g.trapped else DIM)
	btn(x+10,y+117,182,34,"自动轮换","feed",0,g.feed)
	btn(x+198,y+117,182,34,"付费修补","replenish",0,g.replenish)

func draw_groups():
	group_boxes.clear()
	var groups: Array = frame.groups.filter(func(g):return not g.team)
	var title := "" if selected.is_empty() else "空群 · 点击单位卡部署   + 新建战斗群   P 托管"
	var g := player()
	if not g.is_empty() and g.size:
		title = "%02d  %s  组织度 %d%%   %s   前线 %d/%d   部署 %d"%[g.id+1,g.label,g.org*100,"撤退" if g.retreat else MODES[g.mode],g.front,g.size,g.queued]
	if mode==3 and not g.is_empty():
		for i in 3: btn(493+i*80,706,75,27,["单列","双列","三列"][i],"columns",i+1,g.columns==i+1)
	if not g.is_empty() and g.size:
		title+="   人员 %d/%d   轮换 %d"%[g.people,g.seats,g.count-g.front]
		if g.objective>=0:
			title+="  "+("守" if frame.owner[g.objective]==0 else "夺")+"ABCDEFGHI"[g.objective]
		if g.trapped: title+="  断补 %d/%d"%[g.trapped,g.front]
	var width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x + 22
	if not title.is_empty():
		box(Rect2(630-width*.5,748,width,24),INK)
		label(641-width*.5,765,title,CYAN)
	if not g.is_empty() and g.size:
		btn(roundi(635+width*.5),748,71,24,"后勤 L","service",0,show_service)
		if show_service: draw_service(g)
	var n := mini(9,groups.size())
	var left := maxi(group_roster.GROUP_LEFT if group_roster.area.has_area() else 38,630 - n*46-19)
	if groups.size()>9:
		btn(left-35,810,29,69,"<","prev")
		btn(left+n*92+46,810,29,69,">","next")
	for i in n:
		var item: Dictionary = groups[i+offset]
		var x := left+i*92
		var col := GOLD if item.id in selected else CYAN
		btn(x,810,86,69,"","select",item.id,item.id in selected)
		group_boxes[item.id]=Rect2(x,810,86,69)
		pixel_block(group_boxes[item.id],col,false)
		pixel_block(Rect2(x+5,833,76,32),INK)
		box(Rect2(x+5,814,76,17),INK,Color.BLACK)
		draw_texture(skin.signs[item.role],Vector2(x+10,818),col)
		label(x+56,827,"%02d"%(item.id+1),col)
		label(x+6,845,item.label,col,12,77)
		label(x+6,861,("空群" if item.size==0 else MODES[item.mode])+"    %d"%item.count,col)
		if item.size:
			meter(Vector2(x+6,866),15,float(item.front)/item.size,GOLD)
			meter(Vector2(x+6,871),15,item.org,GREEN)
	btn(left+n*92,810,40,69,"+","create")
	group_roster.draw(self)

func draw_window():
	buttons.clear()
	pixel_block(Rect2(0,0,1440,900),Color(INK,.73))
	skin.bevel(self,Rect2(279,136,882,628))
	box(Rect2(285,142,870,616),INK,CYAN)
	var titles := {"help":"作战简报","again":"重新开始","newMap":"选择战场"}
	label(313,187,titles[popup],CYAN,24)
	btn(1090,156,45,34,"X","close")
	if popup=="newMap":
		if not generating:
			btn(551,156,164,34,"预设战场","map_tab",0,not custom_tab)
			btn(721,156,164,34,"自定义地图","map_tab",1,custom_tab)
		if custom_tab: draw_generation()
		else: draw_winter()
	elif popup=="help":
		var notes:=[
			["01   指挥与行军",[
				"左键点选或框选，Shift 多选。点空地取消选择。",
				"右键移动至区域。右键房屋，指定一个步兵班驻楼。",
				"A  拖出推进线，战斗群沿整条线展开。",
				"D  拖出穿插路线，战斗群沿线行军。",
				"Q  圈选炮击区，Shift + Q 取消炮击。",
				"S  停止    R  撤退    Z  撤销    P  AI 托管",
				"按住 C 查看协同，指向友军再移动可测距。"]],
			["02   部署与轮换",[
				"开战前可调整双方起始资金、收入倍率。",
				"点击 + 新建群。点击单位卡或拖到群牌补充编制。",
				"点击左下编制栏展开，滚轮翻页，指向型号看人员。",
				"黄条为到场比例，绿条为组织度。L 查看后勤。",
				"同群步兵长途行军可自动搭乘步战车或运兵车。",
				"接敌或接近目标后下车。轮换期间补充反坦克弹。",
				"采购年代可混编。AA 页提供武装直升机和防空车。"]],
			["03   接敌与占领",[
				"房屋能掩护步兵。按住 Alt 查看驻军和减伤。",
				"起火时撤离，建筑倒塌会造成伤亡。",
				"地形、墙体和火炮俯仰角限制射界。",
				"友军会避让枪线，流弹、爆炸和撞车仍可能误伤。",
				"装甲分正、侧、后和顶面，动能弹随距离损失穿深。",
				"单方占点需 10 秒，争夺时暂停，每 5 秒结算一次。",
				"先到 %d 分或 25 分钟结束时领先的一方获胜。"%Battle.VICTORY_POINTS]],
			["04   空军与视图",[
				"Y  切换空军。拦截和制空覆盖全场。",
				"近援按战区出动。飞机沿途侦察，每架次最多两击。",
				"中键拖动地图，滚轮缩放。F 全图，Tab 雷达。",
				"V  切换控制区。悬停资金查看预算和友伤损失。",
				"空格  暂停或继续    F3  性能    F6  设置",
				"F7  插帧    F8  超分    F9  光影    F11  全屏",
				"镜头缩放时，地表和单位的像素细节自动调整。"]]]
		for i in notes.size():
			var x:=313+416*(i%2)
			var y:=228+261*(i/2)
			label(x,y,notes[i][0],GOLD)
			pixel_block(Rect2(x,y+9,390,1),Color("245260"))
			for n in notes[i][1].size(): label(x,y+33+n*28,notes[i][1][n],LIGHT)
	else:
		label(320,264,"重新开始会清空当前对局。",GOLD)
		btn(320,326,162,40,"确认重新开始","reset")

func reversed_buttons() -> Array:
	var copy := buttons.duplicate()
	copy.reverse()
	return copy

static func winter_folder(index: int) -> String:
	return ProjectSettings.globalize_path("res://assets/winter/"+WINTER[index][0])

func load_winter_cards():
	if not winter_cards.is_empty(): return
	for i in WINTER.size():
		var folder := winter_folder(i)
		if folder==map_folder: winter_index=i
		var config = JSON.parse_string(FileAccess.get_file_as_string(folder+"/map.json"))
		Battle.Terrain.expand(config)
		var preview := Image.load_from_file(folder+"/lod/top.png")
		preview.resize(240,240,Image.INTERPOLATE_LANCZOS)
		winter_cards.append([ImageTexture.create_from_image(preview),config.extent,config.points,config.entries])

func draw_winter():
	for i in WINTER.size():
		var x := 313+276*i
		var card: Array = winter_cards[i]
		var area := Rect2(x,221,262,390)
		var selected_map := i==winter_index
		var accent := GOLD if selected_map else (CYAN if area.has_point(cursor) else DIM)
		box(area,PANEL,accent)
		buttons.append([area,"winter",i])
		label(x+12,256,WINTER[i][1],accent,24)
		label(x+178,253,"%d × %d km"%[card[1]/100,card[1]/100],LIGHT)
		var origin := Vector2(x+11,274)
		draw_texture_rect(card[0],Rect2(origin,Vector2(240,240)),false)
		var scale_px := 239.0/float(card[1])
		for p in card[2]:
			var at := origin+Vector2(p[0],p[1])*scale_px
			pixel_block(Rect2(at-Vector2.ONE*5,Vector2.ONE*11),INK)
			pixel_block(Rect2(at-Vector2.ONE*3,Vector2.ONE*7),[GOLD,BLUE,RED][int(p[2])+1])
		for team in 2:
			for entry in card[3][team]:
				var at := origin+Vector2(entry[0],entry[1])*scale_px
				pixel_block(Rect2(at-Vector2(4,6),Vector2(9,13)),INK)
				pixel_block(Rect2(at-Vector2(2,4),Vector2(5,9)),BLUE if team==0 else RED)
		label(x+11,546,WINTER[i][2])
		btn(x+11,565,240,32,"已选定" if selected_map else "选择战场","winter",i,selected_map)
	label(315,649,"■  我方",BLUE)
	label(402,649,"■  敌方",RED)
	label(489,649,"■  中立据点",GOLD)
	label(614,649,"两侧短条为进场点",DIM)
	label(315,712,"开始新局会替换当前对局。",DIM)
	btn(523,686,171,40,"风暴渡口开局","launch_map",-2)
	btn(704,686,154,40,"默认平原开局","launch_map",-1)
	btn(868,686,257,40,WINTER[winter_index][1]+"    开始新局","launch_map",winter_index,true)

func load_battle(folder:String):
	map_folder=folder
	get_tree().call_deferred("reload_current_scene")

func draw_generation():
	if generating:
		label(332,300,"正在生成地图和地形遮挡，请稍候……",CYAN)
		return
	for i in 4:
		var n := (i+1)*8
		var km:=roundi(n*Battle.Terrain.FIELD_SCALE)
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
	label(320,656,"原始雾川固定为 10 km。自定义地图由本机 Node 与 Edge 离线生成。",DIM)
	label(320,690,map_status,GOLD)
	btn(899,690,217,37,"生成并开始新局","generate")

func start_generation():
	if not map_seed.is_valid_int() or map_seed.length()>9:
		map_status = "请输入 1 至 9 位数字"
		return
	var node := OS.get_environment("USERPROFILE")+"/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node.exe"
	var script := ProjectSettings.globalize_path("res://../work/migration/art.cjs").simplify_path()
	if not FileAccess.file_exists(node) or not FileAccess.file_exists(script):
		map_status = "找不到本机地图生成工具"
		return
	pending_map = profile_dir+("/mapB" if map_folder.ends_with("mapA") else "/mapA")
	var args := PackedStringArray([script,"--custom",pending_map,str(size_km),map_seed,str(style),str(int(no_bridge)),str(swim)])
	if field.volume: args.append("--with-3d")
	generating = true
	builder.start(generate_map.bind(node,args))

func generate_map(node: String,args: PackedStringArray) -> int:
	return OS.execute(node,args)

func check_generation():
	if builder.is_alive(): return
	generating = false
	if builder.wait_to_finish()==0 and FileAccess.file_exists(pending_map+"/map.json"):
		load_battle(pending_map)
	else:
		map_status="地图生成失败，已保留原对局"
		queue_redraw()




