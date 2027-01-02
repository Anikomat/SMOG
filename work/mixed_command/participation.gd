extends "live.gd"
## Per-squad after-action observations. Only known contacts count for the
## weapon and visibility tests. True proximity is a separate diagnostic.
class Watch extends Ledger:
	var units:={}
	var assignments:={}
	var end_tick:=0
	var entered:=[0,0]
	var points:=[]
	func new_row(u,t):
		return {"id":u.id,"sku":u.model.id,"team":u.team,"g":u.group,"born":t,"last":t,
			"state":"","time":{},"orders":0,"order":-1,"touched":0,"ever_walked":false,
			"near":0,"reported":0,"reachable":0,"sighted":0,"aboard_lane":0,"compatible":0,
			"range_gap":1e5,"town":0,"indoors":0,"house_claim":0,"indoor_shots":0,"indoor_hits":0,
			"approach":0,"took_cover":0,"arrival":0,"capture":0,"point":1e5,"member":0,
			"last_goal":-1,"tried":0,"sitting":0,"ridden":false,"legs":0,"last_ride":-1,"ranged_at_exit":0,"change_goal":0,"objective":Vector2.INF,"passenger":0,"moving":0,"active":0,
			"end_range":-1,"closest":1e5,"end_close":1e5,"end_team":1e5,"team_min":1e5,
			"stopped":0,"max_stop":0,"hold_fire":0,"advance":0,"inside_car":0,
			"changed":0,"foot_dist":0.,"dist":0.,"end_order":0,"ground":0,"body":0,
			"at_gate":0,"near_truth":0,"mismatch":0,"seen_foot":0,"low":0,"covered":0,"exposed":0,"closest_foot":1e5,"terrain":0,
			"last_order":-1,"plan":-1,"first_close":-1,"lift":0,"immobile":0,
			"first_exit":-1,"reserve_sec":0,"outside_sec":0,"reserve_outside":0,"post_outside":0,
			"retask":0,"rapid":0,"switch_role":0,"return_flag":0,"hunt_shift":0,
			"indoor_pick":0,"temp_pick":0,"temp_shots":0,"gone":false}
	func shot(b,u,v,slot,person,retained,chance,success):
		super.shot(b,u,v,slot,person,retained,chance,success)
		if person<0 or u.model.id==7:return
		if not units.has(u.id): units[u.id]=new_row(u,b.time)
		if u.garrison>=0:
			units[u.id].indoor_shots+=1
			if success:units[u.id].indoor_hits+=1
			if u.house_cover_until>=0:units[u.id].temp_shots+=1
	func state_of(b,u,g,aboard,road):
		if g.disbanding:return "exit"
		if g.retreat:return "retreat"
		if u.state:return "service"
		if u.staging:return "staged"
		if u.garrison>=0:return "house"
		if u.house_goal>=0:return "to_house"
		if aboard:return "carrier_move" if u.pos.distance_squared_to(u.prev)>.00001 else "carrier_stop"
		if road:return "car_move" if u.pos.distance_squared_to(u.prev)>.00001 else "car_stop"
		if u.boarding or u.collecting_car():return "pickup"
		if u.leg>=u.goals.size():return "hold" if g.mode==b.HOLD else "arrived"
		if u.rejoin_idle:return "rejoin"
		if u.concealment or u.prone:return "cover"
		if u.moving:return "advance" if g.mode==b.ADVANCE else "march"
		return "stuck" if u.retry>0 or u.route_attempt>0 else "waiting"

	func probe(b,u,g,r,aboard,enemies):
		var mask:=0
		var distance:=INF
		var contact:=false
		var viable:=false
		var reached:=false
		var visible:=false
		var wrong:=false
		var close_gap:=false
		var along:=false
		var finish:Vector2=u.goals[-1] if u.leg<u.goals.size() else u.pos
		for v in enemies:
			var gap:float=u.pos.distance_squared_to(v.pos)
			distance=minf(distance,gap)
			if gap>805.*805. or v.seen<b.time:continue
			if not contact:
				contact=true
				for j in u.people.health.size():
					if u.people.health[j]<=0.:continue
					for k in u.model.kits[j]:
						if u.supplied(u.model.weapons[int(k)]): mask|=1<<int(k)
			var d:=sqrt(gap)
			var slot:=B.Assault.weapon(b,u,v,mask,d)
			if slot<0:
				if d<=u.model.directRange:wrong=true
				continue
			viable=true
			var w:Dictionary=u.model.weapons[slot]
			r.range_gap=minf(r.range_gap,2.*(d-w.range))
			if d>w.range:
				# Offline measure only. Does the straight segment to the current
				# endpoint ever come within reach of a reported contact?
				if d-w.range<=250.:
					close_gap=true
					if not along and not u.pos.is_equal_approx(finish):
						var p:=Geometry2D.get_closest_point_to_segment(v.pos,u.pos,finish)
						along=p.distance_to(v.pos)<=w.range
				continue
			reached=true
			if not visible and B.Assault.Geometry.visible(b,u.pos,u,v): visible=true
		r.end_close=roundi(sqrt(distance)*2.) if is_finite(distance) else 100000
		if not aboard:r.closest_foot=mini(r.closest_foot,r.end_close)
		r.closest=mini(r.closest,r.end_close)
		if distance<=u.model.directRange*u.model.directRange: r.near_truth+=1
		if distance<=805.*805.:r.near+=1
		if contact:r.reported+=1
		if wrong:r.mismatch+=1
		if viable:r.compatible+=1
		if reached:
			if r.first_close<0:r.first_close=b.time
			r.reachable+=1
		if visible:
			if aboard:r.aboard_lane+=1
			else:r.sighted+=1
		if not fire.has(u.id) and not g.retreat and not g.disbanding and not u.state and not u.staging and not b.deathmatch:
			var reserve:bool=g.plan_order==g.order_id and g.plan_screen.is_finite() and g.mode==b.ADVANCE
			if reserve: r.reserve_sec+=1
			if close_gap and not reached and not along:
				r.outside_sec+=1
				if reserve: r.reserve_outside+=1
				if u.garrison>=0: r.post_outside+=1
		if u.garrison>=0 and visible:r.indoor_pick+=1
		if u.garrison<0 and not aboard and not b.map.structures.bins.is_empty() and (b.time+u.id)%25<5:
			for h in b.map.structures.nearby(u.pos,52.):
				if b.quarters.suitable(b,h) and u.pos.distance_squared_to(b.environment.props.pos[h])<52.*52.:
					r.town+=1
					break
		var center:float=u.pos.distance_to(g.center)
		r.end_team=roundi(2.*center)
		r.team_min=mini(r.team_min,r.end_team)
		for i in points.size():
			var d:float=u.pos.distance_to(points[i])
			r.point=minf(r.point,d*2.)
			if d<100.:r.touched+=1
			if b.sectors.contains(i,u.pos-points[i]):
				r.capture+=1
				if b.owner[i]==u.team:r.member+=1

	# Track ordinary AI decisions separately from a destroyed flag, an
	# evacuation and a hunt. Changing only the facing of a line is not a
	# reassignment. Keep the historic endpoint counter for comparability.
	func order_change(b,g,r):
		var active:bool=not b.deathmatch and not g.retreat and g.plan_order==g.order_id \
			and g.objective>=0 and g.mode in [b.ADVANCE,b.COLUMN] and not g.line.is_empty()
		var previous:Dictionary=assignments.get(r.id,{})
		if not active:
			assignments.erase(r.id)
			return
		var reserve:bool=g.plan_screen.is_finite()
		var goal:Vector2=g.plan_screen if reserve else b.points[g.objective]
		if not previous.is_empty():
			var elapsed:int=g.issued_at-previous.tick
			var changed:bool=previous.flag!=g.objective
			var flip:bool=not changed and reserve!=previous.reserve
			if changed or flip or goal.distance_squared_to(previous.goal)>75.*75.:
				r.retask+=1
				if elapsed<=150: r.rapid+=1
				if flip: r.switch_role+=1
				if changed and elapsed<=300 and g.objective==previous.prior: r.return_flag+=1
		assignments[r.id]={"flag":g.objective,"reserve":reserve,"goal":goal,"tick":g.issued_at,
			"prior":previous.get("flag",-1)}

	func sample(b):
		super.sample(b)
		end_tick=b.time
		entered=b.quarters.entries.duplicate()
		points=b.points
		var ground:=[[],[]]
		if b.time%5==0:
			for v in b.living:
				if not v.aerial and not v.embarked() and v.hp>0.:ground[v.team].append(v)
		for u in b.living:
			if not u.people.foot or u.model.id==7:continue
			if not units.has(u.id):units[u.id]=new_row(u,b.time)
			var r:Dictionary=units[u.id]
			r.last=b.time
			var g=b.groups[u.group]
			var aboard:bool=u.embarked()
			var road:bool=u.riding_car()
			var state:String=state_of(b,u,g,aboard,road)
			var dist:float=u.pos.distance_to(u.prev)*2.
			if state!=r.state:r.changed+=1
			if r.order!=g.order_id:
				order_change(b,g,r)
				r.orders+=1
				r.order=g.order_id
				if g.line.size():
					if r.objective.is_finite() and r.objective.distance_squared_to(g.line[-1])>75.*75.:
						r.change_goal+=1
						if b.deathmatch:r.hunt_shift+=1
					r.objective=g.line[-1]
				r.last_order=b.time
			if u.garrison>=0 and state!=r.state:
				r.indoors+=1
				if u.house_cover_until>=0:r.temp_pick+=1
			if state=="to_house" and state!=r.state:r.house_claim+=1
			r.state=state
			r.time[state]=r.time.get(state,0)+1
			r.end_order=g.mode
			r.plan=g.plan_type
			r.end_range=roundi(2.*u.pos.distance_to(g.line[-1])) if g.line.size() else -1
			r.last_goal=roundi(2.*u.pos.distance_to(u.goals[u.leg])) if u.leg<u.goals.size() else -1
			if g.mode==b.ADVANCE:r.advance+=1
			if g.mode==b.ADVANCE and not g.retreat and not u.staging and not u.state:r.active+=1
			if u.leg>=u.goals.size() and g.mode==b.ADVANCE:r.arrival+=1
			if u.ride and u.ride.get_ref():r.lift+=1
			if aboard or road:
				r.passenger+=1
				if not r.ridden:r.legs+=1
				r.ridden=true
				r.last_ride=b.time
			elif not u.staging and not u.state and not g.retreat:
				if r.ridden and r.end_close<1e5:r.ranged_at_exit=r.end_close
				r.ridden=false
				r.ground+=1
				if u.prone:r.sitting+=1
				if u.engagement and u.engagement.low:r.low+=1
				if b.map.sheltered(u.pos):r.terrain+=1
				if u.seen>=b.time:r.seen_foot+=1
				if u.engagement and u.engagement.covered:r.covered+=1
				if u.garrison<0 and u.seen>=b.time:r.exposed+=1
				r.foot_dist+=minf(4.,dist)
				if u.moving:r.ever_walked=true
			if road:r.inside_car+=1
			if dist>.006:r.moving+=1
			r.dist+=dist
			if u.pos.distance_squared_to(g.entry)<80.*80.:r.at_gate+=1
			elif r.first_exit<0:r.first_exit=b.time
			if not u.in_body:r.body+=1
			if u.engagement:
				r.approach+=1
				if u.engagement.mode==B.Squad.Engagement.FIRE:r.tried+=1
				if u.engagement.marks.size():r.took_cover+=1
			if u.hold_fire:r.hold_fire+=1
			if dist<.01 and u.leg<u.goals.size() and not u.staging and not u.state and not g.retreat and u.garrison<0:
				r.stopped+=1
				r.max_stop=maxi(r.max_stop,r.stopped)
				r.immobile+=1
			else:r.stopped=0
			if b.time%5==0:probe(b,u,g,r,aboard or road,ground[1-u.team])
	func checkpoint():
		var active:=units
		units=active.duplicate(true)
		var snapshot=result()
		units=active
		return snapshot

	func result():
		var result=super.result()
		for id in rifle:
			var u=seen[id]
			if not units.has(id):units[id]=new_row(u,end_tick)
			var r:Dictionary=units[id]
			r.erase("objective")
			var cause=final_loss.get(id,["","","",""])
			r.weapon=cause[1]
			r.origin=cause[3]
			r.gone=r.last<end_tick and u.people.alive>0
			r.status="fired" if fire.has(id) else ("dead" if u.people.alive==0 else ("gone" if r.gone else "quiet"))
			r.first=first.get(id,-1)
			r.aa=u.last_aa_fire>=0
			r.hits=hit.has(id)
			r.hit_before=damaged.has(id)
			r.targeted=near.has(id)
			r.survive=u.people.alive
			r.range_gap=roundi(r.range_gap)
			r.point=roundi(r.point)
			r.foot_dist=roundi(r.foot_dist)
			r.dist=roundi(r.dist)
		result.states=units.values()
		result.entered=entered
		return result

func ledger():
	return Watch.new()
