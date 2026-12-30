extends SceneTree
# The player orders a push through an occupied sector. Both sides have
# ordinary ammunition, rotation and paid repairs, without any forced damage.
const S=preload("res://sim/session.gd")
const B=S.Battle
const F=B.Deployment.Formation
const A=preload("res://tests/arenas.gd")

func duel(seed_id:int,mode:int,tempo:int):
	var layout:=A.arena(928311+seed_id,seed_id%8)
	layout.seed=928311+seed_id
	var session:=S.new(layout)
	var b=session._battle
	b.pilot=[false,false]
	var group=b.groups[0]
	var threat=b.groups[1]
	var p:=Vector2(270,193)
	var force:=F.pack(b.data,[2,4,8,12][seed_id%4],1)
	var rival:=F.pack(b.data,[4,6,2,10][seed_id%4],1)
	session._apply(["buy",0,force])
	session._apply(["tempo",[0],tempo])
	b.buy(threat,rival)
	var line:=PackedVector2Array([p])
	if mode==b.ADVANCE: line=PackedVector2Array([p-Vector2(0,50),p+Vector2(0,50)])
	if mode==b.COLUMN: line=PackedVector2Array([Vector2(80,206),Vector2(146,232),Vector2(228,231),p])
	session._apply(["order",[0],mode,line])
	b.issue(threat,b.ADVANCE,PackedVector2Array([Vector2(196,125),Vector2(196,245)]))
	var initial:int=group.order_id
	var row:={"seed":seed_id,"mode":mode,"tempo":tempo,"reached":0,"slots":0,"survivors":0,"started":0,"tick":-1,"near":0,"inside":0,"late":0,"open":0,"paused":0,"cover":0,"delay":0,"loss":0,"retreat":0,"engaged":0,"duty":0,"moved":0}
	var seen:={}
	var touched:={}
	var slots:={}
	var held:={}
	var stops:={}
	for n in 550:
		b.step()
		if group.retreat or initial!=group.order_id:
			row.retreat+=1
			continue
		for u in group.units:
			if u.state or u.staging or u.role>=4 or u.defence or u.hp<=0.: continue
			if not seen.has(u.id): seen[u.id]=true
			if u.pos.distance_to(p)<62.:
				row.near+=1
				touched[u.id]=true
				slots[u.slot]=true
				if row.tick<0: row.tick=b.time
			if u.pos.x>=192.: row.inside+=1
			if u.pos.x<108.: row.late+=1
			if u.embarked() or u.goals.is_empty() or u.leg>=u.goals.size() or u.pos.distance_to(p)<62.: continue
			row.open+=1
			if u.engaged_until>=b.time: row.engaged+=1
			if u.avoid_until>b.time or u.garrison>=0 or u.house_goal>=0: row.cover+=1
			if u.regroup: row.delay+=1
			if u.moving: row.moved+=1
			if not held.has(u.id) or u.pos.distance_to(held[u.id])>5.:
				held[u.id]=u.pos
				stops[u.id]=b.time
			if b.time-stops[u.id]>=50: row.paused+=1
	row.reached=touched.size()
	row.slots=slots.size()
	for u in group.units:
		if u.hp>0. and touched.has(u.id): row.survivors+=1
	row.started=seen.size()
	row.loss=group.lost_value
	row.duty=b.scores[0]-b.scores[1]
	return row

func _init():
	var args:=OS.get_cmdline_user_args()
	var modes:=[1,2,3]
	if args.size(): modes=[int(args[0])]
	var start:=128 if "--unseen" in args else 0
	var count:=24 if "--long" in args else (8 if "--full" in args else 2)
	for m in modes:
		for key in range(start,start+count):
			for tempo in 3: print("RUN ",JSON.stringify(duel(key,m,tempo)))
	print("ORDER CONTACT complete")
	quit()
