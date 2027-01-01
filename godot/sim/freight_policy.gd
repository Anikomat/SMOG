extends RefCounted
# Residual route value, used only with current sightings. The rule score
# always remains active, including on old saves or invalid checkpoints.
const FILE:="res://assets/freight.json"
const INPUT:=12
const HIDDEN:=12
var w:=PackedFloat32Array()
var bias:=PackedFloat32Array()
var out:=PackedFloat32Array()
var blend:=0.
var calls:=0
var wide:=false
var tracked

func load_config(cfg) -> bool:
	if not cfg is Dictionary or cfg.get("schema")!="freight1": return false
	for key in ["w","bias","out"]:
		var a=cfg.get(key)
		if not a is Array or a.size()!=(INPUT*HIDDEN if key=="w" else HIDDEN): return false
		for v in a:
			if not (v is float or v is int) or not is_finite(v) or absf(v)>100.: return false
	var weight=cfg.get("blend")
	if not (weight is float or weight is int) or not is_finite(weight) or weight<0. or weight>5.: return false
	var fallback
	if cfg.has("tracked"):
		# A single optional, complete checkpoint for tracked carriers.
		# Nested selectors would be ambiguous and are not supported.
		if not cfg.tracked is Dictionary or cfg.tracked.has("tracked"): return false
		fallback=get_script().new()
		if not fallback.load_config(cfg.tracked): return false
	tracked=fallback
	w=PackedFloat32Array(cfg.w)
	bias=PackedFloat32Array(cfg.bias)
	out=PackedFloat32Array(cfg.out)
	blend=weight
	return true

func value(x:PackedFloat32Array) -> float:
	calls+=1
	if tracked and x[9]>.5: return tracked.value(x)
	var y:=0.
	for j in HIDDEN:
		var h:=bias[j]
		for i in INPUT: h+=x[i]*w[j*INPUT+i]
		y+=tanh(h)*out[j]
	return blend*clampf(y,-2.,2.)
