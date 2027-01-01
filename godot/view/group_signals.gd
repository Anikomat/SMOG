extends RefCounted
# Only consumes immutable, friendly intent rows from Session.
const R=preload("res://sim/reinforcements.gd")
const Field=preload("res://view/field.gd")
const VIEW=Rect2(0,42,Field.SIZE.x,849)
const FAINT=Color("071620bc")
const WALK=Color("80f6db")
const TRACK=Color("ff9866")
const FRAME=Color("f6dc8c")
enum { IDLE, MARCH, PUSH, FILE, FIRE, HOLD, SERVICE, CUT, BACK, COVER, BUILD, RUSH, DEPLOY, MISSING }
const WORD:=["待命","移动","推进","穿插","交火","集结","轮换","断补","撤退","隐蔽","补员","直达","部署","缺编"]
# Hand-drawn nine-pixel status glyphs. Their silhouettes remain distinct
# when the near-empty card is too small for a sentence.
const GLYPHS:=[
	[0,238,238,238,238,238,238,238,0],
	[16,24,28,510,511,510,28,24,16],
	[16,56,124,238,198,16,56,108,198],
	[8,12,510,12,8,96,255,96,32],
	[273,146,124,56,511,56,124,146,273],
	[511,257,130,68,56,108,238,511,511],
	[56,56,56,511,511,511,56,56,56],
	[16,56,56,124,108,238,254,455,511],
	[34,102,204,408,408,408,204,102,34],
	[16,124,511,257,257,130,198,108,56],
	[56,56,511,511,56,56,0,511,257],
	[32,48,56,508,126,31,14,6,2],
	[511,257,297,365,511,365,297,257,511],
	[511,257,257,257,381,257,257,257,511]]
const SWITCH_TICKS:=roundi(2.0/Field.DT)

class BadgeStatus:
	var shown:int
	var candidate:int
	var since:int

	func _init(initial:int,tick:int):
		shown=initial
		candidate=initial
		since=tick

	func observe(value:int,tick:int):
		if value!=candidate:
			candidate=value
			since=tick
		if value==FIRE or tick-since>=SWITCH_TICKS:
			shown=value

var _statuses:Dictionary[int,BadgeStatus]={}
var _last_tick:=-1
var icons:=[]
var tooltip:=""
var pointer:=Vector2.ZERO
var hint_color:=Color.WHITE
var brackets:=0
var arrows:=0
var links:=0

func _init():
	for row in GLYPHS:
		var img:=Image.create(9,9,false,Image.FORMAT_RGBA8)
		img.fill(Color.TRANSPARENT)
		for y in 9:
			for x in 9:
				if row[y]&(1<<(8-x)): img.set_pixel(x,y,Color.WHITE)
		icons.append(ImageTexture.create_from_image(img))

# Update every friendly group on each snapshot, including off-screen groups.
# Drawing the map and the strip or refreshing a paused frame costs no ticks.
func update(frame:Dictionary):
	var tick:int=frame.tick
	if tick<_last_tick: _statuses.clear()
	_last_tick=tick
	var current:Dictionary[int,BadgeStatus]={}
	for g in frame.groups:
		if g.team or g.get("ally",false) or not g.size: continue
		var value:=state(g)
		var status:BadgeStatus=_statuses.get(g.id)
		if status: status.observe(value,tick)
		else: status=BadgeStatus.new(value,tick)
		current[g.id]=status
	_statuses=current

func displayed(g:Dictionary) -> int:
	return _statuses[g.id].shown if _statuses.has(g.id) else state(g)

static func state(g:Dictionary) -> int:
	if g.engaged: return FIRE
	if g.cut: return CUT
	if g.retreat: return BACK
	if not g.count and g.size:
		if g.queued: return DEPLOY if g.fresh else BUILD
		if g.get("parked",0)==g.size: return IDLE
		return BUILD if g.replenish else MISSING
	if g.gathering or (g.staged and g.front==0): return HOLD
	if g.evading and g.evading*2>=maxi(1,g.front): return COVER
	if g.tempo==2 and g.mode in [2,3]: return RUSH
	if g.staged or g.queued: return HOLD
	if g.incoming and g.mode==0: return MARCH
	if g.rotating and g.get("freight",Vector3i.ZERO)==Vector3i.ZERO: return SERVICE
	if g.losses and g.replenish: return BUILD
	return clampi(g.mode,0,3)

static func color(c,index:int) -> Color:
	if index in [FIRE,CUT,BACK,MISSING]: return c.RED
	if index in [HOLD,RUSH,BUILD]: return c.GOLD
	if index in [SERVICE,COVER]: return c.GREEN
	return c.DIM if index==IDLE else c.CYAN

func badge(c,g:Dictionary,at:Vector2,wide:bool):
	if not g.size: return
	var key:=displayed(g)
	var risk:bool=g.get("disband_review",-1)>=0
	var tint:Color=c.RED if risk else color(c,key)
	var rect:=Rect2(at.round(),Vector2(55 if wide else 17,17))
	c.pixel_block(rect.grow(1),Color("031019"))
	c.pixel_block(rect,c.INK)
	var lead:bool=g.get("tip",false)
	c.pixel_block(rect,c.GOLD if lead else tint.darkened(.38),false)
	c.draw_texture(icons[key],rect.position+Vector2(4,4),tint)
	var word:String="矛头" if lead and key==3 else WORD[key]
	if g.get("disbanding",false): word="裁撤"
	elif risk: word="拟撤"
	if wide: c.label(at.x+20,at.y+13,word,c.GOLD if lead and not risk else tint)
	if rect.has_point(c.cursor) and c.popup=="" and c.mode==0:
		pointer=rect.position
		hint_color=tint
		tooltip="%02d  %s   %s · %s   补员%s"%[g.number,WORD[key],R.TEMPOS[g.tempo],R.DENSITIES[g.density],R.PRIORITIES[g.priority] if g.replenish else "关"]
		if g.get("disbanding",false): tooltip="%02d  裁撤中   已返还 $%d   余部预计 $%d"%[g.number,g.refund,g.estimate]
		elif risk: tooltip="%02d  补员缺口过大   AI 最早 %d 秒后考虑裁撤   按 P 接管"%[g.number,g.disband_review]
		if lead: tooltip+="    穿插前锋"
		if g.get("guards",0)>0: tooltip+="    掩护 %d"%g.guards
		if g.deferred>=0: tooltip+="    撤退后"+c.MODES[g.deferred]
		elif g.staged: tooltip+="    集结 %d"%g.staged
		elif g.gathering: tooltip+="    先头减速等候主力"
		elif g.queued: tooltip+="    待进场 %d"%g.queued
		elif g.incoming: tooltip+="    在途 %d"%g.incoming
		elif g.losses: tooltip+="    缺编 %d"%g.losses
		if g.progress.y:
			tooltip+="    到位 %d/%d"%[g.progress.x,g.progress.y]
			if g.progress.z: tooltip+="  绕行 %d"%g.progress.z
			if g.progress.w: tooltip+="  执行命令 %d"%g.progress.w
		c.buttons.append([rect,"select",g.id])

func tip(c):
	if tooltip=="" or c.air_mode or c.big_map or c.popup!="": return
	var span:float=c.font.get_string_size(tooltip,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x+19.
	var p:=Vector2(clampf(pointer.x-10.,5.,Field.SIZE.x-5.-span),pointer.y-29. if pointer.y>75 else pointer.y+22.)
	c.box(Rect2(p,Vector2(span,24)),c.INK,hint_color)
	c.label(p.x+9,p.y+17,tooltip,hint_color)

func corners(c,at:Vector2,radius:float,tint:Color):
	var r:=roundf(radius)
	var arm:=clampf(roundf(r*.48),2.,10.)
	for x in [-1,1]:
		for y in [-1,1]:
			var p:=at+Vector2(r*x,r*y)
			var a:=p-Vector2(arm*x,0.)
			var d:=p-Vector2(0.,arm*y)
			c.pixel_trace(a,p,FAINT,3)
			c.pixel_trace(p,d,FAINT,3)
			c.pixel_trace(a,p,tint,1)
			c.pixel_trace(p,d,tint,1)
	brackets+=1

func arrow(c,p:Vector2,end:Vector2,radius:float,tint:Color):
	var axis:=p.direction_to(end)
	if axis==Vector2.ZERO: return
	var start:=p+axis*(radius+2.)
	var tip:=start+axis*clampf(p.distance_to(end)-radius,12.,26.)
	for pair in [[start,tip],[tip,tip-axis.rotated(.56)*6.],[tip,tip-axis.rotated(-.56)*6.]]:
		c.pixel_trace(pair[0],pair[1],FAINT,3)
		c.pixel_trace(pair[0],pair[1],tint,1)
	arrows+=1

func target(c,p:Vector2,point:Vector3,radius:float,marked:Dictionary):
	var dest:=Vector2(point.x,point.y)
	var q:Vector2=c.field.screen(dest)
	if point.z>3.: q=Field.AirDisplay.position(c.field,dest,point.z,point.z>130.)
	var d:=p.distance_to(q)
	if d<radius+6: return
	var a:=p.move_toward(q,radius+2)
	var z:=q.move_toward(p,6.)
	if not VIEW.has_point(q): z=a.move_toward(z,65.)
	c.draw_dashed_line(a,z,Color("140e10a3"),2.,5.,true,false)
	c.draw_dashed_line(a,z,Color(TRACK,.82),1.,5.,true,false)
	if VIEW.has_point(q) and not marked.has(q):
		c.pixel_mark(q,6,TRACK)
		marked[q]=true
	links+=1

func draw(c):
	tooltip=""
	brackets=0
	arrows=0
	links=0
	if c.selected.is_empty() or c.big_map or c.popup!="" or c.inspect_actions: return
	var f:Dictionary=c.frame
	if not f.has("intent"): return
	var zoom:float=c.field.scale_factor
	var visible:={}
	var marked:={}
	for g in f.groups:
		if g.team or not g.id in c.selected: continue
		if g.deferred>=0 and not g.deferred_line.is_empty():
			var prev:Vector2=c.badge_point(g)
			for q in g.deferred_line:
				var next:Vector2=c.field.screen(q)
				c.draw_dashed_line(prev,next,Color(c.GOLD,.68),1.,6.)
				prev=next
		var first:=int(g.first)
		while first<g.end:
			var stop:=first+1
			var id:int=f.squads[first]
			while stop<g.end and f.squads[stop]==id: stop+=1
			var foot:bool=f.members[first]>=0
			var indoor:bool=f.indoor.has(id)
			var each:bool=foot and zoom>=1.8 and not indoor
			var tint:Color=c.GREEN if f.hiding.has(id) else (c.CYAN if f.states[first] or f.staging.has(id) else FRAME)
			var center:=Vector2.ZERO
			var count:=0
			var focus:=Vector3.INF
			for j in range(first,stop):
				var p:Vector2=c.row_screen(j)
				if not VIEW.has_point(p): continue
				center+=p
				count+=1
				if each: corners(c,p,clampf(zoom*1.04,4.,10.),tint)
				if f.tracks.has(j):
					focus=f.tracks[j]
					if each and zoom>=3.: target(c,p,focus,6.,marked)
			if count:
				center/=count
				var radius:=clampf(zoom*(2.7 if foot else 4.6),6.,38.)
				if indoor: radius=10.
				if not each:
					var cell:=Vector2i(center/6.)
					if zoom>.45 or not visible.has(cell): corners(c,center,radius,tint)
					visible[cell]=true
				if f.passengers.has(id): c.pixel_block(Rect2(center+Vector2(-3,radius),Vector2(7,3)),c.CYAN)
				if focus.is_finite() and not (each and zoom>=3.): target(c,center,focus,radius,marked)
				if f.intent.has(id) and not indoor:
					var origin:Vector2=f.observers.get(id,f.pos[first])
					var goal:Vector2=center+c.field.screen(f.intent[id])-c.field.screen(origin)
					arrow(c,center,goal,radius,WALK if not f.hiding.has(id) else c.GOLD)
			first=stop

# Draw the common thrust once, even when the user selects every wing.
# Screen-sized arrowheads stay legible in both orthographic renderers.
static func axis(c,points:PackedVector2Array):
	if points.size()<2: return
	var tip:=points[-1]
	var back:=points.size()-2
	while back>0 and points[back].distance_to(tip)<16.: back-=1
	var forward:=points[back].direction_to(tip)
	if forward==Vector2.ZERO: return
	var side:=forward.orthogonal()
	var span:=clampf(points[back].distance_to(tip)*.52,7.,19.)
	var arrow:=PackedVector2Array([tip-forward*span+side*span*.63,tip,tip-forward*span-side*span*.63])
	for pass_id in 2:
		var ink:Color=Color(c.INK,.8) if pass_id==0 else c.GOLD
		c.pixel_path(points,ink,5 if pass_id==0 else 3)
		c.pixel_path(arrow,ink,7 if pass_id==0 else 4)
		c.pixel_trace(tip-forward*span*.52+side*span*.35,tip-forward*span*.52-side*span*.35,ink,4 if pass_id==0 else 3)
