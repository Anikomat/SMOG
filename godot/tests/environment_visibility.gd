extends SceneTree
# Test the foliage/smoke accelerator independently of crest and wall geometry after
# falls, changing wind, rebuilding and fire extinction, including edge rays.
const Battle=preload("res://sim/battle.gd")
var samples:=0
var failures:=0
var microseconds:=0
var positions:=PackedVector2Array()
var answers:=PackedByteArray()

func literal(m:Battle.Terrain,a:Vector2,b:Vector2) -> bool:
	var n:=ceili(a.distance_to(b)/5.)
	if n<=3: return true
	var occlusion:=0
	for j in range(1,n):
		var k:=m.index(a.lerp(b,float(j)/n))
		match m.tiles[k]:
			4:
				if not m.has_relief and j>1 and j<n-1: return false
			2: occlusion+=[6,5,4,1,0][m.obscurity[k]]
			3:
				if m.structures.boxes.is_empty(): occlusion+=4-m.obscurity[k]
		if not m.smoke.is_empty(): occlusion+=m.smoke[k]
		if occlusion>=16: return false
	return true

func exercise(b:Battle):
	var data:=b.environment
	var m:=b.map
	var rng:=RandomNumberGenerator.new()
	rng.seed=345789+data.time
	positions.clear()
	answers.clear()
	var live:=data.smoke_cells
	for i in 24000:
		var p:=Vector2(rng.randf(),rng.randf())*m.extent
		if i%4==0 and not live.is_empty():
			var k:=live[(i/4)%live.size()]
			p=(Vector2(k%m.width,k/m.width)+Vector2.ONE*.5)*m.pitch
		var angle:=rng.randf()*TAU
		var q:=Vector2.from_angle(angle)*rng.randf_range(4.,181.)
		var a:=p-q*.4
		var c:=p+q*.6
		if i%3==0:
			a=a.snapped(Vector2.ONE*m.pitch)
			c=c.snapped(Vector2.ONE*m.pitch)
		if i%5==0: c.x=a.x
		if i%7==0: a.y=c.y
		positions.append(a)
		positions.append(c)
		answers.append(int(literal(m,a,c)))
	var start:=Time.get_ticks_usec()
	for i in answers.size():
		if int(m.foliage(positions[i*2],positions[i*2+1]))!=answers[i]:
			if failures<5: printerr("mismatch ",positions[i*2],positions[i*2+1])
			failures+=1
	var elapsed:=Time.get_ticks_usec()-start
	microseconds+=elapsed
	samples+=answers.size()
	print("smoke cells ",live.size()," rays ",answers.size()," ms ",elapsed*.001)

func _init():
	var b:=Battle.new()
	var e=b.environment
	var r:=RandomNumberGenerator.new()
	r.seed=357
	for j in 110:
		var p:=Vector2(r.randf(),r.randf())*b.map.extent
		e.strike(p,20.,110.)
		e.start_fire(-500-j,p,1.68,60)
	e.flush(b)
	exercise(b)
	for i in 13:
		b.time+=1
		e.step(b)
	exercise(b)
	for key in e.fires.keys(): e.stop_fire(key)
	e.flush(b)
	exercise(b)
	print("DYNAMIC VISIBILITY rays ",samples," failures ",failures," lookup ms ",microseconds*.001)
	quit(1 if failures else 0)
