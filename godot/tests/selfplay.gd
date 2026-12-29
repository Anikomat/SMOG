extends SceneTree
const Battle=preload("res://sim/battle.gd")
const Command=Battle.Tactics.Commander
const TICKS:=300
var actor:=Command.new()
var rows:=[]
var samples:=[]

const Arenas=preload("res://tests/arenas.gd")

func distance(b,g)->float:
	var d:=INF
	for u in g.units:
		if u.state==0 and u.model.k<4 and u.hp>0:
			d=minf(d,u.pos.distance_to(b.points[g.objective]))
	return minf(d,384.)

func play(seed_id:int,layout:int,team:int):
	var b:=Battle.new(seed_id,Arenas.arena(seed_id,layout))
	var rand:=RandomNumberGenerator.new()
	rand.seed=seed_id*89
	b.pilot=[false,false]
	b.money=[60.,60.]
	b.income=.22
	b.create(0,"B",2)
	b.create(1,"B",2)
	# In training both sides sample the same policy. Evaluation swaps
	# exactly one side against the previously deployed group network.
	actor.training=team<0
	actor.rng.seed=seed_id+8175
	actor.samples.clear()
	actor.calls=[0,0]
	b.tactics.commanders=[actor,actor] if team<0 else [actor if team==0 else null,actor if team==1 else null]
	var kits:=[[0,0,1,2,3,5],[0,6,8,10,4,16],[0,0,9,11,12,17],[6,7,1,2,13,14]]
	for g in b.groups:
		var wing:=int(g.id/2)
		var kit:Array=kits[(seed_id/3+wing)%kits.size()]
		g.size=kit.size()
		g.entry=Vector2(384*g.team,64+256*wing)
		g.center=Vector2(42 if g.team==0 else 342,99+186*wing)
		for j in kit.size():
			var p:=g.center+Vector2(rand.randf_range(-12,12),j*10-25)
			b.spawn(g,kit[j],p)
	var returns:=[[],[],[],[]]
	var last_dist:=[0.,0.,0.,0.]
	var last_order:=[-1,-1,-1,-1]
	var last_tk:={}
	var last_loss:=[0.,0.,0.,0.]
	var missions:=[0,0]
	var success:=[0,0]
	var converted_columns:=[0,0]
	var destination:=[-1,-1,-1,-1]
	var captured:=[0,0]
	var reached:=[false,false,false,false]
	var pressure:=[0,0]
	var previous:=b.owner.duplicate()
	var old_scores:=b.scores.duplicate()
	for tick in TICKS:
		if tick%20==0:
			var reserved:=[{},{}]
			for g in b.groups:
				if not g.alive or g.retreat or g.units.is_empty(): continue
				b.tactics.command(b,g,reserved[g.team])
				if g.order_id!=last_order[g.id]:
					last_order[g.id]=g.order_id
					last_dist[g.id]=distance(b,g)
					if destination[g.id]!=g.objective:
						destination[g.id]=-1
					if g.mode==b.COLUMN:
						reached[g.id]=false
						missions[g.team]+=1
						destination[g.id]=g.objective
		b.step()
		if b.time%5: continue
		for side in 2:
			pressure[side]+=b.owner.count(side)
			for i in b.points.size():
				if b.owner[i]==side and previous[i]!=side: captured[side]+=1
		for g in b.groups:
			var side:int=g.team
			var foe:=1-side
			var id:int=g.id
			var goal:int=g.objective
			var now:=distance(b,g)
			var value:float=.08*(b.owner.count(side)-b.owner.count(foe))
			value+=.8*((b.scores[side]-old_scores[side])-(b.scores[foe]-old_scores[foe]))
			value-=.006*(g.lost_value-last_loss[id])
			last_loss[id]=g.lost_value
			value-=.25*(g.tk_cost-last_tk.get(id,0.))
			last_tk[id]=g.tk_cost
			if g.alive and not g.retreat and g.plan_order==g.order_id:
				var near:bool=now<=Battle.CAPTURE_RADIUS
				value+=.012*clampf(last_dist[id]-now,-15,15)
				var converted:bool=b.owner[goal]==side and previous[goal]!=side
				if near and b.presence[goal]==side+1:
					value+=.18 if b.owner[goal]!=side else .035
					if destination[id]==goal and not reached[id]:
						reached[id]=true
						success[side]+=1
					if converted:
						value+=2.5
						if destination[id]==goal:
							# Credit the column even after it unfolds on the objective.
							converted_columns[side]+=1
							destination[id]=-1
							value+=1.25
				if b.owner[goal]==foe and previous[goal]==side: value-=1.5
				if g.cut: value-=.12
				if g.mode==b.COLUMN and not near and now>=last_dist[id]: value-=.06
			returns[id].append(value)
			last_dist[id]=now
		previous=b.owner.duplicate()
		old_scores=b.scores.duplicate()
	if actor.training:
		for s in actor.samples:
			var total:=0.
			var gain:=1.
			var track:Array=returns[s[1]]
			for j in range(s[0]/5,track.size()):
				total+=gain*track[j]
				gain*=.947
			samples.append([s[2],s[3],s[4],s[5],total])
	rows.append({"seed":seed_id,"map":layout,"team":team,"scores":b.scores,"points":[b.owner.count(0),b.owner.count(1)],
		"captures":captured,"point_seconds":pressure,"columns":missions,"arrivals":success,"converted":converted_columns,"calls":actor.calls.duplicate()})

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.size()!=5 or not actor.load_model(args[0]):
		quit(1)
		return
	for i in int(args[3]):
		var s:=int(args[2])+i
		if args[4]=="train": play(s,[0,1,2,3,6,7][s%6],-1)
		else:
			for team in 2: play(s,s%8 if args[4]=="eval" else [0,1,2,3,6,7][s%6],team)
	var out:=FileAccess.open(args[1],FileAccess.WRITE)
	out.store_string(JSON.stringify({"rows":rows,"samples":samples},"",false,true))
	out.close()
	quit()
