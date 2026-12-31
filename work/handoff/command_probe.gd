extends SceneTree
const Session=preload("res://sim/session.gd")
const Arenas=preload("res://tests/arenas.gd")
func setup(roster=[2,2,4,5], slots=[0,1,2,3]):
	var c=Arenas.arena(451,0)
	c.seed=451
	var s=Session.new(c)
	var b=s._battle
	b.pilot=[false,false]
	b.time=25
	b.map.tiles.fill(0)
	var g=b.groups[0]
	g.size=4
	for i in 4:
		b.spawn(g,roster[i],Vector2(70,140+slots[i]*24))
	return s

func _init():
	for mode in [0,1,2,3]:
		var s=setup()
		var b=s._battle
		var g=b.groups[0]
		var line=PackedVector2Array([Vector2(300,192)])
		if mode==b.COLUMN: line=PackedVector2Array([Vector2(130,192),Vector2(130,80),Vector2(300,80),Vector2(300,192)])
		if mode==b.ADVANCE: line=PackedVector2Array([Vector2(300,96),Vector2(300,288)])
		s._apply(["order",[0],mode,line])
		var id=g.order_id
		var goals=[]
		for u in g.units: goals.append(u.goals[-1] if u.goals.size() else u.pos)
		var poses=[]
		for i in 750:
			b.step()
			if i in [149,449,749]:
				var pos=[]
				for u in g.units: pos.append(u.pos.round())
				poses.append(pos)
		print("mode ",mode," order ",id,"->",g.order_id," goals ",goals," positions@30,90,150s ",poses)
	for slots in [[0,1,2,3],[2,3,0,1],[0,2,3,1]]:
		var roster=slots.map(func(j):return [2,2,4,5][j])
		var s=setup(roster,slots)
		var b=s._battle
		var g=b.groups[0]
		s._apply(["order",[0],b.ADVANCE,PackedVector2Array([Vector2(300,96),Vector2(300,288)])])
		var marks=[]
		for u in g.units:
			if u.model.id==2: marks.append(u.goals[-1].round())
		for i in 450: b.step()
		var actual=[]
		for u in g.units:
			if u.model.id==2: actual.append(u.pos.round())
		print("same start, roster ",roster," tank goals ",marks," actual@90s ",actual)
	for action in ["order","halt","back","undo"]:
		var s=setup()
		var b=s._battle
		var g=b.groups[0]
		b.issue(g,b.ADVANCE,PackedVector2Array([Vector2(300,96),Vector2(300,288)]))
		b.step()
		for i in 70: b.step()
		var id=g.order_id
		print("before ",action," retreat ",g.retreat," field strength ",g.joined_ratio()," mode ",g.mode," order ",id)
		s._apply([action,[0],b.COLUMN,PackedVector2Array([Vector2(120,160),Vector2(290,110)])])
		b.step()
		print("after ",action," retreat ",g.retreat," field strength ",g.joined_ratio()," mode ",g.mode," order ",g.order_id)
	quit()
