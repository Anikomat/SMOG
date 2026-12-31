extends RefCounted
## Steep terminal path between the published warning and the exact impact.
const Shell=preload("res://view/shell_trace.gd")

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
	Shell.draw(c,head,arc.span.normalized()*-1.,true)
