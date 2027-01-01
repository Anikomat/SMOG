extends SceneTree
## Four recorded demonstrations on the shipping map. The fixtures choose
## spawns, the initial lift and a player order. The observers only read events.
const B=preload("res://sim/battle.gd")
const Cmd=preload("res://sim/player_commands.gd")
var foot:B.Squad
var mate:B.Squad
var carrier:B.Squad
var tank:B.Squad
var enemy:B.Squad
var house:=-1
var mark:=Vector2.INF
var start:=Vector2.INF
var aim:=Vector2.INF
var order:=-1
var at:=0
var logbook:=[]
var count:={}
var hits:={}
var sheltered:=0
var hits_inside:=0
var out_at:=-1
var in_at:=-1
var low_at:=-1
var up_at:=-1
var first:={}
var good:=true
var line:=PackedVector2Array()
var landed:=-1
var mounted_shots:=0
var tree_at:=-1
var cover_at:=-1
var turned_at:=-1
var trail:=0.

func add(b:B,team:int,m:int,p:Vector2) -> B.Squad:
	var g:=b.groups[team]
	g.roster.append(m)
	g.size+=1
	var u:=b.spawn(g,m,p)
	if not b.map.passable(p,p,u.swim,u.clearance): good=false
	return u

func begin(b:B,seed_id:int):
	b.configure_versus(false)
	b.income=0.
	b.air.auto_enabled=false
	b.rng.seed=seed_id
	for g in b.groups:
		g.replenish=false
		g.feed=false
		g.car_lift=false
		g.size=0
		b.issue(g,b.HOLD,PackedVector2Array([g.center]))
	logbook.clear()
	count.clear()
	hits.clear()
	first.clear()
	sheltered=0
	hits_inside=0
	in_at=-1
	out_at=-1
	low_at=-1
	up_at=-1
	good=true
	landed=-1
	mounted_shots=0
	tree_at=-1
	cover_at=-1
	turned_at=-1
	trail=0.
	house=-1
	foot=null
	tank=null
	mate=null
	enemy=null
	carrier=null

func advance(b:B,axis:Vector2,span:float):
	b.weapons.recorder=self
	b.groups[0].center=start
	if enemy: b.groups[1].center=enemy.pos
	var offset:=axis.orthogonal()*span
	Cmd.apply(b,Cmd.order([0],b.ADVANCE,PackedVector2Array([aim+offset,aim-offset])))
	order=b.groups[0].order_id
	line=b.groups[0].line.duplicate()
	at=b.time

func shot(b,u,v,_slot,_person,_steady,_chance,hit):
	if u==carrier and foot.embarked(): mounted_shots+=1
	if not first.has(u.id):
		first[u.id]=b.time-at
		logbook.append([b.time-at,"shot",u.id,v.id,u.pos,v.pos])
	if u==foot and u.garrison>=0:
		if sheltered==0: logbook.append([b.time-at,"window",u.pos,v.pos])
		sheltered+=1
		if hit: hits_inside+=1
	count[u.id]=count.get(u.id,0)+1
	if hit:hits[u.id]=hits.get(u.id,0)+1

func inspect(b:B):
	var t:=b.time-at
	if order!=b.groups[0].order_id or line!=b.groups[0].line: good=false
	if carrier and not foot.embarked() and landed<0:
		landed=t
		logbook.append([t,"dismount",foot.pos])
	if tank and tank.engagement and tank.engagement.mode==B.Squad.Engagement.SUPPORT and cover_at<0: cover_at=t
	if foot.engagement and not foot.engagement.marks.is_empty() and turned_at<0: turned_at=t
	if not foot.embarked() and b.map.tiles[b.map.index(foot.pos)]==2 and tree_at<0:
		tree_at=t
		logbook.append([t,"woods",foot.pos])
	if not foot.embarked() and foot.moving: trail+=foot.pos.distance_to(foot.prev)
	if foot.prone and low_at<0:
		low_at=t
		logbook.append([t,"down",foot.pos])
	if not foot.prone and low_at>0 and up_at<0:
		up_at=t
		logbook.append([t,"up",foot.pos])
	if foot.garrison>=0 and in_at<0:
		in_at=t
		logbook.append([t,"entered",foot.garrison,foot.pos])
	if foot.garrison<0 and in_at>0 and out_at<0:
		out_at=t
		logbook.append([t,"out",foot.pos])

func setup_house(b:B,h:int,k:int,foe:int,offset:float=0.):
	house=h
	var p:Vector2=b.environment.props.pos[h]
	var axis:=Vector2.from_angle(deg_to_rad(k*15.))
	var side:=axis.orthogonal()
	start=p-axis*(14.+offset)
	mark=p
	aim=p+axis*95.
	foot=add(b,0,0,start)
	mate=add(b,0,3,p-axis*5.+side*42.)
	enemy=add(b,1,foe,p+axis*111.)
	advance(b,axis,26.)

func setup_walk(b:B,theta:float,gap:float):
	for _i in 450: b.step()
	var axis:=Vector2.from_angle(deg_to_rad(16.))
	var side:=axis.orthogonal()
	start=Vector2(71.13,337.45)
	aim=start+axis*325.
	mark=start+Vector2.RIGHT.rotated(deg_to_rad(theta))*gap+axis*3.
	foot=add(b,0,0,start)
	mate=add(b,0,6,start+side*16.-axis*3.)
	advance(b,axis,21.)
	if not b.support.request(b,1,"artillery",mark): good=false

func setup_column(b:B,mount:bool,forward:bool):
	var axis:=Vector2.from_angle(deg_to_rad(16.))
	var side:=axis.orthogonal()
	aim=b.points[1]+Vector2.from_angle(4.*PI*.238)*68.
	start=aim-axis*332.
	mark=start+axis*303.
	tank=add(b,0,2,start-axis*25.+side*32.)
	# In the forest demonstration the scouts already hold the edge.
	foot=add(b,0,0,start+Vector2(75,-25) if forward else start)
	mate=add(b,0,6,start+axis*7.-side*24.)
	if mount:carrier=add(b,0,1,start+Vector2(1.,-1.))
	var models:Array=[8,6,0] if mount else [1,6,0,6]
	for i in models.size():
		var defender:=add(b,1,models[i],mark+side*[19.,0.,-21.,-42.][i])
		if i==0: enemy=defender
	advance(b,axis,36.)
	if mount:
		foot.ride=weakref(carrier)
		carrier.rider=weakref(foot)
		b.transport.sync(foot,carrier)
		foot.ride_origin=carrier.pos
		foot.ride_check=85

func setup(b:B,params:Array):
	begin(b,int(params[4]))
	match params[0]:
		"walk": setup_walk(b,float(params[1]),float(params[2]))
		"room": setup_house(b,int(params[1]),int(params[2]),int(params[3]),float(params[5]) if params.size()>5 else 0.)
		"ride","woods","rear": setup_column(b,params[0]=="ride",params[0]=="woods")
		_: good=false

func example(config:Dictionary,params:Array,steps:int) -> bool:
	var b:=B.new(config.seed,config)
	setup(b,params)
	for tick in steps:
		b.step()
		inspect(b)
	print("Freight ",params[0]," first ",first," hits ",hits," mounted ",mounted_shots," landed ",landed,
		" cover ",cover_at," detour ",turned_at," forest ",tree_at," window ",sheltered,"/",hits_inside,
		" inside ",in_at,"..",out_at," prone ",low_at,"..",up_at)
	if not good: return false
	match params[0]:
		"walk": return trail>1. and low_at>0 and up_at>low_at and foot.moving and foot.people.alive>0
		"room": return in_at>0 and out_at>in_at and hits_inside>0 and b.quarters.entries[0]==1 and foot.pos.x>mark.x
		"rear":
			# Original rear start. A screening tank may finish the fight
			# before the riflemen reach the trees. Record that case too.
			return turned_at>0 and trail>20. and (hits.has(foot.id) or b.groups[1].units.is_empty())
	for u in [foot,mate,tank]:
		if not hits.has(u.id): return false
	if cover_at<0: return false
	if carrier: return mounted_shots>0 and landed>0 and first[foot.id]>landed
	return turned_at>0 and first[tank.id]<tree_at and tree_at<first[foot.id]

func _init():
	var cfg:=B.Maps.load_map(B.Maps.folder("freight"),true,false)
	var ok:=true
	for test in [["ride",0,0,0,237,275],["woods",0,0,0,237,340],["rear",0,0,0,237,1150],
			["walk",350,25,0,237,62],["room",7093,0,0,237,0,304]]:
		if not example(cfg,test.slice(0,-1),test[-1]):
			printerr("Check freight example ",test[0])
			ok=false
	quit(int(not ok))
