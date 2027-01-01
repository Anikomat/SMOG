extends RefCounted
const Pace=preload("res://sim/pace.gd")
# Hold C over a friendly, then point at the ground. Only terrain and the
# player's own snapshot enter these two independent geometry checks.
const Geometry=preload("res://sim/fire_geometry.gd")
const FireReadout=preload("res://view/fire_readout.gd")
const NONE:=Vector2i(-1,-2)
const TILE:=["平地","道路","森林","城镇","山地","水域","桥梁"]
const Hud=preload("res://view/hud_layout.gd")
const FIELD:=Rect2(8,46,Hud.FIELD.x-19,652)

static func pick(ui) -> Vector2i:
	if ui.field.scale_factor<2.6 or ui.mode or ui.drag>=0 or ui.show_service: return NONE
	if not FIELD.has_point(ui.cursor) or ui.group_roster.area.has_point(ui.cursor): return NONE
	var j:int=ui.unit_at_cursor()
	var f:Dictionary=ui.frame
	if j<0 or j>=f.squads.size() or not ground_row(f,j): return NONE
	if not f.ammunition.has(f.squads[j]): return NONE
	for group in f.groups:
		if not group.team and group.id in ui.selected and j>=group.first and j<group.end:
			return Vector2i(f.squads[j],f.members[j])
	return NONE

# The presentation also stores both ground AA vehicles in special.
static func ground_row(f:Dictionary,j:int) -> bool:
	return f.states[j]==0 and (not f.special.has(j) or f.special[j].z<=3.)

static func find_row(f:Dictionary,key:Vector2i,selected:Array) -> int:
	if key==NONE or not f.ammunition.has(key.x): return -1
	for g in f.groups:
		if g.team or g.id not in selected: continue
		for j in range(g.first,g.end):
			if f.squads[j]==key.x and f.members[j]==key.y:
				return j if ground_row(f,j) else -1
	return -1

const SAMPLES:=24
enum Lane { FAR, OPEN, BLOCKED, INDIRECT, CLOSE, AIR, NONE_GROUND, ELEVATION, FRIEND }
const EYES:=["视距外","可见","地形遮挡"]
const SHOTS:=["超出射程","射界通畅","地形遮挡","间接火力","距离过近","非对地","无武器","俯仰超限","友军挡线"]

# All 24 samples share one list of potential friendlies. Use the player's
# published rows, never the simulation's live traffic index or enemy state.
static func context(map,f:Dictionary,j:int,model:Dictionary,end:Vector2) -> Dictionary:
	var squad:int=f.squads[j]
	var room:int=f.get("indoor",{}).get(squad,{}).get("house",-1)
	var unit:={"aerial":false,"people":{"foot":model.k==0},"role":model.k,"garrison":room}
	var height:=Geometry.eye_height(model.k==0,model.k==2,room,0.)
	var origin:Vector2=f.pos[j]
	var direction:=origin.direction_to(end)
	var length:=origin.distance_to(end)
	var bodies:=[]
	for g in f.groups:
		if g.team!=0: continue
		for k in range(g.first,g.end):
			if k==j or f.indoor.has(f.squads[k]): continue
			if f.special.has(k) and f.special[k].z>3.: continue
			var p:Vector2=f.pos[k]
			var offset:=p-origin
			var ahead:=offset.dot(direction)
			if ahead<=0. or ahead>=length: continue
			var side:=absf(offset.cross(direction))
			if side>1.14+.13+Geometry.SAFETY_FAN: continue
			var soldier:bool=f.members[k]>=0
			var slot:int=(f.equipment[k]/8)%21
			var radius:=.34 if soldier else (1.14 if slot in [2,10,11] else .89)
			bodies.append([ahead,side,radius,map.altitude(p),1.89 if soldier else 3.2])
	return {"unit":unit,"height":height,"floor":map.altitude(origin)+height,
		"bodies":bodies,"moving":origin.distance_squared_to(f.prev[j])>.0001}

static func line_state(map,origin:Vector2,end:Vector2,d:float,w:Dictionary,ctx:Dictionary) -> int:
	var unit:Dictionary=ctx.unit
	if w.indirect:
		var arc:=Geometry.arc_rise(d)
		return Lane.INDIRECT if map.obstruction(origin,end,map.altitude(origin)+2.,map.altitude(end)+1.,unit.garrison,-1,arc)>=1. else Lane.BLOCKED
	var target:float=map.altitude(end)+Geometry.INFANTRY_HEIGHT
	if not Geometry.within_arc(unit,w,d,target-ctx.floor): return Lane.ELEVATION
	if not map.clear(origin,end,true,unit.garrison,-1,ctx.height,Geometry.INFANTRY_HEIGHT): return Lane.BLOCKED
	var fan:=Geometry.safety_fan(w,d,ctx.moving)
	for body in ctx.bodies:
		if body[0]>=d: continue
		var t:float=body[0]/d
		if body[1]>body[2]+.13+t*fan: continue
		var altitude:float=lerpf(ctx.floor,target,t)-body[3]
		if altitude>=-.25 and altitude<=body[4]: return Lane.FRIEND
	return Lane.OPEN

static func channels(map,observer:Vector2,origin:Vector2,end:Vector2,sight:float,w:Dictionary,ctx:={}) -> Vector2i:
	var state:=Vector2i(Lane.FAR,Lane.NONE_GROUND)
	var range_sq:=sight*sight
	if Geometry.in_woods(map,end,0.): range_sq*=Geometry.WOOD_SIGHT_SQ
	if observer.distance_squared_to(end)<=range_sq:
		var house:int=-1 if ctx.is_empty() else ctx.unit.garrison
		var height:float=ctx.get("height",1.85)
		var facade:=int(map.structures.first(end,end,0.).y)
		state.x=Lane.OPEN if map.clear(observer,end,true,house,facade,height,Geometry.INFANTRY_HEIGHT) else Lane.BLOCKED
	if w.is_empty(): return state
	var distance:=origin.distance_to(end)
	if w.get("air_only",false): state.y=Lane.AIR
	elif distance>w.range: state.y=Lane.FAR
	elif distance<w.min: state.y=Lane.CLOSE
	elif not ctx.is_empty(): state.y=line_state(map,origin,end,distance,w,ctx)
	elif w.indirect: state.y=Lane.INDIRECT
	elif origin==observer and state.x==Lane.BLOCKED: state.y=Lane.BLOCKED
	else: state.y=Lane.OPEN if map.clear(origin,end,true) else Lane.BLOCKED
	return state

static func measure(map,observer:Vector2,origin:Vector2,end:Vector2,sight:float,w:Dictionary,ctx:={}) -> Dictionary:
	var state:=channels(map,observer,origin,end,sight,w,ctx)
	return {"distance":roundi(origin.distance_to(end)*Pace.METRES),"eye":EYES[state.x],"shot":SHOTS[state.y],"tile":TILE[map.tiles[map.index(end)]],"channels":state}

# Each tick is an independent query to a ground point on the same ruler.
# An observer and the muzzle can be on different sides of the same trees.
static func sample_lane(map,observer:Vector2,origin:Vector2,end:Vector2,sight:float,w:Dictionary,last:Vector2i,ctx:={}) -> Array[Vector2i]:
	var row:Array[Vector2i]=[]
	for i in range(1,SAMPLES):
		row.append(channels(map,observer,origin,origin.lerp(end,float(i)/SAMPLES),sight,w,ctx))
	row.append(last)
	return row

static func tint(ui,kind:int,eye:bool) -> Color:
	if kind==Lane.OPEN: return ui.CYAN if eye else ui.GREEN
	if kind in [Lane.BLOCKED,Lane.ELEVATION,Lane.FRIEND]: return ui.RED
	if kind==Lane.INDIRECT: return ui.GOLD
	return Color("425661")

static func trace(ui,start:Vector2,target:Vector2,row:Array[Vector2i]):
	var a:=start
	var kind:=row[0].y
	# Keep the shooter attached to the interpolated sprite, with a single
	# change of ink at each range or obstruction transition.
	for i in range(1,SAMPLES+1):
		if i<SAMPLES and kind==row[i].y: continue
		var b:=start.lerp(target,float(i)/SAMPLES)
		var ink:Color=tint(ui,kind,false) if kind in [Lane.OPEN,Lane.BLOCKED,Lane.ELEVATION,Lane.FRIEND] else ui.GOLD
		ui.pixel_trace(a,b,Color(ui.INK,.84),3,6)
		ui.pixel_trace(a,b,ink,1,6)
		if i==SAMPLES: break
		if b.distance_squared_to(start)>64. and b.distance_squared_to(target)>64.:
			ui.pixel_mark(b,3,ui.INK)
			ui.pixel_mark(b,2,ui.RED if row[i].y in [Lane.BLOCKED,Lane.ELEVATION,Lane.FRIEND] else ui.GOLD)
		a=b
		kind=row[i].y

# Anchor the graphic to the same interpolated sprite the player picked.
# Simulation distances and terrain queries continue to use the last committed step.
static func anchor(field,j:int) -> Vector2:
	for index in field.hover_count:
		if field.hover_ids[index]!=j: continue
		# Recorded hover tables contain fixed pixels without a live GPU pass.
		if "frames" in field and field.frames.intermediate: return field.hover_pixel(index)
		return field.hover_points[index]
	return Vector2.INF

static func panel_pos(cursor:Vector2,start:Vector2) -> Vector2i:
	# Put the readout beyond the cursor. Near a screen edge, prefer the
	# opposite side on the other axis to keep trees and range changes visible.
	var left:=cursor.x>969 or (cursor.x>=285 and start.x>cursor.x)
	var below:=cursor.y<161 or (cursor.y<=579 and start.y<=cursor.y)
	return Vector2i(clampi(int(cursor.x)+(-276 if left else 21),9,990),
			clampi(int(cursor.y)+(19 if below else -113),48,599))

static func draw(ui,key:Vector2i) -> bool:
	if key==NONE or not FIELD.has_point(ui.cursor) or ui.group_roster.area.has_point(ui.cursor): return false
	var f:Dictionary=ui.frame
	var j:=find_row(f,key,ui.selected)
	if j<0: return false
	var field=ui.field
	var origin:Vector2=f.pos[j]
	var start:Vector2=ui.roof_point(f.indoor[key.x]) if f.indoor.has(key.x) else anchor(field,j)
	if not FIELD.has_point(start) or start.distance_squared_to(ui.cursor)<30.*30.: return false
	var end:Vector2=field.world(ui.cursor)
	var data:Dictionary=ui.session.data.units[f.equipment[j]/8]
	var slot:int=f.equipment[j]%8
	var gun:Dictionary=data.weapons[slot] if slot<data.weapons.size() else {}
	var observer:Vector2=f.observers.get(key.x,origin)
	var sight:float=data.sight*field.map.visibility
	var ctx:=context(field.map,f,j,data,end)
	var result:=measure(field.map,observer,origin,end,sight,gun,ctx)
	var eye:Color=ui.CYAN if result.eye=="可见" else ui.GOLD
	var color:Color=ui.GREEN if result.shot=="射界通畅" else (ui.RED if result.channels.y in [Lane.BLOCKED,Lane.ELEVATION,Lane.FRIEND] else ui.GOLD)
	var target:Vector2=field.screen(end)
	if not FIELD.has_point(target): return false
	var row:=sample_lane(field.map,observer,origin,end,sight,gun,result.channels,ctx)
	trace(ui,start,target,row)
	ui.pixel_mark(start,3,ui.INK)
	ui.pixel_mark(start,2,ui.CYAN)
	ui.pixel_block(Rect2(target-Vector2(5,5),Vector2(11,11)),color,false)
	var panel:=panel_pos(ui.cursor,start)
	var x:=panel.x
	var y:=panel.y
	if ui.group_roster.area.has_area() and x<ui.group_roster.area.end.x:
		y=mini(y,int(ui.group_roster.area.position.y)-101)
	var unit:="#%03d"%(key.x+1)+("-%02d"%(key.y+1) if key.y>=0 else "")
	var weapon:String=gun.name if not gun.is_empty() else data.name
	var status:="缺弹" if f.reloads[j]<0 else ("装填" if f.reloads[j]>0 else "就绪")
	if f.has("braking") and f.reloads[j]==0.:
		var pending:=FireReadout.pending(f,j)
		if pending!="": status=pending
	ui.box(Rect2(x,y,256,96),ui.INK,ui.CYAN)
	ui.label(x+9,y+17,"%s   %s    %dm"%[unit,result.tile,result.distance],ui.LIGHT)
	if result.channels.y==Lane.OPEN and gun.has("mount") and f.has("drive"):
		var motion:=FireReadout.disturbance(f,j,data)
		var r:=FireReadout.S.retention(gun,motion,origin.distance_to(end))
		ui.label(x+154,y+17,FireReadout.value(gun,r),ui.CYAN if r>=.6 else ui.GOLD)
	ui.label(x+9,y+35,"班组视野  %dm"%roundi(sight*Pace.METRES),ui.DIM)
	ui.label(x+168,y+35,result.eye,eye)
	for i in SAMPLES:
		ui.pixel_block(Rect2(x+9+i*10,y+40,8,3),tint(ui,row[i].x,true))
		if row[i].y not in [Lane.NONE_GROUND,Lane.AIR]:
			ui.pixel_block(Rect2(x+9+i*10,y+86,8,3),tint(ui,row[i].y,false))
	ui.label(x+9,y+62,weapon.left(19),ui.CYAN)
	if not gun.is_empty():
		# The lane is separate from the amount of turn still required
		# to point the ready weapon at this cursor, without issuing an order.
		if f.reloads[j]==0 and key.y<0 and f.has("actions") and gun.has("cone"):
			var gap:=absf(angle_difference(f.actions[j].z,(end-origin).angle()))
			if gap>gun.cone: status="需转 %d°"%roundi(rad_to_deg(gap))
		ui.label(x+168,y+62,status,ui.GREEN if status=="就绪" else ui.GOLD)
		var label:="斜距" if gun.get("air_only",false) else "射程"
		ui.label(x+9,y+80,"%s  %d - %dm"%[label,roundi(gun.min*Pace.METRES),roundi(gun.range*Pace.METRES)],ui.DIM)
	ui.label(x+168,y+80,result.shot,color)
	return true
