extends SceneTree
const Vision=preload("res://sim/terrain_vision.gd")

class Faulty extends Vision:
	var fault:=""

	func script_rows(map:Terrain,first:int,end:int,width:int) -> PackedByteArray:
		if fault=="allocation": return PackedByteArray()
		return super.script_rows(map,first,end,width)

	func assemble(size:Vector2i,n:int,track:bool) -> PackedByteArray:
		# Change completed strips after the join. Paired errors preserve total
		# length and can only be detected by checking each strip separately.
		if fault=="missing":
			if track: owner_strips[0]=PackedInt32Array()
			else: strips[0]=PackedByteArray()
		elif fault=="shift" and n>1:
			if track:
				owner_strips[0].remove_at(0)
				owner_strips[1].append(0)
			else:
				strips[0].remove_at(0)
				strips[1].append(0)
		var pixels:=super.assemble(size,n,track)
		if fault in ["image","allocation"]: pixels.resize(1)
		return pixels

var failures:=0
var checks:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func exercise(map:Vision.Terrain,track:bool):
	var v:=Faulty.new()
	v.incremental=track
	v.workers=2
	var ref:=Vision.new()
	ref.native=false
	ref.parallel=false
	var f:={"pos":[Vector2(30,35),Vector2(132,105),Vector2(39,122),Vector2(151,150)],
		"sprites":[0,0,0,576],"squads":[1,2,3,4],"sight":[36.,30.,27.,0.],"environment":{"time":0}}
	var bytes:=map.hex.width*map.hex.rows*4
	var last:=v.snapshot(f,map)
	check(last.size()==bytes and last==ref.snapshot(f,map),"initial")
	for mode in ["missing","shift","image"]:
		v.parallel=mode=="shift"
		v.fault=mode
		f.pos[0].x+=30.
		var expected:=ref.snapshot(f,map)
		var recovered:=v.snapshot(f,map)
		check(expected!=last and recovered==expected,mode+" redraw")
		check(v.previous.is_empty() and v.owners.is_empty() and v.changes.is_empty(),mode+" discarded")
		v.fault=""
		var builds:=v.rebuilds
		check(v.snapshot(f,map)==expected and v.rebuilds==builds+1,mode+" retry")
		check(v.owners.size()==(bytes/4 if track else 0),mode+" owners")
		check(v.snapshot(f,map)==expected and v.rebuilds==builds+1,mode+" cache")
		last=expected
	f.pos[1].y-=29.
	last=v.snapshot(f,map)
	check(last==ref.snapshot(f,map) and v.changes.is_empty()!=track,"resume")
	v.fault="allocation"
	f.pos[1].y-=29.
	check(v.snapshot(f,map)==last and v.previous.is_empty(),"keep last valid frame")
	v.fault=""
	var restored:=v.snapshot(f,map)
	check(restored!=last and restored==ref.snapshot(f,map),"retry after allocation failure")

func _init():
	var grid:=PackedByteArray()
	grid.resize(20*20)
	var map:=Vision.Terrain.new({"extent":160,"grid":grid,"elevation":[]})
	exercise(map,false)
	var supported:=Vision.new().incremental
	if supported: exercise(map,true)
	print("VISION RECOVERY native ",map.native," incremental ",supported," checks ",checks," failures ",failures)
	quit(int(failures>0))
