extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Demo=preload("res://tests/fixtures/air.gd")
func _init():
	var b:=Battle.new()
	Demo.setup(b)
	print("start ",b.time," rounds ",b.air.combat.rounds.size()," fighters ",b.air.active[0].size()," land contacts ",b.air.clashes[0].size())
	# A shot fired during the pre-roll does not count as a demonstration.
	var initial_sam:=[b.air.stats[0].sam,b.air.stats[1].sam]
	var signals:=[]
	var seen:={}
	for tick in 590:
		b.step()
		for team in 2:
			var s:Dictionary=b.air.stats[team]
			for name in ["gun","sam","interceptions","strikes","assist","lost","returned"]:
				if name=="sam" and s.sam<=initial_sam[team]: continue
				if s[name] and not seen.has(name):
					seen[name]=b.time
					signals.append([b.time,name,team])
		if b.time%25==0 and b.time<=336:
			var pair:=[]
			for f in b.air.crews[0]:
				var v=f.aircraft[0]
				pair.append([v.state,Vector2i(v.pos),v.seen>=b.time])
			print("tick ",b.time," crew ",pair," rounds ",b.air.combat.rounds.size())
	print("events ",signals)
	print("demo ",b.air.stats)
	var valid:=seen.has("interceptions") and seen.has("strikes") and seen.has("gun") and seen.has("sam") and seen.has("assist")
	print("AIR DEMO failures ",int(not valid))
	quit(int(not valid))
