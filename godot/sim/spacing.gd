extends RefCounted
# Resolve friendly overlap as a nudge, never as a blocked navigation cell.
const Squad=preload("res://sim/squad.gd")
const OFFSETS:=[-513,-512,-511,-1,0,1,511,512,513]
const PITCH := 16.0
var buckets := {}
var active:Array[int]=[]
const Structures=preload("res://sim/structures.gd")
const Hex=preload("res://sim/hex_grid.gd")
const Compute=preload("res://sim/compute.gd")
var native:=Compute.enabled
var parallel:=Compute.parallel
var sides:=[[],[]]
var positions:=PackedVector2Array()
var starts:=PackedVector2Array()
var stops:=PackedVector2Array()
var flags:=PackedByteArray()

# Flags and the five-vector result row are shared with native/spacing.c.
enum { ACTIVE=1, MOVING=2, FOOT=4, AIR=8, RED=16, SWIM=32, WIDE=64, AT_END=128 }
func _packed(units:Array,map) -> bool:
	var n:=units.size()
	positions.resize(n)
	starts.resize(n)
	stops.resize(n)
	flags.resize(n)
	for i in n:
		var u:Squad=units[i]
		if u.garrison>=0 or u.embarked() or u.riding_car() or u.house_goal>=0 or u.boarding:
			flags[i]=0
			continue
		var f:=ACTIVE
		positions[i]=u.pos
		if u.moving: f|=MOVING
		if u.aerial: f|=AIR
		if u.team==1: f|=RED
		if u.role==0: f|=WIDE
		if u.people.foot:
			if u.clearance!=Structures.FOOT: return false
			f|=FOOT
			starts[i]=u.prev
			if u.swim: f|=SWIM
			if u.moving and not u.aerial and u.leg>=u.goals.size() and not u.goals.is_empty():
				f|=AT_END
				stops[i]=u.goals[-1]
		flags[i]=f
	var h:Hex=map.hex
	var s:Structures=map.structures
	var cfg:=PackedFloat64Array([map.extent,PITCH,Hex.PERIOD.x,Hex.PERIOD.y,h.width,h.rows,Structures.FOOT])
	var out:PackedVector2Array=ClassDB.class_call_static(&"SmogKernel",&"friendly_spacing",positions,starts,stops,flags,cfg,
		map.width,map.pitch,map.has_relief,map.tiles,map.steep,s.stride,Structures.BIN,s.rows,s.bounds_data,s.standing)
	# Exact coincidences use Godot's rotated direction. Only publish once
	# the kernel has resolved the whole phase, otherwise replay in script.
	if out.size()!=n*5: return false
	for i in n:
		var u:Squad=units[i]
		var j:=i*5
		if (flags[i]&FOOT)==0:
			u.steering_force=out[j]
			continue
		u.pos=out[j]
		u.steering_force=Vector2.ZERO
		u.people.nearby.clear()
		for k in range(j+1,j+5):
			if out[k].x<0.: break
			u.people.nearby.append(out[k])
	return true

func apply(units: Array, map):
	for key in active:
		buckets[key].clear()
	active.clear()
	if native and units.size()>=48 and map.native and map.extent<510.*PITCH and not map.structures.rows.is_empty():
		if _packed(units,map): return
	var split:bool=parallel and units.size()>=240 and map.extent<510.*PITCH
	sides[0].clear()
	sides[1].clear()
	for u:Squad in units:
		u.steering_force=Vector2.ZERO
		if u.garrison>=0 or u.embarked() or u.riding_car() or u.house_goal>=0 or u.boarding: continue
		if u.people.foot: u.people.nearby.clear()
		var key: int = floori(u.pos.x/PITCH)+floori(u.pos.y/PITCH)*512+u.team*524288
		if not buckets.has(key):
			buckets[key]=[]
		var bucket: Array = buckets[key]
		if bucket.is_empty():
			active.append(key)
			if split: sides[u.team].append(key)
		bucket.append(u)
	# Neighbours can only be friendly. Preserve bucket order within a
	# team because later soldiers see earlier adjustments to positions.
	if split and sides[0].size()>=24 and sides[1].size()>=24:
		var task:=WorkerThreadPool.add_task(_separate.bind(sides[0],map),true,"Friendly spacing")
		_separate(sides[1],map)
		WorkerThreadPool.wait_for_task_completion(task)
	else: _separate(active,map)

func _separate(keys:Array,map):
	for key:int in keys:
		var bucket: Array = buckets[key]
		for u:Squad in bucket:
			if not u.moving and not u.people.foot: continue
			var force := Vector2.ZERO
			for offset:int in OFFSETS:
				var list = buckets.get(key+offset)
				if list==null: continue
				for v:Squad in list:
					if u==v or u.aerial!=v.aerial: continue
					var d: Vector2 = u.pos-v.pos
					var separation := 15.0 if u.role==0 or v.role==0 else 13.0
					var length := d.length_squared()
					# A personal-space hint only, with no shared orders or contacts.
					if u.people.foot and v.people.foot and length<400. and u.people.nearby.size()<4:
						u.people.nearby.append(v.pos)
					if not u.moving or length >= separation*separation: continue
					if length < .001:
						force+=Vector2.RIGHT.rotated((u.id+v.id)*2.4)*(1 if u.id<v.id else -1)
					else:
						force+=d.normalized()*(separation-sqrt(length))*.22
			if force.length_squared()<.0001: continue
			if not u.people.foot:
				u.steering_force=force.limit_length(1.)
				continue
			# An oncoming column must be able to pass on a narrow bridge.
			var travel:=u.pos-u.prev
			if force.dot(travel)<0. and travel.length_squared()>.00001:
				force-=force.project(travel)*.75
			# A fixed push can cancel an entire slow stride close to a vehicle
			# or a corner. Reserve forward progress even on rough ground.
			var stride:=travel.length()
			var delta:=(travel+force.limit_length(minf(.72,stride*.32))).limit_length(stride)
			var next: Vector2 = (u.prev+delta).clampf(1,map.extent-1)
			if not u.aerial and u.leg>=u.goals.size() and not u.goals.is_empty() and map.hex.cell(next)!=map.hex.cell(u.goals[-1]): continue
			if map.passable(u.pos,next,u.swim,u.clearance) and map.passable(u.prev,next,u.swim,u.clearance):
				u.pos=next
