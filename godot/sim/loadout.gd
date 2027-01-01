extends RefCounted
## Signed ground SKUs and fixed-wing card IDs share a saved slot, never a
## purchase command. Reserve a separate range as the land catalogue grows.
const Era=preload("res://sim/eras.gd")
const Air=preload("res://sim/air_catalog.gd")
const SIZE:=24
const JET:=1000
const EMPTY:=-1

static func valid(slots:Variant) -> bool:
	if not slots is Array or slots.size()!=SIZE: return false
	for sku in slots:
		if not sku is int: return false
		if sku>=JET:
			if sku>=JET+Air.CARD_COUNT:return false
		elif sku<EMPTY or sku>=Era.TOTAL:return false
	return true

static func aircraft(kind:int,era:int,nato:=false) -> int:
	return JET+Air.card(kind,era,nato)

static func model(units:Array,sku:int) -> Dictionary:
	if sku<JET:return units[sku]
	var id:=sku-JET
	var kind:=Air.card_kind(id)
	var m:=Air.jet(kind,Air.card_era(id),id>=Air.SIDE_CARDS)
	m.id=Era.COUNT+kind
	m.sku=sku
	return m

static func permits(slots:Array,ids:Array) -> bool:
	if slots.is_empty():return true
	for id in ids:
		if id<0 or id>=Era.TOTAL or not slots.has(int(id)):return false
	return true

# Presets are role requests. Prefer the original type, then an equivalent
# in the same class. Resolve ties in slot order, without changing the deck.
static func fit(units:Array,slots:Array,ids:Array,budget:=-1) -> Array:
	if slots.is_empty():return ids
	var result:=[]
	for id in ids:
		var best:=-1
		var score:=-1
		for sku in slots:
			if sku<0 or sku>=JET:continue
			var m:Dictionary=units[sku]
			if budget>=0 and m.price>budget:continue
			var target:Dictionary=units[id]
			var same_class:bool=m.k==target.k and (m.id in Air.GROUND)==(target.id in Air.GROUND)
			var rank:=3 if id==sku else (2 if m.id==target.id else (1 if same_class else 0))
			if rank>score:
				score=rank
				best=sku
		if best<0 or (score==0 and budget<0):
			if budget<0:return []
			break
		result.append(best)
		if budget>=0:budget-=int(units[best].price)
	return result
