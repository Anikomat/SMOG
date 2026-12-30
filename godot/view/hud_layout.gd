extends RefCounted
# Native pixels. Share one boundary between input, 2D, 3D and reconstruction.
const WINDOW:=Vector2(1440,900)
const BAR:=140
const FIELD:=Vector2(WINDOW.x-BAR,WINDOW.y)
const MID:=int(FIELD.x*.5)
const PAD:=5
const X:=int(FIELD.x)+PAD
const WIDTH:=BAR-2*PAD
const TAB_WIDTH:=WIDTH/5
const TILE:=(WIDTH-2)/2
const ROW:=69
const HEAD:=237
const TOP:=HEAD+30
const TRACK:=WIDTH-10
const RADAR:=Rect2(X,7,WIDTH,WIDTH)
const BALANCE:=Rect2(X,145,WIDTH,24)
const MARKET:=Rect2(X,TOP,WIDTH,ROW*8)
const RATE:=Rect2(X,187,WIDTH,16)
const OPENING:=Rect2(X,217,WIDTH,17)

static func tile(i:int) -> Rect2:
	return Rect2(X+(TILE+2)*(i%2),TOP+ROW*(i/2),TILE,ROW-1)

static func fraction(rect:Rect2,at:Vector2) -> float:
	return clampf((at.x-rect.position.x-5.)/(rect.size.x-10.),0.,1.)
