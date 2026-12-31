extends RefCounted
# Separate learned parameters for contact movement and group spacing.
# Each row has its own bounds so the choices stay ordered after training.
const PATH:="res://assets/group_policy.json"
const INITIAL:=[
	[.62,84,12],[1.,54,18],[1.55,19,33],
	[.66,27,88],[1.,62,65],[1.5,96,25]]
const LOW:=[[.38,65,8],[.82,40,15],[1.26,9,26],[.54,16,74],[.93,45,45],[1.28,80,12]]
const HIGH:=[[.76,94,14],[1.17,60,23],[2.,19,45],[.78,38,105],[1.07,70,69],[1.78,120,39]]
static var rows:=read_policy()

static func read_policy(path:=PATH) -> Array:
	if not FileAccess.file_exists(path): return INITIAL.duplicate(true)
	var model=JSON.parse_string(FileAccess.get_file_as_string(path))
	if model is Dictionary and model.get("schema")=="group-1" and valid(model.get("rows")):
		return model.rows
	return INITIAL.duplicate(true)

static func valid(values:Variant) -> bool:
	if not values is Array or values.size()!=6: return false
	for i in 6:
		if not values[i] is Array or values[i].size()!=3: return false
		for j in 3:
			var x=values[i][j]
			if not (x is float or x is int) or not is_finite(x) or x<LOW[i][j] or x>HIGH[i][j]: return false
	return true

static func interval(density:int) -> float:
	return rows[3+density][0]
