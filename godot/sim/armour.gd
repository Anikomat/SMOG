extends RefCounted
# A rating-to-rating comparison after a hit. No extra random roll, and no
# consumption while the target selector is only evaluating a candidate.
enum { FRONT,SIDE,REAR,TOP }
const EROSION:=[.34,.255,.195]
const FACES:=["正面","侧面","后部","顶部"]

# Only for a committed hit. Return the multiplier, face, penetrating power,
# plate, panel usage and pre-roll damage including terrain cover.
static func impact(map,v,w:Dictionary,origin:Vector2,scale:float) -> PackedFloat64Array:
	var reactive:=0.
	if w.chemical and v.panels>0:
		reactive=(11. if v.model.era==1 else 20.)*(.17 if w.tandem else 1.)
	var erosion:float=0. if w.chemical or w.kind=="shell" else EROSION[w.era]
	var floor_hit:=0. if w.kind in ["rifle","mg","hmg","auto"] else .035
	var result:PackedFloat64Array=ClassDB.class_call_static(&"SmogKernel",&"plate_impact",
		origin,v.pos,Vector2.from_angle(v.heading),v.model.armour,bool(w.indirect),float(w.pen),
		float(w.get("range",1.)),erosion,reactive,floor_hit,scale,float(w.damage),float(w.vs[v.model.protection]),
		v.altitude,map.width,map.tiles,map.shelter,map.pitch)
	if result[1]>=0.:
		v.last_face=int(result[1])
		v.last_pen=result[2]
		v.last_plate=result[3]
		v.panels-=int(result[4])
	return result

static func face(v,origin:Vector2,top:bool) -> int:
	if top: return TOP
	var direction:=Vector2.from_angle(v.heading)
	var x:=direction.dot(v.pos.direction_to(origin))
	if x>.68: return FRONT
	return REAR if x<-.72 else SIDE

static func penetration(w:Dictionary,d:float) -> float:
	if w.chemical: return w.pen
	var erosion:float=EROSION[w.era]
	if w.kind=="shell": return w.pen
	return w.pen*(1.-erosion*clampf(d/maxf(1.,w.range),0.,1.))

static func factor(v,w:Dictionary,origin:Vector2,d:float,commit:=false,top:=false) -> float:
	if v.model.k==0 or not w.has("pen"): return 1.
	var sector:=face(v,origin,top or w.indirect)
	var plate:float=v.model.armour[sector]
	if plate<.01: return 1.
	var pen:=penetration(w,d)
	var reactive:bool=sector in [FRONT,SIDE] and w.chemical and v.panels>0
	if reactive: plate+= (11. if v.model.era==1 else 20.)*(.17 if w.tandem else 1.)
	var ratio:=pen/plate
	if commit:
		if reactive: v.panels-=1
		v.last_face=sector
		v.last_pen=pen
		v.last_plate=plate
	if sector==TOP: return clampf(.48+.67*ratio,.38,1.19)
	# Existing weapon vs target coefficients still handle spall and soft
	# targets. The facing calculation controls how much reaches the hull.
	if ratio<=.45: return .0 if w.kind in ["rifle","mg","hmg","auto"] else .035
	if ratio<.72: return lerpf(.035,.23,(ratio-.45)/.27)
	if ratio<.90: return lerpf(.23,.93,(ratio-.72)/.18)
	if ratio<1.: return lerpf(.93,1.,(ratio-.90)*10.)
	return minf(1.28,1.+(ratio-1.)*.21)
