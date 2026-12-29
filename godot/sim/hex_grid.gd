extends RefCounted

# Pointy-top odd rows. The two interleaved lattices match the HTML map.
const R := 9.5
const DX := 1.7320508075688772 * R
const DY := 1.5 * R
const PERIOD := Vector2(DX,2*DY)
var width: int
var rows: int

func _init(extent: int):
	width = ceili(extent / DX) + 1
	rows = ceili(extent / DY) + 1

static func at(p: Vector2) -> Vector2i:
	var a := (p / PERIOD + Vector2.ONE*.5).floor()
	var b := (p / PERIOD).floor() + Vector2.ONE*.5
	if p.distance_squared_to(a * PERIOD) <= p.distance_squared_to(b * PERIOD):
		return Vector2i(int(a.x),int(a.y)*2)
	return Vector2i(floori(b.x),int(b.y*2))

static func center(x: int,y: int) -> Vector2:
	return Vector2((x+.5*(y&1))*DX,y*DY)

func cell(p: Vector2) -> int:
	var c := at(p)
	return clampi(c.x,0,width-1)+width*clampi(c.y,0,rows-1)

func point(idx: int) -> Vector2:
	return center(idx%width,idx/width)

func adjacent(idx: int) -> PackedInt32Array:
	var x := idx%width
	var y := idx/width
	var links := PackedInt32Array()
	for row in range(maxi(0,y-1),mini(rows,y+2)):
		var start := x-1 if y==row else x-1+(y&1)
		var end := x+1 if y==row else start+1
		for col in range(maxi(0,start),mini(width,end+1)):
			var n := row*width+col
			if n!=idx: links.append(n)
	return links
