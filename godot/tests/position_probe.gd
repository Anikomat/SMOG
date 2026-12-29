extends SceneTree
# Exact trajectory and firing log from the three playable openings.
const Battle=preload("res://sim/battle.gd")
const Drill=preload("res://tests/fixtures/position.gd")
var unit
var tape:=[]
var seen:=0

func shot(b,u,_v,slot,seat,retention,chance,hit):
	if unit!=u: return
	tape.append([b.time,slot,seat,snappedf(retention,.0001),snappedf(chance,.0001),hit])

func _init():
	for entry in Drill.CASES:
		var b:=Battle.new(74219)
		Drill.setup(b,entry.start-1,entry.origin)
		unit=Drill.actor(b,entry.unit)
		b.weapons.recorder=self
		tape.clear()
		var marks:=[]
		for i in 17:
			b.step()
			if not unit.fire_site: continue
			var s=unit.fire_site
			var p:Vector2=unit.pos if s.member<0 else unit.people.pos[s.member]
			marks.append([b.time,s.member,s.slot,s.wait_from,s.arrived,snappedf(p.distance_to(s.point),.01)])
		print("EVENT ",entry.label," ",tape," marks ",marks.slice(-5))
		b.weapons.recorder=null
	quit()
