extends RefCounted
# Plan one rendezvous, then launch individual aircraft at the map boundary.
# All sampling is deterministic and independent of the hit and damage RNG.
const C=preload("res://sim/air_catalog.gd")
const Jet=preload("res://sim/airframe.gd")

class Leg:
	var plane:Jet
	var gate:=Vector2.ZERO
	var aim:=Vector2.ZERO
	var inward:=Vector2.ZERO
	var outward:=Vector2.ZERO
	var offset:=Vector2.ZERO
	var sweep:=false
	var bias:=0.
	var travel:=0.
	var tick:=0
	var path:=PackedVector2Array()

# A support flight approaches its reported contact from either
# friendly flank or the rear, never over the opponent's end of the map.
static func plan(b,air,f,anchor:Vector2,track) -> Array[Leg]:
	var size:float=air.extent
	var forward:=1. if f.team==0 else -1.
	var rear:=.1 if f.team==0 else size-.1
	var depth:=absf(anchor.x-rear)
	var ready:=[]
	for p in f.aircraft:
		if p.state==Jet.READY: ready.append(p)
	var n:=ready.size()
	var legs:Array[Leg]=[]
	if n==0: return legs
	if f.task==C.CARPET:
		# Fixed lanes keep each surviving aircraft over its own strip.
		var area:=C.footprint(anchor,size)
		for i in n:
			var leg:=Leg.new()
			leg.plane=ready[i]
			var lane:=C.drop_point(area,leg.plane.index,0)
			leg.gate=Vector2(rear,lane.y)
			leg.inward=Vector2(forward,0.)
			leg.outward=-leg.inward
			leg.aim=leg.gate+leg.inward*(size*2.)
			leg.tick=b.time+i*2
			legs.append(leg)
		return legs
	if f.launches==0: f.first_slot=fposmod(b.time*.03683,1.)
	var key:float=air.route_phase+f.number*.438317+f.team*.371+f.first_slot+f.launches*.618034
	var bias:=fposmod(key*1.81,1.)-.5
	var along:=clampf(anchor.y/size,.22,.78)
	var sweep:bool=f.task==C.CAP and not track
	var patrol:Vector2=air.station(f)
	var speed:float=ready[0].model.speed*C.Pace.MAP_PER_MPS
	if f.task==C.CAS: speed*=.88
	var spread:=minf(.84,.43+.66*depth/size)
	var lo:=clampf(along-spread*.5+bias*.12,.065,.935-spread)
	var near_side:=anchor.y<.5*size
	if absf(anchor.y-size*.5)<size*.18: near_side=fposmod(key*2.33,1.)<.5
	for i in n:
		var route:=Leg.new()
		var mix:=fposmod(key*.77+i*.618034,1.)-.5
		var row:=float(i)/maxi(1,n-1) if n>1 else .5
		var y:=clampf(lo+spread*row+mix*.058,.045,.955)
		route.gate=Vector2(rear,size*y)
		route.inward=Vector2(forward,0)
		var near_end:bool=i==(0 if near_side else n-1)
		var far_end:bool=i==(n-1 if near_side else 0)
		var flank:bool=near_end or (far_end and fposmod(key,1.)<.56 and n>2)
		var north:bool=i==0 if n>1 else near_side
		# Very shallow or corner tasks need room for the inbound turn.
		if flank and depth>.22*size and absf(anchor.y-(0. if north else size))>.19*size:
			var inset:=clampf(depth*(.37+mix*.34),.074*size,.32*size)
			route.gate=Vector2(rear+forward*inset,.1 if north else size-.1)
			route.inward=Vector2.DOWN if north else Vector2.UP
		else: flank=false
		route.sweep=sweep
		route.offset=Vector2.DOWN*(row-.5)*minf(50.,.05*size)
		route.aim=anchor
		if track:
			route.aim=air.lead(route.gate,track.pos,track.velocity,ready[0].model.dash*C.Pace.MAP_PER_MPS,12./C.FLIGHT_RATE)
			route.aim=route.aim.clampf(.055*size,.945*size)
		elif sweep:
			# Individual patrol lanes converge on the station, then fan
			# out instead of following one banked turn in a rigid line.
			var lane:=clampf(patrol.y/size+(row-.5)*.33+bias*.11,.17,.83)
			if flank: lane=clampf(lane+route.inward.y*.29,.26,.74)
			route.aim=Vector2(rear+forward*size*.78,size*lane)
		var dir:=route.gate.direction_to(route.aim)
		if dir.dot(route.inward)<.32:
			dir=(dir.slide(route.inward)+route.inward*.40).normalized()
			route.aim=route.gate+dir*size*.45
		route.outward=Vector2(-forward,0.)
		route.bias=mix*.21
		if sweep and flank: route.outward=route.inward
		elif absf(mix)>.31: route.outward=Vector2.UP if mix>0. else Vector2.DOWN
		route.travel=route.gate.distance_to(patrol if sweep else anchor)/(speed*b.DT)
		legs.append(route)
	# Long routes leave first. A common intended arrival time keeps a
	# four-ship package close in time even with unequal distances to fly.
	legs.sort_custom(func(a,c):return a.travel>c.travel)
	var previous:int=b.time
	for i in n:
		var leg:Leg=legs[i]
		leg.plane=ready[i]
		var ideal:int=b.time+roundi(legs[0].travel-leg.travel)
		var spacing:=2 if size>=600 else 1
		var max_gap:=maxi(spacing+2,ceili(size/(speed*b.DT)*.27)) if f.task==C.CAS else spacing+2
		if i: previous=clampi(ideal,previous+spacing,previous+max_gap)
		leg.tick=previous
		if sweep:
			# A silent patrol includes the turn home. Offset the start by
			# whole ticks if the planned tracks cross at the same time.
			leg.path=air.patrol_track(b,f,leg)
			for attempt in 12:
				if not conflicts(leg,legs,i): break
				leg.tick+=1
			previous=leg.tick
	for leg in legs: leg.path.clear()
	return legs

static func conflicts(cur:Leg,legs:Array[Leg],count:int) -> bool:
	for j in count:
		var other:=legs[j]
		var shift:=cur.tick-other.tick
		var n:=mini(other.path.size()-shift,cur.path.size())
		for k in range(1,n):
			var delta:=cur.path[k]-other.path[k+shift]
			if delta.length_squared()>150.*150.: continue
			var prev:=cur.path[k-1]-other.path[k+shift-1]
			if Geometry2D.get_closest_point_to_segment(Vector2.ZERO,prev,delta).length_squared()<19.*19.: return true
	return false

static func begin(p:Jet,leg:Leg,now:int,size:float,dt:float):
	p.launch(leg.gate,leg.aim,now,size,dt)
	p.ingress=leg.inward
	p.sweeping=leg.sweep
	p.sweep_goal=leg.aim
	p.wing_offset=leg.offset if not leg.sweep else Vector2.ZERO
	p.outward=leg.outward
	p.exit_bias=leg.bias

static func depart(b,air,f):
	while not f.departures.is_empty() and f.departures[0].tick<=b.time:
		var leg:Leg=f.departures.pop_front()
		var p:=leg.plane
		if p.state!=Jet.READY or f.task==C.NONE: continue
		begin(p,leg,b.time,air.extent,b.DT)
		air.stats[f.team].launched+=1
		f.sorties+=1
