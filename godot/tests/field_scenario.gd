extends SceneTree
# Exercise the actual authored bridge, compare the local repair to a fresh
# graph and confirm scene-side changes never mutate previous snapshots.
const Battle=preload("res://sim/battle.gd")
const Exercise=preload("res://tests/fixtures/battlefield.gd")
var checks:=0
var failures:=0
var edges:=0

func check(pass_condition:bool,msg:String):
	checks+=1
	if not pass_condition:
		failures+=1
		push_error(msg)

func compare_graph(a:AStar2D,b:AStar2D,links:Array=[]) -> bool:
	if a.get_point_count()!=b.get_point_count(): return false
	for id in a.get_point_ids():
		if not b.has_point(id) or not a.get_point_position(id).is_equal_approx(b.get_point_position(id)):
			print("node mismatch ",id)
			return false
		var aa:=a.get_point_connections(id)
		var bb:=b.get_point_connections(id)
		aa.sort()
		bb.sort()
		if aa!=bb:
			print("adjacency mismatch ",id," ",aa," vs ",bb)
			return false
		if not links.is_empty():
			var supply:PackedInt64Array=links[id].duplicate()
			supply.sort()
			if supply!=bb: return false
		edges+=bb.size()
	return true

func compare(b:Battle):
	var m=b.map
	var other:=Battle.Terrain.new({"grid":m.tiles,"elevation":m.heights,"extent":m.extent,"source_extent":m.source_extent})
	check(compare_graph(m.land,other.land,b.front.supply_links),"road and supply graph, tick %d"%b.time)
	check(compare_graph(m.amphibious,other.amphibious),"water graph, tick %d"%b.time)
	var bad:=0
	for idx in b.front.dry.size():
		if bool(b.front.dry[idx])!=other.land.has_point(idx): bad+=1
	check(bad==0,"supply banks")

func _init():
	var cfg=JSON.parse_string(FileAccess.get_file_as_string(Exercise.folder()+"/map.json"))
	var b:=Battle.new(int(cfg.seed),cfg)
	Exercise.setup(b)
	var e=b.environment
	var o=e.props
	var id:int=o.lookup("crossing")
	check(e.scene_name=="风暴渡口" and id>=0 and o.lookup("west_barn")>=0,"external scenario anchors")
	if id<0:
		quit(1)
		return
	var left:=Vector2(435,499)
	var right:=Vector2(571,499)
	var deck:PackedInt32Array=o.spans[id]
	check(not deck.is_empty(),"got deck cells")
	var first=e.snapshot()
	check(b.map.traversable(left,right),"intact at first order")
	var cut:={}
	var runs:=0
	for n in 215:
		b.step()
		var t:=b.time
		if t==27:
			check(o.stage[o.lookup("west_tank")]==3 and o.stage[o.lookup("west_barn")]==3,"linked oil fire and barn")
		if t==39: check(o.stage[id]==1,"first damage")
		if t==57: check(o.stage[id]==2,"second damage")
		if t==71:
			for h in e.hulks.values():
				if h.model==10 and h.era==1: runs+=1
			check(runs>0,"authored vehicle in hull list")
		if t in [78,183]:
			var broken:=t==78
			var state=e.snapshot()
			if broken: cut=state
			var invalid:=0
			for k in deck:
				if state.ground.soil[k]!=(5 if broken else 6) or not state.ground.cells.has(k): invalid+=1
			check(invalid==0,"whole deck reaches the display")
			check((o.stage[id]==3)==broken,"bridge state")
			check(b.map.traversable(left,right)!=broken,"bank traversal")
			compare(b)
		if t==145:
			check(e.climate.rain>.97 and e.climate.vision<.75 and e.climate.wet>.1,"storm affects tactical visibility and drainage")
	check(first.stages[id]==0 and first.ground.soil[deck[0]]==6 and first.smoke.is_empty(),"initial frame immutable")
	check(cut.ground.soil[deck[0]]==5 and cut.stages[id]==3 and not cut.smoke_cells.is_empty(),"broken frame immutable")
	check(b.map.routing_epoch==2,"one local update per topology change")
	check(b.weapons.fired>0 and e.impacts>8,"live engagement")
	print("SCENARIO checks ",checks," directed edges ",edges," shots ",b.weapons.fired," failures ",failures)
	quit(1 if failures else 0)
