extends SceneTree
# Compare both observer row parities and exact RGBA bytes, including the
# boundary cases that are close enough for float32 rounding to matter.
const Mask=preload("res://view/vision_mask.gd")
const Hex=Mask.Hex

func reference(sight:int,parity:int) -> Array:
	var n:=ceili(sight/Hex.DY)
	var mask:=Image.create(n*2+1,n*2+1,false,Image.FORMAT_RGBA8)
	var dim:=mask.duplicate() as Image
	var origin := Hex.center(0,parity)
	for y in range(-n,n+1):
		for x in range(-n,n+1):
			if Hex.center(x,y+parity).distance_squared_to(origin)<=sight*sight:
				mask.set_pixel(x+n,y+n,Color.WHITE)
				dim.set_pixel(x+n,y+n,Color(.38,.38,.38,1))
	return [mask,dim,Rect2i(0,0,2*n+1,2*n+1),Vector2i(n,n)]

func _init():
	var failures:=0
	var count:=0
	var slow:=0
	var fast:=0
	var radii:=[0,1,14,15,16,17,28,29,57,114,285,570,940,1120,1325,1450,1711]
	for i in range(9,1680,43): radii.append(i)
	for sight:int in radii:
		for parity in 2:
			var t:=Time.get_ticks_usec()
			var expected:=reference(sight,parity)
			var mid:=Time.get_ticks_usec()
			var actual:=Mask.make_stamp(sight,parity)
			slow+=mid-t
			fast+=Time.get_ticks_usec()-mid
			count+=1
			if expected[0].get_data()!=actual[0].get_data() or expected[1].get_data()!=actual[1].get_data() or expected[2]!=actual[2] or expected[3]!=actual[3]:
				failures+=1
				printerr("FAIL vision ",sight," row ",parity)
	failures+=compare_maps()
	print("VISION MASKS ",count," reference ms ",slow*.001," actual ms ",fast*.001," failures ",failures)
	quit(int(failures>0))

func compare_maps() -> int:
	var reference_path:=Mask.new()
	var actual:=Mask.new()
	reference_path.native=false
	var eyes:=Image.create(305,352,false,Image.FORMAT_RGBA8)
	var memory:=eyes.duplicate() as Image
	var other:=eyes.duplicate() as Image
	var history:=memory.duplicate() as Image
	var rand:=RandomNumberGenerator.new()
	rand.seed=6233
	for t in 180:
		var frame:={"pos":PackedVector2Array(),"sight":PackedFloat32Array(),"sprites":PackedInt32Array(),
			"squads":PackedInt32Array(),"observers":{},"lingering":{},"air":{"planes":[]}}
		for j in (t%9):
			var cell:=Hex.center(rand.randi_range(0,304),rand.randi_range(0,351))
			frame.pos.append(cell)
			frame.sight.append(rand.randf_range(1.,1550.) if j%3 else 0.)
			frame.sprites.append(622 if j%3==0 else 12)
			frame.squads.append(16+j)
			if j%3==1: frame.observers[16+j]=cell+Vector2(29.,45.)
			if j%2: frame.lingering[16+j]=true
		if t%4:
			frame.air.planes.append({"team":0,"pos":Hex.center(rand.randi_range(-45,350),rand.randi_range(-35,390)),"sight":1450.})
			frame.air.planes.append({"team":1,"pos":Hex.center(0,0),"sight":2500.})
		reference_path.paint(frame,eyes,memory)
		actual.paint(frame,other,history)
		if eyes.get_data()!=other.get_data() or memory.get_data()!=history.get_data() or reference_path.brushes.size()>Mask.MAX_BRUSHES:
			printerr("FAIL vision map ",t)
			return 1
	print("VISION MAPS 180 native ",actual.native)
	return 0
