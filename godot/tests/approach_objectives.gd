extends "res://tests/field_arena.gd"
# Offline only. Presence flags come from capture() and are never a planning input.
var arrival:=[-1,-1,-1,-1,-1]
var taken:=[-1,-1,-1,-1,-1]
var contest:=[0,0,0,0,0]
var alone:=[0,0,0,0,0]
var occupations:=[0,0,0,0,0]
var by_role:=[]
var seq:={}
var worst:=[]
var current:={}
var hot:={}

func before_deploy(b,job):
	if job.variant!="active":
		b.tactics.approach.configure(job.variant)
	for k in 4:
		by_role.append({"exposed":0,"seen":0,"cover":0,"count":0,"stopped":0,"held":0,"arrived":0,"guns":0,"pauses":0,"stalled":0,"no_contact":0,"moving":0,"idle":0})

func stop_run(id):
	if seq.has(id):
		if seq[id]>=8:
			var info:Array=current[id]
			if worst.is_empty() or worst[0]<seq[id]:
				worst=[seq[id],id]+info
		seq.erase(id)
		current.erase(id)

func after_step(b):
	if b.time%5: return
	for n in mini(5,b.points.size()):
		var mask:int=b.presence[n]
		if mask!=0 and arrival[n]<0: arrival[n]=b.time/5
		if b.owner[n]>=0 and taken[n]<0: taken[n]=b.time/5
		if mask==3: contest[n]+=1
		if mask in [1,2]: alone[n]+=1
		occupations[n]=maxi(occupations[n],absi(b.occupation[n]))
	if b.time<50: return
	for u in b.living:
		var g=b.groups[u.group]
		if u.state!=0 or u.hp<=0 or u.role>=4 or u.aerial or u.defence or g.retreat:
			stop_run(u.id)
			continue
		var r:Dictionary=by_role[u.role]
		r.count+=1
		var cover:bool=b.map.tiles[b.map.index(u.pos)] in [2,3]
		if cover: r.cover+=1
		if u.seen>=b.time: r.seen+=1
		if cover or u.seen<b.time or u.engaged_until>=b.time:
			stop_run(u.id)
			continue
		seq[u.id]=seq.get(u.id,0)+1
		current[u.id]=[u.role,g.mode,int(u.pos.x),int(u.pos.y),int(u.leg>=u.goals.size()),int(u.contact_until<b.time),int(u.ammo),b.time/5]
		r.exposed+=1
		if u.contact_until<b.time: r.no_contact+=1
		if u.hold_fire and b.time<u.next_plan-3: r.held+=1
		if u.last_shot>=b.time-10: r.guns+=1
		if u.pos.distance_squared_to(u.prev)>.01:
			r.moving+=1
			continue
		r.stopped+=1
		if u.leg>=u.goals.size(): r.arrived+=1
		elif u.covering_ally>=0 or u.people.watch: r.pauses+=1
		elif u.retry>b.time: r.stalled+=1
		else: r.idle+=1

func report(b) -> Dictionary:
	for id in seq.keys(): stop_run(id)
	return {"arrival":arrival,"taken":taken,"single":alone,"contest":contest,"peak":occupations,"roles":by_role,"worst":worst,"points":b.points.slice(0,5)}
