extends RefCounted
## Same palette and scale as a field gun round. Limit the on-screen size
## independently of the height of the arc, including at maximum zoom.
const VIEW:=Rect2(Vector2.ZERO,preload("res://view/hud_layout.gd").FIELD)
const HULL:=Color("322e2b")
const LIP:=Color("c8b599")
const SMOKE:=Color("d5d2bf")

static func draw(c,tip:Vector2,dir:Vector2,large:bool):
	if dir.is_zero_approx() or not VIEW.grow(42.).has_point(tip): return
	var k:=clampf((sqrt(c.field.scale_factor)-.45)/1.85,0.,1.)
	var length:=lerpf(6.,10.,k) if large else lerpf(3.,5.,k)
	var width:=roundf(lerpf(2.,3.,k) if large else lerpf(1.,2.,k))
	var base:=tip-dir*length
	var step:=dir*(lerpf(16.,27.,k) if large else lerpf(8.,16.,k))*.25
	for i in 4:
		c.pixel_trace(base-step*i,base-step*(i+1),Color(SMOKE,.65-.15*i),2. if large and i==0 else 1.)
	c.pixel_trace(base,tip,HULL,width)
	# A glint on one edge keeps a thin dark body readable against forest.
	c.pixel_trace(base+dir.orthogonal(),base+dir.orthogonal()+dir*length*.45,LIP,1.)
	c.pixel_block(Rect2(tip,Vector2.ONE),Color("ffc46c"))
