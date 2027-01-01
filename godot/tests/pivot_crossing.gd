extends SceneTree
## Reservation regression. A stationary tracked pivot has not committed to
## the crossing projected by its instantaneous heading. A moving column,
## a locked pair and a parked bumper must keep their ordinary safeguards.
const Battle=preload("res://sim/battle.gd")
var failures:=0

func test(mode:int):
	var grid:=PackedByteArray()
	grid.resize(40*40)
	grid.fill(1)
	var b:=Battle.new(882,{"extent":320,"grid":grid,"elevation":[],"points":[[244,160,-1]]})
	b.time=44
	var g=b.groups[0]
	var truck=b.spawn(g,5,Vector2(100,100))
	truck.freight=true
	truck.heading=0.
	truck.goals=PackedVector2Array([Vector2(280,100)])
	truck.route=truck.goals.duplicate()
	truck.prev=truck.pos-Vector2.RIGHT
	truck.before=truck.pos-Vector2.RIGHT*2.
	var tank=b.spawn(g,2,Vector2(109,94) if mode in [0,1,5,6] else Vector2(104,100))
	if mode==4:
		tank.pos=truck.pos+Vector2(2.15,0.)
	tank.heading=PI*.5 if mode in [0,1,5,6] else PI
	tank.goals=PackedVector2Array([Vector2(109,220) if mode in [1,5,6] else Vector2(50,tank.pos.y)])
	tank.route=tank.goals.duplicate()
	tank.prev=tank.pos-Vector2.DOWN if mode==1 else tank.pos
	if mode==0: tank.slewing=true
	if mode==2: truck.before=truck.pos
	if mode==4: tank.prev=tank.pos+Vector2(.25,0.)
	if mode==3: tank.leg=1
	b.traffic.rebuild(b)
	# Preserve an existing lease through a short pause. An uncommitted
	# stationary tank, even after it stops slewing, cannot open a new one.
	if mode==5: b.traffic.reserve(0,Vector2(109,100),Vector2.DOWN,false)
	var rate:=b.traffic.safe_speed(truck,truck.goals[0],6.,Battle.DT,b.map)
	var zone:=b.traffic.junction(0,truck.pos)
	print("RIGHT OF WAY ",mode," speed ",rate," reserved ",zone!=null," back ",truck.back_out)
	var ok:bool
	match mode:
		0,6: ok=rate==6. and zone==null
		1,5: ok=rate==0. and zone!=null
		2: ok=rate==0. and zone!=null and truck.back_out
		3: ok=rate==0. and zone==null
		4: ok=rate>=0. and rate*Battle.DT<=.06 and zone==null
	if not ok:
		failures+=1
		printerr("FAIL reservation scenario ",mode)

func _init():
	for mode in 7: test(mode)
	print("PIVOT CROSSING failures ",failures)
	quit(int(failures>0))
