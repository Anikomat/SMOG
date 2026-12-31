extends "res://sim/rotation.gd"
# Offline paired evaluation only. Red is fixed, blue uses the game DNN
# unless the harness supplies explicit linear coefficients.
const BASE := [1.3,1.0,.8,.36,-.22,-.14,-.48, .34,.0,.0,.0]
var blue:=PackedFloat32Array()

static func linear_weights() -> PackedFloat32Array:
	var cfg=JSON.parse_string(FileAccess.get_file_as_string("res://assets/rotation_policy.json"))
	if cfg is Dictionary and cfg.get("version",0)==1 and cfg.weights.size()==BASE.size():
		return PackedFloat32Array(cfg.weights)
	return PackedFloat32Array()

static func quota(n:int,strength:float,deficit:float,wallet:float,w:PackedFloat32Array,limit:float) -> int:
	var fraction:=w[7]+w[8]*(1-strength)+w[9]*deficit+w[10]*minf(1,wallet/160)
	return clampi(roundi(n*fraction),1,maxi(1,ceili(n*limit)))

func select(b,g,n:int,away:int,deficit:float):
	if g.team==0 and blue.is_empty():
		super.select(b,g,n,away,deficit)
		return
	var w:=blue if g.team==0 else PackedFloat32Array(BASE)
	var slots:=quota(n,g.joined_ratio(),deficit,b.money[g.team],w,b.rules.rotate_limit)-away
	if slots<=0: return
	for item in eligible(b,g,w):
		var u=item[1]
		var idle_refit:bool=g.mode==b.HOLD and u.people.alive<u.model.seats and u.engaged_until<b.time
		var needs_ammo:bool=(u.model.k==5 and u.cargo<.22*u.model.cargo) or (u.model.k!=5 and u.ammo<=42)
		if idle_refit or needs_ammo or u.hp<.4*u.model.hp or u.people.alive*2<=u.model.seats or item[0]>0:
			request(b,g,u,item[2])
			slots-=1
			if slots==0: break
