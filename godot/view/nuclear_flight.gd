extends RefCounted
## The warning and re-entry cone share one immutable impact record.
## The visible segment is already in a steep terminal dive.
const Hud=preload("res://view/hud_layout.gd")
const Air=preload("res://view/air_display.gd")
const VIEW:=Rect2(Vector2.ZERO,Hud.FIELD)
const LIVERY:=[Color("68e9ff"),Color("ff7050")]
const OUTLINE:=Color("18232a")

class Arc:
	var end:Vector2
	var span:Vector2
	var lift:float

	func _init(field,state:Dictionary):
		var p:Vector2=state.source
		var zoom:float=field.scale_factor
		end=field.screen(state.target)
		var edge:Vector2=field.ground.position+Vector2(p.x-p.y,(p.x+p.y)*.5)*zoom-end
		lift=clampf(940.*pow(zoom,.22),755.,1310.)
		span=Vector2(signf(edge.x)*lift*.14,-lift)

	func point(t:float) -> Vector2:
		return end+span*(1.-pow(clampf(t,0.,1.),1.62))

func draw(c,state:Dictionary):
	if state.due<0 or state.impact>=0 or c.big_map: return
	var age:float=c.frame.tick+c.interp-state.start
	var t:=clampf(age/(state.due-state.start),0.,1.)
	var arc:=Arc.new(c.field,state)
	var head:=arc.point(t)
	var axis:=arc.point(t-.002).direction_to(head)
	var size:=clampf(.55+.60*sqrt(c.field.scale_factor),.77,2.65)
	var tint:Color=LIVERY[state.team]
	var exhaust:=head-axis*(14.*size)
	if VIEW.grow(155.*size).has_point(head): trail(c,arc,t,head,exhaust,size)
	if VIEW.grow(30.*size).has_point(head):
		vehicle(c,head,axis,size,tint,age)
	elif VIEW.has_point(arc.end):
		# When zoomed in on the target the vehicle itself is off camera
		# until late in the warning. Mark the actual incoming bearing.
		bearing(c,arc.end,head,tint)

func bearing(c,at:Vector2,source:Vector2,tint:Color):
	var dir:=at.direction_to(source)
	var side:=dir.orthogonal()
	var inset:=Rect2(21,90,Hud.FIELD.x-42,681)
	var origin:=at.clamp(inset.position,inset.end)
	var edge:=Vector2(inset.end.x if dir.x>0. else inset.position.x,inset.end.y if dir.y>0. else inset.position.y)
	var distance:=(edge-origin).abs()/dir.abs().max(Vector2(.0001,.0001))
	var p:=origin+dir*minf(distance.x,distance.y)
	for i in 2:
		for edge_side in [-1.,1.]:
			var tail:Vector2=p+side*edge_side*6.
			c.pixel_trace(p-dir*7.,tail,OUTLINE,4.)
			c.pixel_trace(p-dir*7.,tail,tint,2.)
		p-=dir*7.

func trail(c,arc:Arc,t:float,head:Vector2,exhaust:Vector2,z:float):
	var last:=exhaust
	var age:=t*40.
	for i in range(1,27):
		var pos:=arc.point(t-i*.008)
		if head.distance_to(pos)<14.*z: continue
		var f:=i/27.
		var axis:=pos.direction_to(last)
		var girth:=z*(1.-f)*(.82+.18*sin(age*4.2-i*1.27))
		pos+=axis.orthogonal()*(sin((age-i*.32)*1.84)*z*f*4.)
		var width:=axis.orthogonal()*girth
		c.draw_colored_polygon(PackedVector2Array([last+width*10.,last-width*10.,pos-width*9.,pos+width*9.]),Color(1.,.27,.08,(1.-f)*.28))
		c.pixel_trace(last,pos,Color(1.,.61,.23,(1.-f)*.87),maxf(1.,5.*girth))
		c.pixel_trace(last,pos,Color(1.,.94,.68,(1.-f)*.97),maxf(1.,2.*girth))
		last=pos

func vehicle(c,tip:Vector2,axis:Vector2,z:float,tint:Color,age:float):
	var up:=-axis*z
	var side:=axis.orthogonal()*z
	var shoulder:=tip+up*15.
	var hot:=tip+up*4.
	# Narrow ablating cone, luminous bow shock, two faceted wakes.
	for i in [3.,2.,1.]:
		c.draw_circle(hot,z*6.4*i,Color(1.,.36,.06,.105))
	for sign_side in [-1.,1.]:
		var s:Vector2=side*sign_side
		var wake:=shoulder+up*(17.+cos(age*3.1+sign_side)*4.)
		c.draw_colored_polygon(PackedVector2Array([tip-up*2.,shoulder+s*9.,wake+s*6.,shoulder]),Color("f05b23"))
		c.draw_colored_polygon(PackedVector2Array([tip,shoulder+s*7.,wake+s*2.,shoulder-s]),Color("ffc04e"))
		c.draw_colored_polygon(PackedVector2Array([tip+up*2.,shoulder+s*5.,shoulder]),Color("483635") if sign_side<0 else Color("c9ac88"))
		c.pixel_trace(tip,shoulder+s*6.,Color("fff1a3"),maxf(1.,1.65*z))
	c.pixel_trace(shoulder-side*4.,shoulder+side*4.,tint,1.6*z)
	c.draw_circle(tip,2.4*z,Color("fffcdf"))
