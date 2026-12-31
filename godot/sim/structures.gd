extends RefCounted

# Exact, destructible footprints within the much coarser movement hexes.
# The catalog owns the object IDs. No reference back to the map or renderer.
const BIN:=22.
const FOOT:=.26
const HULL:=1.05
const CLEARANCE:=1.6
const NONE:=Vector2(1.,-1.)
var bins:={}
# Nominal lot before rotation, centred at its world position. Only
# non-axial lots need a local frame. Every ray keeps its own world t.
var boxes:={}
var axes:={}
const RECORD:=7
var tops:={}
var closed:={}
var stride:=0
var occupied:=PackedInt32Array()
var revision:=0
const Compute=preload("res://sim/compute.gd")
var native:=Compute.enabled
var rows:=PackedInt32Array()
var bounds_data:=PackedFloat64Array()
var standing:=PackedByteArray()

func setup(map,props):
	stride=ceili(map.extent/BIN)+1
	for id in props.pos.size():
		if props.kind[id]!=props.HOUSE and (props.kind[id]!=props.SERVICE or props.style[id]==5): continue
		var dimensions:Vector3=props.sizes[id]
		var size:=Vector2(dimensions.x,dimensions.y)
		var center:Vector2=props.pos[id]
		var bounds:=Rect2(center-size*.5,size)
		boxes[id]=bounds
		if props.yaw[id]: axes[id]=Vector2.from_angle(props.yaw[id])
		tops[id]=map.altitude(center)+maxf(2.6,dimensions.z*1.55)
		closed[id]=props.stage[id]<3
		var reach:=envelope(id,CLEARANCE)
		var p:=Vector2i((reach.position/BIN).floor()).maxi(0)
		var q:=Vector2i((reach.end/BIN).floor()).mini(stride-1)
		for y in range(p.y,q.y+1):
			for x in range(p.x,q.x+1):
				var key:=y*stride+x
				if not bins.has(key): bins[key]=[]
				bins[key].append(id)
	# Conservative prefix of all authored footprints including the clearance
	# margin. Rubble can only remove a blocker. Repair needs no table rebuild.
	if bins.is_empty(): return
	var width:=stride+1
	occupied.resize(width*width)
	for y in stride:
		var n:=0
		for x in stride:
			if bins.has(y*stride+x): n+=1
			occupied[(y+1)*width+x+1]=n+occupied[y*width+x+1]

	if native:
		var cells:=[]
		cells.resize(stride*stride)
		for i in cells.size(): cells[i]=bins.get(i,[])
		rows=Compute.rows(cells)
		standing.resize(props.pos.size())
		bounds_data.resize(RECORD*standing.size())
		for id:int in boxes:
			var r:Rect2=boxes[id]
			bounds_data[id*RECORD]=r.position.x
			bounds_data[id*RECORD+1]=r.position.y
			bounds_data[id*RECORD+2]=r.size.x
			bounds_data[id*RECORD+3]=r.size.y
			bounds_data[id*RECORD+4]=tops[id]
			var axis:Vector2=axes.get(id,Vector2.RIGHT)
			bounds_data[id*RECORD+5]=axis.x
			bounds_data[id*RECORD+6]=axis.y
			standing[id]=int(closed[id])

func copy_layout(other):
	# Footprints never move. The render thread gets independent, observed
	# damage flags and can safely lag the simulation after losing vision.
	stride=other.stride
	bins=other.bins
	boxes=other.boxes
	axes=other.axes
	tops=other.tops
	occupied=other.occupied
	rows=other.rows
	bounds_data=other.bounds_data
	standing.resize(other.standing.size())
	standing.fill(1)
	for id in boxes: closed[id]=true

func envelope(id:int,pad:=0.) -> Rect2:
	var box:Rect2=boxes[id]
	if not axes.has(id): return box.grow(pad)
	var axis:Vector2=axes[id].abs()
	var size:=box.size+Vector2.ONE*(2.*pad)
	var extent:=Vector2(axis.dot(size),axis.dot(Vector2(size.y,size.x)))
	return Rect2(box.get_center()-.5*extent,extent)

func local_point(id:int,p:Vector2) -> Vector2:
	if not axes.has(id): return p
	var origin:Vector2=boxes[id].get_center()
	var axis:Vector2=axes[id]
	return origin+Vector2(axis.dot(p-origin),axis.cross(p-origin))

func world_point(id:int,p:Vector2) -> Vector2:
	if not axes.has(id): return p
	var origin:Vector2=boxes[id].get_center()
	var axis:Vector2=axes[id]
	var q:=p-origin
	return origin+axis*q.x+Vector2(-axis.y,axis.x)*q.y

func contains(id:int,p:Vector2) -> bool:
	return boxes[id].has_point(local_point(id,p))

func crossing(id:int,a:Vector2,d:Vector2,pad:float) -> Vector2:
	var r:Rect2=boxes[id]
	if not axes.has(id): return interval(a,d,r.grow(pad))
	var axis:Vector2=axes[id]
	return interval(local_point(id,a),Vector2(axis.dot(d),axis.cross(d)),r.grow(pad))

func set_closed(id:int,value:bool):
	if closed.has(id) and closed[id]!=value:
		closed[id]=value
		if not standing.is_empty(): standing[id]=int(value)
		revision+=1

func nearby(p:Vector2,radius:float) -> Array:
	var found:={}
	var a:=Vector2i(((p-Vector2.ONE*radius)/BIN).floor()).maxi(0)
	var b:=Vector2i(((p+Vector2.ONE*radius)/BIN).floor()).mini(stride-1)
	for y in range(a.y,b.y+1):
		for x in range(a.x,b.x+1):
			var list=bins.get(x+y*stride)
			if list==null: continue
			for id:int in list:
				if closed[id]: found[id]=true
	return found.keys()

# The interval where the horizontal segment is inside a footprint.
static func interval(a:Vector2,d:Vector2,rect:Rect2) -> Vector2:
	var low:=0.
	var high:=1.
	if absf(d.x)<.00001:
		if a.x<rect.position.x or a.x>rect.end.x: return Vector2(2.,-1.)
	else:
		var x:=(rect.position.x-a.x)/d.x
		var x1:=(rect.end.x-a.x)/d.x
		low=maxf(low,minf(x,x1))
		high=minf(high,maxf(x,x1))
		if low>high: return Vector2(2.,-1.)
	if absf(d.y)<.00001:
		if a.y<rect.position.y or a.y>rect.end.y: return Vector2(2.,-1.)
	else:
		var y:=(rect.position.y-a.y)/d.y
		var y1:=(rect.end.y-a.y)/d.y
		low=maxf(low,minf(y,y1))
		high=minf(high,maxf(y,y1))
	return Vector2(low,high)

# First impact and prop ID. Only a garrison's own firing/target windows
# are exempt. Downward paths can also intersect a roof between both walls.
func first(a:Vector2,b:Vector2,pad:=0.,za:=-INF,zb:=-INF,origin:=-1,target:=-1,arc:=0.) -> Vector2:
	if bins.is_empty(): return NONE
	var c:=Vector2i((a/BIN).floor()).clampi(0,stride-1)
	var end:=Vector2i((b/BIN).floor()).clampi(0,stride-1)
	if c==end:
		if not bins.has(c.x+c.y*stride): return NONE
	else:
		var x0:=mini(c.x,end.x)
		var x1:=maxi(c.x,end.x)+1
		var y0:=mini(c.y,end.y)*(stride+1)
		var y1:=(maxi(c.y,end.y)+1)*(stride+1)
		if occupied[y1+x1]-occupied[y1+x0]==occupied[y0+x1]-occupied[y0+x0]: return NONE
	if native and not rows.is_empty():
		return ClassDB.class_call_static(&"SmogKernel",&"oriented_hit",a,b,pad,za,zb,origin,target,arc,stride,BIN,rows,bounds_data,standing)
	var d:=b-a
	var step:=Vector2i(d.sign())
	var sx:=BIN/absf(d.x) if d.x else INF
	var sy:=BIN/absf(d.y) if d.y else INF
	var tx:=((c.x+int(d.x>0))*BIN-a.x)/d.x if d.x else INF
	var ty:=((c.y+int(d.y>0))*BIN-a.y)/d.y if d.y else INF
	var best:=NONE
	while true:
		var list=bins.get(c.x+c.y*stride)
		if list!=null:
			for id:int in list:
				if id==origin or id==target or not closed[id]: continue
				var hit:=crossing(id,a,d,pad)
				if hit.x>hit.y or hit.x>best.x: continue
				if za!=-INF:
					var top:float=tops[id]
					if lerpf(za,zb,hit.x)+4.*arc*hit.x*(1.-hit.x)>top:
						# Height along a lobbed shot is concave. If both wall
						# crossings clear the roof, so does the entire span.
						if lerpf(za,zb,hit.y)+4.*arc*hit.y*(1.-hit.y)>top: continue
						if arc>0.:
							var rise:=zb-za+4.*arc
							hit.x=(rise+sqrt(maxf(0.,rise*rise+16.*arc*(za-top))))/(8.*arc)
						else: hit.x=(top-za)/(zb-za)
						if hit.x>=best.x: continue
				best=Vector2(hit.x,id)
		if c==end or (best.y>=0. and best.x<=minf(tx,ty)): break
		if c.y==end.y or (c.x!=end.x and tx<ty):
			c.x+=step.x
			tx+=sx
		else:
			c.y+=step.y
			ty+=sy
	return best

func outside(map,p:Vector2,swim:bool,pad:float) -> Vector2:
	var q:=p.clampf(1.,map.extent-1.)
	for attempt in 8:
		var hit:=first(q,q,pad)
		if hit.y<0. and (swim or map.tiles[map.index(q)]!=5): return q
		if hit.y<0.: break
		var id:=int(hit.y)
		var r:Rect2=boxes[id].grow(pad+.24)
		var local:=local_point(id,q)
		var nearest:=Vector2.INF
		for v:Vector2 in [Vector2(r.position.x,local.y),Vector2(r.end.x,local.y),Vector2(local.x,r.position.y),Vector2(local.x,r.end.y),r.position,r.end,Vector2(r.position.x,r.end.y),Vector2(r.end.x,r.position.y)]:
			v=world_point(id,v)
			if v!=v.clampf(1.,map.extent-1.) or (not swim and map.tiles[map.index(v)]==5): continue
			if v.distance_squared_to(p)>=nearest.distance_squared_to(p) or first(v,v,pad).y>=0: continue
			nearest=v
		if nearest.is_finite(): return nearest
		q=(q+Vector2.RIGHT.rotated(attempt*2.4)*3.).clampf(1.,map.extent-1.)
	# Overlapping footprints, water or a very large structure.
	for level in range(1,49):
		for j in 16:
			var v:Vector2=(p+Vector2.RIGHT.rotated(j*TAU/16.)*level*2.).clampf(1.,map.extent-1.)
			if (swim or map.tiles[map.index(v)]!=5) and first(v,v,pad).y<0.: return v
	return p

# A bounded local visibility graph connects the corners of the blocking
# footprints. The shared strategic hex route remains valid across demolitions.
func detour(map,a:Vector2,b:Vector2,swim:bool,pad:float) -> PackedVector2Array:
	var result:=PackedVector2Array()
	var from:=a
	for attempt in 24:
		var hit:=first(from,b,pad)
		if hit.y<0.:
			if not map.ground_segment(from,b,swim): return PackedVector2Array()
			result.append(b)
			return result
		var rect:Rect2=boxes[int(hit.y)]
		var center:=rect.get_center()
		var step:=next_exit(map,from,b,swim,pad,int(hit.y))
		var tail:=b if not step.is_finite() else step
		var nodes:=[from,tail]
		var graph:=AStar2D.new()
		var district:=nearby(center,maxf(18.,rect.size.length()+9.))
		# Add the first blocker first to keep routes deterministic even in towns.
		district.erase(int(hit.y))
		district.push_front(int(hit.y))
		for id:int in district:
			var r:Rect2=boxes[id].grow(pad+(.55 if pad<.5 else 1.45))
			if id!=int(hit.y) and r.get_center().distance_to(center)>maxf(18.,rect.size.length()+9.): continue
			for p:Vector2 in [r.position,r.end,Vector2(r.position.x,r.end.y),Vector2(r.end.x,r.position.y)]:
				p=world_point(id,p)
				if p!=p.clampf(1.,map.extent-1.) or (not swim and map.tiles[map.index(p)]==5): continue
				if first(p,p,pad).y<0.: nodes.append(p)
			if nodes.size()>=48: break
		for i in nodes.size():
			graph.add_point(i,nodes[i])
			for j in i:
				if i==1 or not map.passable(nodes[i],nodes[j],swim,pad): continue
				graph.connect_points(i,j)
			if i>=5 and (i-1)%4==0 and graph.get_id_path(0,1).size()>0: break
		var chain:=graph.get_point_path(0,1)
		if chain.size()<2: return PackedVector2Array()
		for i in range(1,chain.size()): result.append(chain[i])
		from=tail
		if from==b: return result
	return PackedVector2Array()

func next_exit(map,a:Vector2,b:Vector2,swim:bool,pad:float,id:int) -> Vector2:
	var t:=crossing(id,a,b-a,pad).y
	var p:=a.lerp(b,t)
	if p.distance_to(b)<9.: return b
	for j in 12:
		var v:=p.move_toward(b,6.+j*3.)
		if v==b or (first(v,v,pad).y<0. and map.ground_segment(v,v,swim)): return v
	return b
