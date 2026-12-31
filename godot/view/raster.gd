extends Node2D

# All overlays share nearest-sampled bitmap stamps. Cache only bounded sizes.
const FlagLayout=preload("res://view/hud_layout.gd")
const STRIKE_RADIUS:=9
var _white: ImageTexture
var _marks := {}
var _strokes := {}
var _disc: ImageTexture

func _init():
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var im := Image.create(1,1,false,Image.FORMAT_RGBA8)
	im.fill(Color.WHITE)
	_white = ImageTexture.create_from_image(im)
	for radius in [2,3,6,STRIKE_RADIUS]+range(FlagLayout.FLAG_MIN,FlagLayout.FLAG_MAX+1):
		var n: int = radius*2+1
		im = Image.create(n,n,false,Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var dx := absi(x-radius)
				var dy := absi(y-radius)
				if radius>=FlagLayout.FLAG_MIN:
					var inset:int=radius-dx-dy
					if inset<0: continue
					var tone := Color("151d1d") if inset>3 else Color.WHITE
					if inset==0 or inset==4: tone=Color("0a1010")
					elif inset==3: tone=Color("938b73")
					elif inset>4 and y%3==1: tone=Color("252c2e")
					im.set_pixel(x,y,tone)
				elif radius==STRIKE_RADIUS:
					# Keep the target itself visible. Dark rims survive both
					# bright sand and dark terrain under the CRT mask.
					var outer:=maxi(dx,dy)
					var inner:=mini(dx,dy)
					if outer==8 and inner>=4:
						im.set_pixel(x,y,Color.WHITE)
					elif outer>=7 and inner>=3:
						im.set_pixel(x,y,Color("12191e"))
					elif inner==0 and outer>=4:
						im.set_pixel(x,y,Color.WHITE)
					elif inner<=1 and outer>=3:
						im.set_pixel(x,y,Color("12191e"))
				elif radius==6:
					if (dx<=1 and dy>=3) or (dy<=1 and dx>=3) or (dx==3 and dy==3):
						im.set_pixel(x,y,Color.WHITE)
				elif dx+dy<=radius+1:
					im.set_pixel(x,y,Color.WHITE)
		_marks[radius]=ImageTexture.create_from_image(im)

func pixel_mark(p: Vector2,radius: int,col: Color):
	draw_texture(_marks[radius],p.round()-Vector2.ONE*radius,col)

func pixel_block(r: Rect2,col: Color,filled:=true,thickness:=1):
	var size := r.size.round()
	if size.x<1 or size.y<1: return
	var pos := r.position.round()
	if filled:
		draw_texture_rect(_white,Rect2(pos,size),false,col)
	else:
		var dx := Vector2(size.x-thickness,0)
		var dy := Vector2(0,size.y-thickness)
		for anchor in [pos,pos+dx]:
			draw_texture_rect(_white,Rect2(anchor,Vector2(thickness,size.y)),false,col)
		for anchor in [pos,pos+dy]:
			draw_texture_rect(_white,Rect2(anchor,Vector2(size.x,thickness)),false,col)

func pixel_trace(a: Vector2,b: Vector2,col: Color,weight:=1.0,dash:=0):
	var delta := b-a
	var count := maxi(1,ceili(maxf(absf(delta.x),absf(delta.y))))
	var step := 32 if not dash else dash*2
	var w := clampi(roundi(weight),1,6)
	if not dash and (absf(delta.x)<.5 or absf(delta.y)<.5):
		pixel_block(Rect2(a.min(b)-Vector2.ONE*floorf(w*.5),delta.abs()+Vector2.ONE*w),col)
		return
	for i in range(0,count,step):
		var start := (a+delta*(float(i)/count)).round()
		if start.x< -40 or start.x>1480 or start.y< -40 or start.y>940: continue
		var end := (a+delta*minf(1.0,float(i+(dash if dash else step))/count)).round()
		var d := Vector2i(end-start)
		var key := Vector3i(d.x,d.y,w)
		if not _strokes.has(key):
			var im := Image.create(absi(d.x)+w,absi(d.y)+w,false,Image.FORMAT_RGBA8)
			var n := maxi(1,maxi(absi(d.x),absi(d.y)))
			for j in n+1:
				var xy := Vector2i((Vector2(d)*float(j)/n).round())-d.min(Vector2i.ZERO)
				im.fill_rect(Rect2i(xy,Vector2i(w,w)),Color.WHITE)
			if _strokes.size()>=1024: _strokes.erase(_strokes.keys()[0])
			_strokes[key]=ImageTexture.create_from_image(im)
		draw_texture(_strokes[key],start.min(end)-Vector2.ONE*floorf(w*.5),col)

func pixel_path(points: PackedVector2Array,col: Color,w: int):
	for i in range(1,points.size()):
		pixel_trace(points[i-1],points[i],col,w)

func pixel_zone(at: Vector2,radii: Vector2,color: Color,shaded:=true):
	if not Rect2(at-radii,radii*2).intersects(Rect2(0,0,1440,900)): return
	# Keep the strokes at bitmap pitch. Stretching a hatched stamp over the
	# entire objective puts thick scanlines through the troops at high zoom.
	var tint:=.095*(1.-smoothstep(60.,330.,radii.x))
	if shaded and tint>.002:
		if not _disc:
			var im:=Image.create(257,257,false,Image.FORMAT_RGBA8)
			for y in range(-128,129):
				var half:=roundi(sqrt(16384.-y*y))
				im.fill_rect(Rect2i(128-half,y+128,2*half+1,1),Color.WHITE)
			_disc=ImageTexture.create_from_image(im)
		draw_texture_rect(_disc,Rect2((at-radii).round(),radii.round()*2+Vector2.ONE),false,Color(color,color.a*tint))
	# Anchor dashes to the world, with short cached 1-pixel bitmap strokes
	# along each arc. At most three strokes per dash at maximum zoom.
	var count:=24 if shaded else 16
	var step:=TAU/count
	var pieces:=clampi(ceili(sqrt(radii.x)*step*.23),1,4)
	for i in count:
		var a:=at+radii*Vector2.from_angle(i*step)
		for j in pieces:
			var b:=at+radii*Vector2.from_angle((i+.46*(j+1)/pieces)*step)
			pixel_trace(a,b,color)
			a=b

