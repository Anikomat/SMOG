extends SceneTree
const B=preload("res://sim/battle.gd")
const Vision=preload("res://sim/terrain_vision.gd")
const Old=preload("res://view/vision_mask.gd")

func observers(b:B,n:int,t:int,moving:int,air:bool) -> Dictionary:
	var frame:={"environment":{"ground":{}},"pos":[],"sight":[],"sprites":[],"squads":[],"observers":{},"air":{"planes":[]}}
	for i in n:
		var center:Vector2=b.points[(i/10)%5]
		var pos:=center+Vector2.from_angle(2.4*i)*float(40+(i*17)%420)+Vector2(t*2. if i<moving else 0.,0.)
		var id:int=[0,0,1,2,8,3,6,4,5,11][i%10]
		var m:Dictionary=b.data.units[id]
		frame.pos.append(b.map.safe_point(pos,false))
		frame.sight.append(m.sight)
		frame.sprites.append(id*32)
		frame.squads.append(i)
		if m.k==0: frame.observers[i]=frame.pos[-1]
	if n>=60:
		for i in 2: frame.air.planes.append({"team":0,"alt":520.,"pos":b.points[i]+Vector2(20*t if air else 0,0),"sight":1130.})
	return frame

# Run with -- --delta. Alternate measurement order on the same input and
# compare the complete RGBA images, leaving the first frame out of timing.
func compare(b:B,name:String) -> bool:
	var delta:=Vision.new()
	if not delta.incremental:
		printerr("Incremental fog benchmark requires an updated native module")
		return false
	var full:=Vision.new()
	full.incremental=false
	var map:=b.map
	delta.prepare_rooms(map,Vector2i(map.hex.width,map.hex.rows))
	full.share_rooms(delta)
	for mode in ["one","ten","air","half","all","smoke","surface"]:
		var moving:int={"one":1,"ten":10,"air":0,"half":70,"all":140,"smoke":8,"surface":8}[mode]
		var times:=[[],[]]
		for t in 12:
			var frame:=observers(b,140,t,moving,mode in ["air","half","all"])
			if mode=="smoke":
				var mask:=PackedByteArray()
				mask.resize(map.tiles.size())
				var k:=map.index(b.points[0]+Vector2(t*10.,0.))
				mask[k]=20
				map.put_smoke(mask,PackedInt32Array([k]))
			elif mode=="surface":
				map.put_smoke(PackedByteArray())
				map.obscurity[map.index(b.points[1]+Vector2(t*10.,0.))]=(t%3)+1
			full.previous.clear()
			var pixels:=[null,null]
			for j in 2:
				var index:=(t+j)%2
				var projector:=delta if index else full
				var start:=Time.get_ticks_usec()
				pixels[index]=projector.snapshot(frame,map)
				if t: times[index].append((Time.get_ticks_usec()-start)*.001)
			if pixels[0]!=pixels[1]:
				printerr("Vision mismatch ",name," ",mode," ",t)
				return false
		for series in times: series.sort()
		print(name," ",mode," full ",times[0][5]," incremental ",times[1][5]," ms")
	return true

func _init():
	var vision:=Vision.new()
	var old:=Old.new()
	for name in ["moscow","four_lakes"]:
		var b:=B.new(523,B.Maps.load_map(B.Maps.folder(name),true,false))
		if "--delta" in OS.get_cmdline_user_args():
			if not compare(b,name):
				quit(1)
				return
			continue
		var map:=b.map
		var eyes:=Image.create(map.hex.width,map.hex.rows,false,Image.FORMAT_RGBA8)
		var memory:=eyes.duplicate() as Image
		print(name," native ",vision.native," buildings ",map.structures.boxes.size()," relief ",map.has_relief)
		for n in [12,60,140]:
			var times:=[]
			var rounds:=11
			var cached:=[]
			var render:=[]
			vision.prepare_rooms(map,eyes.get_size())
			var count:=0
			var circle:=0
			for t in rounds:
				var frame:=observers(b,n,t,n,true)
				var s:=Time.get_ticks_usec()
				old.paint(frame,eyes,memory)
				circle+=Time.get_ticks_usec()-s
				s=Time.get_ticks_usec()
				frame.vision_pixels=vision.snapshot(frame,map)
				times.append((Time.get_ticks_usec()-s)*.001)
				s=Time.get_ticks_usec()
				old.paint(frame,eyes,memory,map)
				render.append((Time.get_ticks_usec()-s)*.001)
				s=Time.get_ticks_usec()
				vision.snapshot(frame,map)
				cached.append((Time.get_ticks_usec()-s)*.001)
				count+=eyes.get_data().count(255)/4
			times.sort()
			cached.sort()
			render.sort()
			print(name," n ",n," old avg ",circle*.001/rounds," worker median ",times[rounds/2]," cached ",cached[rounds/2]," render ",render[rounds/2]," ms visible ",count/rounds)
	quit()
