extends RefCounted
# One reproducible encounter on the ordinary plain. Only deployment and
# the initial orders are authored. All paths, contacts and shots are live.
const Era=preload("res://sim/eras.gd")
const CENTER:=Vector2(684.,610.)
const POINT:=Vector2(754.,607.)
const START:=31

static func place(b,g,rows:Array):
	g.replenish=false
	g.size=rows.size()
	for row in rows:
		var slot:=Era.sku(row[0],row[1])
		g.roster.append(slot)
		b.spawn(g,slot,Vector2(row[2],row[3]))

static func setup(b,warmup:=START):
	b.pilot=[false,false]
	b.points[2]=POINT
	b.owner[2]=1
	var a=b.groups[0]
	a.label="村西先遣群"
	place(b,a,[[3,1,573,535],[0,1,584,550],[6,1,592,572],[0,1,609,594],[1,1,541,609],
		[0,1,589,625],[0,1,601,643],[7,1,574,660],[2,1,531,676],[5,1,494,680]])
	b.issue(a,b.ADVANCE,PackedVector2Array([Vector2(769,516),Vector2(734,711)]))
	var d=b.groups[1]
	d.label="村口守备群"
	place(b,d,[[0,1,748,551],[0,1,721,573],[6,1,726,605],[0,1,731,630],[7,1,762,647],[0,1,764,679]])
	var support=b.create(1,"东侧机动群",1)
	place(b,support,[[0,1,792,575],[8,1,857,610],[0,1,801,659]])
	b.issue(support,b.ADVANCE,PackedVector2Array([Vector2(696,545),Vector2(694,680)]))
	for i in warmup: b.step()
