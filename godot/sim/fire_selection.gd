extends RefCounted
## Ground fire selector. The score is a multiplier on the existing
## penetration, range, stance and weapon suitability calculation.
const Squad=preload("res://sim/squad.gd")
const Armour=preload("res://sim/armour.gd")
const PATH:="res://assets/fire_selection.json"
const LOWER:=[0.,0.,0.,.06,.0]
const UPPER:=[4.,2.,1.8,.48,1.1]
var weights:=PackedFloat32Array([1.65,.81,.61,.18,.45])
var enabled:=[true,true]
var pending:={}

func _init():
	if not FileAccess.file_exists(PATH): return
	var data=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary or data.get("schema")!="fire-selection-1": return
	var values=data.get("weights")
	if not values is Array or values.size()!=weights.size(): return
	for i in values.size():
		if not (values[i] is float or values[i] is int) or not is_finite(values[i]) or values[i]<LOWER[i] or values[i]>UPPER[i]: return
	weights=PackedFloat32Array(values)

func reset():
	pending.clear()

# Only reserve rounds that could leave the barrel soon. Completed direct
# shots have already reduced HP and must never count against it twice.
func reserve(u:Squad,v:Squad,slot:int):
	if u.cooldown[slot]>.6: return
	var w:Dictionary=u.model.weapons[slot]
	var turn:=absf(angle_difference(u.gun_yaw,(v.pos-u.pos).angle()))
	if turn>w.cone+u.model.ring_step*3.: return
	var factor:=Armour.factor(v,w,u.pos,u.pos.distance_to(v.pos))
	var expected:float=w.damage*w.vs[v.protection]*factor*w.accuracy
	pending[v.id]=pending.get(v.id,0.)+expected

# Estimate danger from a *reported* model. Do not read enemy ammunition,
# reload, current orders, intended target or unobserved contacts.
func rating(u:Squad,v:Squad,d:float,tracking:bool) -> float:
	var threat:=0.
	for weapon:Dictionary in v.model.weapons:
		if weapon.get("air_only",false) or d<weapon.min or d>weapon.range: continue
		var danger:float=weapon.damage*weapon.vs[u.protection]
		threat=maxf(threat,danger)
	var armed:=minf(1.,threat/45.)
	var wounded:=clampf(1.-v.hp/v.model.hp,0.,1.)
	var access:=0.
	if not u.people.foot:
		var radians:=absf(angle_difference(u.gun_yaw,(v.pos-u.pos).angle()))
		access=clampf(radians/(maxf(.01,u.model.ring_step)*9.),0.,1.)
	var pressure:=float(pending.get(v.id,0.))/maxf(1.,v.hp)
	var score:=(1.+weights[0]*armed)*(1.+weights[1]*wounded)
	if tracking: score*=1.+weights[3]
	return score/((1.+weights[2]*access)*(1.+weights[4]*minf(1.5,pressure)))
