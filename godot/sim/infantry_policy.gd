extends RefCounted
## Residual scores for a mixed group. The existing commander and dispatch
## network still propose orders and gates. No replay data is used here.
const PATH:="res://assets/infantry_policy.json"
const WIDTHS:={"order":10,"post":10,"entry":6}
static var defaults:=load_policy()
var weights:Dictionary=defaults

static func validate(data:Variant) -> Dictionary:
	if not data is Dictionary or data.get("schema")!="infantry-1": return {}
	var result:={}
	for name in WIDTHS:
		var row=data.get(name)
		if not row is Array or row.size()!=WIDTHS[name]: return {}
		for x in row:
			if not (x is float or x is int) or not is_finite(x) or absf(x)>10.: return {}
		result[name]=PackedFloat32Array(row)
	return result

static func load_policy() -> Dictionary:
	if not FileAccess.file_exists(PATH): return {}
	var parsed:=JSON.new()
	if parsed.parse(FileAccess.get_file_as_string(PATH))!=OK: return {}
	return validate(parsed.data)

func score(head:String,x:PackedFloat32Array) -> float:
	if weights.is_empty(): return 0.
	var w:PackedFloat32Array=weights[head]
	var result:=0.
	for i in w.size(): result+=x[i]*w[i]
	return result

func stay(_group:int,x:PackedFloat32Array) -> bool:
	return score("order",x)>=0.

func post(_group:int,x:PackedFloat32Array) -> float:
	return score("post",x)

func entry(x:PackedFloat32Array) -> float:
	return clampf(score("entry",x),-2.,2.)
