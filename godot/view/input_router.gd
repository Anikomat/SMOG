extends RefCounted
## All input passes through this router. A modal consumes events before
## tools or map gestures. Switching tools drops unfinished pointer capture.
const Session = preload("res://sim/session.gd")
const Props=preload("res://sim/field_objects.gd")
const Hud=preload("res://view/hud_layout.gd")
const Field = preload("res://view/field.gd")
const Battle = preload("res://sim/battle.gd")
const SightProbe=preload("res://view/sight_probe.gd")

enum Gesture { SELECT, MOVE, ADVANCE, COLUMN, ZONE, PAN }

static func captured(c) -> bool:
	return c.drag>=0 or c.card_drag>=0 or c.radar_drag or c.slider!=""

static func cancel(c):
	c.support.cancel()
	c.drag=-1
	c.mode=Gesture.SELECT
	c.line.clear()
	c.card_drag=-1
	c.slider=""
	c.radar_drag=false

func handle(c,event:InputEvent):
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode==KEY_F11 or (event.alt_pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER])):
		c.conditions.inspect=false
		c.conditions.handle(c,"display",int(not c.conditions.screen.full(c.get_window())))
		c.get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode==KEY_ALT and not event.echo:
		c.conditions.inspect=event.pressed
		c.queue_redraw()
		return
	if event is InputEventKey and event.keycode==KEY_C and not event.echo:
		c.inspect_actions=event.pressed and c.popup=="" and not c.air_mode and not c.big_map
		c.inspection_key=SightProbe.pick(c) if c.inspect_actions else SightProbe.NONE
		c.queue_redraw()
		return
	if intercept(c,event):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: c.act("pause")
			KEY_P: c.act("ai")
			KEY_A: c.act("mode",2)
			KEY_D: c.act("mode",3)
			KEY_Q:
				if event.shift_pressed: c.act("zone")
				else: c.act("mode",4)
			KEY_F3: c.debug = not c.debug
			KEY_ESCAPE: cancel(c)
		c.queue_redraw()
	if event is InputEventMouseMotion:
		c.cursor = event.position
		if c.drag == Gesture.PAN:
			c.field.center -= event.relative / c.field.scale_factor
			c.field.reframe()
			c.field.present(c.frame,c.interp)
		elif c.drag in [Gesture.ADVANCE,Gesture.COLUMN] and c.field.world(c.cursor).distance_to(c.line[-1]) > 14:
			c.line.append(c.field.world(c.cursor))
		c.queue_redraw()
	if not event is InputEventMouseButton:
		return
	c.cursor = event.position
	if event.pressed:
		press(c,event)
	elif c.drag != -1 and event.button_index==c.drag_button:
		release(c)

func press(c,event:InputEventMouseButton):
	if event.button_index == MOUSE_BUTTON_LEFT:
		for b in c.reversed_buttons():
			if b[0].has_point(c.cursor):
				# Keys and pointer events can arrive before the next draw.
				# An old in-world badge must not steal the start of an order.
				if b[1]=="select" and c.mode!=Gesture.SELECT and b[0].position.y!=c.STRIP_Y: continue
				if b[1] == "card":
					c.card_drag = b[2]
					c.card_start = c.cursor
				else:
					c.act(b[1],b[2])
				return
	if c.cursor.x >= Field.SIZE.x:
		return
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		c.field.zoom_at(c.cursor,1.22 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0/1.22)
		c.refresh()
		return
	if c.drag>=0: return
	c.select_add = event.shift_pressed
	c.start = c.cursor
	c.drag_button=event.button_index
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		c.drag = Gesture.PAN
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		if c.selected.is_empty(): return
		c.drag = c.mode if c.mode in [Gesture.ADVANCE,Gesture.COLUMN] else Gesture.MOVE
	elif event.button_index==MOUSE_BUTTON_LEFT:
		c.drag = c.mode
	else: return
	c.line = PackedVector2Array([c.field.world(c.cursor)])

func release(c):
	if c.drag == Gesture.SELECT:
		c.pick_on_map()
	elif c.drag == Gesture.ZONE:
		var r := clampf(c.line[0].distance_to(c.field.world(c.cursor)),18,200)
		c.pending.append(["zone",Vector3(c.line[0].x,c.line[0].y,r)])
	elif c.drag in [Gesture.MOVE,Gesture.ADVANCE,Gesture.COLUMN]:
		var goal:Vector2=c.field.world(c.cursor)
		if c.drag == Gesture.MOVE:
			c.line.clear()
			# A roof projects behind its footprint. Pick the actual 3D
			# structure and let the group assign its own infantry.
			var view=c.field.landscape
			var house:int=view.pick(c.cursor)
			if house>=0 and view.data.kind[house]==Props.HOUSE and view.known[house]<3:
				goal=view.data.positions[house]
		# Preserve painted loops. A stationary tap and a tiny mouse
		# movement both request an automatically oriented order.
		if c.line.size()==1 and c.line[0].distance_to(goal)<=4.: c.line.clear()
		if not c.line.is_empty() and c.line[-1].distance_to(goal)<2.: c.line[-1]=goal
		else: c.line.append(goal)
		if not c.selected.is_empty(): c.pending.append(Session.Commands.order(c.selected,c.drag,c.line))
	if c.drag != Gesture.PAN:
		c.mode = 0
	c.drag = -1
	c.queue_redraw()

func intercept(c,event:InputEvent) -> bool:
	if c.generating: return true
	if c.support.aiming and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE,KEY_B,KEY_L,KEY_N,KEY_H,KEY_A,KEY_D,KEY_M,KEY_R,KEY_S,KEY_Q,KEY_TAB,KEY_Y,KEY_F6]:
			c.support.cancel()
			c.queue_redraw()
			if event.keycode==KEY_ESCAPE: return true
	if event is InputEventKey and event.pressed and not event.echo:
		if c.popup == "newMap" and c.seed_input:
			if event.keycode == KEY_BACKSPACE: c.map_seed = c.map_seed.left(-1)
			elif event.keycode in [KEY_ENTER,KEY_ESCAPE]: c.seed_input=false
			elif event.unicode>=48 and event.unicode<=57 and c.map_seed.length()<9: c.map_seed += char(event.unicode)
			c.queue_redraw()
			return true
		if c.popup != "":
			if event.keycode == KEY_ESCAPE:
				c.popup = ""
				c.queue_redraw()
			return true
		if c.conditions.keypress(c,event.keycode): return true
		if c.air_panel.keypress(c,event.keycode): return true
		var hot := {KEY_B:"formations",KEY_L:"service",KEY_N:"newMap",KEY_V:"control",KEY_M:"move",KEY_R:"retreat",KEY_S:"idle",KEY_Z:"undo",KEY_H:"help",KEY_F:"fit",KEY_TAB:"expand"}
		if event.keycode == KEY_ESCAPE and c.big_map:
			c.big_map = false
			c.queue_redraw()
			return true
		if hot.has(event.keycode):
			c.act(hot[event.keycode])
			return true
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return false
	c.cursor = event.position
	if c.popup != "":
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for b in c.buttons:
				if b[0].has_point(c.cursor):
					c.act(b[1],b[2])
					break
		c.queue_redraw()
		return true
	if event is InputEventMouseButton and c.support.mouse(c,event): return true
	if c.conditions.mouse(c,event): return true
	if c.air_panel.mouse(c,event): return true
	if event is InputEventMouseButton and c.group_roster.handle(c,event): return true
	if c.show_service and not c.air_mode and not c.big_map and c.group_panel.rect.has_point(c.cursor) and event is InputEventMouseButton and event.pressed and c.drag<0:
		if event.button_index==MOUSE_BUTTON_LEFT:
			for action in c.reversed_buttons():
				if action[1] in ["priority","tempo","density","release","replenish","feed","service"] and action[0].has_point(c.cursor):
					c.act(action[1],action[2])
					break
		return true
	if event is InputEventMouseButton and event.pressed and not c.frame.deathmatch and c.CARD_LIST.has_point(c.cursor) and c.card_drag<0 and not c.big_map:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			c.act("cards_scroll",1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1)
			return true
	if c.card_drag >= 0:
		if event is InputEventMouseButton and not event.pressed:
			for id in c.group_boxes:
				if c.group_boxes[id].has_point(c.cursor):
					c.selected = [id]
			if c.card_start.distance_to(c.cursor)<8 or (c.cursor.y>=800 and not c.group_roster.area.has_point(c.cursor)):
				c.act("buy",c.card_drag)
			c.card_drag = -1
		c.queue_redraw()
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if c.radar.has_point(c.cursor):
			c.radar_drag = true
		elif not c.live and not c.frame.deathmatch and Rect2(Hud.X,237,Hud.WIDTH,23).has_point(c.cursor):
			c.slider="duration"
		elif not c.live and not c.frame.deathmatch and c.OPENING_RECT.has_point(c.cursor):
			c.slider = "opening"
		elif not c.live and not c.frame.deathmatch and c.RATE_RECT.has_point(c.cursor):
			c.slider = "rate"
		elif c.big_map:
			c.big_map = false
			c.queue_redraw()
			return true
	if c.radar_drag or c.slider != "":
		if c.radar_drag:
			c.field.focus_on(c.field.chart_point(((c.cursor-c.radar.position)/c.radar.size*c.extent).clampf(0,c.extent)))
			c.field.present(c.frame,c.interp)
		elif not c.live and c.slider=="duration":
			var idx:=roundi(Hud.fraction(c.OPENING_RECT,c.cursor)*(Battle.Maps.MINUTES.size()-1))
			c.pending.append(["duration",Battle.Maps.MINUTES[idx]])
		elif not c.live and c.slider == "opening":
			var amount:=roundi(Hud.fraction(c.OPENING_RECT,c.cursor)*Battle.OPENING_LIMIT)
			c.pending.append(["opening",amount])
		elif not c.live and c.slider == "rate":
			c.income = roundf(Hud.fraction(c.RATE_RECT,c.cursor)*20.)*.25
			c.pending.append(["rate",c.income])
		if event is InputEventMouseButton and not event.pressed:
			c.radar_drag = false
			c.slider = ""
		c.queue_redraw()
		return true
	return false
