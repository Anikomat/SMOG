extends Node2D
## Only blur pixels that the renderer has already shown. Peeling an entire
## building would disclose troops and sights on the far side of its walls.
const Props=preload("res://sim/field_objects.gd")
const Geo=preload("res://view/model_geo.gd")
const UVS:= [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
var marks:Array[Dictionary]=[]
var glyphs:=Node2D.new()

func _init():
	var glass:=ShaderMaterial.new()
	glass.shader=preload("res://view/covered_allies.gdshader")
	material=glass
	add_child(glyphs)
	glyphs.draw.connect(draw_glyphs)
	visible=false

func present(view,frame:Dictionary,selected:Array,cursor:Vector2,enabled:bool):
	marks.clear()
	var f=view.field
	if enabled and f.scale_factor>=2.6 and f.hover_count>0:
		var hovered:int=f.person_at(cursor)
		var eligible:=PackedByteArray()
		eligible.resize(frame.pos.size())
		for g in frame.groups:
			if g.team!=0: continue
			if g.id in selected:
				for j in range(g.first,g.end): eligible[j]=1
			elif hovered>=g.first and hovered<g.end: eligible[hovered]=1
		for k in f.hover_count:
			var j:int=f.hover_ids[k]
			if not eligible[j] or frame.equipment[j]/8%21==18 or frame.indoor.has(frame.squads[j]): continue
			var point:Vector2=f.hover_pixel(k)
			if not Rect2(Vector2.ZERO,f.SIZE).has_point(point): continue
			var house:int=view.pick(point)
			if house<0 or view.known[house]>=3 or view.data.kind[house]!=Props.HOUSE: continue
			var rel:Vector2=frame.pos[j]-view.data.positions[house]
			var box:Vector3=view.data.dimensions[house]
			if rel.x>box.x*.5 or rel.y>box.y*.5: continue
			var pose:int=f.hover_poses[k]
			var body:Vector2=Geo.HALF_SIZE[pose>>10]
			var scale:float=f.scale_factor*f.METRE
			marks.append({"p":point,"hull":body*scale,"axis":Vector2.from_angle(((pose&31)+4)*PI/16),
				"r":maxf(8.,scale*.85+2.),"focus":hovered==j})
	visible=not marks.is_empty()
	if visible:
		queue_redraw()
		glyphs.queue_redraw()

func _draw():
	for m in marks:
		var radius:float=m.r+m.hull.x*1.22
		var corners:=PackedVector2Array()
		for uv:Vector2 in UVS: corners.append(m.p+(uv*2.-Vector2.ONE)*radius*Vector2(1.26,1.))
		draw_primitive(corners,PackedColorArray([Color.WHITE]),PackedVector2Array(UVS),null)

func draw_glyphs():
	for m in marks:
		var ink:=Color("ffdb85") if m.focus else Color("87faff")
		var at:Vector2=m.p
		if m.hull==Vector2.ZERO:
			glyphs.draw_circle(at,m.r*.53,Color("112830"))
			glyphs.draw_circle(at,m.r*.34,ink)
			continue
		var axis:Vector2=m.axis
		var along:Vector2=axis*maxf(m.hull.x,5.)*Vector2(1.,.5)
		var across:Vector2=axis.orthogonal()*maxf(m.hull.y,3.)*Vector2(1.,.5)
		var corners:=PackedVector2Array([at+along,at+along*.56+across,at-along+across,
			at-along-across,at+along*.56-across,at+along])
		glyphs.draw_colored_polygon(corners,Color("153747"))
		glyphs.draw_polyline(corners,ink,1.5)
		glyphs.draw_line(at,at+along*1.38,ink,2.)
