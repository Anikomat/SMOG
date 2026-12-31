extends RefCounted
# Native pixels. Share one boundary between input, 2D, 3D and reconstruction.
const Ranges=preload("res://sim/support_ranges.gd")
const FLAG_MIN:=19
const FLAG_MAX:=22
const WINDOW:=Vector2(1440,900)
const BAR:=140
const FIELD:=Vector2(WINDOW.x-BAR,WINDOW.y)
# Usable camera area between the top strip and the order panel.
const VIEW:=Rect2(0,42,FIELD.x,706)
const MID:=int(FIELD.x*.5)
const PAD:=5
const X:=int(FIELD.x)+PAD
const WIDTH:=BAR-2*PAD
const TAB_WIDTH:=WIDTH/4
const TILE:=(WIDTH-2)/2
const ROW:=52
const HEAD:=261
const TOP:=HEAD+32
const ROWS:=10
const TRACK:=WIDTH-10
const RADAR:=Rect2(X,7,WIDTH,WIDTH)
const BALANCE:=Rect2(X,145,WIDTH,24)
const MARKET:=Rect2(X,TOP,WIDTH,ROW*ROWS)
const RATE:=Rect2(X,187,WIDTH,16)
const OPENING:=Rect2(X,217,WIDTH,17)

# Keep the bottom tip 11 px above the objective. The same silhouettes
# drive the targeting cursor, so even the corners of a home flag work.
static func flag_radius(ranges:Dictionary) -> int:
	var t:=clampf(inverse_lerp(Ranges.POINT,Ranges.LARGE_POINT,ranges.point),0.,1.)
	return roundi(lerpf(FLAG_MIN,FLAG_MAX,t))

static func flag_center(at:Vector2,radius:int) -> Vector2:
	return (at-Vector2(0,radius+11)).round()

static func flag_base(p:Vector2,radius:int) -> Rect2:
	var half:=Vector2(radius-4,radius-1)
	return Rect2(p-half,half*2.)

static func on_flag(cursor:Vector2,at:Vector2,radius:int,mask:int) -> bool:
	var p:=flag_center(at,radius)
	if mask!=3: return flag_base(p,radius).has_point(cursor)
	var d:Vector2=(cursor.round()-p).abs()
	return d.x+d.y<=radius

static func round_clock(frame:Dictionary) -> String:
	if frame.deathmatch: return "歼灭战    无时限"
	if not frame.time_limit: return "时长    不限"
	var delta:int=frame.time_limit-frame.tick
	if delta<=0 and (frame.winner<0 or delta<0):
		var over:int=-delta/5
		return "加时    %02d:%02d"%[over/60,over%60]
	var left:=ceili(delta/5.)
	return "剩余    %02d:%02d"%[left/60,left%60]

static func tile(i:int) -> Rect2:
	return Rect2(X+(TILE+2)*(i%2),TOP+ROW*(i/2),TILE,ROW-2)

static func fraction(rect:Rect2,at:Vector2) -> float:
	return clampf((at.x-rect.position.x-5.)/(rect.size.x-10.),0.,1.)
