extends SceneTree
const Battle=preload("res://sim/battle.gd")
var failures:=0
var checks:=0
func expect(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func arena(house:=true,ridge:=false) -> Battle:
	var grid:=PackedByteArray()
	grid.resize(900)
	var h:=PackedInt32Array()
	h.resize(900)
	if ridge:
		for y in range(4,26): h[15+y*30]=14
	var props:=[{"kind":"house","id":"home","at":[120,120],"size":[12,10,7],"variant":9}] if house else []
	var b:=Battle.new(32,{"extent":240,"grid":grid,"elevation":h,"environment":{"objects":props,"climate":"temperate","spread":false},"entries":[[[0,48],[0,120],[0,206]],[[240,48],[240,120],[240,206]]],"points":[[120,120,-1]]})
	b.pilot=[false,false]
	b.map.budget=30
	return b

func spawn(b:Battle,side:int,m:int,p:Vector2):
	var g=b.groups[side]
	g.size+=1
	g.roster.append(m)
	return b.spawn(g,m,p)
func trial(id:int,plural:int):
	var b:=arena()
	var g=b.groups[0]
	b.install_bundle(JSON.parse_string(FileAccess.get_file_as_string("res://assets/validated_ai.json")))
	var u=spawn(b,0,7,Vector2(13,119))
	var v=spawn(b,0,id,Vector2(9,124))
	var ids:=[g.id]
	if plural:
		var another=b.create(0,"motor",0)
		var kind:=2 if plural==1 else 0
		another.size=1
		another.roster.append(kind)
		b.spawn(another,kind,Vector2(8,25))
		ids.push_front(another.id)
	var at:=Vector2(120,120)
	b.issue_many(ids,b.MOVE,PackedVector2Array([at]))
	var times:=[g.shelter_squad,-1,-1,-1,-1,-1]
	for n in 450:
		b.step()
		if u.embarked() and times[1]<0: times[1]=b.time
		elif times[1]>=0 and not u.ride and times[2]<0: times[2]=b.time
		if u.garrison>=0:
			times[3]=b.time
			break
	var start:Vector2=u.pos
	if u.garrison>=0:
		var tank=spawn(b,1,2,Vector2(184,120))
		var before:int=u.at_rounds
		tank.cooldown.fill(500.)
		v.cooldown.fill(500.)
		for q in 110:
			b.step()
			if u.at_rounds<before:
				times[4]=b.time
				break
		b.issue(g,b.MOVE,PackedVector2Array([Vector2(20,150)]))
		for q in 30:
			b.step()
			if u.garrison<0 and u.pos.distance_to(at)>9.:
				times[5]=b.time
				break
	print("FLOW ",id," ",plural," ",times," ",start," ",v.pos," ",u.hp," ",b.discipline.cost)
func _init():
	for id in [1,8,9]:
		for plural in 3: trial(id,plural)
	quit()
