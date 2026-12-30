extends RefCounted
## Shells from outside the battlefield descend on a shared timeline.
## The ordinary projectile renderer retains splash and impact debris.
const Gun=preload("res://sim/offmap_artillery.gd")
const Hud=preload("res://view/hud_layout.gd")

static func descent(end:Vector2,axis:Vector2,left:float,zoom:float) -> Vector2:
	var u:=clampf(left/Gun.FLIGHT,0.,1.)
	var height:=clampf(775.*pow(zoom,.32),494.,1200.)
	return end+Vector2(-axis.x*.23*u,-u*(1.48-.48*u))*height

func draw(c,state:Dictionary):
	if state.due<0 or c.big_map or c.frame.tick>=state.end: return
	var t:float=c.frame.tick+clampf(c.interp,0.,1.)
	var ink:Color=c.GOLD if state.team==0 else c.RED
	var at:Vector2=c.field.screen(state.target)
	var axis:Vector2=c.field.screen(state.origin).direction_to(at)
	# Two travelling chevrons point from the friendly map edge into the area.
	var pulse:=fposmod(t,6.)/6.
	for j in 2:
		var head:=at-axis*(12.+(j+1.-pulse)*10.)
		var width:=4. if state.due>t else 3.
		for side:float in [-1.,1.]:
			var tail:=head-axis*width+axis.orthogonal()*side*width
			c.pixel_trace(tail,head,Color(ink,1.-.37*j),2)
	for point:Vector3 in state.incoming:
		var dt:=point.z-t
		if dt<0. or dt>Gun.FLIGHT: continue
		var pos:Vector2=c.field.screen(Vector2(point.x,point.y))
		var zoom:float=c.field.scale_factor
		var head:=descent(pos,axis,dt,zoom)
		if Rect2(Vector2.ZERO,Hud.FIELD).grow(48.).has_point(head):
			var size:=clampf(sqrt(zoom),.84,2.25)
			var dir:Vector2=descent(pos,axis,dt+.08,zoom).direction_to(head)
			for j in 5:
				var color:=Color(1.,.54+.078*j,.22,.61*(1.-j*.17))
				c.pixel_trace(head-dir*(j*6.*size),head-dir*((j+1)*6.*size),color,2.*size)
			c.pixel_trace(head-dir*(8.*size),head,Color("fff2b0"),1.28*size)
			c.pixel_trace(head-dir*(2.7*size),head,Color("402b27"),2.2*size)
			c.pixel_mark(head,2,Color("ffca63"))
		if dt>6.: continue
		var radius:=3.+dt*1.3
		var tint:=Color(ink,1.-.1*dt)
		for d in [Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP]:
			c.pixel_trace(pos+d*radius,pos+d*(radius+3.),tint,1)
