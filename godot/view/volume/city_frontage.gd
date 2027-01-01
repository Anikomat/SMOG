extends RefCounted
## Attached apartment houses with shops at street level. Local +Z is the street.
## The shell reaches both party walls at X = +/-0.5.

const Damage=preload("res://view/volume/city_damage.gd")
const WALLS:=[Color("d4bc91"),Color("a9b9a2"),Color("ad745d"),Color("c6a48a"),Color("b4b9b1"),Color("d3c5a8")]
const TRIMS:=[Color("eee0bd"),Color("d5d4bc"),Color("d6ac89"),Color("e0cbb0"),Color("8c9994"),Color("a49a85")]
const PLINTHS:=[Color("81705e"),Color("65776c"),Color("78594c"),Color("776b60"),Color("747b78"),Color("918779")]
const ENAMELS:=[Color("416963"),Color("805345"),Color("4c6473"),Color("596d49"),Color("724c40"),Color("52666a")]
const ROOF:=Color("626b66")
const METAL:=Color("78827b")
const DARK:=Color("353c3a")
const GLASS:=Color("435b60")
const LETTER:=Color("ede0ba")
const WORDS:=["ХЛЕБ","АПТЕКА","КНИГИ","КАФЕ","ПРОДУКТЫ","ОПТИКА"]

static func build(m, floors:int, finish:int, state:int, near:bool):
	var f:=clampi(finish-1,0,5)
	var wall:Color=WALLS[f]
	var trim:Color=TRIMS[f]
	var base:Color=PLINTHS[f]
	var enamel:Color=ENAMELS[f]
	if state==3:
		Damage.ruins(m,wall,f,near,12)
		return
	if state>0:
		var soot:=.15 if state==1 else .31
		wall=wall.darkened(soot)
		trim=trim.darkened(soot)
		base=base.darkened(soot)
		enamel=enamel.darkened(soot)
	var levels:=clampi(floors,5,8)
	var ground:float=clampf(3.92/m.metres.y,.154,.274)
	var roof:=.862
	var rise:=(roof-ground)/float(levels-1)
	# A local collapse takes out the top corner of two floors.
	var cut:=roof-2.*rise
	m.box(0,0,-.012,1.,.836,.066,base)
	if state==2:
		m.box(0,0,.054,1.,.828,cut-.054,wall)
		m.box(-.196,0,cut,.608,.828,roof-cut,wall)
		m.box(.441,0,cut,.118,.828,roof-cut,wall)
		m.box(.245,-.31,cut,.274,.208,roof-cut,wall)
		# Exposed floor plate in the missing rooms.
		m.box(.245,.094,cut,.27,.618,.016,base)
		if near:
			for j in 5:
				Damage.piece(m,Vector3(.14+j*.049,cut+.017,.28-float(j%3)*.095),Vector2(.025,.043),j*.8,.025+float(j%2)*.015,base)
	else:
		m.box(0,0,.054,1.,.828,roof-.054,wall)
	# Tile or cut stone at the commercial level.
	m.box(0,0,.054,.999,.832,ground-.054,base)
	m.box(0,0,ground-.012,1.,.846,.018,trim)
	_shops(m,f,state,near,base,enamel,trim,ground)
	for j in range(levels-1):
		var y:=ground+j*rise
		var absent:=state==2 and y>=cut-.001
		if near and not absent:
			_masonry(m,f,y,rise,wall,trim)
		# The continuous belt courses stop at the collapse.
		if f in [0,1,3,5] or j==levels-2:
			if absent:
				m.box(-.196,0,y,.608,.839,.007,trim)
				m.box(.441,0,y,.118,.839,.007,trim)
			else:
				m.box(0,0,y,1.,.839,.007,trim)
		for i in 10:
			var x:float=-.45+(i+.5)*.09
			if absent and x>.108 and x<.382: continue
			_window(m,x,y,rise,i,j,f,state,near,trim,enamel)
		# Courtyard windows and service access.
		var rear_count:=8 if near else 5
		for i in rear_count:
			var x:float=-.44+(i+.5)*.88/float(rear_count)
			if absent and x>.108 and x<.382: continue
			var broken:=state>0 and (i*7+j*3+f)%9<state
			m.panel(Vector3.FORWARD,.415,x-.025,x+.025,y+rise*.20,y+rise*.79,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				m.panel(Vector3.FORWARD,.417,x-.030,x+.030,y+rise*.17,y+rise*.20,trim)
	# Fire walls are largely blank where the next house abuts.
	for n:Vector3 in [Vector3.LEFT,Vector3.RIGHT]:
		if near and f in [2,3,4]:
			for j in range(1,levels):
				var y:=ground+(j-1)*rise
				m.panel(n,.5005,-.31,.30,y,y+.004,base)
	m.panel(Vector3.FORWARD,.416,-.10,.10,.055,.158,DARK)
	if near:
		m.panel(Vector3.FORWARD,.418,-.004,.004,.06,.15,METAL)
		m.panel(Vector3.FORWARD,.418,-.09,.09,.13,.137,METAL)
	_roof(m,roof,f,state,near,trim,base)

static func _masonry(m,f:int,y:float,rise:float,wall:Color,trim:Color):
	# Brick courses, plaster pilasters and panel joints distinguish the finishes.
	if f==2 or f==3:
		var mortar:=wall.lightened(.13) if f==2 else wall.darkened(.13)
		for i in 10:
			var x:float=-.45+i*.09
			for k in 2:
				var yy:=y+rise*(.19+k*.45)
				_face(m,x-.009,x+.009,yy,yy+.0015,.4147,mortar)
		if f==2:
			_face(m,-.495,.495,y+rise*.88,y+rise*.895,.4147,mortar)
	elif f in [0,1,5]:
		for x:float in [-.486,-.27,0.,.27,.486]:
			_face(m,x-.003,x+.003,y+.009,y+rise-.008,.415,trim.darkened(.10))
	elif f==4:
		for i in range(11):
			var x:float=-.45+i*.09
			_face(m,x-.0012,x+.0012,y+.008,y+rise-.005,.415,wall.darkened(.24))

# The front coordinate x increases from left to right when seen from the street.
static func _face(m,x0:float,x1:float,y0:float,y1:float,z:float,c:Color,mat:=35):
	m.panel(Vector3.BACK,z,-x1,-x0,y0,y1,c,mat)

static func _window(m,x:float,y:float,rise:float,i:int,j:int,f:int,state:int,near:bool,trim:Color,enamel:Color):
	var w:=.025 if f in [0,1,2] else .031
	var bottom:=y+rise*.22
	var top:=y+rise*.80
	var broken:=state>0 and ((i*11+j*7+f*3)%13<state*2)
	if near:
		_face(m,x-w-.004,x+w+.004,bottom-.005,top+.005,.415,trim)
	_face(m,x-w,x+w,bottom,top,.417,DARK if broken else GLASS,35 if broken else m.WINDOW)
	if near:
		if not broken:
			_face(m,x-.0013,x+.0013,bottom,top,.419,trim)
			_face(m,x-w,x+w,top-rise*.15,top-rise*.15+.003,.419,trim)
		_face(m,x-w-.006,x+w+.006,bottom-.006,bottom-.001,.428,trim)
		if f in [0,1] and j==0:
			_face(m,x-w-.007,x+w+.007,top+.005,top+.011,.426,trim)
	# Balconies on alternating vertical stacks, with a slab and iron rail.
	if f in [0,2,3,5] and i%3==1 and j>0 and not broken:
		var deck:=bottom-.012
		if near:
			m.box(x,.440,deck,.077,.060,.007,trim)
		else:
			m.quad(Vector3(x-.038,deck,.414),Vector3(x+.038,deck,.414),Vector3(x+.038,deck,.47),Vector3(x-.038,deck,.47),trim)
		_face(m,x-.037,x+.037,deck+.015,deck+rise*.24,.470,enamel)
		if near:
			_face(m,x-.039,x+.039,deck+rise*.25,deck+rise*.25+.003,.473,METAL)
			for k in 4:
				var bx:=x-.030+k*.020
				_face(m,bx-.001,bx+.001,deck+.006,deck+rise*.25,.472,METAL)

static func _shops(m,f:int,state:int,near:bool,base:Color,enamel:Color,trim:Color,ground:float):
	for s in 3:
		var first:int=m.vertices.size()
		var left:float=-.5+s/3.
		var right:=left+1./3.
		var mid:=(left+right)*.5
		# Framed fascia, with a painted enamel sign.
		_face(m,left+.012,right-.012,.161,.196,.420,enamel)
		if near and state<2:
			_sign(m,WORDS[(f+s*2)%6],mid,.166,.024,.284)
		elif state<2:
			_face(m,mid-.104,mid+.104,.173,.184,.422,LETTER)
		# Two display windows and an entrance beside them.
		var bounds:=[Vector2(left+.018,left+.097),Vector2(left+.105,left+.216),Vector2(left+.229,right-.019)]
		for b in 3:
			var span:Vector2=bounds[b]
			var bottom:=.025 if b==2 else .055
			if b==2:
				var w:float=minf(1.78/m.metres.x,span.y-span.x)
				span=Vector2(span.y-w,span.y)
				bottom=.154-2.17/m.metres.y*.205/ground
			var broken:=state>0 and (s*3+b+f)%4<state
			_face(m,span.x,span.y,bottom,.154,.419,DARK if broken else GLASS,35 if broken else m.WINDOW)
			if near:
				_face(m,span.x,span.y,bottom-.004,bottom,.421,trim)
				if not broken:
					_face(m,span.x,span.y,.135,.138,.421,enamel)
					if b!=2:
						_face(m,(span.x+span.y)*.5-.001,(span.x+span.y)*.5+.001,bottom,.154,.422,enamel)
					else:
						_face(m,span.x+.008,span.x+.012,.088,.106,.423,METAL)
		if state<2 and (s+f)%3!=1:
			# Sloping canvas canopy and a hanging valance.
			var x0:=left+.010
			var x1:=right-.010
			var a:=Vector3(x0,.158,.421)
			var b:=Vector3(x1,.158,.421)
			var c:=Vector3(x1,.145,.489)
			var d:=Vector3(x0,.145,.489)
			m.quad(a,b,c,d,enamel)
			m.quad(d,c,c-Vector3.UP*.006,d-Vector3.UP*.006,enamel)
			if near:
				for k in range(1,7):
					var x:=x0+(x1-x0)*k/7.
					m.quad(Vector3(x,.1583,.421),Vector3(x+.003,.1583,.421),Vector3(x+.003,.1453,.489),Vector3(x,.1453,.489),trim)
		for j in range(first,m.vertices.size()):
			m.vertices[j].y*=ground/.205
	if near:
		# Stone joints across the visible base course.
		for i in 20:
			var x:float=-.5+i*.05
			_face(m,x+.002,x+.0035,.056,.069,.417,base.darkened(.20))

static func _roof(m,h:float,f:int,state:int,near:bool,trim:Color,base:Color):
	var parts:=[Vector2(-.5,.5)] if state!=2 else [Vector2(-.5,.108),Vector2(.382,.5)]
	for span:Vector2 in parts:
		var x:=(span.x+span.y)*.5
		var w:=span.y-span.x
		m.box(x,0,h,w,.85,.015,trim)
		m.box(x,0,h+.015,w,.826,.009,ROOF)
		if near:
			m.box(x,.409,h+.024,w,.010,.009,base)
			m.box(x,-.409,h+.024,w,.010,.009,base)
	if state==2:
		m.box(.245,-.31,h,.27,.208,.024,ROOF)
	# Stair exits, flues, ventilation equipment and ducts.
	for x:float in ([-.32,-.02,.29] if near else [-.30,.22]):
		if state==2 and x>.10: continue
		m.box(x,-.18,h+.024,.115,.22,.040,base)
		m.box(x,-.18,h+.064,.125,.23,.006,ROOF)
		if near:
			m.panel(Vector3.BACK,.071,-x-.028,-x+.028,h+.032,h+.057,DARK)
	for i in (4 if near else 2):
		var x:float=-.39+i*.245
		if state==2 and x>.07: continue
		m.box(x,.12,h+.024,.065,.093,.016,METAL)
		if near:
			m.box(x,.12,h+.040,.071,.10,.004,ROOF)
			for j in 3:
				var a:=Vector3(x-.024+j*.021,h+.046,.082)
				var b:=a+Vector3.RIGHT*.006
				m.quad(a,b,b+Vector3.BACK*.076,a+Vector3.BACK*.076,DARK)
	for x:float in ([-.43,-.14,.17,.42] if near else [-.43,.42]):
		if state==2 and x>0: continue
		m.box(x,-.32,h+.024,.025,.052,.034,base)
		m.box(x,-.32,h+.058,.034,.060,.006,ROOF)

# Simple monoline Cyrillic lettering for the small enamel fascias.
const GLYPHS:={
	"А":[[0,0,.5,1],[.5,1,1,0],[.22,.42,.78,.42]],
	"Б":[[0,0,0,1],[0,1,1,1],[0,.52,.78,.52],[.78,.52,1,.36],[1,.36,1,.13],[1,.13,.78,0],[.78,0,0,0]],
	"В":[[0,0,0,1],[0,1,.72,1],[.72,1,1,.84],[1,.84,1,.65],[1,.65,.7,.51],[.7,.51,0,.51],[.7,.51,1,.35],[1,.35,1,.15],[1,.15,.7,0],[.7,0,0,0]],
	"Г":[[0,0,0,1],[0,1,1,1]],
	"Д":[[0,0,0,.16],[0,.16,1,.16],[1,.16,1,0],[.12,.16,.30,1],[.30,1,.84,1],[.84,1,.84,.16]],
	"Е":[[0,0,0,1],[0,1,1,1],[0,.5,.8,.5],[0,0,1,0]],
	"И":[[0,0,0,1],[0,0,1,1],[1,0,1,1]],
	"К":[[0,0,0,1],[0,.47,1,1],[0,.47,1,0]],
	"Л":[[0,0,.42,1],[.42,1,1,1],[1,1,1,0]],
	"М":[[0,0,0,1],[0,1,.5,.40],[.5,.40,1,1],[1,1,1,0]],
	"Н":[[0,0,0,1],[1,0,1,1],[0,.5,1,.5]],
	"О":[[0,.12,0,.88],[0,.88,.2,1],[.2,1,.8,1],[.8,1,1,.88],[1,.88,1,.12],[1,.12,.8,0],[.8,0,.2,0],[.2,0,0,.12]],
	"П":[[0,0,0,1],[0,1,1,1],[1,1,1,0]],
	"Р":[[0,0,0,1],[0,1,.78,1],[.78,1,1,.83],[1,.83,1,.63],[1,.63,.78,.5],[.78,.5,0,.5]],
	"Т":[[0,1,1,1],[.5,1,.5,0]],
	"У":[[0,1,.53,.42],[1,1,.38,0]],
	"Ф":[[.5,0,.5,1],[.5,.85,.12,.75],[.12,.75,0,.5],[0,.5,.12,.27],[.12,.27,.5,.2],[.5,.85,.88,.75],[.88,.75,1,.5],[1,.5,.88,.27],[.88,.27,.5,.2]],
	"Х":[[0,0,1,1],[0,1,1,0]],
	"Ы":[[0,0,0,1],[0,.5,.43,.5],[.43,.5,.62,.35],[.62,.35,.62,.15],[.62,.15,.43,0],[.43,0,0,0],[1,0,1,1]]
}

static func _sign(m,word:String,center:float,y:float,h:float,max_width:float):
	var step:=minf(h*.85,max_width/float(word.length()))
	var w:=step*.70
	var start:=center-(step*(word.length()-1)+w)*.5
	for i in word.length():
		var glyph:Array=GLYPHS.get(word[i],[])
		for line:Array in glyph:
			var a:=Vector2(start+i*step+line[0]*w,y+line[1]*h)
			var b:=Vector2(start+i*step+line[2]*w,y+line[3]*h)
			var d:=(b-a).normalized().orthogonal()*.0011
			var p:=a+d
			var q:=b+d
			var r:=b-d
			var t:=a-d
			m.quad(Vector3(p.x,p.y,.422),Vector3(q.x,q.y,.422),Vector3(r.x,r.y,.422),Vector3(t.x,t.y,.422),LETTER)
