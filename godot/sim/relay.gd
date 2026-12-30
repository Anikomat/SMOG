extends RefCounted
# Choose soldiers who can actually cover a move. Contacts come from the
# previous visibility pass. Never follow the object after it leaves sight.
const Group=preload("res://sim/battlegroup.gd")
const Weapons=preload("res://sim/weapons.gd")
const Squad=preload("res://sim/squad.gd")

static func visible(b,u:Squad,at:Vector2,radius:=22.) -> Squad:
	var guns:Weapons=b.weapons
	var near:=Vector2i(at/guns.CELL)
	var side:int=guns.side
	var now:int=b.time
	var best:Squad
	var d2:=radius*radius
	var bins:Array=guns.bins[1-u.team]
	var span:float=radius+guns.ground_step
	var unit:int=guns.CELL
	var left:=maxi(maxi(0,near.x-1),floori((at.x-span)/unit))
	var right:=mini(mini(side,near.x+2),floori((at.x+span)/unit)+1)
	var low:=maxi(maxi(0,near.y-1),floori((at.y-span)/unit))
	var high:=mini(mini(side,near.y+2),floori((at.y+span)/unit)+1)
	for y in range(low,high):
		for x in range(left,right):
			var list:Array=bins[x+y*side]
			if list.size()>7:
				var dx:=maxf(0.,absf(at.x-(x+.5)*unit)-unit*.5-guns.ground_step)
				var dy:=maxf(0.,absf(at.y-(y+.5)*unit)-unit*.5-guns.ground_step)
				if dx*dx+dy*dy>d2: continue
			for v:Squad in list:
				if v.seen<now or v.hp<=0 or v.aerial: continue
				var d:=at.distance_squared_to(v.pos)
				if d<d2:
					if d==0.: return v
					d2=d
					best=v
	return best

# An unloaded weapon, a lost specialist and a shot blocked by a hill
# cannot anchor the other half of a squad. Keep recent bursts planted.
static func viable(b,u:Squad,v:Squad,j:int,holding:bool) -> float:
	var m:=u.people
	var start:Vector2=m.pos[j]
	var kit:Array=u.model.kits[j]
	var recent:bool=holding and b.time-m.last_shot[j]<=2
	var best:=-1.
	for k in kit.size():
		var wait:int=m.reload_at[j*2+k]-b.time
		if wait>2 and not recent: continue
		var w:Dictionary=u.model.weapons[int(kit[k])]
		if w.vs[v.protection]<=.02 or w.indirect or not u.can_fire(w): continue
		if w.anti_tank and (v.protection==5 or (v.role==3 and u.at_rounds<=1 and v.id!=u.source)): continue
		if v.people.foot:
			if not b.weapons.member_target(b,start,v,w,j+b.time).is_finite(): continue
		else:
			var dist:=start.distance_squared_to(v.pos)
			if dist>w.range*w.range or dist<w.min*w.min or not b.map.clear(start,v.pos,true): continue
		best=maxf(best,(1.3 if w.kind=="mg" else 1.)-.15*maxi(0,wait) if wait<=2 else .5)
	return best

static func prepare(b,g:Group,u:Squad):
	var m:=u.people
	var now:int=b.time
	var old:int=m.watch
	m.watch=0
	if old: m.guard.fill(0)
	if g.retreat or g.mode!=b.ADVANCE or u.leg>=u.goals.size() or u.state!=0 or now<u.avoid_until or m.alive<2: return
	if u.hold_fire and now<u.next_plan-3: return
	var expires:int=u.contact_until
	if b.weapons.active.is_empty(): return
	var v:Squad
	if expires>=0 and expires>=now-6:
		var contact:Vector2=u.contact
		v=visible(b,u,contact)
	# A neighbour can have spotted a contact before our first volley.
	# Scan only the local cells, stagger checks and revalidate every hold.
	if v==null and (old or (u.id+now)%3==0):
		v=visible(b,u,u.pos,minf(64.,u.model.directRange+10.))
	if v==null: return
	var scores:=PackedFloat32Array()
	scores.resize(m.health.size())
	scores.fill(-1.)
	var changing:bool=now>=m.handoff or old==0
	var limit:=maxi(1,m.alive/2)
	var confirmed:=0
	# A valid incumbent gains 3 points until handoff. Even the strongest
	# new candidate scores at most 1.65, so skip its ray when all slots hold.
	for pass_id in (1 if changing else 2):
		for j in m.health.size():
			var held:=bool(old&(1<<j))
			if not changing and held!=(pass_id==0): continue
			if m.health[j]<=0 or u.pos.distance_squared_to(m.pos[j])>17.*17.: continue
			if u.fire_site and u.fire_site.member==j and u.fire_site.arrived<0: continue
			var value:=viable(b,u,v,j,held)
			if value<0.: continue
			if held and not changing: value+=3.
			if changing and not (m.previous_watch&(1<<j)): value+=2.
			if b.map.sheltered(m.pos[j]): value+=.35
			scores[j]=value
			confirmed+=1
		if confirmed>=limit: break
	# Preserve a moving element. A ready replacement takes over only
	# after the previous one has had a chance to complete its burst.
	for n in mini(limit,confirmed):
		var j:=0
		for i in scores.size():
			if scores[i]>scores[j]: j=i
		if scores[j]<0.: break
		scores[j]=-1.
		m.watch|=1<<j
		m.guard[j]=now+1
	if m.watch: m.watch_focus=v.pos
	if m.watch and changing:
		m.previous_watch=m.watch
		m.handoff=now+5
