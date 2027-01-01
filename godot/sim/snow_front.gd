extends RefCounted
## A local travel-time field. Every pixel is the least cost of reaching
## that ground cell, not a radial texture or a new damage roll per tick.
const SIDE:=41
const HALF:=20
const SCALE:=192.
const Ranges=preload("res://sim/support_ranges.gd")
const LIMIT:=Ranges.LIMIT
const START:=Ranges.SNOW
const NEIGHBORS:=[Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP,
	Vector2i(1,1),Vector2i(-1,1),Vector2i(-1,-1),Vector2i(1,-1)]

static func reach(t:float,start:=START,limit:=LIMIT) -> float:
	return lerpf(start,limit,smoothstep(0.,.78,t))

static func flood(map,origin:Vector2,wind:Vector2,limit:=LIMIT) -> PackedByteArray:
	# Compute once on arrival, using the actual ground after any prior craters.
	var stride:=limit/HALF
	var size:=SIDE*SIDE
	var effort:=PackedFloat32Array()
	var altitude:=PackedFloat32Array()
	var distance:=PackedFloat32Array()
	var queued:=PackedByteArray()
	var result:=PackedByteArray()
	effort.resize(size)
	altitude.resize(size)
	distance.resize(size)
	distance.fill(1e6)
	queued.resize(size)
	result.resize(size)
	result.fill(255)
	var drift:=wind.limit_length(12.)/12.
	var delay:=PackedFloat32Array()
	var run:=PackedFloat32Array()
	for step:Vector2i in NEIGHBORS:
		var heading:=Vector2(step)
		run.append(Ranges.Pace.metres(stride)*heading.length())
		delay.append(heading.length()*(.94-.24*heading.normalized().dot(drift)))
	for j in size:
		var relative:=Vector2(j%SIDE-HALF,j/SIDE-HALF)
		var p:=origin+relative*stride
		if p.x<0 or p.y<0 or p.x>=map.extent or p.y>=map.extent: continue
		var cell:int=map.index(p)
		altitude[j]=map.altitude(p)
		var tile:int=map.tiles[cell]
		# Slower through dense blocks and canopies. Roads, rivers and low
		# ground carry the front around obstacles, including diagonal streets.
		effort[j]=1.+(.25 if tile==2 else .43)*map.cover_at(cell) if tile in [2,3] else (.82 if tile in [1,5,6] else 1.)
	var source:=HALF*SIDE+HALF
	var pending:=PackedInt32Array([source])
	var cursor:=0
	distance[source]=0.
	while cursor<pending.size():
		var j:=pending[cursor]
		cursor+=1
		queued[j]=0
		var x:=j%SIDE
		var y:=j/SIDE
		for k in 8:
			var delta:Vector2i=NEIGHBORS[k]
			var nx:=x+delta.x
			var ny:=y+delta.y
			if nx<0 or ny<0 or nx>=SIDE or ny>=SIDE: continue
			var n:=ny*SIDE+nx
			if effort[n]==0.: continue
			var slope:=clampf((altitude[n]-altitude[j])/run[k],-.17,.85)
			var next:=distance[j]+delay[k]*(effort[n]+slope)
			if next>=distance[n]-.0001 or next>HALF*1.33: continue
			distance[n]=next
			if queued[n]==0:
				pending.append(n)
				queued[n]=1
	for j in size:
		var cost:=maxf(Vector2(j%SIDE-HALF,j/SIDE-HALF).length(),distance[j])
		result[j]=clampi(roundi(cost*SCALE/HALF),0,255)
	return result

# GPU samples the same four texels, with their centres mapped to integer nodes.
static func path(flow:PackedByteArray,offset:Vector2,limit:=LIMIT) -> float:
	if offset.length_squared()>=limit*limit: return INF
	if flow.is_empty(): return offset.length()
	var uv:=offset/(limit/HALF)+Vector2.ONE*HALF
	var x:=clampi(floori(uv.x),0,SIDE-2)
	var y:=clampi(floori(uv.y),0,SIDE-2)
	var j:=y*SIDE+x
	var upper:=lerpf(flow[j],flow[j+1],uv.x-x)
	var lower:=lerpf(flow[j+SIDE],flow[j+SIDE+1],uv.x-x)
	return lerpf(upper,lower,uv.y-y)*(limit/SCALE)
