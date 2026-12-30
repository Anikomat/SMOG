extends SceneTree
const Crater=preload("res://sim/crater.gd")
var checks:=0
var failures:=0

func check(ok:bool,why:String):
	checks+=1
	if not ok:
		failures+=1
		if failures<8: printerr("FAIL ",why)

func _init():
	call_deferred("run")

func run():
	var all:=PackedVector4Array()
	var rng:=RandomNumberGenerator.new()
	rng.seed=550623
	var site:=Vector2(1928.,2896.)
	var field:=Crater.new(5000)
	var stamps:=[]
	var texture:ImageTexture
	var uploads:=[]
	for i in 120:
		var p:=site if i%4==0 else Vector2(rng.randf_range(20.,4980.),rng.randf_range(20.,4980.))
		all=all.duplicate()
		all.append(Vector4(p.x,p.y,60.,i*10))
		var start:=Time.get_ticks_usec()
		field.sync(all)
		stamps.append(.001*(Time.get_ticks_usec()-start))
		if DisplayServer.get_name()!="headless":
			var submit:=Time.get_ticks_usec()
			if texture: texture.update(field.image)
			else: texture=ImageTexture.create_from_image(field.image)
			uploads.append((Time.get_ticks_usec()-submit)*.001)
			await RenderingServer.frame_post_draw
			if i in [0,1,2,24,67,119]:
				check(texture.get_image().get_data()==field.image.get_data(),"complete GPU image after shot %d"%(i+1))
		check(field.sample(site)==(-9. if i<4 else -18.),"old bowl retained and bounded")
		check(field.cleared(p),"local removal lookup")
	stamps.sort()
	print("GRID ",field.width," pitch ",field.pitch," stamps ms median ",stamps[60]," max ",stamps.back())
	if texture:
		uploads.sort()
		print("GRID texture upload submit ms median ",uploads[60]," max ",uploads.back())
	var max_error:=0.
	for i in 1024:
		var c:=all[i%all.size()]
		var p:=Vector2(c.x,c.y)+Vector2.from_angle(i*1.7)*fmod(i*3.08,95.)
		if not Rect2(0,0,5000,5000).has_point(p): continue
		var k:=Vector2i((p/field.pitch).round())
		check(field.image.get_pixelv(k).r==field.sample(Vector2(k)*field.pitch),"texture and CPU sample equal")
		check(field.cleared(p)==Crater.swept(p,all),"fog removal matches records")
		max_error=maxf(max_error,absf(field.sample(p)-Crater.displacement(p,all)))
	print("GRID maximum profile interpolation difference ",max_error)
	check(max_error<.32,"bounded sampling difference")
	var last:=all[-1]
	var old_heights:=field.heights.duplicate()
	field.sync(all.slice(0,2))
	check(field.sample(site)==-9. and field.sample(Vector2(last.x,last.y))==0.,"rewind discards later impacts")
	field.sync(all)
	check(field.heights==old_heights,"deterministic replay")
	var alternate:=all.duplicate()
	alternate.reverse()
	field.sync(alternate)
	check(field.heights==old_heights,"same-length alternate branch, order independent")
	field.sync(PackedVector4Array())
	check(field.sample(site)==0. and not field.cleared(site),"empty replay resets geometry and clearing")
	print("CRATER LAYERS checks ",checks," failures ",failures)
	quit(int(failures>0))
