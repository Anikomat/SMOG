extends RefCounted

# Every simulator uses actual health lost, never attempted or excess damage.
# A crew loss and the loss of the hull are different economic events.
var loss:=[0.,0.]
var people:=[0,0]
var destroyed:=[0,0]
var cost:=[0.,0.]
var causes:=[{},{}]
var entry:=[0.,0.]
var from_air:=[0.,0.]
var withheld:=[0,0]
var crashes:=[0,0]
var run_over:=[0,0]

static func penalty(v,actual:float,was:int) -> float:
	if actual<=0.: return 0.
	var casualties:=maxi(0,was-int(v.people.alive))
	var wipe:=0.
	if v.hp<=0.: wipe=4. if v.model.k==0 else 10.
	return .16*actual+5.*casualties+wipe

func charge(b,v,attacker,team:int,actual:float,was:int,kind:=""):
	if team<0 or team!=v.team or actual<=0.: return
	var amount:=penalty(v,actual,was)
	loss[team]+=actual
	people[team]+=maxi(0,was-int(v.people.alive))
	destroyed[team]+=int(v.hp<=0.)
	cost[team]+=amount
	if kind=="ram": kind="trample" if v.people.foot else "collision"
	if kind=="": kind="other"
	causes[team][kind]=causes[team].get(kind,0.)+amount
	if minf(v.pos.x,b.map.extent-v.pos.x)<45.: entry[team]+=amount
	if attacker!=null:
		b.groups[attacker.group].tk_cost+=amount
	elif kind not in ["nuclear","artillery","blizzard"]:
		from_air[team]+=amount

# A scan may consider many weapons and many possible enemy soldiers.
# Count only one blocked firing opportunity per squad and simulation step.
func blocked(u,tick:int):
	if u.blocked_tick==tick: return
	u.blocked_tick=tick
	withheld[u.team]+=1

func report(team:int) -> Dictionary:
	return {"damage":loss[team],"people":people[team],"destroyed":destroyed[team],
		"cost":cost[team],"withheld":withheld[team],"crashes":crashes[team],"run_over":run_over[team]}
