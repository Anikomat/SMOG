extends RefCounted
# Score each valid (objective, approach) pair with the same network.
const PATH:="res://assets/command.json"
const WIDTHS:=[20,16,12,1]
const Board=preload("res://sim/objective_plan.gd")
var coordinate:=true
var weights:=Board.defaults
var layers:=[]
var h:=PackedFloat32Array()
var z:=PackedFloat32Array()
var output:=PackedFloat32Array([0.])
var training:=false
var rng:=RandomNumberGenerator.new()
var samples:=[]
var calls:=[0,0]
var last_scores:=PackedFloat32Array()

func load_model(path:=PATH) -> bool:
	if not FileAccess.file_exists(path): return false
	var model=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not model is Dictionary or str(model.get("schema"))!="mission1": return false
	return load_layers(model.get("layers"))

func load_layers(stack) -> bool:
	if not stack is Array or stack.size()!=3: return false
	var params:=[]
	for i in 3:
		if not stack[i] is Dictionary: return false
		for key in ["w","b"]:
			var row=stack[i].get(key)
			if not row is Array or row.size()!=WIDTHS[i+1]*(WIDTHS[i] if key=="w" else 1): return false
			for n in row:
				if not (n is float or n is int) or not is_finite(n) or absf(n)>100: return false
			params.append(PackedFloat32Array(row))
	layers=params
	h.resize(16)
	z.resize(12)
	return true

func pick(brain,b,g,features:Array,bias:=PackedFloat32Array()) -> int:
	brain.calls[1]+=1
	return choose(brain,b.time,g.team,g.id,features,bias)

func choose(brain,tick:int,team:int,id:int,features:Array,bias:=PackedFloat32Array()) -> int:
	var scores:=PackedFloat32Array()
	var best:=0
	for x in features:
		output=brain.evaluate(x,layers,h,z,output)
		var score:=output[0]+(0. if bias.is_empty() else bias[scores.size()])
		scores.append(score)
		if score>scores[best]: best=scores.size()-1
	last_scores=scores
	calls[team]+=1
	if not training: return best
	var top:=scores[best]
	var total:=0.
	for score in scores: total+=exp(score-top)
	var r:=rng.randf()*total
	for i in scores.size():
		r-=exp(scores[i]-top)
		if r<=0:
			best=i
			break
	samples.append([tick,id,team,features,best,scores[best]-top-log(total)])
	return best

func exposure(b,team:int,start:Vector2,end:Vector2) -> float:
	var total:=0.
	for i in range(1,9):
		var p:=start.lerp(end,i/9.)
		var tile:int=b.map.tiles[b.map.index(p)]
		if tile==5: total+=1.
		elif tile==4: total+=.8
		elif tile in [2,3]: total+=.42
		if b.front.zones[b.front.cell(p)]==2-team: total+=.65
	return total/8.

# One pass per side, scoped to Battle.strategy. Four qualifying contacts
# saturate a point. Never persist this observation between planning rounds.
static func point_pressure(b,s:int,pressure:PackedFloat32Array):
	var now:int=b.time
	var points:PackedVector2Array=b.points
	pressure.resize(points.size())
	pressure.fill(0.)
	for u in b.living:
		if u.team==s or u.seen<now or u.hp<=0. or u.model.k>=4: continue
		var p:Vector2=u.pos
		for i in points.size():
			if pressure[i]<1. and points[i].distance_squared_to(p)<105*105: pressure[i]+=.25

# Compare a real alternative with the order in progress. The first
# bound is uninterrupted. Afterwards the learned preference may extend
# it, but it cannot lock an idle group in place indefinitely.
static func stay(b,g,board:Board,goal:int,screen:Vector2,secured:bool,committed:int) -> bool:
	if g.cut or not b.point_masks[g.objective]: return false
	var reserve:bool=g.plan_screen.is_finite()
	var target:Vector2=g.plan_screen if reserve else b.points[g.objective]
	var offset:float=board.origin(g).distance_to(target)
	var age:int=b.time-g.issued_at
	if age<185: return true
	if age>=clampi(ceili(offset)+360,360,1200): return false
	var x:=PackedFloat32Array([1.,minf(1.,age/900.),minf(1.,offset/650.),float(reserve),float(secured),
		float(board.covered(g,g.objective)),minf(1.,board.pressure[g.objective]),float(committed>0),
		float(goal==g.objective),float(screen.is_finite())])
	return b.infantry.stay(g.id,x)

func command(brain,b,g,reserved:Dictionary,pressure:PackedFloat32Array,board:Board=null):
	if g.retreat or b.points.is_empty(): return
	var s:int=g.team
	var active:bool=g.objective>=0 and g.plan_order==g.order_id and g.mode!=b.HOLD
	var secured:bool=active and b.owner[g.objective]==s
	var deploy:bool=active and g.mode==b.COLUMN and (secured or g.center.distance_to(b.points[g.objective])<55.)
	var alert:=false
	var reroute:=false
	if board:
		var hazard:=board.warning(board.origin(g),b.ranges.edge+22.)
		if hazard.is_finite():
			var refuge:=board.refuge(b,g,hazard)
			if g.plan_order!=g.order_id or g.plan_type!=4 or g.plan_screen.distance_squared_to(refuge)>35.*35. or board.warning(g.plan_screen,b.ranges.edge).is_finite():
				b.issue(g,b.MOVE,PackedVector2Array([refuge]))
				g.plan_order=g.order_id
				g.plan_screen=refuge
				g.plan_type=4
				g.plan_due=b.time+15
			board.reserve(g,-1,refuge)
			return
		if active:
			reroute=board.route_alert(b,g)
			var reserve:bool=g.plan_screen.is_finite()
			var danger:=board.warning(b.points[g.objective],b.ranges.edge).is_finite()
			alert=reroute or (danger and not reserve) or (secured and board.required[g.objective]==0. and not reserve)
			# Release a reserve immediately for an empty or contested flag.
			# With an assault already on its way a single extra sighting need
			# not reverse a second group still far from the sector.
			if reserve and not danger and not board.covered(g,g.objective):
				alert=alert or Board.rival_progress(b,s,g.objective) or (not secured and board.committed[g.objective]<.5)
			if reserve and board.claims[g.id]>=0 and board.claims[g.id]!=g.objective and b.owner[board.claims[g.id]]!=s:
				alert=true
			if alert: deploy=false
	if active and b.time<g.plan_due and not deploy and not alert:
		if not g.plan_screen.is_finite(): reserved[g.objective]=true
		return
	var strength:float=g.joined_ratio()
	var actions:=[]
	var features:=[]
	var bias:=PackedFloat32Array()
	var mobile:=0.
	var engaged:=0.
	var combat:=0
	var foot:=0
	var closing:=0
	var committed:=0
	for u in g.units:
		if u.model.k>=4 or u.state!=0: continue
		combat+=1
		if u.model.k>0: mobile+=1
		elif u.model.id!=7:
			foot+=1
			if u.deploying() or u.house_goal>=0 or u.garrison>=0 or u.last_clash>=b.time-25: closing+=1
			if not u.staging and u.in_body and not u.ride and not u.riding_car():
				var near_fire:bool=u.engagement!=null and u.engagement.slot>=0 and u.engagement.focus.distance_to(u.pos)<=u.model.directRange+70.
				if near_fire or u.last_clash>=b.time-22 or ((u.house_goal>=0 or u.garrison>=0) and u.house_cover_until>=0): committed+=1
		if u.engaged_until>=b.time: engaged+=1
	# Finish an uncontested capture before choosing a new AI objective.
	# Do not tie a second group to a point already covered by an ally.
	var finish:=-1
	var pin:Vector2=board.badges[g.id] if board else g.capture_position()
	if not g.cut and pin.is_finite() and not deploy:
		for i in b.points.size():
			if not b.point_masks[i]: continue
			if b.owner[i]==s or Board.rival_progress(b,s,i): continue
			if board:
				if board.covered(g,i) or board.warning(b.points[i],b.ranges.edge).is_finite(): continue
			elif reserved.has(i): continue
			if b.sectors.contains(i,pin-b.points[i]):
				finish=i
				break
	if pressure.is_empty(): point_pressure(b,s,pressure)
	for i in b.points.size():
		if not b.point_masks[i]: continue
		if (deploy and i!=g.objective) or (finish>=0 and i!=finish): continue
		var p:Vector2=b.points[i]
		var d:float=g.center.distance_to(p)
		var risk:=exposure(b,s,g.center,p)
		var owned:bool=b.owner[i]==s
		var rival:bool=b.owner[i]==1-s
		var contested:=pressure[i]
		var same:bool=active and g.objective==i
		var paying:bool=b.scoring_point(s,i)
		var priority:bool=b.scoring_point(1-s,i)
		var claimed:bool=board.covered(g,i) if board else reserved.has(i)
		var value:=board.adjustment(b,g,i) if board else 0.
		if board and foot>0 and not alert and not deploy and finish<0:
			# Distant reserves should not swap flanks every time a contact
			# blinks. Keep a useful approach, but release spare strength
			# after capture and always react to public hazard warnings.
			value-=minf(d/780.,2.8)
			if not owned and (rival or contested>0.): value+=1.5
			if owned and claimed and board.required[i]<=1.: value-=3.
			if active and not same and not secured and b.point_masks[g.objective]:
				var current:Vector2=b.points[g.objective]
				var turn:float=1.-g.center.direction_to(current).dot(g.center.direction_to(p))
				var recent:=clampf(1.-(b.time-g.issued_at)/420.,0.,1.)
				value-=(.45+.75*turn)*recent
				if closing>0 and not board.covered(g,g.objective): value-=1.65
			if same and closing>0 and not claimed: value+=.9
		var lateral:Vector2=g.center.direction_to(p).orthogonal()*clampf(d*.27,24,100)
		for style in 4:
			var flank:=style>=2
			var waypoint:=p
			var detour:=0.
			var gain:=0.
			if flank:
				# No free-floating flank. A column must bypass pressure or
				# difficult terrain to take a live scoring/denial objective.
				if owned or d<82 or deploy or finish>=0 or g.isolation>=.5 or not (paying or rival and priority): continue
				var side:=1 if style==2 else -1
				waypoint=b.map.dry((g.center.lerp(p,.54)+lateral*side).clampf(2,b.map.extent-2))
				if board and not board.warnings.is_empty() and (board.threatened(board.origin(g),waypoint,b.ranges.edge).is_finite() or board.threatened(waypoint,p,b.ranges.edge).is_finite()): continue
				if (waypoint-g.center).dot(lateral.normalized())*side<14: continue
				var via:=.5*(exposure(b,s,g.center,waypoint)+exposure(b,s,waypoint,p))
				gain=risk-via
				detour=(g.center.distance_to(waypoint)+waypoint.distance_to(p)-d)/d
				if detour>.35 or (gain<.095 and not (rival and contested>0 and gain>=0)): continue
				if same and g.mode==b.COLUMN and g.plan_type!=style: continue
			var obs:=PackedFloat32Array([minf(1,d/b.map.extent),float(owned),float(rival),float(paying),float(priority),
				float(claimed),float(same),contested,float(b.sectors.contains(i,pin-p))+maxf(0.,b.occupation[i]*(1-2*s)/float(b.CAPTURE_SECONDS)),minf(1.,risk),strength,g.isolation,
				mobile/maxi(1,combat),engaged/maxi(1,combat),minf(1.,combat/12.),float(style==1),
				float(flank),gain,detour,float(same and style==g.plan_type)])
			features.append(obs)
			if board: bias.append(value)
			actions.append([i,style,waypoint])
	if actions.is_empty(): return
	var selected:=pick(brain,b,g,features,bias)
	if board and not training and (g.allied_ai or b.pilot[s]) and not alert and not deploy and finish<0 and not g.cut and board.warnings.is_empty() and not committed:
		# The first order often precedes the first disembarkation or even
		# the first unit. Consider the roster already paid for, too.
		var mixed:=foot>0
		if not mixed:
			for ticket in g.arrivals:
				var model:Dictionary=b.data.units[ticket.sku]
				if model.k==0 and model.id!=7:
					mixed=true
					break
		if mixed and (not active or b.time-g.issued_at>=185):
			selected=b.field_policy.mission(b,g,board,selected,actions,features,last_scores)
	var chosen:Array=actions[selected]
	var goal:int=chosen[0]
	var style:int=chosen[1]
	var screen:=Vector2.INF
	if board:
		if board.covered(g,goal) or board.warning(b.points[goal],b.ranges.edge).is_finite():
			if foot>0 and board.covered(g,goal) and board.warnings.is_empty() and (not active or not g.plan_screen.is_finite() or not secured or board.required[goal]>1.):
				screen=board.contact_screen(b,g,goal)
			if not screen.is_finite(): screen=board.screen_at(b,g,goal)
			if screen.is_finite(): style=0
		if active and foot>0 and g.mode==b.ADVANCE and not deploy and not alert and finish<0:
			var prior:Vector2=g.plan_screen
			var same_post:bool=screen.is_finite() and prior.is_finite() and screen.distance_to(prior)<82.
			var same_role:bool=not screen.is_finite() and not prior.is_finite() and style<2
			if (goal==g.objective and (same_role or same_post)) or stay(b,g,board,goal,screen,secured,committed):
				g.plan_due=b.time+20
				board.reserve(g,g.objective,prior)
				if not prior.is_finite(): reserved[g.objective]=true
				return
		board.reserve(g,goal,screen)
	if not screen.is_finite(): reserved[goal]=true
	g.plan_due=b.time+60
	if board and foot>0 and screen.is_finite() and not alert:
		g.plan_due=b.time+clampi(roundi(g.center.distance_to(screen)*.4),145,440)
	if active and not reroute and goal==g.objective and style==g.plan_type and screen==g.plan_screen: return
	g.objective=goal
	g.plan_type=style
	var target:Vector2=screen if screen.is_finite() else b.points[goal]
	if board and not screen.is_finite() and board.required[goal]>1.:
		# Reinforcements can contest from different parts of the sector.
		# Aim at the near half on the group's existing side of the advance.
		var approach:=target.direction_to(g.center)
		if approach.is_zero_approx(): approach=Vector2.RIGHT
		var flank:=signf(g.center.y-target.y)
		if flank==0.: flank=1. if g.id%2 else -1.
		var entry:=approach.rotated((1. if s else -1.)*flank*.54)
		var closer:Vector2=b.map.dry(target+entry*b.ranges.point*.52)
		if closer.distance_to(target)<b.ranges.point*.63 and b.sectors.contains(goal,closer-target) and not board.warning(closer,b.ranges.edge).is_finite(): target=closer
	elif board and board.high_alert and not screen.is_finite() and board.required[goal]==1.:
		# Enter on the near side of the sector. Keep room for the
		# formation and for badge movement while the capture clock runs.
		var entry:Vector2=target.direction_to(g.center)
		var rim:float=maxf(0.,minf(b.ranges.point*.48,b.ranges.point-g.size*5.))
		var closer:Vector2=b.map.dry(target+entry*rim)
		if closer.distance_to(target)<b.ranges.point*.60 and b.sectors.contains(goal,closer-target) and not board.warning(closer,b.ranges.edge).is_finite(): target=closer
	var line:=PackedVector2Array()
	if style>=2:
		line.append(chosen[2])
		line.append(target)
	else:
		# Keep both ends of an AI support line on the same side of the
		# capture circle. Player-authored lines and density remain free.
		var dir:Vector2=b.points[goal].direction_to(target) if screen.is_finite() else g.center.direction_to(target)
		if dir==Vector2.ZERO: dir=Vector2.RIGHT.rotated(PI*s)
		var normal:=dir.orthogonal()
		if g.units.size()>1 and normal.dot(g.units[-1].pos-g.units[0].pos)<0: normal=-normal
		var span:=clampf(g.size*7.,30.,96.) if style==0 else clampf(g.size*10.,54.,168.)
		line.append(b.map.dry((target-normal*span).clampf(2,b.map.extent-2)))
		line.append(b.map.dry((target+normal*span).clampf(2,b.map.extent-2)))
	var via:=board.approach_via(b,g,goal,target) if board and style<2 else Vector2.INF
	b.issue(g,b.COLUMN if style>=2 else b.ADVANCE,line,true,null,via)
	g.plan_screen=screen
	g.plan_order=g.order_id
