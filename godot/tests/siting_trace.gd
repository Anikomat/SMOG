extends RefCounted
# Outcome labels are computed after the choice. No reference to any of
# these records exists during normal inference.
var rng:=RandomNumberGenerator.new()
var pending:={}
var rows:=[]
var training:=false

func sample(b,u,inputs:Array,prior:Array,best:int) -> int:
	if not training: return best
	if u.id in pending: finish(b,u.id)
	var pick:=rng.randi_range(0,inputs.size()-1)
	pending[u.id]={"u":u,"x":inputs,"prior":prior,"action":pick,"start":b.time,
		"gain":0.,"harm":0.,"recon":0.,"support":0.,"seen":0,"exposed":0,"fire":0,"cover":0,
		"danger":0,"n":0,"loc":u.pos,"end":u.goals[u.leg]}
	return pick

func contact(u,_v,_tick):
	if u.id in pending: pending[u.id].recon+=1.

func damage(v,u,actual:float,_was:int,_tick:int):
	if v.id in pending: pending[v.id].harm+=actual/v.model.hp
	if u!=null and u.id in pending: pending[u.id].gain+=actual/v.model.hp if v.team!=u.team else -preload("res://sim/discipline.gd").penalty(v,actual,_was)

func fire(_u,_cost): pass

func service(u,supply,repair):
	if u.id in pending: pending[u.id].support+=(supply+repair)*.05

func step(b):
	for id in pending.keys():
		var e:Dictionary=pending[id]
		var u=e.u
		e.n+=1
		if u.hp>0:
			var cover:bool=b.map.tiles[b.map.index(u.pos)] in [2,3]
			e.cover+=int(cover)
			e.seen+=int(u.seen>=b.time)
			e.exposed+=int(u.seen>=b.time and not cover and u.engaged_until<b.time)
			e.fire+=int(u.engaged_until>=b.time)
			e.danger+=int(u.response>=b.time)
		if u.hp<=0 or u.state!=0 or b.time-e.start>=15: finish(b,id)

func finish(b,id):
	var e:Dictionary=pending[id]
	var u=e.u
	pending.erase(id)
	if e.n<=0: return
	var progress:float=(e.loc.distance_to(e.end)-u.pos.distance_to(e.end))/maxf(1.,e.n*b.DT*u.model.speed)
	rows.append([u.role,e.x,e.prior,e.action,[e.seen,e.exposed,e.fire,e.cover,e.danger,e.n,
		e.gain,e.harm,e.recon,e.support,progress,int(u.hp<=0)]])
