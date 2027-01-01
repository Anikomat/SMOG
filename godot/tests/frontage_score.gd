extends RefCounted
## Training only. Sample after each simulated second. A badge takes a flag,
## so several formations sharing a blast area incur a cost only in excess
## of the force needed there. No input or information goes back to the AI.
const Nuclear=preload("res://sim/nuclear_strike.gd")
const Artillery=preload("res://sim/offmap_artillery.gd")
const Board=preload("res://sim/objective_plan.gd")
const REQUIRED:=4.
const GRACE:=3
var samples:=0
var scoring_seconds:=0
var deployed_seconds:=[0,0]
var active:={}
var dwell:={}
var flag_dwell:={}
var shell_dwell:={}
var credit:={}
var peak:=[0,0]
var inside:=[0.,0.]
var extra:=[0.,0.]
var common:=[0.,0.]
var lingering:=[0.,0.]
var nuclear:=[0.,0.]
var barrage:=[0.,0.]
var charges:=[0.,0.]

class Presence:
	var id:int
	var strength:=0.
	var exposed:=0.
	var capture:=false
	var at:=Vector2.ZERO
	var duration:=0.
	var flag_duration:=0.
	var shell_duration:=0.

func duration(clock:Dictionary,id:int,place:int) -> float:
	var previous:Vector3i=clock.get(id,Vector3i(-1,-1,0))
	var age:=previous.z+1 if previous.x==place and previous.y==samples-1 else 1
	clock[id]=Vector3i(place,samples,age)
	return clampf((age-GRACE)/4.,0.,1.)

func sample(b):
	samples+=1
	if b.deathmatch: return
	scoring_seconds+=1
	var by_point:=[{},{}]
	var needs:=[PackedFloat32Array(),PackedFloat32Array()]
	for side in 2: Board.observe(b,side,needs[side],1./REQUIRED)
	var ready:=[false,false]
	var warnings:=PackedVector2Array()
	var barrages:=PackedVector2Array()
	var channels:=PackedInt32Array()
	var in_fire:=[[],[]]
	var channel_id:=0
	for support in [b.support,b.ally_support]:
		if support==null: continue
		for strike in support.nukes:
			if Board.potential(b,1-strike.team,strike): ready[1-strike.team]=true
			if strike.due>=b.time and strike.impact<0: warnings.append(strike.target)
		for battery in support.batteries:
			if battery.due>=0 and battery.end>=b.time:
				barrages.append(battery.target)
				channels.append(channel_id)
			channel_id+=1
	var reach:float=b.ranges.edge
	var capture:float=b.ranges.point
	for g in b.groups:
		if not g.alive or g.retreat or g.units.is_empty(): continue
		var pin:Vector2=g.capture_position()
		if not pin.is_finite(): continue
		deployed_seconds[g.team]+=1
		active[g.id]=int(active.get(g.id,0))+1
		var key:=-1
		var nearest:=reach*reach
		for i in b.points.size():
			if not b.point_masks[i]: continue
			var d:=pin.distance_squared_to(b.points[i])
			if d>nearest: continue
			nearest=d
			key=i
		var zone:=-1
		for i in barrages.size():
			if pin.distance_squared_to(barrages[i])<b.ranges.artillery*b.ranges.artillery:
				zone=i
				break
		if key<0 and zone<0: continue
		var team:int=g.team
		var p:Vector2=b.points[key] if key>=0 else barrages[zone]
		var entry:=Presence.new()
		entry.id=g.id
		entry.at=pin
		entry.capture=key>=0 and nearest<=capture*capture
		var available:=0.
		var troops:=0.
		var exposed:=0.
		var rolling:=0
		var combat:=0
		for u in g.units:
			if u.staging or u.hp<=0. or u.aerial or u.state!=0 or u.role>=4 or u.defence or u.ride: continue
			var value:=clampf(u.hp/u.model.hp,0.,1.)
			troops+=value
			combat+=1
			if u.moving: rolling+=1
			if key<0: continue
			var d:float=u.pos.distance_to(p)
			if d>=reach: continue
			available+=value
			exposed+=value*Nuclear.strength(d,b.ranges.core,reach)
		# A column passing across an unrelated flag is not a second
		# garrison. If it stops, normal grace starts on arrival.
		var transit:bool=g.mode==b.COLUMN and rolling*2>=combat and combat>0 and (key<0 or g.plan_order!=g.order_id or g.objective!=key)
		# A reserve can spend minutes outside the circle before moving in
		# to relieve the holder. Its flag clock starts only upon entry.
		if key>=0 and not transit:
			entry.duration=duration(dwell,g.id,key)
			if entry.capture: entry.flag_duration=duration(flag_dwell,g.id,key)
		# Penalize a second intact badge parking within a shell's footprint
		# during a public barrage, including away from flags. Never inspect
		# the shell scatter or charge a convoy passing through the zone.
		if zone>=0 and troops>0. and rolling*2<combat:
			entry.shell_duration=duration(shell_dwell,g.id,channels[zone])
			in_fire[team].append([entry,minf(1.,troops/REQUIRED)])
		if available<=0.: continue
		entry.strength=minf(1.,available/REQUIRED)
		entry.exposed=exposed/available
		if not by_point[team].has(key): by_point[team][key]=[]
		by_point[team][key].append(entry)
	for side in 2:
		for holder in in_fire[side]:
			var row:Presence=holder[0]
			if row.shell_duration<=0.: continue
			var overlap:=0.
			for neighbour in in_fire[side]:
				var other:Presence=neighbour[0]
				if row==other: continue
				var surplus:=maxf(0.,holder[1]+neighbour[1]-1.)
				var close:=1.-smoothstep(Artillery.HE.blast,2.*Artillery.HE.blast,row.at.distance_to(other.at))
				overlap=maxf(overlap,surplus*close*minf(row.shell_duration,other.shell_duration))
			if overlap==0.: continue
			barrage[side]+=overlap
			charges[side]+=.11*overlap
			credit[row.id]=float(credit.get(row.id,0.))+.11*overlap
		for key:int in by_point[side]:
			var near:Array=by_point[side][key]
			var total:=0.
			var scoring:=0.
			var settled:=0.
			var holding:=0.
			var pins:=0
			for row:Presence in near:
				total+=row.strength*row.exposed
				if row.duration>0.: settled+=row.strength*row.exposed
				if row.capture:
					scoring+=row.strength
					if row.flag_duration>0.: holding+=row.strength
					pins+=1
			inside[side]+=pins
			peak[side]=maxi(peak[side],pins)
			if near.size()<2: continue
			# Extra strength is justified by visible defenders or contested
			# control. Understrength remnants can combine into one holder.
			var demand:float=needs[side][key]
			# Keep raw occupancy for analysis, including handovers. Charge
			# only sustained overlap: a newcomer must not immediately incur
			# a cost on the incumbent. A half-group deficit needs one real
			# relief order, and cannot be filled by a fractional order.
			extra[side]+=maxf(0.,scoring-demand)
			common[side]+=maxf(0.,total-demand)
			var budget:=ceilf(demand)
			var excess:=maxf(0.,holding-budget)
			var shared:=maxf(0.,settled-budget)
			lingering[side]+=excess
			var alert:bool=ready[side]
			for mark in warnings:
				if mark.distance_squared_to(b.points[key])<=reach*reach: alert=true
			if alert: nuclear[side]+=shared
			if excess<=0. and shared<=0.: continue
			for row:Presence in near:
				if row.duration<=0.: continue
				# Adjacent badges are also vulnerable to conventional area
				# fire. The radius comes from the live game's shell profile.
				var close:=0.
				for other:Presence in near:
					if other!=row and other.duration>0.:
						close=maxf(close,1.-smoothstep(Artillery.HE.blast,Artillery.HE.blast*3.,row.at.distance_to(other.at)))
				var flag:=excess/maxf(1.,holding) if row.capture else 0.
				var area:=row.exposed*shared/maxf(1.,settled)
				var fee:=row.strength*(row.flag_duration*.43*flag+row.duration*((.41 if alert else .12)*area+.16*close*area))
				charges[side]+=fee
				credit[row.id]=float(credit.get(row.id,0.))+fee

func group_penalty(id:int) -> float:
	return clampf(float(credit.get(id,0.))/maxi(1,active.get(id,0)),0.,1.)

func results() -> Array:
	var out:=[]
	for side in 2:
		# Real deployed time, not the late-game peak multiplied by the
		# full match. A deathmatch tail cannot dilute prior crowd costs.
		out.append({"samples":samples,"scoring_seconds":scoring_seconds,"deployed_seconds":deployed_seconds[side],
			"charge":charges[side],"badge_seconds":inside[side],"peak_badges":peak[side],
			"excess_seconds":extra[side],"lingering_seconds":lingering[side],"shared_seconds":common[side],
			"nuclear_seconds":nuclear[side],"barrage_seconds":barrage[side],
			"penalty":clampf(charges[side]/maxf(1.,deployed_seconds[side]),0.,1.)})
	return out
