extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Front=preload("res://sim/front.gd")
var checks:=0

func same(b,plain,fast):
	plain.update(b)
	fast.update(b)
	checks+=1
	if plain.zones!=fast.zones or plain.linked!=fast.linked:
		printerr("FAIL front differs at pass ",checks)
		quit(1)
		return false
	return true

func _init():
	var grid:=PackedByteArray()
	grid.resize(150*150)
	for y in 150: grid[75+y*150]=6 if y==75 else 5
	var b:=Battle.new(123,{"extent":1200,"grid":grid,"elevation":[]})
	var plain:=Front.new(b.map)
	var fast:=Front.new(b.map)
	fast.enable_blocks()
	if not same(b,plain,fast): return
	# A complete perimeter encloses an untouched block. An adjacent disputed
	# opening must prevent annexation. Exercise both before random movements.
	for y in range(7,62):
		for x in range(6,58):
			if x in [6,57] or y in [7,61]:
				var i:int=x+y*plain.width
				plain.zones[i]=1
				fast.zones[i]=1
	var disputed:=23+7*plain.width
	plain.zones[disputed]=0
	fast.zones[disputed]=0
	var pos:=plain.point(disputed)
	b.spawn(b.groups[0],1,pos)
	b.spawn(b.groups[1],1,pos)
	if not same(b,plain,fast): return
	plain.zones[disputed]=1
	fast.zones[disputed]=1
	if not same(b,plain,fast): return
	var rng:=RandomNumberGenerator.new()
	rng.seed=5744
	for i in 30: b.spawn(b.groups[i%2],1,Vector2(0,0))
	for tick in 75:
		for u in b.living:
			u.pos=Vector2(rng.randf_range(10,1190),rng.randf_range(10,1190))
		if tick in [5,35]:
			var bridge:=75+75*150
			b.map.tiles[bridge]=5 if tick==5 else 6
			var patch:=b.map.patch_routes({bridge:true})
			plain.refresh_routes(b.map,patch)
			fast.refresh_routes(b.map,patch)
		if tick==45: b.data.entries[0][0]=[200,200]
		if not same(b,plain,fast): return
	print("FRONT BLOCKS ",checks," exact comparisons")
	quit()
