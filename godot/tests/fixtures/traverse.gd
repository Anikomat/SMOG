extends RefCounted

# The two groups start on reciprocal bearings at the edge of a field. A
# single bend is the only order; both crews find and engage the other side
# using normal observation, vehicle steering and fire control.
const CENTER:=Vector2(860.,986.)
const ZOOM:=14.

static func deploy(b,side:int,id:int,site:Vector2,heading:float):
	var g=b.groups[side]
	g.size=1
	g.columns=1
	g.replenish=false
	g.roster.append(id)
	var u=b.spawn(g,id,site)
	g.center=u.pos
	u.face=heading
	u.heading=heading
	u.turn_from=heading
	u.turn_before=heading
	u.gun_yaw=heading
	u.gun_from=heading
	u.gun_before=heading

static func setup(b):
	b.pilot=[false,false]
	b.groups[0].label="机动组"
	b.groups[1].label="警戒组"
	deploy(b,0,2,CENTER+Vector2(-6,17),-PI*.25)
	deploy(b,1,10,CENTER+Vector2(-23,-6),PI*.75)
	b.issue(b.groups[0],b.COLUMN,PackedVector2Array([CENTER+Vector2(15,-4),CENTER+Vector2(-7,-26)]))
