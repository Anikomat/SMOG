extends RefCounted
## Shells from outside the battlefield descend on a shared timeline.
## The ordinary projectile renderer retains splash and impact debris.
const Gun=preload("res://sim/offmap_artillery.gd")
const Shell=preload("res://view/shell_trace.gd")

static func descent(end:Vector2,axis:Vector2,left:float,zoom:float) -> Vector2:
	var u:=clampf(left/Gun.FLIGHT,0.,1.)
	var height:=clampf(775.*pow(zoom,.32),494.,1200.)
	return end+Vector2(-axis.x*.23*u,-u*(1.48-.48*u))*height

func draw(c,state:Dictionary):
	if state.due<0 or c.big_map or c.frame.tick>=state.end: return
	var t:float=c.frame.tick+clampf(c.interp,0.,1.)
	var at:Vector2=c.field.screen(state.target)
	var axis:Vector2=c.field.screen(state.origin).direction_to(at)
	for point:Vector3 in state.incoming:
		var dt:=point.z-t
		if dt<0. or dt>Gun.FLIGHT: continue
		var pos:Vector2=c.field.screen(Vector2(point.x,point.y))
		var zoom:float=c.field.scale_factor
		var head:=descent(pos,axis,dt,zoom)
		var dir:=head.direction_to(descent(pos,axis,dt-.08,zoom)) if dt>=.08 else descent(pos,axis,dt+.08,zoom).direction_to(head)
		Shell.draw(c,head,dir,false)
