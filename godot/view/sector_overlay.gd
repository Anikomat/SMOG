extends RefCounted
## Project once per terrain revision. Camera moves only transform cached paths.
const Battle=preload("res://sim/battle.gd")
const Hud=preload("res://view/hud_layout.gd")
const INK:=Color("07121a")
const TINT:=[Color("78caff"),Color("ff8977"),Color("ffda83")]
var source:Battle.Sectors
var basis:=0.
var revision:=-1
var plots:Dictionary={}

class Plot:
	var line:=PackedVector2Array()
	var box:Rect2
	var center:Vector2
	var interior:=PackedVector2Array()
	var label_at:Vector2
	var span:=0.
	func _init(f,shape:PackedVector2Array,at:Vector2):
		center=f.project(at)
		box=Rect2(center,Vector2.ZERO)
		# Sample along long edges, including the bends over road embankments.
		for i in shape.size():
			var a:=shape[i-1]
			var b:=shape[i]
			var count:=maxi(1,ceili(a.distance_to(b)/20.))
			for j in count:
				var q:Vector2=f.project(a.lerp(b,float(j)/count))
				line.append(q)
				box=box.expand(q)
		if not Geometry2D.triangulate_polygon(line).is_empty(): interior=line.duplicate()
		# Pick the widest leg near the middle of the projected block. A road
		# junction need not be at the visual centre of an asymmetric polygon.
		label_at=center
		var best:=-1.
		for t in [.5,.45,.55,.4,.6]:
			var y:float=box.position.y+box.size.y*t
			var crossings:=PackedFloat32Array()
			for i in line.size():
				var a:=line[i-1]
				var b:=line[i]
				if (a.y>y)!=(b.y>y): crossings.append(a.x+(y-a.y)*(b.x-a.x)/(b.y-a.y))
			crossings.sort()
			for i in range(1,crossings.size(),2):
				var size:=crossings[i]-crossings[i-1]
				var score:=size*(1.-absf(t-.5))
				if score>best:
					span=size
					best=score
					label_at=Vector2((crossings[i]+crossings[i-1])*.5,y)
		line.append(line[0])

func plot(f,origin:Vector2,shape:PackedVector2Array,center:Vector2) -> Plot:
	if not plots.has(origin):
		plots[origin]=Plot.new(f,shape,center)
	return plots[origin]

# Reuse the battle geometry on printed charts and the expanded radar.
static func chart(c,shape:PackedVector2Array,at:Vector2,ratio:float,color:Color,width:=1.):
	var line:=Transform2D(Vector2.RIGHT*ratio,Vector2.DOWN*ratio,at)*shape
	if not Geometry2D.triangulate_polygon(line).is_empty():
		c.draw_colored_polygon(line,Color(color,.18))
	line.append(line[0])
	c.draw_polyline(line,color,width,true)

static func opacity(z:float) -> float:
	return 1.-smoothstep(1.3,4.2,z)

static func outline(c,zone:Plot,tint:Color,alpha:float,strong:bool):
	var z:float=c.field.scale_factor
	var width:=2. if strong else 1.3
	c.draw_set_transform(c.field.ground.position,0.,Vector2.ONE*z)
	if not zone.interior.is_empty():
		c.draw_colored_polygon(zone.interior,Color(tint,alpha*(.18 if strong else .108)))
	c.draw_polyline(zone.line,Color(INK,alpha*.46),(width+1.6)/z,true)
	c.draw_polyline(zone.line,Color(tint,alpha*.87),width/z,true)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)

# Fixed strokes for the nine standard IDs stay legible when projected.
# Each pair is a pen coordinate on a 6 by 8 grid. A gap lifts the pen.
const LETTERS:={"A":"08204068 1555","B":"08005061635404 5465675808","C":"6150100107185867","D":"00406266480800","E":"60000868 0454","F":"600008 0454","G":"61501001071858676434","H":"0008 6068 0464","I":"0060 3038 0868"}
var glyphs:Dictionary={}

func _init():
	for key in LETTERS:
		glyphs[key]=[]
		for pen in LETTERS[key].split(" "):
			var path:=PackedVector2Array()
			for j in range(0,pen.length(),2):
				path.append(Vector2(int(pen[j])-3,int(pen[j+1])-4)*4.)
			glyphs[key].append(path)

func stamp(c,at:Vector2,text:String,scale:float,tint:Color,alpha:float):
	# A compressed, slightly oblique stencil. The shadow follows the lettering.
	var tilt:=smoothstep(1.,2.,scale)
	var x:=Vector2(1.,-.15*tilt)*scale
	var y:=Vector2(.15*tilt,1.-.15*tilt)*scale
	if glyphs.has(text):
		for shadow in [true,false]:
			var start:=at+Vector2(.5,1.)*scale if shadow else at
			c.draw_set_transform_matrix(Transform2D(x*.25,y*.25,start))
			for path in glyphs[text]:
				c.draw_polyline(path,Color(INK,alpha*.69) if shadow else Color(tint,alpha),5.6 if shadow else 4.3,true)
		c.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var offset:=Vector2(-.5*c.font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x,4.).round()
	c.draw_set_transform_matrix(Transform2D(x,y,at.round()))
	c.draw_string(c.font,offset+Vector2(1,1),text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color(INK,alpha*.78))
	c.draw_string(c.font,offset,text,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color(tint,alpha))
	c.draw_set_transform_matrix(Transform2D.IDENTITY)

static func progress(c,i:int,at:Vector2):
	var amount:int=c.frame.occupation[i]
	var disputed:bool=c.frame.presence[i]==3
	if not amount and not disputed: return
	var start:Vector2=(at-Vector2(20,0)).round()
	c.draw_rect(Rect2(start-Vector2.ONE,Vector2(42,5)),c.GOLD if disputed else INK)
	c.draw_rect(Rect2(start,Vector2(40,3)),INK)
	if amount:
		c.draw_rect(Rect2(start,Vector2(40.*absi(amount)/Battle.CAPTURE_SECONDS,3)),c.BLUE if amount>0 else c.RED)

func draw(c):
	var f=c.field
	var frame:Dictionary=c.frame
	var sectors:Battle.Sectors=c.session.sectors
	var z:float=f.scale_factor
	var mask:bool=c.support.choice==3
	var alpha:=opacity(z)*(.6 if c.air_mode else 1.)
	if source!=sectors or basis!=f.view_sign or revision!=f.map.craters.size():
		source=sectors
		basis=f.view_sign
		revision=f.map.craters.size()
		plots.clear()
	var view:=Rect2(-f.ground.position/z,Hud.FIELD/z)
	for i in frame.points.size():
		if not frame.point_masks[i]: continue
		var p:Vector2=frame.points[i]
		var zone:Plot=plots[p] if plots.has(p) else plot(f,p,Transform2D(0.,p)*sectors.outlines[i],p)
		if not zone.box.intersects(view): continue
		var at:Vector2=zone.label_at*z+f.ground.position
		var color:Color=TINT[frame.owner[i]]
		if alpha>0. or mask:
			outline(c,zone,c.GOLD if mask else color,1. if mask else alpha,mask or frame.presence[i]==3)
		var w:=zone.span*z
		var h:=zone.box.size.y*z
		# Ground stencils carry a tactical ID only, never a place name.
		var size:=clampf(minf(w/19.,h/19.),1.40,3.35)
		if alpha>0.: stamp(c,at,frame.point_ids[i],size,color.lightened(.09),alpha*.91)
		progress(c,i,at+Vector2(0,6.+size*5.))
	if c.air_mode or frame.deathmatch: return
	var selected:Dictionary=c.player()
	for s in 2:
		for j in 3:
			var a:Array=c.session.data.entries[s][j]
			var p:=Vector2(a[0],a[1])
			var shape:PackedVector2Array=sectors.gates[p]
			var center:=p.lerp(shape[2],.44)
			var zone:=plot(f,p,shape,center)
			if not zone.box.intersects(view): continue
			var active:bool=not s and not selected.is_empty() and selected.entry==p
			var hover:bool=not s and gate_hit(c,p)
			var ink:Color=c.GOLD if active else (TINT[1] if s else c.CYAN)
			var weight:=maxf(alpha,.76 if hover else 0.)
			if weight<=0.: continue
			outline(c,zone,ink,weight*.86,active or hover)
			var at:Vector2=zone.label_at*z+f.ground.position
			var wide:=zone.box.size.x*z
			var dir:Vector2=f.flat(shape[2]-p).normalized()
			var span:=clampf(wide*.115,4.,20.)
			var wing:=dir.orthogonal()*span*.75
			for k in 2:
				var nose:=at+dir*span*(.08+.86*k)
				var back:=nose-dir*span*.82
				var path:=PackedVector2Array([back-wing,nose,back+wing])
				var width:=clampf(span*.3,1.6,4.)
				c.draw_polyline(path,Color(INK,weight*.65),width+2.,true)
				c.draw_polyline(path,Color(ink,weight),width,true)

func gate_hit(c,entry:Vector2) -> bool:
	var local:Vector2=(c.cursor-c.field.ground.position)/c.field.scale_factor
	var zone:Plot=plots.get(entry)
	return zone!=null and zone.box.has_point(local) and Geometry2D.is_point_in_polygon(local,zone.line)

func gate_at(c) -> int:
	if c.air_mode or c.big_map or c.frame.deathmatch or source!=c.session.sectors: return -1
	for j in 3:
		var a:Array=c.session.data.entries[0][j]
		if gate_hit(c,Vector2(a[0],a[1])): return j
	return -1
