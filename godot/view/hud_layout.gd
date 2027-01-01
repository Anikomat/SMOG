extends RefCounted
# Native pixels. Share one boundary between input, 2D, 3D and reconstruction.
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

static func deck_tile(i:int) -> Rect2:
	var pitch:=int(MARKET.size.y)/12
	return Rect2(X+(TILE+2)*(i%2),TOP+pitch*(i/2),TILE,pitch-2)

static func fraction(rect:Rect2,at:Vector2) -> float:
	return clampf((at.x-rect.position.x-5.)/(rect.size.x-10.),0.,1.)
