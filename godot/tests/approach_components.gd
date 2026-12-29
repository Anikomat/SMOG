extends "res://tests/approach_audit.gd"
# Isolate one mechanism at a time. These observers are read only, after each step.
const SWITCHES:=["enabled","relay","escort","secure"]
var by_role:=[]
var members_walking:=0
var members_sheltered:=0

func before_deploy(b,job):
	super.before_deploy(b,job)
	if job.has("minus"):
		var name:String=job.minus
		assert(name in SWITCHES and job.variant=="active")
		policy.set(name,[false,false])
	for i in 4: by_role.append([0,0,0,0,0,0])

func after_step(b):
	super.after_step(b)
	if b.time<50: return
	for u in b.living:
		if u.role>=4 or u.aerial or u.defence or u.hp<=0 or u.state!=0 or b.groups[u.group].retreat: continue
		var row:Array=by_role[u.role]
		if u.pos.distance_squared_to(u.prev)>.01:
			row[0]+=1
			if u.seen>=b.time:
				row[1]+=1
				if b.map.tiles[b.map.index(u.pos)] not in [2,3]:
					row[2]+=1
					if u.engaged_until<b.time: row[3]+=1
		if not u.people.foot: continue
		var g=b.groups[u.group]
		if g.mode!=b.ADVANCE or u.leg>=u.goals.size(): continue
		var m=u.people
		if maxi(u.engaged_until,u.contact_until)<b.time: continue
		for j in m.health.size():
			if m.health[j]<=0 or m.pos[j].distance_squared_to(m.prev[j])<=.01: continue
			members_walking+=1
			if b.map.tiles[b.map.index(m.pos[j])] in [2,3]:
				members_sheltered+=1
			row[4]+=1
			row[5]+=int(u.seen>=b.time and b.map.tiles[b.map.index(m.pos[j])] not in [2,3])

func report(b) -> Dictionary:
	var result:=super.report(b)
	result.roles=by_role
	result.walking_cover=100.*members_sheltered/maxi(1,members_walking)
	return result
