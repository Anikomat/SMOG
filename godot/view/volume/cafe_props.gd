extends RefCounted
## Pavement fittings. Local +Z faces the street.

const RED := Color("a64232")
const CREAM := Color("e1cb9c")
const IRON := Color("304e42")
const EDGE := Color("607966")
const WOOD := Color("70533a")
const LEAF := [Color("567342"), Color("67834a"), Color("49663a"), Color("738b51")]
const GLYPHS := {
	"Н":["101","101","111","101","101"], "О":["111","101","101","101","111"],
	"В":["110","101","110","101","110"], "С":["111","100","100","100","111"],
	"Т":["111","010","010","010","010"], "И":["101","101","111","101","101"],
	"М":["101","111","111","101","101"], "К":["101","101","110","101","101"],
	"А":["010","101","111","101","101"], "Р":["110","101","110","100","100"],
	"Е":["111","100","110","100","111"], "Д":["011","101","101","111","101"],
	"Я":["111","101","111","011","101"], "З":["111","001","111","001","111"],
	"Л":["011","101","101","101","101"], "Ь":["100","100","110","101","110"],
	"Ц":["101","101","101","111","001"], "Ы":["101","101","111","101","111"]
}

static func build(m, kind:int):
	match kind:
		0: cafe(m)
		1: news(m)
		2: tree(m)
		3: flowers(m)

static func radial(r:float, y:float, a:float) -> Vector3:
	return Vector3(r*cos(a),y,r*sin(a))

static func cafe(m):
	# Central pedestal and round enamel top.
	m.tube(Vector3(0,.02,0),Vector3(0,.09,0),.33,.28,IRON,10)
	m.tube(Vector3(0,.09,0),Vector3(0,.74,0),.065,.05,IRON,8)
	m.tube(Vector3(0,.72,0),Vector3(0,.79,0),.62,.62,WOOD,16)
	m.tube(Vector3(0,.79,0),Vector3(0,.815,0),.60,.60,CREAM,16)
	# Chairs face the table, each with a curved back and slender legs.
	for side:float in [-1.,1.]:
		var x := side*1.02
		m.box(x,.43,0,.47,.065,.47,RED)
		for dx:float in [-.18,.18]:
			for dz:float in [-.18,.18]:
				m.tube(Vector3(x+dx*1.15,.025,dz*1.15),Vector3(x+dx,.45,dz),.024,.024,IRON,5)
		var back := x+side*.21
		for z:float in [-.19,.19]:
			m.tube(Vector3(back,.43,z),Vector3(back+side*.05,.91,z),.025,.025,IRON,5)
		m.box(back+side*.035,.69,0,.052,.09,.43,RED)
		m.box(back+side*.05,.81,0,.052,.09,.43,RED)
	# Offset pole leaves the tabletop clear for the parasol mounting.
	m.tube(Vector3(0,.78,0),Vector3(0,2.91,0),.033,.027,IRON,7)
	for i in 12:
		var a := TAU*i/12
		var b := TAU*(i+1)/12
		var col:Color = CREAM if i%2==0 else RED
		var p := radial(1.62,2.40,a)
		var q := radial(1.62,2.40,b)
		var r := radial(.82,2.69,a)
		var s := radial(.82,2.69,b)
		m.face(Vector3(0,2.9,0),r,s,Vector3(0,2.9,0),col)
		m.face(r,p,q,s,col)
		m.face(p,p-Vector3.UP*.13,q-Vector3.UP*.13,q,col)
	m.tube(Vector3(0,2.88,0),Vector3(0,2.99,0),.055,.016,IRON,6)

static func lettering(m, word:String, x:float, y:float, z:float, size:float, col:Color):
	# Small block lettering on the front of the printed notice.
	for n in word.length():
		var rows:Array = GLYPHS.get(word[n], [])
		for j in rows.size():
			for k in 3:
				if rows[j][k] != "1": continue
				var l := x+(n*4+k)*size
				var t := y-j*size
				m.face(Vector3(l,t,z),Vector3(l+size,t,z),Vector3(l+size,t-size,z),Vector3(l,t-size,z),col)

static func news(m):
	m.tube(Vector3(0,.015,0),Vector3(0,.13,0),.56,.53,IRON,8)
	m.tube(Vector3(0,.13,0),Vector3(0,.22,0),.53,.43,EDGE,8)
	m.tube(Vector3(0,.22,0),Vector3(0,2.22,0),.43,.43,IRON,8)
	m.tube(Vector3(0,2.22,0),Vector3(0,2.31,0),.49,.53,EDGE,8)
	m.tube(Vector3(0,2.31,0),Vector3(0,2.55,0),.53,.17,IRON,8)
	m.tube(Vector3(0,2.55,0),Vector3(0,2.65,0),.12,.04,EDGE,6)
	# The display projects just beyond the octagonal column.
	m.box(0,.44,.396,.65,1.58,.055,EDGE)
	m.box(0,.49,.429,.56,1.48,.018,CREAM)
	m.box(0,1.70,.445,.51,.23,.014,RED)
	lettering(m,"НОВОСТИ",-.223,1.895,.455,.016,CREAM)
	lettering(m,"МОСКВА",-.215,1.60,.448,.017,IRON)
	m.box(0,1.02,.444,.46,.37,.012,Color("6e8c88"))
	# Illustration of a skyline on the poster.
	for i in 5:
		var h := .08 + float((i*3+2)%5)*.035
		m.box(-.18+i*.09,1.035,.454,.065,h,.009,IRON)
	for i in 4:
		m.box(0,.64+i*.075,.446,.43 if i%2==0 else .34,.014,.01,WOOD)
	# A second, smaller notice on the reverse.
	m.box(0,.55,-.416,.58,1.35,.045,EDGE)
	m.box(0,.61,-.444,.49,1.23,.018,CREAM)
	m.box(0,1.57,-.459,.43,.17,.014,RED)
	for i in 7:
		m.box(0,.76+i*.095,-.457,.39 if i%3 else .29,.015,.012,WOOD)

static func crown(m, center:Vector3, rx:float, ry:float, rz:float, seed:int):
	# Uneven, low-poly lobes overlap to produce a tapered deciduous silhouette.
	var rings:Array = []
	for j in 2:
		var ring:Array = []
		for i in 6:
			var a := TAU*(float(i)/6.0 + j*.065)
			var wobble := .86 + .065*float((i*7+j*3+seed*5)%5)
			var scale := .88 if j==0 else 1.0
			ring.append(center+Vector3(rx*cos(a)*wobble*scale,ry*(-.40 if j==0 else .38),rz*sin(a)*wobble*scale))
		rings.append(ring)
	for i in 6:
		var k := (i+1)%6
		var col:Color = LEAF[(seed+i/3)%4]
		m.face(center-Vector3.UP*ry,rings[0][k],rings[0][i],center-Vector3.UP*ry,col,32)
		m.face(rings[0][i],rings[0][k],rings[1][k],rings[1][i],col,32)
		m.face(rings[1][i],rings[1][k],center+Vector3.UP*ry,center+Vector3.UP*ry,LEAF[(seed+1)%4],32)

static func tree(m):
	# A square, flush iron grate with a central opening.
	m.box(0,-.06,0,1.54,.055,1.54,Color("4e5143"))
	for s:float in [-.73,.73]:
		m.box(s,0,0,.08,.035,1.54,IRON,38)
		m.box(0,0,s,1.40,.035,.08,IRON,38)
	for i in 9:
		var x := -.60+i*.15
		if absf(x)<.24:
			m.box(x,0,-.49,.034,.03,.43,EDGE,38)
			m.box(x,0,.49,.034,.03,.43,EDGE,38)
		else:
			m.box(x,0,0,.034,.03,1.37,EDGE,38)
	m.tube(Vector3(0,-.01,0),Vector3(.04,1.8,0),.17,.11,WOOD,7)
	m.tube(Vector3(.04,1.8,0),Vector3(.02,3.75,.04),.11,.047,WOOD,6)
	for i in 4:
		var a := TAU*i/4 + .3
		var end := radial(.96,3.55+(i%2)*.45,a)
		m.tube(Vector3(.04,2.05+i*.22,0),end,.068,.025,WOOD,5)
		crown(m,end+Vector3.UP*.35,.64,.78,.64,i)
	crown(m,Vector3(.02,4.67,.04),.78,.93,.76,2)

static func flowers(m):
	# A small green-painted flower stand with a striped pitched canopy.
	m.box(0,.08,0,1.88,.78,.88,IRON)
	m.box(0,.82,0,2.04,.075,1.02,WOOD)
	for x:float in [-.73,-.36,0.,.36,.73]:
		m.box(x,.19,.445,.29,.49,.025,EDGE)
	for x:float in [-.91,.91]:
		for z:float in [-.40,.40]:
			m.tube(Vector3(x,.87,z),Vector3(x,2.31,z),.028,.028,IRON,5)
	for i in 8:
		var l := -1.12+i*.28
		var r := l+.28
		var col:Color = CREAM if i%2==0 else EDGE
		m.face(Vector3(l,2.52,0),Vector3(r,2.52,0),Vector3(r,2.27,.67),Vector3(l,2.27,.67),col)
		m.face(Vector3(l,2.27,-.67),Vector3(r,2.27,-.67),Vector3(r,2.52,0),Vector3(l,2.52,0),col)
		m.face(Vector3(l,2.27,.67),Vector3(r,2.27,.67),Vector3(r,2.15,.67),Vector3(l,2.15,.67),col)
	m.box(0,1.83,.435,.76,.25,.04,IRON)
	lettering(m,"ЦВЕТЫ",-.30,2.035,.459,.026,CREAM)
	for j in 3:
		var x := -.62+j*.62
		m.tube(Vector3(x,.90,0),Vector3(x,1.20,0),.115,.16,EDGE,6)
		for i in 4:
			var a := TAU*i/4+j*.5
			var p := Vector3(x+cos(a)*.13,1.45+float((i+j)%3)*.07,sin(a)*.13)
			m.tube(Vector3(x,1.12,0),p,.012,.009,LEAF[1],4)
			var col:Color = [RED,Color("d8a64e"),Color("bd819a")][j]
			for k in 5:
				var t := TAU*k/5
				var u := TAU*(k+1)/5
				m.face(p+Vector3.UP*.05,p+Vector3(cos(t)*.082,.018,sin(t)*.082),p+Vector3(cos(u)*.082,.018,sin(u)*.082),p+Vector3.UP*.05,col)
