extends SceneTree
## Every authored gate, including asymmetric urban and winter entry zones.
const Battle=preload("res://sim/battle.gd")
const Maps=Battle.Maps
const Commands=preload("res://sim/player_commands.gd")
var failures:=0
var gates:=0
var units:=0

func check(ok:bool,why:String):
	if ok: return
	failures+=1
	printerr("FAIL ",why)

func run_map(id:String):
	var b:=Battle.new(71,Maps.load_map(Maps.folder(id),true,false))
	b.pilot=[false,false]
	b.income=0
	b.money=[10000.,10000.]
	b.air.auto_enabled=false
	var expected:=[0,0]
	for side in 2:
		for gate in 3:
			var g=b.groups[side] if gate==1 else b.create(side,id,gate)
			var name=id+"/"+str(side)+"/"+str(gate)
			var direction:=1. if side==0 else -1.
			var polygon:PackedVector2Array=b.sectors.gates[g.entry]
			var depth:float=absf(polygon[2].x-g.entry.x)
			var start:Vector2=g.entry+Vector2(direction*(depth+85.),0.)
			check(b.buy(g,[1,0,2,5]),name+" purchase")
			for i in 4:
				var p:Vector2=(start+Vector2(0,(i-1)*9)).clampf(8.,b.map.extent-8.)
				var ticket=g.arrivals[0]
				var u=b.spawn(g,ticket.sku,p,ticket)
				u.joined=true
				u.in_body=true
				u.cooldown.fill(9999.)
				check(not b.demobilization.inside(b,g,u.pos),name+" starts outside")
				units+=1
			b.Reinforcements.track_body(g,b.time)
			expected[side]+=b.demobilization.estimate(g)
			Commands.apply(b,["disband",g.id],side)
			check(g.disbanding and g.units.size()==4,name+" starts")
			for u in g.units:
				check(b.demobilization.inside(b,g,u.goals[-1]),name+" arrival inside")
			gates+=1
	var money=b.money.duplicate()
	for i in 2300:
		b.step()
		if b.living.is_empty(): break
	for u in b.living:
		printerr(id," remaining ",[u.group,u.model.name,u.pos,u.goals,u.route_attempt,u.leg,u.route.size(),u.car.mode if u.car else -1])
	check(b.living.is_empty() and b.demobilization.completed==[3,3,0,0],id+" all complete")
	for side in 2:
		check(b.money[side]==money[side]+b.demobilization.returned[side],id+" wallet "+str(side))
		check(b.demobilization.returned[side]==expected[side],id+" refund "+str([side,b.demobilization.returned[side],expected[side]]))
	print(id," ",b.time," ticks, ",b.living.size()," remaining")

func _init():
	for row in Maps.presets: run_map(row.id)
	print("DEMOBILIZATION GATES ",gates," units ",units," failures ",failures)
	quit(int(failures!=0))
