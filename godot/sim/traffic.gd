extends RefCounted
# One combat-space index for moving hulls, individual soldiers, fire lanes
# and blast safety. Passengers have no outside body. A house protects its
# occupants from contact but its windows still count in the blast query.
const CELL:=24.
const STRIDE:=4096
# The margin is used for bin membership only. Collision and actual shots
# still use physical body radii, independent of intended weapon dispersion.
const SAFETY_FAN=preload("res://sim/fire_geometry.gd").SAFETY_FAN
const IMPACT:={"kind":"ram","vs":[1.,1.,1.,1.,1.,1.,1.],"damage":1.,"indirect":true}
var stamp:=-1
var bins:={}
var active:=[]
var owners:=[]
var points:=PackedVector2Array()
var radii:=PackedFloat32Array()
var motions:=PackedVector2Array()
var floors:=PackedFloat32Array()
var seats:=PackedInt32Array()
var hulls:=PackedInt32Array()
var count:=0

func rebuild(b):
	stamp=b.time
	for list in active: list.clear()
	active.clear()
	hulls.clear()
	var old:=count
	count=0
	for u in b.living:
		if u.hp<=0. or u.embarked() or u.altitude>3.: continue
		if u.people.foot:
			for j in u.people.health.size():
				if u.people.health[j]>0.: add(b,u,u.people.pos[j],j,.34)
		else:
			if not u.aerial: hulls.append(count)
			add(b,u,u.pos,-1,1.14 if u.role==2 else .89)
	for i in range(count,old): owners[i]=null

func add(b,u,p:Vector2,seat:int,radius:float):
	var i:=count
	count+=1
	if count>owners.size():
		var n:=maxi(128,count*2)
		owners.resize(n)
		points.resize(n)
		seats.resize(n)
		radii.resize(n)
		floors.resize(n)
		motions.resize(n)
	owners[i]=u
	seats[i]=seat
	points[i]=p
	radii[i]=radius
	floors[i]=b.map.altitude(p)
	motions[i]=p-(u.prev if seat<0 else u.people.prev[seat])
	# Duplicate edge bodies only. A ray visits a single chain of cells.
	var margin:=radius+.13+SAFETY_FAN
	for y in range(floori((p.y-margin)/CELL),floori((p.y+margin)/CELL)+1):
		for x in range(floori((p.x-margin)/CELL),floori((p.x+margin)/CELL)+1):
			var key:=y*STRIDE+x
			if not bins.has(key): bins[key]=[]
			var list:Array=bins[key]
			if list.is_empty(): active.append(list)
			list.append(i)

func friendly_at(b,team:int,p:Vector2,r:float,exclude=null) -> bool:
	if stamp!=b.time: rebuild(b)
	for y in range(floori((p.y-r)/CELL),floori((p.y+r)/CELL)+1):
		for x in range(floori((p.x-r)/CELL),floori((p.x+r)/CELL)+1):
			var list=bins.get(x+y*STRIDE)
			if list==null: continue
			for i:int in list:
				var v=owners[i]
				if v!=exclude and v.team==team and v.hp>0 and points[i].distance_squared_to(p)<=r*r and (seats[i]<0 or v.people.health[seats[i]]>0.): return true
	return false

# Return the first body along the actual ray. Intended safety checks consider
# friendly silhouettes only. Ballistic resolution includes both teams.
func intercept(b,u,v,seat:int,a:Vector2,end:Vector2,za:float,zb:float,safety:bool,fan:=0.) -> Vector2:
	if stamp!=b.time: rebuild(b)
	var d:=end-a
	var length2:=d.length_squared()
	var best:=Vector2(1.,-1.)
	if length2<=.0001: return best
	var c:=Vector2i((a/CELL).floor())
	var finish:=Vector2i((end/CELL).floor())
	var step:=Vector2i(d.sign())
	var sx:=CELL/absf(d.x) if d.x else INF
	var sy:=CELL/absf(d.y) if d.y else INF
	var tx:=((c.x+int(d.x>0))*CELL-a.x)/d.x if d.x else INF
	var ty:=((c.y+int(d.y>0))*CELL-a.y)/d.y if d.y else INF
	while true:
		var list=bins.get(c.x+c.y*STRIDE)
		if list!=null:
			for i:int in list:
				var q=owners[i]
				if q==v or q.hp<=0. or (safety and q.team!=u.team) or q.garrison>=0 or q.embarked(): continue
				if q==u and (seats[i]==seat or seat<0): continue
				if seats[i]>=0 and q.people.health[seats[i]]<=0.: continue
				var rel:=points[i]-a
				var t:=d.dot(rel)/length2
				if t<=.00001 or t>=1.: continue
				var r:=radii[i]+(.13+t*fan if safety else 0.)
				var cross:=rel.cross(d)
				var perpendicular:=cross*cross/length2
				if perpendicular>r*r: continue
				var entry:=maxf(.00001,t-sqrt((r*r-perpendicular)/length2))
				if entry>=best.x: continue
				var height:=lerpf(za,zb,t)-floors[i]
				if height<-.25 or height>(1.89 if seats[i]>=0 else 3.2): continue
				best=Vector2(entry,i)
		if c==finish or (best.y>=0 and best.x<=minf(tx,ty)): break
		if c.y==finish.y or (c.x!=finish.x and tx<ty):
			c.x+=step.x
			tx+=sx
		else:
			c.y+=step.y
			ty+=sy
	return best

# Predict short crossings from the previous completed step. Every driver
# sees the same motion snapshot, independent of the order of group updates.
# At walking speed an ally can still pass through a tight formation.
func safe_speed(u,dest:Vector2,speed:float,dt:float) -> float:
	if speed<1.5 or count==0: return speed
	var a:Vector2=u.pos
	var aim:=a.direction_to(dest)
	var axis:=Vector2.from_angle(u.heading)
	if axis.dot(aim)<0.: axis=-axis
	var stride:=minf(speed*dt,a.distance_to(dest))
	var reach:=maxf(6.,stride*2.3+3.8)
	var own:=1.14 if u.role==2 else .89
	var result:=speed
	var loading=u.rider.get_ref() if u.rider else null
	for y in range(floori((a.y-reach)/CELL),floori((a.y+reach)/CELL)+1):
		for x in range(floori((a.x-reach)/CELL),floori((a.x+reach)/CELL)+1):
			var list=bins.get(x+y*STRIDE)
			if list==null: continue
			for j:int in list:
				var rel:=points[j]-a
				if rel.length_squared()>reach*reach: continue
				var v=owners[j]
				if v==u or v==loading or v.team!=u.team or v.aerial or v.garrison>=0 or v.hp<=0. or v.embarked(): continue
				if seats[j]>=0 and v.people.health[seats[j]]<=0.: continue
				var ahead:=rel.dot(axis)
				if ahead<.01: continue
				var gap:=own+radii[j]+.38
				var other:=motions[j]
				var closing:=axis*stride-other
				var t:=rel.dot(closing)
				if t<0.: continue
				t=minf(2.3,t/maxf(.0001,closing.length_squared()))
				if (rel-closing*t).length_squared()>gap*gap: continue
				# Speed-match a convoy. Meet an oncoming crossing at a crawl,
				# with both drivers below the combined damage threshold.
				var lead:=maxf(0.,other.dot(axis)/dt)
				var cap:=maxf(1.36,lead+maxf(0.,ahead-gap-.6)*.88)
				if cap<result:
					result=cap
					u.yield_until=stamp+2
					if cap<=1.36: return cap
	return result

func contacts(b):
	if stamp!=b.time: rebuild(b)
	for idx in hulls:
		var u=owners[idx]
		if u.hp<=0. or u.crash_until>=b.time: continue
		var path:Vector2=u.pos-u.prev
		if path.length_squared()<.0001: continue
		var p:Vector2=u.pos
		var checked:={}
		var reach:=maxf(6.,path.length()+3.)
		for y in range(floori((p.y-reach)/CELL),floori((p.y+reach)/CELL)+1):
			for x in range(floori((p.x-reach)/CELL),floori((p.x+reach)/CELL)+1):
				var list=bins.get(x+y*STRIDE)
				if list==null: continue
				for j:int in list:
					if j==idx or checked.has(j) or p.distance_squared_to(points[j])>reach*reach: continue
					checked[j]=true
					touch(b,idx,j,path)

func touch(b,i:int,j:int,path:Vector2):
	var u=owners[i]
	var v=owners[j]
	var seat:=seats[j]
	if v.hp<=0. or u.hp<=0. or v.garrison>=0 or u.crash_until>=b.time or v.aerial: return
	if seat>=0 and v.people.health[seat]<=0.: return
	if u.rider and u.rider.get_ref()==v: return
	var prev:Vector2=v.prev if seat<0 else v.people.prev[seat]
	var motion:=points[j]-prev
	var approach:=path-motion
	var diff:Vector2=prev-u.prev
	var span:=diff.length()
	if span<.01 or approach.dot(diff)<=0.: return
	var forward:=path.dot(diff)/span
	if forward<=0.: return
	var speed:float=approach.dot(diff)/span/b.DT
	var close:=diff-approach*clampf(diff.dot(approach)/maxf(.00001,approach.length_squared()),0.,1.)
	var radius:=radii[i]+radii[j]
	# Slow down before entering a friendly crossing. Persistent walking overlap
	# and coincident spawns are not ram impacts.
	if u.team==v.team and diff.dot(path)>0. and absf(diff.cross(path))<path.length()*(radius+.65):
		u.yield_until=b.time+3
	if close.length_squared()>radius*radius or span<radius*.90 or speed<3.4: return
	if not b.map.passable(u.prev,prev,true,.05): return
	if seat>=0:
		if forward/b.DT<3.3: return
		b.discipline.run_over[u.team]+=1
		var severity:=clampf((forward/b.DT-2.)/4.,.35,1.6)
		b.weapons.damage(b,v,IMPACT,u,points[j],v.people.max_hp*severity,seat)
		u.yield_until=b.time+4
		return
	if b.time-u.last_collision<9 or b.time-v.last_collision<9: return
	if forward< -motion.dot(diff)/span: return
	u.last_collision=b.time
	v.last_collision=b.time
	u.crash_until=b.time+3
	v.crash_until=b.time+3
	b.discipline.crashes[u.team]+=1
	var weight:float=(1.65 if u.role==2 else 1.)/(1.65 if v.role==2 else 1.)
	var amount:=clampf((speed-2.)*.98,1.,23.)
	b.weapons.damage(b,v,IMPACT,u,v.pos,amount*weight)
	# Recoil belongs to the initiating driver as well on a friendly collision.
	b.weapons.damage(b,u,IMPACT,u if u.team==v.team else v,u.pos,amount*.55/weight)
