extends RefCounted
## One painted axis per player order. No references to squads or groups:
## this plan can also be held in a pending order or the undo stack.
const Squad=preload("res://sim/squad.gd")
var serial:int
var spine:=PackedVector2Array()
var distances:=PackedFloat32Array()
var stations:={}
var leader:int
var length:float
var depth_scale:=1.

# A triangular front with bounded files. x is lateral, y is distance behind
# the tip. Fill incomplete ranks symmetrically, including two-group attacks.
static func wedge(i:int,count:int,files:int) -> Vector2:
	var row:=0
	var first:=0
	while first+mini(files,row+1)<=i:
		first+=mini(files,row+1)
		row+=1
	var width:=mini(count-first,mini(files,row+1))
	var side:=i-first-(width-1)*.5
	if width==1 and row>0 and files>1:
		side=.5 if row%2 else -.5
	return Vector2(side,row)

static func role(m:Dictionary) -> int:
	if m.k==2: return 0
	if m.k==1: return 1
	if m.k==3 or m.k==0: return 2
	return 3

func _init(b,groups:Array,axis:PackedVector2Array,number:int):
	serial=number
	var center:=Vector2.ZERO
	var ranks:={}
	for g in groups:
		center+=g.center
		var value:=0.
		for u in g.units:
			if u.hp<=0 or u.state!=0 or u.staging or u.embarked(): continue
			value+=[6,3,1,0][role(u.model)]
		# Empty and reorganising groups can follow later. Avoid choosing
		# an empty command card while mobile elements are available.
		if g.units.is_empty() and not g.arrivals.is_empty():
			for ticket in g.arrivals: value+=[.6,.3,.1,0.][role(b.data.units[ticket.sku])]
		ranks[g.id]=-2 if g.retreat else (-1 if g.size==0 else value)
	center/=groups.size()
	spine.append(center)
	distances.append(0.)
	for p in axis:
		length+=spine[-1].distance_to(p)
		spine.append(p)
		distances.append(length)
	var ordered:=groups.duplicate()
	ordered.sort_custom(func(a,c):
		if ranks[a.id]!=ranks[c.id]: return ranks[a.id]>ranks[c.id]
		var da:float=a.center.distance_squared_to(axis[-1])
		var dc:float=c.center.distance_squared_to(axis[-1])
		return da<dc if da!=dc else a.id<c.id)
	leader=ordered[0].id
	var side:=center.direction_to(axis[-1]).orthogonal()
	# Assign each echelon from left to right, independent of click order.
	var start:=0
	var width:=1
	var max_depth:=0.
	while start<ordered.size():
		var row:=ordered.slice(start,start+width)
		row.sort_custom(func(a,c): return a.center.dot(side)<c.center.dot(side))
		for j in row.size():
			var at:=wedge(start+j,ordered.size(),5)
			stations[row[j].id]=at*Vector2(48.,48.)
			var files:int=[1,3,5][row[j].columns-1]
			var rear:=wedge(maxi(0,row[j].size-1),maxi(1,row[j].size),files)
			max_depth=maxf(max_depth,at.y*48.+rear.y*(7. if files==1 else 9.)+9.)
		start+=width
		width=mini(5,width+1)
	depth_scale=minf(1.,length*.48/maxf(1.,max_depth))

func offset(b,g,u:Squad,index:int) -> Vector2:
	var priority:=role(u.model)
	var before:=0
	var nominal:bool=u.roster_slot>=0 and u.roster_slot<g.roster.size()
	var count:int=g.roster.size() if nominal else g.units.size()
	for j in count:
		var m:Dictionary=b.data.units[g.roster[j]] if nominal else g.units[j].model
		var other:=role(m)
		if other<priority or (other==priority and j<(u.roster_slot if nominal else index)): before+=1
	var local:=wedge(before,count,[1,3,5][g.columns-1])
	local*=Vector2(10.,7. if g.columns==1 else 9.)*g.Policy.interval(g.density)
	if priority==3: local.y+=9.
	var result:Vector2=stations[g.id]+local
	# Even a short tap should move the rear forward, not reverse the column.
	result.y=minf(result.y*depth_scale,length*.60)
	result.x*=clampf(length/96.,.22,1.)
	return result

func sample(at:float,side:float,b,u:Squad) -> Vector2:
	var j:=clampi(distances.bsearch(at),1,spine.size()-1)
	var dir:=spine[j-1].direction_to(spine[j])
	var p:=spine[j-1]+dir*(at-distances[j-1])
	# Close up near bends. Offsetting every vertex by the full frontage
	# makes the inside wing fold backwards on tight curves.
	if j>1 and spine[j-2].direction_to(spine[j-1]).dot(dir)<.93:
		side=clampf(side,-.52*(at-distances[j-1]),.52*(at-distances[j-1]))
	if j+1<spine.size() and dir.dot(spine[j].direction_to(spine[j+1]))<.93:
		var room:=maxf(0.,distances[j]-at)*.52
		side=clampf(side,-room,room)
	var across:=dir.orthogonal()*side
	for attempt in 5:
		var q:=p+across
		if q==q.clampf(2.,b.map.extent-2.) and (u.aerial or b.map.passable(p,q,u.swim,u.clearance)): return q
		across*=.5
	return p

func goals(b,g,u:Squad,index:int):
	var pos:=offset(b,g,u,index)
	u.spear_depth=pos.y
	for j in range(1,spine.size()):
		var at:=float(distances[j])*(1.-pos.y/maxf(1.,length))
		u.goals.append(sample(at,pos.x,b,u))

# Follow live forward elements, not array order. Compare remaining route
# lengths so that a turn cannot flip which wing is ahead. A disabled or
# separated lead never stops the attack indefinitely.
func limit(b,g,u:Squad) -> float:
	if u.spear_depth<=0. or u.leg>=u.goals.size() or u.aerial: return INF
	var front=b.groups[leader]
	if front.spear!=self or front.units.is_empty(): front=g
	var closest:=INF
	var rolling:=0.
	for v in front.units:
		if v.state!=0 or v.staging or v.ride or v.hp<=0 or v.aerial or v.garrison>=0: continue
		if v.spear_depth>=u.spear_depth: continue
		if v.leg>=v.goals.size(): return INF
		if v.leg>u.leg: return INF
		if v.leg==u.leg:
			var remaining:float=v.pos.distance_to(v.goals[v.leg])
			if remaining<closest:
				closest=remaining
				rolling=v.pos.distance_to(v.prev)/Squad.DT if v.moving else 0.
	if closest==INF: return INF
	var clearance:=u.pos.distance_to(u.goals[u.leg])-closest
	if clearance>0.:
		u.column_wait=-1
		return maxf(2.5,rolling+.55*(clearance-1.))
	if u.column_wait<0: u.column_wait=b.time
	if b.time-u.column_wait<[38,18,6][g.tempo]: return maxf(0.,rolling+.55*(clearance-1.))
	return INF
