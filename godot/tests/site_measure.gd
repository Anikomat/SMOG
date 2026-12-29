extends RefCounted
# Read-only measurements. Nothing here enters the planner or network.
const Policy=preload("res://sim/fire_position.gd")
var policy
var totals:=[{},{}]
func configure(b,job:Dictionary) -> bool:
	policy=b.tactics.positions
	if b.tactics.enabled!=[true,true] or b.tactics.fire_pace.enabled!=[true,true]: return false
	if job.get("site_model","")!="":
		if not policy.load_model(job.site_model): return false
	elif policy.enabled!=[true,true] or policy.layers.size()!=6: return false
	policy.enabled=[false,false]
	if int(job.team)==2: policy.enabled=[true,true]
	elif int(job.team)>=0: policy.enabled[int(job.team)]=true
	if job.has("margins"): policy.margin=PackedFloat32Array(job.margins)
	b.weapons.recorder=self
	return true

func shot(b,u,_v,i:int,member:int,retained:float,chance:float,hit:bool):
	if u.aerial or u.defence or u.role>3: return
	var w:Dictionary=u.model.weapons[i]
	var key:=str(5 if member>=0 and w.kind=="rifle" else Policy.role(u,w))
	var t:Dictionary=totals[u.team]
	if not t.has(key):
		t[key]={"shots":0,"hits":0,"expected":0.,"retention":0.,"covered":0,"moving":0,"at_site":0,"during":0,"sited_hits":0}
	var row:Dictionary=t[key]
	var p:Vector2=u.people.pos[member] if member>=0 else u.pos
	var prev:Vector2=u.people.prev[member] if member>=0 else u.prev
	row.shots+=1
	row.hits+=int(hit)
	row.expected+=chance
	row.retention+=retained
	row.covered+=int(b.map.sheltered(p))
	row.moving+=int(p.distance_squared_to(prev)>.01)
	if u.fire_site and u.fire_site.member==member and u.fire_site.slot==i:
		row.during+=1
		if p.distance_squared_to(u.fire_site.point)<=2.25:
			row.at_site+=1
			row.sited_hits+=int(hit)

func result() -> Dictionary:
	return {"run":policy.run,"inferences":policy.calls,"considered":policy.considered,"orders":policy.orders,
		"rolling":policy.rolling,"lost":policy.lost,"direct":totals}
