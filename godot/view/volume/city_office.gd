extends RefCounted
## Administrative office tower. A chamfered curtain wall rises from a stone lobby.
## Local +Z is the entrance. All dimensions use the district unit box.

const Damage=preload("res://view/volume/city_damage.gd")
const STONE := [Color("c4ae8d"),Color("b8ae97"),Color("b39980"),Color("d0bc99"),Color("a9b3aa"),
	Color("c0a080"),Color("b4ad9d"),Color("ae8a70"),Color("a9b6a2"),Color("a0b1b0")]
const GLASS := [Color("354b52"),Color("304b50"),Color("394b50"),Color("354a50"),Color("304b60"),
	Color("35494b"),Color("394d56"),Color("36494b"),Color("34514f"),Color("344c60")]
const DARK := Color("303637")
const METAL := Color("576362")
const ROOF := Color("555e5b")
const BASE := Color("77786c")

static func _ring(w:float, d:float, z:float, cut:float) -> Array:
	var x := w*.5
	var v := d*.5
	return [Vector3(-x+cut,0,z-v), Vector3(x-cut,0,z-v),
		Vector3(x,0,z-v+cut), Vector3(x,0,z+v-cut),
		Vector3(x-cut,0,z+v), Vector3(-x+cut,0,z+v),
		Vector3(-x,0,z+v-cut), Vector3(-x,0,z-v+cut)]

static func _solid(m, ring:Array, lo:float, hi:float, col:Color):
	var low := Vector3.UP*lo
	var high := Vector3.UP*hi
	var center := Vector3.ZERO
	for p:Vector3 in ring: center += p
	center /= float(ring.size())
	for i in ring.size():
		var a:Vector3 = ring[i]
		var b:Vector3 = ring[(i+1)%ring.size()]
		m.quad(a+low,b+low,b+high,a+high,col)
		m.triangle(center+high,a+high,b+high,col.lightened(.035))

static func _face(m, a:Vector3, b:Vector3, lo:float, hi:float, col:Color, mat:=35):
	m.quad(a+Vector3.UP*lo,b+Vector3.UP*lo,b+Vector3.UP*hi,a+Vector3.UP*hi,col,mat)

static func build(m, floors:int, finish:int, state:int, near:bool):
	var f := clampi(finish,0,9)
	var stone:Color = STONE[f]
	var glass:Color = GLASS[f]
	var rows := 18 if floors >= 16 else 14
	if state == 3:
		Damage.ruins(m,stone,f,near,7)
		return
	if state > 0:
		stone = stone.darkened(.15 if state == 1 else .36)
		glass = glass.darkened(.19 if state == 1 else .37)
	var podium := _ring(1.00,.98,0,.10)
	var tower := _ring(.88,.82,-.035,.105)
	var plinth := _ring(1.045,1.025,0,.105)
	_solid(m,plinth,0,.018,BASE)
	_solid(m,podium,.018,.105,stone)
	_solid(m,podium,.105,.118,BASE if state else stone.lightened(.10))
	# Lobby glazing and piers wrap the angled corners.
	for e in podium.size():
		var a:Vector3 = podium[e]
		var b:Vector3 = podium[(e+1)%podium.size()]
		var tangent := (b-a).normalized()
		var normal := Vector3(tangent.z,0,-tangent.x)
		var count := 5 if e%2 == 0 else 1
		for j in count:
			var t0 := (float(j)+.13)/count
			var t1 := (float(j)+.87)/count
			var p := a.lerp(b,t0)+normal*.0015
			var q := a.lerp(b,t1)+normal*.0015
			var broken := state > 0 and (e*5+j*3)%7 < state
			_face(m,p,q,.033,.092,DARK if broken else glass,35 if broken else m.WINDOW)
	# Centered entrance and canopy on the front (+Z).
	m.box(0,.491,.023,.19,.014,.074,BASE)
	m.box(0,.501,.029,.145,.012,.063,DARK)
	if state < 2:
		m.box(0,.501,.096,.24,.058,.011,stone)
	if near:
		m.box(0,.510,.029,.004,.008,.063,METAL)
		m.box(0,.50,.018,.21,.061,.009,BASE)
	var bottom := .118
	var full_top := .91 if rows == 18 else .88
	var top := full_top
	var visible := rows
	if state == 2:
		visible = roundi(rows*.64)
		top = bottom+(full_top-bottom)*float(visible)/rows
	var step := (full_top-bottom)/rows
	# Solid dark backing is also the spandrel surface between glazing units.
	_solid(m,tower,bottom,top,glass.darkened(.18))
	for e in tower.size():
		var a:Vector3 = tower[e]
		var b:Vector3 = tower[(e+1)%tower.size()]
		var tangent := (b-a).normalized()
		var normal := Vector3(tangent.z,0,-tangent.x)
		var count := 5 if e%2 == 0 else 1
		for row in visible:
			var y := bottom+step*row
			if near:
				for j in count:
					var broken := state > 0 and (e*13+row*7+j*11)%17 < state*2
					if state == 2 and row >= visible-2 and (j+e)%3 == 0: broken = true
					var p := a.lerp(b,(float(j)+.035)/count)+normal*.0015
					var q := a.lerp(b,(float(j)+.965)/count)+normal*.0015
					var tint := glass.lightened(.012*((j*3+row+e)%5))
					_face(m,p,q,y+step*.12,y+step*.88,DARK if broken else tint,35 if broken else m.WINDOW)
			else:
				# At overview distance, one glazing strip represents two storeys.
				if row%2 != 0: continue
				var p := a+normal*.0015
				var q := b+normal*.0015
				var broken := state == 2 and (row+e)%5 == 0
				_face(m,p,q,y+step*.12,minf(top,y+step*1.88),DARK if broken else glass,35 if broken else m.WINDOW)
		# Stone fins emphasize the vertical bays and the chamfered corners.
		for j in (count+1 if near and count > 1 else 2):
			var t := float(j)/float(count) if near and count > 1 else float(j)
			var pos := a.lerp(b,t)
			var width := .006 if j > 0 and j < count else .012
			var p := pos-tangent*width*.5+normal*.003
			var q := pos+tangent*width*.5+normal*.003
			_face(m,p,q,bottom,top,stone)
	# A shallow coping makes the crown legible at both distances.
	if state == 2:
		_solid(m,tower,top,top+.014,DARK)
		Damage.breach(m,Vector3(.06,top+.014,.036),Vector2(.313,.216),stone,near,72,.65)
		for k in 4:
			m.box(-.29+k*.19,-.27,top+.014,.15,.09,.014+.012*(k%3),BASE)
		m.box(-.23,.12,top+.014,.18,.22,.028,stone)
		return
	_solid(m,_ring(.905,.845,-.035,.108),top,top+.018,stone)
	_solid(m,_ring(.87,.81,-.035,.102),top+.018,top+.025,ROOF)
	# Recessed mechanical storey and lift overrun.
	_solid(m,_ring(.61,.52,-.065,.065),top+.025,top+.073,glass.darkened(.15))
	_solid(m,_ring(.64,.55,-.065,.068),top+.073,top+.085,BASE if state else stone)
	_solid(m,_ring(.60,.51,-.065,.06),top+.085,top+.089,ROOF)
	if near:
		for n:Vector3 in [Vector3.BACK,Vector3.FORWARD]:
			var z := -.065+n.z*.261
			for j in 7:
				var x := -.225+j*.075
				_face(m,Vector3(x-.004,0,z),Vector3(x+.004,0,z),top+.03,top+.067,METAL)
		for x:float in [-.26,.26]:
			m.box(x,.255,top+.025,.09,.10,.018,BASE)
			m.box(x,.255,top+.043,.075,.085,.005,ROOF)
	if state == 1:
		m.box(.32,.16,top+.025,.08,.10,.007,DARK)
