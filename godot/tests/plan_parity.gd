extends SceneTree
# Compare both masks, including alternatives discarded before network scoring.
const Profile=preload("res://tests/sim_profile.gd")
const Battle=Profile.Battle
const Maps=Profile.Maps
const Approach=preload("res://sim/approach.gd")
const Compute=preload("res://sim/compute.gd")
var random:=RandomNumberGenerator.new()
var errors:=0

func reference(m:Battle.Terrain,u:Battle.Squad,end:Vector2,points:Array,intel:Array,focus:Vector2) -> int:
	var mask:=0
	for i in points.size():
		var p:Vector2=points[i]
		if not intel.is_empty() and mask and p.distance_squared_to(points[0])<5.: continue
		if p.x<1. or p.y<1. or p.x>m.extent-1 or p.y>m.extent-1: continue
		if not m.traversable(u.pos,p) or not m.traversable(p,end): continue
		mask|=1<<i
		if intel.is_empty() and focus.is_finite() and m.clear(p,focus,true): mask|=256<<i
	if intel.is_empty() or not (mask&1) or mask==1: return mask
	mask|=256
	var base:=Approach.exposure(m,u,points[0],intel)
	for i in range(1,points.size()):
		if not (mask&(1<<i)): continue
		var risk:=Approach.exposure(m,u,points[i],intel)
		if risk[0]>base[0]+.05 or risk[1]>base[1]+.05: continue
		if risk[0]>=base[0] and risk[1]>=base[1] and risk[2]<=base[2]: continue
		mask|=256<<i
	return mask

func exercise(key:String,n:int):
	var b:=Battle.new(870912,Maps.load_map(Maps.folder(key),true,false))
	var m:=b.map
	var units:=[b.spawn(b.groups[0],0,Vector2.ONE),b.spawn(b.groups[0],2,Vector2.ONE)]
	var timing:=[0,0]
	var bends:=0
	for i in n:
		var u:Battle.Squad=units[i%2]
		u.pos=Vector2(random.randf(),random.randf())*m.extent
		if i%7==0: u.pos=u.pos.snapped(Vector2.ONE*m.pitch)
		var direction:=Vector2.from_angle(random.randf_range(-PI,PI))
		var end:=(u.pos+direction*random.randf_range(30.,180.)).clampf(1.,m.extent-1.)
		var base:=u.pos+direction*random.randf_range(18.,36.)
		var offset:=direction.orthogonal()*random.randf_range(4.,19.)
		var points:=[base,base+offset,base-offset,base+offset*(.1 if i%3 else .5)]
		var target:=u.pos+Vector2.from_angle(random.randf_range(-PI,PI))*random.randf_range(10.,210.)
		var intel:=[]
		var focus:=Vector2.INF
		match i%4:
			0,1:
				# Place the contact at a range boundary of a real sample.
				var d:=u.pos.lerp(base,(i/4%4+1)*.25).distance_to(target)
				intel.append([target,d,Vector2(0.,d)])
				if i%4: intel.append([target+offset,126.,Vector2(25.,151.)])
			2,3:
				points.append(base-offset*.5)
				if i%4==2: focus=target
		var start:=Time.get_ticks_usec()
		var expected:=reference(m,u,end,points,intel,focus)
		var middle:=Time.get_ticks_usec()
		var actual:int
		if intel.is_empty():
			var contact:=PackedFloat64Array([focus.x,focus.y]) if focus.is_finite() else PackedFloat64Array()
			actual=Approach.route_mask(m,u,end,PackedVector2Array(points),contact)
		else:
			actual=Approach.exposure_mask(m,u,end,points,intel)
			if actual&0xfe00: bends+=1
		timing[0]+=middle-start
		timing[1]+=Time.get_ticks_usec()-middle
		if actual!=expected:
			errors+=1
			if errors<=8: printerr("FAIL ",key," case ",i," expected ",expected," actual ",actual)
	if not bends:
		errors+=1
		printerr("No eligible bends on ",key)
	print("PLAN ",key," masks ",n," with bends ",bends," script/native ms %.2f / %.2f"%[timing[0]*.001,timing[1]*.001])

func _init():
	if not Compute.enabled:
		printerr("Plan parity needs the current accelerator.")
		quit(1)
		return
	random.seed=904175
	for key in ["plains","freight","moscow"]: exercise(key,2000)
	print("PLAN PARITY failures ",errors)
	quit(int(errors>0))
