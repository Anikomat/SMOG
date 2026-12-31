extends RefCounted
## Cartographic ticks use world metres. The inset uses the same map axes,
## with the camera frustum clipped *before* any coordinate clamping.
const Pace=preload("res://sim/pace.gd")
const Hud=preload("res://view/hud_layout.gd")
const VIEW:=Hud.VIEW
const OUTLINE:=Color("386274")
const STEEL:=Color("122f3c")
const EDGE:=Color("648f95")
const INK:=Color("06161f")
const BRASS:=Color("dcb674")
var cached:=PackedVector2Array()
var locator:=PackedVector2Array()
var focus:=Vector2.ZERO
var anchor:=Vector2.INF
var scale:=-1.
var last_impacts:=-1
var veil:ColorRect
var material:ShaderMaterial

func haze(c):
	var climate:Dictionary=c.frame.environment.climate
	var dust:float=climate.get("dust",0.)
	if dust<=0.:
		if is_instance_valid(veil): veil.visible=false
		return
	if not is_instance_valid(veil):
		veil=ColorRect.new()
		veil.size=Hud.FIELD
		veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
		material=ShaderMaterial.new()
		material.shader=preload("res://view/dust_haze.gdshader")
		material.set_shader_parameter("viewport",Hud.FIELD)
		veil.material=material
		c.field.add_child(veil)
	veil.visible=true
	material.set_shader_parameter("extent",float(c.extent))
	material.set_shader_parameter("origin",c.field.ground.position)
	material.set_shader_parameter("zoom",c.field.scale_factor*c.field.view_sign)
	material.set_shader_parameter("density",dust)
	material.set_shader_parameter("wind",climate.drift)


static func world_at(field,p:Vector2) -> Vector2:
	# Project the actual terrain lift back onto the UNbounded camera ray.
	# The ordinary mouse picker intentionally snaps sky to the nearest bank.
	var q:Vector2=(p-field.ground.position)/field.scale_factor
	var flat:=Vector2(q.y+q.x*.5,q.y-q.x*.5)
	var lift:float=field.floor_map.lift(field.contact(q))
	return (flat+Vector2.ONE*lift)*field.view_sign

static func footprint(field) -> PackedVector2Array:
	var v:=VIEW
	var screen:=[v.position,Vector2(v.end.x,v.position.y),v.end,Vector2(v.position.x,v.end.y)]
	var window:=PackedVector2Array()
	var edge:=float(field.extent)
	var bounds:=PackedVector2Array([Vector2.ZERO,Vector2(edge,0),Vector2(edge,edge),Vector2(0,edge)])
	for i in 4:
		for j in 12:
			var p:Vector2=screen[i].lerp(screen[(i+1)%4],j/12.)
			window.append(world_at(field,p))
	var pieces:=Geometry2D.intersect_polygons(bounds,window)
	var best:=PackedVector2Array()
	for section in pieces:
		if section.size()>best.size(): best=section
	return best

func inset(c):
	var f=c.field
	var r:Rect2=c.radar
	if anchor!=f.ground.position or scale!=f.scale_factor or last_impacts!=f.floor_map.craters.size():
		anchor=f.ground.position
		scale=f.scale_factor
		last_impacts=f.floor_map.craters.size()
		cached=footprint(f)
	locator.clear()
	if cached.is_empty(): return
	var target:Vector2=(r.position+f.chart_point(f.world(VIEW.get_center()))*r.size/c.extent).clamp(r.position+Vector2.ONE,r.end-Vector2.ONE)
	var bounds:=Rect2(target,Vector2.ZERO)
	var loop:=PackedVector2Array()
	for p in cached:
		var q:Vector2=(r.position+f.chart_point(p)*r.size/c.extent).clamp(r.position+Vector2.ONE,r.end-Vector2.ONE)
		bounds=bounds.expand(q)
		if loop.is_empty() or q.distance_squared_to(loop[-1])>.01: loop.append(q)
	# Place the fill and dark backing under the symbols, the single-pixel
	# outline above. Groups can otherwise mask the whole rim during combat.
	locator=loop.duplicate()
	if locator.size()>=3: locator.append(locator[0])
	if maxf(bounds.size.x,bounds.size.y)<16. or loop.size()<3:
		focus=target.round()
		return
	focus=Vector2.INF
	if Geometry2D.triangulate_polygon(loop).size()>0:
		c.draw_colored_polygon(loop,Color(.55,.86,1.,.085))
	c.pixel_path(locator,INK,3)
	if r.grow(-4).has_point(target):
		for axis in [Vector2.RIGHT,Vector2.DOWN]:
			c.pixel_trace(target-3.*axis,target+3.*axis,c.GOLD,1)

func foreground(c):
	if locator.is_empty(): return
	var ink:=Color("d9eee1")
	if locator.size()>1: c.pixel_path(locator,ink,1)
	if not focus.is_finite(): return
	c.pixel_block(Rect2(focus,Vector2.ONE),ink)
	# Detached sight marks help find even a one-pixel view without
	# exaggerating the extent of the ground visible on screen.
	var reach:=0.
	for p in locator: reach=maxf(reach,focus.distance_to(p))
	var gap:=maxf(4.,ceilf(reach)+2.)
	var inner:Rect2=c.radar.grow(-1.)
	for dir in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		var a:Vector2=focus+dir*gap
		var b:Vector2=a+dir*2.
		if not inner.has_point(a) or not inner.has_point(b): continue
		c.pixel_trace(a,b,INK,3)
		c.pixel_trace(a,b,ink,1)

# Clip markers at the chart boundary. Clamping their positions instead would
# give a false impression that a full blast circle fits in a corner.
static func circle(c,at:Vector2,radius:float,ink:Color,width:=1):
	var chart:Rect2=c.radar.grow(-width)
	var last:=at+Vector2.RIGHT*radius
	var n:=clampi(ceili(radius*2.),20,96)
	for i in range(1,n+1):
		var p:=at+Vector2.from_angle(TAU*i/n)*radius
		if chart.has_point(p) and chart.has_point(last): c.pixel_trace(last,p,ink,width)
		last=p

static func perimeter(c):
	var f=c.field
	var box:=VIEW.grow(30)
	var extent:=float(f.extent)
	var total:=Pace.metres(extent)
	var corners:=[Vector2.ZERO,Vector2(extent,0),Vector2(extent,extent),Vector2(0,extent)]
	var occupied:Array[Rect2]=[]
	if not c.air_mode and not c.frame.deathmatch:
		for gates in c.session.data.entries:
			for gate in gates:
				var pin:Vector2=f.screen(Vector2(gate[0],gate[1]))
				occupied.append(Rect2(pin-Vector2(16,16),Vector2(32,32)))
	var km:=500.
	var resolution:float=f.scale_factor*sqrt(1.25)/Pace.METRES
	for interval in [10.,20.,50.,100.,200.,500.,1000.,2000.,5000.]:
		km=interval
		if km*resolution>=57.: break
	var tick:=km/5.
	for k in 4:
		var start:Vector2=corners[k]
		var finish:Vector2=corners[(k+1)%4]
		var p:Vector2=f.screen(start)
		var q:Vector2=f.screen(finish)
		if not Rect2(p,q-p).abs().grow(32.).intersects(box): continue
		var along:=p.direction_to(q)
		var normal:=along.orthogonal()
		var distance:=p.distance_to(q)
		if distance<1.: continue
		var center:float=(box.get_center()-p).dot(along)
		var margin:=box.size.length()*.58
		var lo:=maxi(0,floori((center-margin)*total/distance/tick)-1)
		var hi:=mini(ceili(total/tick),ceili((center+margin)*total/distance/tick)+1)
		var prev:=Vector2.INF
		for i in range(lo,hi+1):
			var metres:=minf(i*tick,total)
			var pos:Vector2=f.screen(start.lerp(finish,metres/total))
			if not box.grow(60.).has_point(pos):
				prev=pos
				continue
			if prev.is_finite():
				var n:=normal*9.
				c.draw_colored_polygon(PackedVector2Array([prev,pos,pos+n,prev+n]),STEEL if i%10<5 else INK)
				c.pixel_trace(prev,pos,EDGE)
				c.pixel_trace(prev+n,pos+n,OUTLINE)
				if i%10<5: c.pixel_trace(prev+n*.69,pos+n*.69,Color("305058"),2)
			prev=pos
			var major:=i%5==0
			var ink:=BRASS if major else EDGE
			c.pixel_trace(pos+normal*2.,pos+normal*(12. if major else 5.),ink,2 if major else 1)
			if not major or not i or metres>=total-.01: continue
			var at:=pos+normal*23.
			if not VIEW.grow(-12.).has_point(at): continue
			var value:=metres if k<2 else total-metres
			var label:=("%02d km"%roundi(value*.001) if km>=1000. else "%d m"%roundi(value))
			var w:float=c.font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
			var rect:=Rect2(at-Vector2(w*.5+2.,8.),Vector2(w+4.,16.))
			if not VIEW.encloses(rect): continue
			var blocked:=false
			for obj in occupied:
				if obj.intersects(rect):
					blocked=true
					break
			if not blocked:
				c.label(at.x-w*.5,at.y+4,label,Color("9fbfc0"),12)
				occupied.append(rect)
		if box.has_point(p):
			c.pixel_block(Rect2(p-Vector2(4,4),Vector2(9,9)),INK)
			c.pixel_block(Rect2(p-Vector2(3,3),Vector2(7,7)),BRASS,false)
			c.pixel_block(Rect2(p-Vector2.ONE,Vector2(3,3)),BRASS)
