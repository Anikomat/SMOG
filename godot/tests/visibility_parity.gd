extends SceneTree
# Compare the summed-area early-out with an independent copy of the
# original 5-unit visibility test, including the near-end hill rule.
const Battle=preload("res://sim/battle.gd")
var failed:=0
var total:=0

func original(map,a:Vector2,end:Vector2) -> bool:
	# Independent reference: no height prefix skip and no per-ray bin traversal.
	var za:float=map.altitude(a)+1.85
	var zb:float=map.altitude(end)+1.85
	var steps:=maxi(2,ceili(a.distance_to(end)/(map.pitch*.36)))
	for j in range(1,steps):
		var t:=float(j)/steps
		if map.altitude(a.lerp(end,t))+.08>lerpf(za,zb,t): return false
	for id in map.structures.nearby(a.lerp(end,.5),a.distance_to(end)*.5+2.):
		var r:Rect2=map.structures.boxes[id]
		var hit:Vector2=map.structures.interval(a,end-a,r)
		if hit.x<=hit.y and hit.x<1. and minf(lerpf(za,zb,hit.x),lerpf(za,zb,hit.y))<=map.structures.tops[id]: return false
	var n:=ceili(a.distance_to(end)/5.)
	var count:=0
	for j in range(1,n):
		var q:=a.lerp(end,float(j)/n)
		var x:=clampi(int(q.x/map.pitch),0,map.width-1)
		var y:=clampi(int(q.y/map.pitch),0,map.width-1)
		var cell:int=x+map.width*y
		var tile:int=map.tiles[cell]
		if tile==4 and not map.has_relief and j>1 and j<n-1: return false
		if tile==2: count+=[6,5,4,1,0][map.obscurity[cell]]
		if tile==3 and map.structures.boxes.is_empty(): count+=4-map.obscurity[cell]
		if count>=16: return false
	return true

func exercise(key:String):
	var config:Dictionary={}
	if key!="valley":
		config=JSON.parse_string(FileAccess.get_file_as_string("res://assets/winter/"+key+"/map.json"))
		config.battlefield=true
	var b:=Battle.new(7017,config)
	var map:=b.map
	if map.blockers.size()!=(map.width+1)*(map.width+1):
		failed+=1
		printerr("FAIL lookup size ",key)
	var r:=RandomNumberGenerator.new()
	r.seed=30212473
	var clear:=0
	var blocked:=0
	for i in 16000:
		var p:=Vector2(r.randf(),r.randf())*map.extent
		var length:=r.randf_range(.1,268.)
		if i%7==0: length=[5.,10.,15.,20.,40.,45.,50.][i%9%7]
		if i%3==0: p=p.snapped(Vector2.ONE*map.pitch)
		var direction:=r.randf_range(-PI,PI)
		if i%4==0: direction=PI*.25*((i/4)%8)
		var q:=p+Vector2.from_angle(direction)*length
		if i%5: q=q.clampf(1.,map.extent-1.)
		var visible:=map.clear(p,q,true)
		if original(map,p,q)!=visible:
			failed+=1
			if failed<4: printerr("FAIL ",key," ray ",p," ",q)
		if visible: clear+=1
		else: blocked+=1
		total+=1
	if not clear or not blocked: failed+=1
	print(key," clear ",clear," blocked ",blocked)

func _init():
	for key in ["valley","basin","west","lake"]: exercise(key)
	print("VISIBILITY rays ",total," failures ",failed)
	quit(int(failed>0))
