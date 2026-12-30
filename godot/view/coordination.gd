extends RefCounted
const Pace=preload("res://sim/pace.gd")
# Inspect only friendly snapshots. No simulation requests, enemy coordinates,
# persistent waypoints or new orders are created by this display.
const Hud=preload("res://view/hud_layout.gd")
const SightProbe=preload("res://view/sight_probe.gd")
const NAMES:=["待命","机动","掩护","开火","绕行","支援"]
const TONES:=[Color("82acb7"),Color("85f4ee"),Color("ffd06b"),Color("fff1be"),Color("79e7b2"),Color("ffca71")]

# Fire is a short event. One soldier can move or cover while also firing.
static func firing(frame:Dictionary,j:int) -> bool:
	return frame.states[j]==0 and frame.tick-frame.actions[j].w<=2 and frame.actions[j].w<=frame.tick

static func tally(counts:Array,frame:Dictionary,j:int) -> int:
	var activity:=stance(frame,j)
	counts[activity]+=1
	if activity!=3 and firing(frame,j): counts[3]+=1
	return activity

static func stance(frame:Dictionary,j:int) -> int:
	if frame.states[j]!=0: return 0
	var id:int=frame.squads[j]
	if frame.screening.has(id): return 5
	if frame.pos[j].distance_squared_to(frame.prev[j])>.01:
		return 4 if frame.turns.has(id) else 1
	if frame.members[j]>=0 and frame.actions[j].x>.5: return 2
	return 3 if firing(frame,j) else 0

static func mark(ui,p:Vector2,state:int,fwd:Vector2):
	if state==0: return
	var color:Color=TONES[state]
	var shadow:=Color("0b191d")
	if state in [1,4]:
		# Two pixel ticks show the actual direction of travel.
		for step in [0,4]:
			var a:Vector2=p+fwd*step
			ui.pixel_block(Rect2(a-Vector2(2,2),Vector2(5,5)),shadow)
			ui.pixel_block(Rect2(a-Vector2(1,1),Vector2(3,3)),color)
	elif state in [2,5]:
		ui.pixel_block(Rect2(p-Vector2(6,3),Vector2(13,6)),shadow)
		ui.pixel_block(Rect2(p-Vector2(5,1),Vector2(11,2)),color)
		if state==5:
			ui.pixel_block(Rect2(p+Vector2(-6,2),Vector2(13,4)),shadow)
			ui.pixel_block(Rect2(p+Vector2(-5,3),Vector2(11,2)),color)
		else:
			for dx in [-5,4]:
				ui.pixel_block(Rect2(p+Vector2(dx,-3),Vector2(2,3)),color)
	else:
		ui.pixel_mark(p,3,shadow)
		ui.pixel_mark(p,2,color)

# Show a single inspected squad's seat numbers only while C is held.
# They match the roster, including gaps left by lost members.
static func seat_tag(ui,at:Vector2,member:int,focus:int):
	var hot:=member==focus
	var p:Vector2=(at+Vector2(-22,-7)).round()
	if p.x<10.: p.x+=31.
	if p.y<47 or p.y>682 or p.x>Hud.FIELD.x-27: return
	ui.pixel_block(Rect2(p,Vector2(13,15)),ui.INK)
	ui.pixel_block(Rect2(p,Vector2(13,15)),ui.GOLD if hot else ui.CYAN,false)
	ui.label(p.x+3,p.y+11,str(member+1),ui.GOLD if hot else ui.LIGHT)

# The nearby roster should not hide the same seats it identifies.
static func roster_origin(ui,j:int,preferred:Vector2,height:float) -> Vector2:
	var points:=PackedVector2Array()
	var field=ui.field
	var id:int=ui.frame.squads[j]
	for n in field.hover_count:
		if ui.frame.squads[field.hover_ids[n]]==id: points.append(field.hover_pixel(n))
	var best:=preferred
	var least:=points.size()+1
	var side:=12. if ui.cursor.x>ui.field.SIZE.x*.5 else 950.
	for origin:Vector2 in [preferred,Vector2(side,preferred.y),Vector2(962.-side,preferred.y),
			Vector2(side,52),Vector2(962.-side,52),Vector2(side,696.-height),Vector2(962.-side,696.-height)]:
		var rect:=Rect2(origin,Vector2(292.,height)).grow(26.)
		if rect.has_point(ui.cursor): continue
		var count:=0
		for p in points:
			if rect.has_point(p): count+=1
		if count<least:
			best=origin
			least=count
		if not count: break
	return best

static func site_marker(ui,at:Vector2,site:Vector4,j:int,captions:Array):
	var goal:Vector2=ui.field.screen(Vector2(site.x,site.y)).round()
	if not Rect2(11,54,Hud.FIELD.x-27,646).has_point(goal): return
	var color:Color=ui.CYAN if site.z==1. else ui.GOLD
	if goal.distance_squared_to(at)>26.*26.:
		ui.pixel_trace(at.move_toward(goal,11.),goal.move_toward(at,8.),Color(color,.83),1,4)
	# Four corners leave the middle clear when the operator arrives.
	var size:=8 if site.z<3. else 11
	for x in [-1,1]:
		for y in [-1,1]:
			var c:=goal+Vector2(x,y)*size
			for side:Vector2 in [Vector2(-x,0),Vector2(0,-y)]:
				var p:=c+side*2.
				var dim:=side.abs()*4.+Vector2.ONE
				ui.pixel_block(Rect2(p-(dim+Vector2.ONE)/2.,dim+Vector2(2,2)),ui.INK)
				ui.pixel_block(Rect2(p-(dim-Vector2.ONE)/2.,dim),color)
	# A few tags on the close-up only. Never crowd multiple nearby sites
	# or cover a unit that is arriving at its destination.
	if captions.size()>=3 or ui.field.scale_factor<5.: return
	var desc:String=["","移射","短停","稳瞄"][int(site.z)]
	var metres:=roundi(ui.frame.pos[j].distance_to(Vector2(site.x,site.y))*Pace.METRES)
	if site.z!=3. and metres>0: desc+=" %dm"%metres
	var width:=ceili(ui.font.get_string_size(desc,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)+10
	var y:=goal.y+14. if goal.y+6.>=at.y else goal.y-34.
	var rect:=Rect2(goal.x-roundf(width*.5),y,width,19.)
	if not Rect2(8,60,Hud.FIELD.x-24,639).encloses(rect) or rect.has_point(ui.cursor): return
	for tag:Rect2 in captions:
		if tag.intersects(rect.grow(3.)): return
	captions.append(rect)
	ui.pixel_block(rect,ui.INK)
	ui.pixel_block(Rect2(rect.position,Vector2(2.,rect.size.y)),color)
	ui.label(rect.position.x+6,y+13,desc,color)

static func draw(ui):
	var f:Dictionary=ui.frame
	var field=ui.field
	var ranges:=[]
	for g in f.groups:
		if not g.team and g.id in ui.selected: ranges.append(Vector2i(g.first,g.end))
	if ranges.is_empty(): return
	var counts:=[0,0,0,0,0,0]
	var close:bool=field.scale_factor>=2.6
	var focus:Vector2i=ui.inspection_key
	if close and focus==SightProbe.NONE: focus=SightProbe.pick(ui)
	if not close:
		for span in ranges:
			for j in range(span.x,span.y):
				if f.special.has(j) or f.states[j]!=0: continue
				tally(counts,f,j)
	var captions:=[]
	var traced:={}
	var linked:={}
	# Only while the inspection key is held, connect a supporting vehicle to
	# the nearest visible member of the squad it is actually supporting.
	if close and not f.screening.is_empty():
		for index in field.hover_count:
			var j:int=field.hover_ids[index]
			if f.members[j]<0 or f.states[j]!=0: continue
			var at:Vector2=field.hover_pixel(index)
			if not Rect2(10,54,Hud.FIELD.x-25,648).has_point(at): continue
			var id:int=f.squads[j]
			if not linked.has(id): linked[id]=[]
			linked[id].append(at)
	for index in field.hover_count:
		var j:int=field.hover_ids[index]
		var show:=false
		for span in ranges:
			if j>=span.x and j<span.y:
				show=true
				break
		if not show or f.special.has(j) or f.states[j]!=0: continue
		var at:Vector2=field.hover_pixel(index)
		if not Rect2(10,54,Hud.FIELD.x-25,648).has_point(at): continue
		var state:=tally(counts,f,j)
		if close and f.site_marks.has(j): site_marker(ui,at,f.site_marks[j],j,captions)
		if focus.y>=0 and f.squads[j]==focus.x and f.members[j]>=0:
			seat_tag(ui,at,f.members[j],focus.y)
		if state==0: continue
		var foot:bool=f.members[j]>=0
		var p:=at+Vector2(0,roundf(field.scale_factor*(1.05 if foot else 2.9))+4)
		var id:int=f.squads[j]
		if state==4 and not traced.has(id):
			var next:Vector2=field.screen(f.turns[id])
			if Rect2(10,54,Hud.FIELD.x-25,650).has_point(next):
				ui.pixel_trace(p,next,Color(TONES[4],.72),1,6)
				ui.pixel_mark(next,6,TONES[4])
			traced[id]=true
		if state==5:
			var target:int=f.screening[id]
			if linked.has(target):
				var nearest:Vector2=linked[target][0]
				for point in linked[target]:
					if p.distance_squared_to(point)<p.distance_squared_to(nearest): nearest=point
				if p.distance_squared_to(nearest)>36.*36.:
					ui.pixel_trace(p,nearest.move_toward(p,14.),Color(TONES[5],.69),1,9)
		var d:Vector2=f.pos[j]-f.prev[j]
		mark(ui,p,state,Vector2(d.x-d.y,(d.x+d.y)*.5).normalized())
		if state!=3 and firing(f,j):
			mark(ui,p+Vector2(10,0),3,Vector2.ZERO)
	var x:=423
	ui.box(Rect2(x,711,415,25),ui.INK)
	ui.label(x+8,728,"C  视区" if close else "C  选中",ui.DIM)
	for k in [1,2,3,4,5]:
		var left:int=x+65+(k-1)*69
		mark(ui,Vector2(left,724),k,Vector2.RIGHT)
		ui.label(left+11,728,"%s %d"%[NAMES[k],counts[k]],TONES[k])
