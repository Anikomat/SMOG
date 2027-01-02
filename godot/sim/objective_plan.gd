extends RefCounted
## One observation per team planning pass. Reservations are in effective
## frontline groups. An artillery unit, a carrier's passengers and a supply
## convoy cannot by themselves reserve a second capture location.
const Group=preload("res://sim/battlegroup.gd")
const PATH:="res://assets/objective_policy.json"
enum { SURPLUS, EMPTY, CONTACT, SHELL, ALERT, RESPONSE, SPACE, RESERVE, SWITCH }
const BASE:=[3.5,1.8,1.1,1.3,2.6,.28,1.18,.65,.45]
const LOW:=[1.2,.35,.1,.2,.7,.13,.92,.35,.10]
const HIGH:=[7.,4.5,3.,3.,6.,.55,1.65,1.3,1.25]
static var defaults:=load_policy()

static func validate(data:Variant) -> PackedFloat32Array:
	if data is Dictionary and data.get("schema")=="objective-1" and data.get("weights") is Array:
		var row:Array=data.weights
		if row.size()==BASE.size():
			for i in row.size():
				if not (row[i] is float or row[i] is int) or not is_finite(row[i]) or row[i]<LOW[i] or row[i]>HIGH[i]:
					return PackedFloat32Array(BASE)
			return PackedFloat32Array(row)
	return PackedFloat32Array(BASE)

static func load_policy() -> PackedFloat32Array:
	if not FileAccess.file_exists(PATH): return PackedFloat32Array(BASE)
	var json:=JSON.new()
	return validate(json.data) if json.parse(FileAccess.get_file_as_string(PATH))==OK else PackedFloat32Array(BASE)

var weights:PackedFloat32Array
var side:int
var required:=PackedFloat32Array()
var pressure:=PackedFloat32Array()
var committed:=PackedFloat32Array()
var power:=PackedFloat32Array()
var mobility:=PackedFloat32Array()
var claims:=PackedInt32Array()
var holder:=PackedInt32Array()
var badges:=PackedVector2Array()
var positions:={}
var passages:={}
var lanes:={}
var shelling:=PackedFloat32Array()
var warnings:=PackedVector2Array()
var high_alert:=false
static var bearings:=_bearings()

static func _bearings() -> PackedVector2Array:
	var turns:=PackedVector2Array([Vector2.RIGHT])
	for j in [1,2,3]:
		var v:=Vector2.from_angle(j*.36)
		turns.append(v)
		turns.append(Vector2(v.x,-v.y))
	return turns

# The flag UI exposes a contest or a changing capture bar, never a lone
# unseen defender on a flag it already owns. Occupation is signed by side.
static func rival_progress(b,team:int,i:int) -> bool:
	return b.presence[i]==3 or b.occupation[i]*(1-2*team)<0

# In a LAN battle the other commander's readiness clock is private. Use
# our team's escalation as a threat estimate, plus known launches and
# their public cooldown. Actual warnings are handled even at DEFCON 5.
static func potential(b,team:int,strike) -> bool:
	if strike.team==team or b.deathmatch or b.winner>=0: return false
	if strike.launches>0: return b.time>=strike.available and strike.impact>=0
	return b.readiness(team).permits("nuclear") or (b.ally_support!=null and b.readiness(team,true).permits("nuclear"))

## Demand must depend on reported units, never on an enemy badge computed
## from the unseen remainder of its group. The evaluator reuses these
## observations with a fixed response independent of candidate weights.
static func observe(b,team:int,demand:PackedFloat32Array,response:float,density:=PackedFloat32Array()):
	var n:int=b.points.size()
	demand.resize(n)
	demand.fill(1.)
	var aggregate:=density.size()==n
	# The planner can stage help for a visible approach. The independent
	# training ledger keeps its tighter radius for justifying overlap.
	var contact:float=b.ranges.point+(121. if aggregate else 60.)
	var contact_squared:=contact*contact
	for u:Group.Squad in b.living:
		if u.team==team or u.seen<b.time or u.hp<=0. or u.role>=4 or u.embarked(): continue
		var ground:bool=not (u.aerial or u.staging or u.ride or (u.defence and u.model.directRange<=0.))
		if not ground and not aggregate: continue
		for i in n:
			if not b.point_masks[i]: continue
			var d:=u.pos.distance_squared_to(b.points[i])
			if aggregate and density[i]<1. and d<105*105: density[i]+=.25
			if ground and d<=contact_squared:
				demand[i]=minf(3.6,demand[i]+response*clampf(u.hp/u.model.hp,.25,1.))
	for i in n:
		if rival_progress(b,team,i): demand[i]=maxf(demand[i],1.5)

func _init(b,team:int,account:int,parameters:PackedFloat32Array):
	side=team
	weights=parameters
	var n:int=b.points.size()
	pressure.resize(n)
	committed.resize(n)
	shelling.resize(n)
	holder.resize(n)
	holder.fill(-1)
	power.resize(b.groups.size())
	mobility.resize(b.groups.size())
	claims.resize(b.groups.size())
	claims.fill(-1)
	badges.resize(b.groups.size())
	badges.fill(Vector2.INF)
	# Only public warning markers, readiness and the visible contact list.
	# Do not inspect incoming shell samples, hidden opponents or their plans.
	for channel in [b.support,b.ally_support]:
		if not channel: continue
		for strike in channel.nukes:
			if potential(b,side,strike): high_alert=true
			if strike.due>=b.time and strike.impact<0: warnings.append(strike.target)
		for battery in channel.batteries:
			if battery.due<0 or battery.end<b.time: continue
			for j in n:
				var d:float=b.points[j].distance_to(battery.target)
				shelling[j]=maxf(shelling[j],1.-smoothstep(0.,b.ranges.artillery,d))
	observe(b,side,required,weights[RESPONSE],pressure)
	for i in n:
		# Keep one additional group available for an opposed assault.
		# Once secured, or if contact is lost, release it to the screen.
		if required[i]>1. and b.owner[i]!=side:
			required[i]=minf(required[i]+1.,4.6)
		# Battle.capture awards uncontested owned flags with an empty circle.
		# Watch from outside after securing one under area-fire risk. As soon
		# as a defender appears or the flag is contested, commit again.
		if b.owner[i]==side and required[i]==1. and (high_alert or shelling[i]>.35):
			required[i]=0.
	for g:Group in b.groups:
		if g.team!=side or not g.alive or g.retreat or g.size<=0: continue
		var available:=0.
		var speed:=0.
		for u in g.units:
			if u.state!=0 or u.hp<=0. or u.role>=4 or u.aerial or u.defence or u.ride or u.staging: continue
			var fraction:=clampf(u.hp/u.model.hp,0.,1.)
			available+=fraction
			var tile:int=b.map.tiles[b.map.index(u.pos)]
			speed+=u.model.speed*u.speed[tile]*fraction/u.crew_delay()
		mobility[g.id]=speed/maxf(.1,available)
		for ticket in g.arrivals:
			if not Group.echelon(b.data.units[ticket.sku]): available+=.45
		# A depleted formation is less reliable as the sole assignment.
		# This never changes a survivor's actual firepower or capture rights.
		power[g.id]=minf(1.,available/mini(4,g.size))*g.readiness_factor()
		if power[g.id]<=0.: continue
		var p:=g.capture_position()
		badges[g.id]=p
		var ordered:bool=g.order_id==g.plan_order and g.objective>=0 and g.mode!=b.HOLD
		if ordered and g.plan_screen.is_finite():
			positions[g.id]=g.plan_screen
		if ordered and b.point_masks[g.objective]:
			var target:=g.plan_screen if g.plan_screen.is_finite() else Vector2(b.points[g.objective])
			var step:=crossing(b,g,g.objective,target)
			if step>=0:
				passages[g.id]=step
				if g.plan_via.is_finite(): lanes[g.id]=g.plan_via
		# An allied human's actual occupation counts even if their order
		# is manual. The planner never writes orders to the other account.
		var inside:=-1
		if p.is_finite():
			for j in n:
				if b.point_masks[j] and b.sectors.contains(j,p-b.points[j]):
					inside=j
					break
		# An attacking group crossing a friendly flag still counts at
		# its destination. A manual allied garrison always counts here.
		var passing:bool=ordered and inside>=0 and inside!=g.objective and b.point_masks[g.objective] and b.owner[inside]==side
		if inside>=0 and not passing and (not ordered or not g.plan_screen.is_finite() or g.account!=account):
			reserve(g,inside)
			var other:=holder[inside]
			if other<0 or (b.groups[other].account==account and (g.account!=account or power[g.id]>power[other])):
				holder[inside]=g.id
		elif ordered and not g.plan_screen.is_finite() and b.point_masks[g.objective]:
			reserve(g,g.objective)
	# Reserve an approaching carrier before the first order, regardless
	# of roster ordering. A fast group already near a live point should
	# not walk away while a distant formation takes its place.
	var open:=PackedInt32Array()
	for j in n:
		if b.point_masks[j] and b.owner[j]!=side and committed[j]<.05 and not warning(b.points[j],b.ranges.edge).is_finite():
			open.append(j)
	while not open.is_empty():
		var first:Group
		var target:=-1
		var best:=INF
		for g:Group in b.groups:
			if g.account!=account or claims[g.id]>=0 or power[g.id]<.55 or not badges[g.id].is_finite(): continue
			if g.plan_order==g.order_id and b.time<g.plan_due: continue
			for j in open:
				var gap:=maxf(0.,badges[g.id].distance_to(b.points[j])-b.ranges.point)
				var eta:=gap/maxf(.6,mobility[g.id])+12.*(1.-power[g.id])
				if not b.scoring_point(side,j): eta+=15.
				if eta>=best: continue
				best=eta
				first=g
				target=j
		if not first: break
		reserve(first,target)
		open.remove_at(open.find(target))

func reserve(g:Group,i:int,screen:=Vector2.INF):
	var previous:=claims[g.id]
	if previous>=0: committed[previous]=maxf(0.,committed[previous]-power[g.id])
	positions.erase(g.id)
	claims[g.id]=-1
	if screen.is_finite():
		positions[g.id]=screen
	elif i>=0:
		committed[i]+=power[g.id]
		claims[g.id]=i

func covered(g:Group,i:int) -> bool:
	if required[i]==0.: return true
	if holder[i]==g.id and power[g.id]>0.: return false
	var other:=committed[i]-(power[g.id] if claims[g.id]==i else 0.)
	return other>=required[i]-.05

func adjustment(b,g:Group,i:int) -> float:
	var demand:=required[i]
	var other:=committed[i]-(power[g.id] if claims[g.id]==i else 0.)
	if holder[i]==g.id: other=0.
	# A partial deficit still needs one complete relief group. Do not
	# penalize the last necessary group as if it were fully redundant.
	var deficit:=maxf(0.,demand-other)
	var surplus:=maxf(0.,other+power[g.id]-demand) if deficit<.05 else 0.
	var benefit:=weights[CONTACT]*clampf(minf(demand-1.,deficit),0.,1.)
	if b.owner[i]!=side and other<.05: benefit+=weights[EMPTY]
	if claims[g.id]==i and not covered(g,i): benefit+=weights[SWITCH]
	var cost:=surplus*(weights[SURPLUS]+(weights[ALERT] if high_alert else 0.))
	cost+=shelling[i]*weights[SHELL]*(.35 if other<.05 else 1.)
	for mark in warnings:
		if mark.distance_to(b.points[i])<=b.ranges.edge: cost+=20.
	return benefit-cost

func warning(pos:Vector2,radius:float) -> Vector2:
	var best:=Vector2.INF
	var near:=radius*radius
	for mark in warnings:
		var d:=pos.distance_squared_to(mark)
		if d<near:
			best=mark
			near=d
	return best

func origin(g:Group) -> Vector2:
	return badges[g.id] if badges[g.id].is_finite() else g.center

# A launch puts the weapon on cooldown. Its public marker, which can be
# offset from the flag centre, remains dangerous regardless of ownership.
func threatened(start:Vector2,target:Vector2,radius:float) -> Vector2:
	var nearest:=INF
	var result:=Vector2.INF
	for mark in warnings:
		var middle:=Geometry2D.get_closest_point_to_segment(mark,start,target)
		if middle.distance_squared_to(mark)>=radius*radius: continue
		var d:=start.distance_squared_to(middle)
		if d<nearest:
			nearest=d
			result=mark
	return result

func route_alert(b,g:Group) -> bool:
	if warnings.is_empty() or g.line.is_empty(): return false
	var start:=origin(g)
	var target:=g.line[-1]
	var via:=g.plan_via
	if g.mode==b.COLUMN and g.line.size()>1: via=g.line[0]
	elif g.mode==b.ADVANCE: target=g.line[0].lerp(target,.5)
	if via.is_finite() and (via-start).dot(target-start)>0.:
		if threatened(start,via,b.ranges.edge).is_finite(): return true
		start=via
	return threatened(start,target,b.ranges.edge).is_finite()

func refuge(b,g:Group,mark:Vector2) -> Vector2:
	var start:=origin(g)
	var away:=mark.direction_to(start)
	if away.is_zero_approx(): away=mark.direction_to(g.entry)
	if away.is_zero_approx(): away=Vector2.LEFT if side==0 else Vector2.RIGHT
	var best:=start
	var cost:=INF
	var safe:float=b.ranges.edge+65.
	# At an edge, clamping a straight withdrawal can leave its endpoint
	# inside even the inner circle. Try both lateral exits and corners.
	for j in 16:
		var turn:float=((j+1)/2)*(1 if j%2 else -1)*TAU/16.
		var raw:=mark+away.rotated(turn)*safe
		var q:Vector2=b.map.dry(raw.clampf(3.,b.map.extent-3.))
		if not q.is_finite(): continue
		var score:=start.distance_to(q)+absf(turn)*8.
		for hazard in warnings:
			var clearance:=q.distance_to(hazard)
			score+=maxf(0.,b.ranges.edge+30.-clearance)*24.
			var nearest:=Geometry2D.get_closest_point_to_segment(hazard,start,q)
			score+=maxf(0.,minf(start.distance_to(hazard),b.ranges.edge)-nearest.distance_to(hazard))*12.
		if score>=cost: continue
		if not b.map.passable(start,q,false,1.): score+=22.
		if score<cost:
			best=q
			cost=score
	return best

# A shared entrance can funnel several formations through the same
# friendly flag even when their actual destination is far beyond it.
func crossing(b,g:Group,goal:int,target:Vector2) -> int:
	var start:=badges[g.id] if badges[g.id].is_finite() else g.center
	var span:=start.distance_to(target)
	if span<b.ranges.point*1.4: return -1
	var axis:=(target-start)/span
	var nearest:=span
	var index:=-1
	for i in b.points.size():
		if i==goal or b.owner[i]!=side or not b.point_masks[i] or rival_progress(b,side,i): continue
		var delta:Vector2=b.points[i]-start
		var forward:=axis.dot(delta)
		if forward<=18. or forward>=nearest or span-forward<b.ranges.point: continue
		var range_limit:float=b.ranges.edge if high_alert or shelling[i]>.35 else b.ranges.point
		if absf(axis.cross(delta))>range_limit+10.: continue
		nearest=forward
		index=i
	return index

func approach_via(b,g:Group,goal:int,target:Vector2) -> Vector2:
	passages.erase(g.id)
	lanes.erase(g.id)
	var start:=origin(g)
	var mark:=threatened(start,target,b.ranges.edge)
	var urgent:=mark.is_finite()
	var i:=-1 if urgent else crossing(b,g,goal,target)
	if not urgent and i<0: return Vector2.INF
	var p:Vector2=mark if urgent else b.points[i]
	var hot:bool=urgent or high_alert or shelling[i]>.35
	# One unopposed crossing may pass straight through. Subsequent
	# groups take different shoulders. Never wait for a lane to clear.
	var clear:=not hot and committed[i]<.5
	for id in passages:
		if passages[id]==i and not lanes.has(id): clear=false
	if not urgent: passages[g.id]=i
	if clear: return Vector2.INF
	var normal:=start.direction_to(target).orthogonal()
	var radius:float=b.ranges.edge if hot else b.ranges.point
	var best:=Vector2.INF
	var score:=INF
	var distance:=start.distance_to(target)
	for offset in ([28.,68.,108.,radius*1.6] if urgent else [28.,68.,108.]):
		for direction in [1.,-1.]:
			var q:Vector2=p+normal*(radius+offset)*direction
			if q!=q.clampf(3.,b.map.extent-3.): continue
			var via:Vector2=b.map.dry(q)
			if not via.is_finite() or via.distance_to(q)>24.: continue
			var cost:=start.distance_to(via)+via.distance_to(target)-distance
			if (not urgent and cost>distance*(.85 if hot else .40)) or cost>=score: continue
			var approach:=Geometry2D.get_closest_point_to_segment(p,start,via)
			var departure:=Geometry2D.get_closest_point_to_segment(p,via,target)
			var gap:=minf(approach.distance_to(p),departure.distance_to(p))
			cost+=maxf(0.,minf(radius+10.,start.distance_to(p))-gap)*(30. if urgent else 5.)
			if urgent:
				for hazard in warnings:
					if hazard==mark: continue
					var a:=Geometry2D.get_closest_point_to_segment(hazard,start,via)
					var z:=Geometry2D.get_closest_point_to_segment(hazard,via,target)
					cost+=maxf(0.,radius-minf(a.distance_to(hazard),z.distance_to(hazard)))*30.
			for id in lanes:
				cost+=maxf(0.,55.-via.distance_to(lanes[id]))*1.7
			if cost>=score: continue
			best=via
			score=cost
	if best.is_finite(): lanes[g.id]=best
	return best

# Keep an extra group near the objective on a separate approach. Try
# occupied sectors last. An existing clear position is stable across plans.
# One nearby reserve may move to a reported contact on its assigned
# flank. Preserve a firing line once occupied. The screen is an AI order,
# never extra pursuit distance added to a player's point or route.
# Prefer a covered approach with a working weapon and an actual line of
# fire to the report. This is only a destination. Occupancy is checked at
# the door so that an unseen garrison cannot influence mission selection.
func covered_approach(b,g:Group,i:int,mark:Vector2,report:Group.Squad,avoid:float) -> Vector2:
	if b.map.structures.bins.is_empty(): return mark
	var target:Vector2=b.points[i]
	var anchor:=origin(g)
	var best:=INF
	var position:=mark
	var teams:=[]
	for u in g.units:
		if not u.people.foot or u.model.id==7 or u.state or u.staging or u.hp<=0.: continue
		if u.pos.distance_squared_to(anchor)>300.*300.: continue
		var mask:int=b.defilade.ready(u,b.data.units.size(),true).mask
		if mask: teams.append([u,mask])
	if teams.is_empty(): return mark
	for id:int in b.map.structures.nearby(mark,70.):
		var p:Vector2=b.environment.props.pos[id]
		if p.distance_squared_to(mark)>70.*70. or not b.quarters.suitable(b,id): continue
		if p.distance_to(target)<avoid or b.sectors.contains(i,p-target): continue
		var room:=true
		for other in positions:
			if other!=g.id and positions[other].distance_squared_to(p)<105.*105.:
				room=false
				break
		if not room: continue
		var cost:float=p.distance_to(mark)+4.*b.environment.props.stage[id]+.25*p.distance_to(anchor)
		var gate:=Vector2.INF
		for pair in teams:
			var aim:float=b.Garrison.window(b,pair[0],id,[report],pair[1])
			if not is_finite(aim) or cost-aim>=best: continue
			if not gate.is_finite():
				gate=b.Garrison.door(b,pair[0],id)
				if not gate.is_finite() or gate.distance_to(target)<avoid or b.sectors.contains(i,gate-target): break
			best=cost-aim
			position=gate
	return position

func contact_screen(b,g:Group,i:int) -> Vector2:
	if power[g.id]<.45 or g.cut or g.retreat or g.disbanding: return Vector2.INF
	var start:=origin(g)
	var objective:Vector2=b.points[i]
	if start.distance_squared_to(objective)>1750.*1750.: return Vector2.INF
	var rifles:=0
	var launcher:=false
	for u in g.units:
		if not u.people.foot or u.model.id==7 or u.state or u.staging or u.hp<=0.: continue
		if u.pos.distance_squared_to(start)>300.*300.: continue
		rifles+=1
		if u.at_rounds>0: launcher=true
	if rifles==0: return Vector2.INF
	var best:=INF
	var mark:=Vector2.INF
	var report:Group.Squad
	var previous:=g.plan_screen if g.objective==i and g.plan_type==0 and g.order_id==g.plan_order else Vector2.INF
	var avoid:float=b.ranges.edge if high_alert else b.ranges.point
	for v in b.living:
		if v.team==g.team or v.hp<=0. or v.seen<b.time or v.aerial or v.staging or v.embarked(): continue
		if not launcher and not v.people.foot and v.role in [1,2]: continue
		var gap:float=start.distance_to(v.pos)
		if gap>920. or gap<.001 or v.pos.distance_squared_to(objective)>1050.*1050.: continue
		if (v.pos-start).dot(start.direction_to(objective))< -130. and gap>360.: continue
		# Get within reach on our own side of the contact. A second group
		# cannot reserve the same approach. Stay outside the capture circle.
		var near:float=107. if v.people.foot or v.role==5 else 89.
		var p:Vector2=v.pos.move_toward(start,minf(gap,near))
		if previous.is_finite() and previous.distance_to(v.pos)<near+22.: p=previous
		if p.distance_to(objective)<avoid or b.sectors.contains(i,p-objective):
			p=objective+objective.direction_to(start)*(avoid+18.)
			if p.distance_to(v.pos)>186.: continue
		if not b.map.passable(p,p,false) or threatened(start,p,b.ranges.edge).is_finite(): continue
		var cost:=start.distance_to(p)+.25*p.distance_to(objective)
		if previous==p: cost-=90.
		if b.map.sheltered(p): cost-=26.
		if cost>=best: continue
		var free:=true
		for other in positions:
			if other!=g.id and positions[other].distance_squared_to(p)<92.*92.:
				free=false
				break
		if free:
			best=cost
			mark=p
			report=v
	if report and mark!=previous: return covered_approach(b,g,i,mark,report,avoid)
	return mark

func screen_at(b,g:Group,i:int) -> Vector2:
	var p:Vector2=b.points[i]
	var radius:float=b.ranges.point+weights[RESERVE]*b.ranges.core
	# Waiting outside the flag can still leave the rear rank inside the
	# same blast. Keep an uncontested reserve near the outer falloff even
	# before a launch is public. A contested point still gets close relief.
	if required[i]<=1.: radius=maxf(radius,b.ranges.edge*.94)
	if high_alert or not warnings.is_empty():
		radius=b.ranges.edge*weights[SPACE]+b.ranges.point*.62
	if shelling[i]>.35: radius=maxf(radius,b.ranges.artillery*.97)
	radius=minf(radius,b.map.extent*.35)
	var separation:=minf(radius*.68,b.ranges.core*1.24)
	var previous:=g.plan_screen
	if g.plan_order==g.order_id and g.objective==i and g.plan_type!=4 and previous.is_finite() and previous.distance_to(p)>=radius*.95 and not b.sectors.contains(i,previous-p) and not warning(previous,b.ranges.edge).is_finite():
		return previous
	var start:=badges[g.id] if badges[g.id].is_finite() else g.center
	var approach:=p.direction_to(start)
	if approach.is_zero_approx(): approach=p.direction_to(g.entry)
	if approach.is_zero_approx(): approach=Vector2.LEFT if side==0 else Vector2.RIGHT
	var flank:=approach.orthogonal()
	# A safe destination on the far side still sends the column through
	# the flag. Add depth on the near side and check the whole approach.
	var clear:float=b.ranges.edge if high_alert or not warnings.is_empty() else b.ranges.point
	var keep:=minf(start.distance_to(p),clear+minf(42.,g.size*5.))
	var best:=Vector2.INF
	var score:=INF
	for layer in 3:
		var depth:=radius+separation*layer
		var cost:=layer*separation*.28
		if cost>=score: break
		for turn in bearings:
			var d:=cost+absf(turn.y)*separation*.21
			if d>=score: continue
			var raw:=p+(approach*turn.x+flank*turn.y)*depth
			var point:Vector2=b.map.dry(raw.clampf(3,b.map.extent-3))
			if not point.is_finite() or b.sectors.contains(i,point-p): continue
			d+=raw.distance_to(point)*1.3
			var closest:=Geometry2D.get_closest_point_to_segment(p,start,point)
			d+=maxf(0.,keep-closest.distance_to(p))*9.
			d+=maxf(0.,clear-point.distance_to(p))*10.
			if d>=score: continue
			for id in positions:
				if id==g.id: continue
				d+=maxf(0.,separation-point.distance_to(positions[id]))*2.
			if d>=score: continue
			if warning(point,b.ranges.edge).is_finite(): d+=radius*6.
			if d<score:
				score=d
				best=point
	return best
