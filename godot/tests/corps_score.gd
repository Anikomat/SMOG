extends RefCounted
# One scorer per group. Damage and survival include both echelons. Only
# the original frontline is expected to reach the order and hold formation.
const Battle=preload("res://sim/battle.gd")
const Squad=Battle.Squad
const Approach=preload("res://sim/approach.gd")
const RADIUS:=45. # 90 m
const BANDS:=[8.,13.,21.]

# Shared only within this battle, rebuilt once per sampled tick. The firing
# bins in Weapons contain visible enemies, not every friendly neighbour.
class Frame:
	var tick:=-1
	var bins:=[{},{}]
	var shots:={}

var frame:Frame
var axis:=Vector2.RIGHT
var strength:=0.
var damage_start:=0.
var initial:={}
var targets:={}
var depths:={}
var expected:=[0.,0.,0.]
var ticks:=0
var progress:=0.
var touched:={}
var present:=0
var shape:=[0.,0.,0.]
var widths:=0.
var measured:=0
var internal:=0
var external:=0
var together:=0

static func frontline(u:Squad) -> bool:
	return u.role<4 and not u.aerial and not u.defence

static func active(u:Squad) -> bool:
	return u.hp>0. and u.state==0 and not u.ride and not u.staging and frontline(u)

func setup(b:Battle,g:Battle.Group,goal:Vector2):
	if not b.has_meta(&"corps_frame"): b.set_meta(&"corps_frame",Frame.new())
	frame=b.get_meta(&"corps_frame")
	axis=g.center.direction_to(goal)
	if axis.is_zero_approx(): axis=g.entry.direction_to(goal)
	if axis.is_zero_approx(): axis=Vector2.RIGHT if g.team==0 else Vector2.LEFT
	damage_start=g.damage_dealt
	for u in g.units:
		if u.hp<=0.: continue
		strength+=u.hp
		initial[u.id]=u.hp
		if not frontline(u): continue
		# Freeze assigned slots here. A later retreat, service route or
		# pathfinding detour must never move the goalposts.
		var mark:=goal if u.goals.is_empty() else u.goals[-1]
		targets[u.id]=mark
		depths[u.id]=maxf(1.,absf((mark-u.pos).dot(axis)))
	var files:=targets.size()
	if g.mode==b.COLUMN: files=mini(files,[1,3,5][g.columns-1])
	for k in 3:
		expected[k]=BANDS[k]*maxi(0,files-1)
		if g.mode==b.ADVANCE and g.path.get_baked_length()>0.:
			expected[k]=minf(expected[k],g.path.get_baked_length())

func index_frame(b:Battle):
	if frame.tick==b.time: return
	frame.tick=b.time
	frame.shots.clear()
	for grid:Dictionary in frame.bins: grid.clear()
	for v:Squad in b.living:
		if not active(v) or (v.hold_fire and b.time<v.next_plan-3): continue
		var grid:Dictionary=frame.bins[v.team]
		var cell:=Vector2i((v.pos/RADIUS).floor())
		if not grid.has(cell): grid[cell]=[]
		grid[cell].append(v)

func assistance(b:Battle,u:Squad):
	if b.tactics==null: return
	var reports:Array=b.tactics.siting.contacts(b,u,true)
	if reports.is_empty(): return
	var grid:Dictionary=frame.bins[u.team]
	var cell:=Vector2i((u.pos/RADIUS).floor())
	var flags:=0
	for y in range(cell.y-1,cell.y+2):
		for x in range(cell.x-1,cell.x+2):
			var nearby=grid.get(Vector2i(x,y))
			if nearby==null: continue
			for v:Squad in nearby:
				var flag:=1 if v.group==u.group else 2
				if flags&flag or v==u or v.pos.distance_squared_to(u.pos)>RADIUS*RADIUS: continue
				# Cache each potential shooter's available fire on each
				# observed target for every friendly group this second.
				if not frame.shots.has(v.id): frame.shots[v.id]={}
				var ready:Dictionary=frame.shots[v.id]
				for report in reports:
					var at:Vector2=report[0]
					if not ready.has(at): ready[at]=Approach.supports(b,v,report)
					if not ready[at]: continue
					flags|=flag
					if flag==1: internal+=1
					else: external+=1
					if flags==3: return
					break

func sample(b:Battle,g:Battle.Group):
	ticks+=1
	if g.units.is_empty() or targets.is_empty(): return
	index_frame(b)
	var line:Array[Squad]=[]
	var low:=INF
	var high:=-INF
	for u in g.units:
		if not targets.has(u.id) or not active(u): continue
		line.append(u)
		var across:=axis.cross(u.pos)
		low=minf(low,across)
		high=maxf(high,across)
		var offset:Vector2=targets[u.id]-u.pos
		var depth:float=depths[u.id]
		var advance:=clampf(1.-absf(axis.dot(offset))/depth,0.,1.)
		progress+=advance*clampf((92.-absf(axis.cross(offset)))/30.,0.,1.)
		if offset.length_squared()<=pow(clampf(depth*.34,4.,16.),2):
			touched[u.id]=true
			present+=1
		assistance(b,u)
	if line.size()<2: return
	var width:=high-low
	widths+=width
	measured+=1
	for u in line:
		var nearest:=INF
		for v in line:
			if v!=u: nearest=minf(nearest,u.pos.distance_squared_to(v.pos))
		nearest=sqrt(nearest)
		if nearest<=RADIUS: together+=1
		for k in 3:
			var band:float=BANDS[k]
			var fit:=maxf(0.,1.-absf(width-expected[k])/maxf(band,expected[k]))
			shape[k]+=.45*maxf(0.,1.-absf(nearest-band)/band)+.55*fit

func result(_b:Battle,g:Battle.Group) -> Array:
	var alive:=0.
	for u in g.units:
		if initial.has(u.id): alive+=clampf(u.hp,0.,initial[u.id])
	var health:=maxf(1.,strength)
	var n:=float(maxi(1,targets.size()))
	var total:=n*maxi(1,ticks)
	# Missing units do not improve cohesion. Index 10 is the complement
	# of time spent in touch, including lost slots. Index 11 counts help
	# from a second group, separately from within-group support at 9.
	return [clampf((g.damage_dealt-damage_start)/health,0.,1.),alive/health,
		progress/total,touched.size()/n,present/total,shape[0]/total,shape[1]/total,
		shape[2]/total,Battle.Pace.metres(widths/maxi(1,measured)),internal/total,
		1.-together/total if not targets.is_empty() and ticks else 0.,external/total]
