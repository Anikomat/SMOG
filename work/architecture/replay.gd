extends SceneTree
# Reproduction of an ordinary auto-pilot match without camera assumptions.
const Session=preload("res://sim/session.gd")
func _init():
	var data:=Session.Battle.Maps.load_map(Session.Battle.Maps.folder("freight"),true,false)
	var sim:=Session.new(data)
	var b:=sim._battle
	b.pilot=[true,true]
	var last:={}
	var marks:=0
	while b.winner<0 and b.time<3300:
		b.step()
		var snap:=b.air.snapshot(b)
		if b.time in [400,1100,1806,1825,1845,2000,2750,3300]:
			print("t ",b.time," scores ",b.scores," launched ",b.air.stats[0].launched," AA strikes ",b.air.stats[0].flak_strikes," crews ",snap.crews.size())
		for plane in snap.planes:
			if plane.team or not plane.get("flak",false): continue
			var id:int=plane.flight
			marks+=1
			if b.time-int(last.get(id,-100))>5: print("visible ",b.time," flight ",id," focus ",plane.strike)
			last[id]=b.time
	if marks<1: printerr("FAIL no visible strike on air defence")
	print("SERIES visible locks ",marks," score ",b.scores," AA hits ",b.air.stats[0].flak_strikes," recorded falls ",b.environment.remains.serial)
	quit(int(marks<1))
