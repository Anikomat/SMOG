extends SceneTree
const Session=preload("res://sim/session.gd")
const Arenas=preload("res://tests/arenas.gd")
const Commands=Session.Commands
const Policy=Session.Battle.Group.Policy
var checks:=0
var failures:=0

func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _init():
	check(FileAccess.file_exists(Policy.PATH) and Policy.valid(JSON.parse_string(FileAccess.get_file_as_string(Policy.PATH)).rows),"trained profile packaged")
	check(Policy.valid(Policy.rows) and not Policy.valid([[1,2,3]]),"profile dimensions")
	var invalid:=Policy.rows.duplicate(true)
	invalid[3][0]=1.3
	check(not Policy.valid(invalid),"reject inverted spacing")
	var s:=Session.new(Arenas.arena(487,0))
	var b:=s._battle
	b.pilot=[false,false]
	b.map.tiles.fill(0)
	var g:=b.groups[0]
	g.center=Vector2(75,192)
	g.entry=Vector2(0,192)
	g.roster=[2,2,2,2,2,2]
	g.size=g.roster.size()
	for i in g.size: b.spawn(g,2,g.center+Vector2(0,i*12-30))
	var front:=PackedVector2Array([Vector2(255,120),Vector2(255,264)])
	b.issue(g,b.ADVANCE,front)
	var serial:=g.order_id
	check(g.density==1 and g.tempo==1,"balanced standard default")
	for tempo in 3:
		s._apply(["tempo",[0],tempo])
		var last:=0.
		for density in 3:
			s._apply(["density",[0],density])
			check(g.density==density and g.tempo==tempo and g.line==front and g.order_id==serial,"axes independent, order unchanged")
			var width:=g.units[0].goals[-1].distance_to(g.units[-1].goals[-1])
			check(width>last+10.,"increasing width")
			last=width
	check(Commands.allowed(["density",[0,1],2],384) and not Commands.allowed(["density",[0,1],"bad"],384),"LAN validation")
	b.versus=true
	b.configure_versus(true)
	Commands.apply(b,["density",[0,1,2,3],0],1)
	check(g.density==2 and b.groups[1].density==0 and b.groups[3].density==1,"opponent and AI isolated")
	var v:=g.units[0]
	v.pos.x+=42.
	b.time=10
	s._apply(["density",[0],0])
	b.reinforcements.pace(b,g)
	check(g.gathering and v.regroup and g.tempo==2,"tight even on a direct push")
	b.time+=120
	b.reinforcements.pace(b,g)
	check(not v.regroup,"bounded waiting")
	s._apply(["tempo",[0],0])
	s._apply(["density",[0],2])
	b.reinforcements.pace(b,g)
	check(not v.regroup,"loose even on fire-first push")
	var line:=PackedVector2Array([Vector2(125,192),Vector2(180,189),Vector2(240,210)])
	b.issue_many([0],b.COLUMN,line)
	v.leg=1
	var plan=g.spear
	var service:=g.units[-1]
	service.state=b.Rotation.OUTBOUND
	service.goals=PackedVector2Array([g.entry])
	s._apply(["density",[0],1])
	check(g.spear==plan and v.leg==1 and g.line==line,"no repeated bend")
	check(service.goals==PackedVector2Array([g.entry]),"service leg unchanged")
	b.withdraw(g,g.entry)
	var destination:=v.goals.duplicate()
	s._apply(["density",[0],0])
	check(g.retreat and v.goals==destination,"withdrawal has priority")
	print("GROUP ORDERS checks ",checks," failures ",failures)
	quit(int(failures>0))
