extends "freight_examples.gd"
## A real AI advance on Freight. The defender arrives after 118 ticks.
## The opening state includes a mounted squad. Only the commander can
## decide where to go, and only the squad can choose a house.
const CONTACT:=118
const STEPS:=310
var post:=-1
var moved_after_exit:=false
var departure:=Vector2.INF

func setup_ai(b:B):
	begin(b,237)
	b.money.fill(0.)
	b.pilot=[true,false]
	house=7085
	mark=b.environment.props.pos[house]
	aim=b.points[1]
	var axis:=mark.direction_to(aim)
	start=mark-axis*17.
	var behind:=start-axis*25.
	foot=add(b,0,0,start)
	carrier=add(b,0,1,start-axis*1.)
	mate=add(b,0,6,behind-axis.orthogonal()*12.)
	foot.ride=weakref(carrier)
	carrier.rider=weakref(foot)
	b.transport.sync(foot,carrier)
	foot.ride_origin=carrier.pos
	foot.ride_check=85
	var g:=b.groups[0]
	g.center=start
	b.Reinforcements.track_body(g,b.time)
	b.weapons.recorder=self
	at=b.time

func step_ai(b:B):
	var t:=b.time-at
	if t==CONTACT:
		var last:=mark.move_toward(aim,minf(105.,aim.distance_to(mark)))
		enemy=add(b,1,0,last)
		b.groups[1].center=last
	b.step()
	if t==0:
		if b.groups[0].plan_order!=b.groups[0].order_id or b.groups[0].mode!=b.ADVANCE: good=false
		order=b.groups[0].order_id
		line=b.groups[0].line.duplicate()
	inspect(b)
	if foot.garrison>=0: post=foot.garrison
	if out_at>0:
		if not departure.is_finite(): departure=foot.pos
		elif foot.moving and foot.pos.distance_to(departure)>2.: moved_after_exit=true

func success() -> bool:
	return good and landed>0 and landed<in_at and in_at<CONTACT and post==house \
		and first.get(foot.id,-1)>CONTACT and hits_inside>0 and out_at>in_at \
		and out_at-in_at<=125 and moved_after_exit

# Optional overhead replay. Positions, headings, orders and fire events are
# sampled after each real step. Capturing never moves a unit or reveals a target.
var recording:=false
var shots:=[]
func shot(b,u,v,slot,person,steady,chance,hit):
	super.shot(b,u,v,slot,person,steady,chance,hit)
	if recording:
		var p:Vector2=u.people.pos[person] if person>=0 else u.pos
		shots.append([u.id,v.id,p.x,p.y,v.pos.x,v.pos.y,hit])

func sample_replay(b:B):
	var g:=b.groups[0]
	var frame:={"t":b.time,"people":[],"order":g.order_id,"pt":g.objective,"screen":g.plan_screen.is_finite(),
		"shots":shots,"fired":count.get(foot.id,0),"hits":hits.get(foot.id,0),"inside":sheltered,"direct":hits_inside}
	for u in b.living:
		var squad:=[]
		if u.people.foot and not u.embarked():
			for j in u.people.pos.size():
				var p:Vector2=u.people.pos[j]
				squad.append([p.x,p.y,u.people.facing[j],u.people.health[j]>0.])
		frame.people.append([u.id,u.pos.x,u.pos.y,u.heading,u.gun_yaw,u.garrison,u.house_goal,u.embarked(),
			u.moving,u.prone,squad,u.people.alive])
	print("STEP ",JSON.stringify(frame))
	shots.clear()

func _init():
	var cfg:=B.Maps.load_map(B.Maps.folder("freight"),true,false)
	var b:=B.new(cfg.seed,cfg)
	setup_ai(b)
	recording="--replay" in OS.get_cmdline_user_args()
	if recording:
		var rect:Rect2=b.map.structures.boxes[house]
		print("POST ",JSON.stringify([mark.x,mark.y,rect.size.x,rect.size.y,b.environment.props.yaw[house]]))
	for tick in STEPS:
		step_ai(b)
		if recording: sample_replay(b)
	print("Freight AI order held ",good," landed ",landed," post ",post," in ",in_at,
		" first ",first.get(foot.id,-1)," window ",sheltered,"/",hits_inside," out ",out_at," resumed ",moved_after_exit)
	quit(int(not success()))
