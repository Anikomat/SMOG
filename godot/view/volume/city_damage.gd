extends RefCounted
## Fractured slabs share a coarse silhouette between zoom levels. Stable
## per-model seeds keep the same wreck at all frame rates and on re-entry.
const ASH:=Color("35312c")
const SLAB:=Color("938773")
const RUST:=Color("724938")
const STEEL:=Color("433f39")

# A tipped wedge of broken masonry. Height varies across the sheared top.
static func piece(m,at:Vector3,span:Vector2,yaw:float,rise:float,tint:Color,simple:=false):
	var f:=Vector3(cos(yaw),0,sin(yaw))*span.x
	var s:=Vector3(-sin(yaw),0,cos(yaw))*span.y
	var a:=at-f-s
	var b:=at+f-s*.61
	var c:=at+f*.72+s
	var d:=at-f*.84+s*.81
	var u:=Vector3.UP*rise
	if simple:
		var top:=at+u+f*.28
		m.triangle(a,b,top,tint)
		m.triangle(b,c,top,tint.darkened(.18))
		m.triangle(c,d,top,tint)
		m.triangle(d,a,top,tint.darkened(.27))
		return
	var ta:=a+u*.22
	var tb:=b+u*.63
	var tc:=c+u
	var td:=d+u*.58
	m.quad(a,b,tb,ta,tint.darkened(.28))
	m.quad(b,c,tc,tb,tint.darkened(.21))
	m.quad(c,d,td,tc,tint.darkened(.37))
	m.quad(d,a,ta,td,tint.darkened(.22))
	m.triangle(ta,tb,tc,tint)
	m.triangle(ta,tc,td,tint.darkened(.1))

# Scorched, uneven floor plates. No coincident debris decal planes.
static func patch(m,rng:RandomNumberGenerator,at:Vector3,span:Vector2,tint:Color):
	var n:=13
	var first:=at+Vector3.RIGHT*span.x
	var last:=first
	for i in range(1,n+1):
		var theta:=TAU*i/n
		var p:=first if i==n else at+Vector3(cos(theta)*span.x,0.,sin(theta)*span.y)*rng.randf_range(.65,1.)
		m.triangle(at,last,p,tint.darkened(rng.randf()*.14))
		last=p

# A shell lost its roof. Keep a few lengths of exposed lintel and scatter
# the rest on the floor below, within the dimensions of the actual breach.
static func breach(m,at:Vector3,span:Vector2,tint:Color,near:bool,key:int,relief:=1.):
	var rng:=RandomNumberGenerator.new()
	rng.seed=6013+key*301
	patch(m,rng,at+Vector3.UP*.003,span,ASH)
	var pigment:=[tint.darkened(.32),SLAB,Color("686054"),tint.darkened(.47),STEEL]
	for i in (22 if near else 5):
		var angle:=rng.randf_range(-PI,PI)
		var distance:=rng.randf_range(.38,.87)
		var v:=Vector2.from_angle(angle)*span*distance
		var size:=rng.randf_range(.018,.039) if i>4 else rng.randf_range(.036,.071)
		var width:=size*rng.randf_range(.22,.62)
		var height:=rng.randf_range(.41,1.08)*size*relief
		piece(m,at+Vector3(v.x,.004,v.y),Vector2(size,width),angle+1.14,height,pigment[i%5],not near)
	if near:
		for i in 3:
			var x:=span.x*(-.43+.32*i)
			var z:=span.y*(.32-.31*i)
			piece(m,at+Vector3(x,.004,z),Vector2(minf(.155,span.x*.55),.009),rng.randf_range(-.8,.8),(.09-.02*i)*relief,STEEL if i else RUST)

static func ruins(m,wall:Color,finish:int,near:bool,family:int):
	var rng:=RandomNumberGenerator.new()
	rng.seed=42593+family*1397+finish*479
	var tall:=family==7
	var rise:=.44 if tall else 1.
	var aspect:=.54 if family in [1,4,6] else .92
	var floor:=.014
	m.box(0,0,0,.948,.908,floor,Color("4d4941"))
	# The footprint is still readable through ash and exposed aggregate.
	patch(m,rng,Vector3(-.15,floor+.001,0),Vector2(.345,.471),Color("292825"))
	patch(m,rng,Vector3(.20,floor+.002,.02),Vector2(.279,.381),Color("393532"))
	var col:=wall.darkened(.34)
	var pigment:=[SLAB,col,Color("676054"),Color("706353"),col.darkened(.18),Color("554e44")]
	# Broken masonry along two former walls, never a bright, intact frame.
	var side:=1. if finish==1 else -1.
	for i in 7:
		var length:=rng.randf_range(.037,.107)
		var to_side:=i>3
		var p:=Vector3(side*.423,floor,-.30+(i-4)*.227) if to_side else Vector3(-.32+.207*i,floor,-.406)
		var h:=rng.randf_range(.057,.181)*rise
		piece(m,p,Vector2(length,.022),(.5*PI if to_side else 0.)+rng.randf_range(-.055,.055),h,col,not near)
	# Place the major pile first so distant and near instances agree.
	for i in (82 if near else 27):
		var theta:=rng.randf_range(-PI,PI)
		var radius:=sqrt(rng.randf())
		var p:=Vector3(.375*radius*cos(theta),floor+.002,.329*radius*sin(theta))
		var size:=rng.randf_range(.054,.109) if i<27 else rng.randf_range(.015,.059)
		var span:=Vector2(size*aspect,size*rng.randf_range(.30,.72))
		var h:float=size*(1.85-radius*.95)*rise
		piece(m,p,span,rng.randf_range(-PI,PI),h,pigment[i%6],not near)
	# Girders and splintered joists follow the pile rather than a tile grid.
	rng.seed+=923
	for i in (11 if near else 4):
		var offset:=Vector3(rng.randf_range(-.31,.31),floor+.009,rng.randf_range(-.28,.28))
		var length:=rng.randf_range(.082,.176)
		piece(m,offset,Vector2(length*aspect,.009),rng.randf_range(-PI,PI),rng.randf_range(.086,.166)*rise,STEEL if i%3 else RUST,not near)
