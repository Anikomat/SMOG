extends RefCounted
# Per-second contributions. Different columns deliberately use a common
# scale before weighting. Unit ids are local to a single episode.
const Supply=preload("res://sim/field_supply.gd")
const WEIGHTS:=[
# task, survival, hits, armor hits, spotting, delivery, repairs, loss, ammo
	[1.5,.6,.9,.1,.2,0,0,1.0,.1], # infantry
	[1.2,.8,.7,.55,.35,0,0,1.2,.2], # mechanized
	[.8,1.1,.6,1.2,.1,0,0,1.6,.2], # armor
	[.45,1.2,.15,0,2.4,0,0,1.3,.10], # reconnaissance
	[.5,1.0,2.4,.25,0,0,0,1.25,.8], # indirect fire
	[0,.1,0,0,0,Supply.DELIVERY_REWARD,.15,Supply.LOSS_PENALTY,0]
]
const Discipline=preload("res://sim/discipline.gd")
var pending_tk:=0.
var events:={}
var observers:={}
var tracks:={}
var roles:={}
var shared:=[]
var previous_cost:=0.0
var previous_loss:=0.0
var totals:=[0.,0.,0.,0.,0.,0.]
var steps:=[0,0,0,0,0,0]
var delivered:=0.0
var repaired:=0.0
var assisted:=0
var shell_damage:=0.0
var last_power:={}

func get_row(u) -> Array:
	if not events.has(u.id): events[u.id]=[0.,0.,0.,0.,0.,0.,0.,0.,0.,0.]
	return events[u.id]

func contact(u,v,tick:int):
	if u.team!=0: return
	observers[v.id]=[u,tick]
	get_row(u)[4]+=.2

func damage(v,u,actual:float,was:int,tick:int):
	if actual<=0: return
	if u!=null and v.team==u.team:
		if u.team!=0: return
		var tk:=Discipline.penalty(v,actual,was)
		roles[u.id]=u.model.k
		get_row(u)[9]+=tk
		pending_tk+=tk
	if v.team==0:
		var row:=get_row(v)
		row[7]+=actual/v.model.hp+.4*(was-v.people.alive)/v.model.seats
		if v.hp<=0: row[7]+=1
	else:
		if u!=null: credit(u,v,actual)
		var spot=observers.get(v.id)
		if spot and spot[1]+15>=tick and spot[0]!=u:
			get_row(spot[0])[4]+=1
			assisted+=1
			observers.erase(v.id)

func credit(u,v,actual:float):
	if u.team!=0: return
	var row:=get_row(u)
	row[2]+=actual/25.0
	if v.model.k in [1,2]: row[3]+=actual/25.0
	if u.model.k==4: shell_damage+=actual

func fire(u,cost:float):
	if u.team==0: get_row(u)[8]+=cost/12.0

func service(u,amount:float,repair:float):
	if u.team!=0: return
	get_row(u)[5]+=amount/15.0
	get_row(u)[6]+=repair/6.0
	delivered+=amount
	repaired+=repair

func measure(b,g):
	var power:=0.0
	var regained:=0.0
	for u in g.units:
		roles[u.id]=u.model.k
		var row:=get_row(u)
		var rating:float=u.people.effective(u)
		if g.mode==b.HOLD:
			# Credit restoration on a real seat, hull or ammunition delta.
			var gain:=maxf(0,rating-last_power.get(u.id,rating))
			regained+=gain
			row[1]+=3.0*gain
		last_power[u.id]=rating
		row[1]+=.08*rating
		if g.mode==b.HOLD:
			power+=rating
		elif u.state==0:
			if u.model.k<4:
				row[0]=.14*rating*clampf((u.pos.x-50)/60.0,0,1)
				power+=rating
			else:
				row[0]=.06*rating if u.pos.x<110 else -.04
		elif u.state==2: row[0]=-.07
	for id in roles:
		var kind:int=roles[id]
		if not tracks.has(id): tracks[id]={}
		if not events.has(id): continue
		var score:=0.0
		var row:Array=events[id]
		for i in 9: score+=float(row[i])*WEIGHTS[kind][i]*(-1 if i>=7 else 1)
		score-=row[9]
		tracks[id][shared.size()]=score
		totals[kind]+=score
		steps[kind]+=1
	var reward:float=power*.07+.08*b.owner.count(0)-.018*(g.lost_value-previous_loss)-.01*(g.spent-previous_cost)
	if g.mode==b.HOLD: reward+=1.4*regained
	shared.append(reward-.35*pending_tk)
	pending_tk=0.
	previous_loss=g.lost_value
	previous_cost=g.spent
	events.clear()

func returns_for(samples:Array) -> Array:
	var result:=[]
	for sample in samples:
		var start:int=sample[0]
		if start>=shared.size(): continue
		var value:=0.0
		var decay:=1.0
		var id:int=sample[1]
		for t in range(start,shared.size()):
			var own:float=tracks[id].get(t,0.0) if id>=0 else 0.0
			value+=decay*(shared[t] if id<0 else own+.32*shared[t])
			decay*=.93
		result.append([sample[3],sample[2],sample[4],sample[5],value])
	return result
