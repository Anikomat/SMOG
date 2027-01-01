extends RefCounted
## Point-mass ragdoll, in metres. Y points up. The joints originate from
## the same model that supplies the live animated infantry. All integration
## is driven by the simulation clock, including pauses and double speed.
const JOINTS:=17
const PHASES:=preload("res://view/rhythm.gd").PHASES
const STEP:=1./60.
const MAX_STEPS:=144
const GRAVITY:=Vector3(0.,-9.81*STEP*STEP,0.)
const RADII:=[.171,.218,.158,.12,.12,.106,.106,.105,.105,.096,.096,.087,.087,.068,.068,.059,.043]
const WEIGHT:=[.125,.102,.42,.221,.221,.212,.212,.53,.53,.78,.78,.75,.75,1.,1.,.75,.87]
const LIMBS:=[[3,7,9],[4,8,10],[5,11,13],[6,12,14]]
# Stored in solver order. Diagonals keep the rib cage and pelvis rigid
# without welding the limbs to the ground when a shoulder lands.
const BONES:=[
	[0,1],[3,4],[5,6],[3,5],[4,6],[3,6],[4,5],[0,5],[0,6],[1,3],[1,4],
	[0,3],[0,4],[1,5],[1,6],[1,2],[3,7],[4,8],[7,9],[8,10],
	[5,11],[6,12],[11,13],[12,14],[15,16]
]
const LIMITS:=[
	[0,2,.63,.737],[5,2,.248,.423],[6,2,.248,.423],
	[3,9,.259,.873],[4,10,.259,.873],[5,13,.173,.639],[6,14,.173,.639],
	[7,8,.192,1.02],[9,10,.155,1.62],[0,11,.257,.848],[0,12,.257,.848],
	[1,11,.261,.576],[1,12,.261,.576],[1,13,.276,.898],[1,14,.276,.898],
	[0,13,.253,1.151],[0,14,.253,1.151],[2,13,.197,1.061],[2,14,.197,1.061]
]
static var library:=PackedVector3Array()
static var resting:=PackedVector3Array()
const SRC:="res://assets/relief/geometry.rigs.bin"
const BAKED:="res://assets/relief/geometry.rest.bin"
var points:=PackedVector3Array()
var previous:=PackedVector3Array()
var sample_from:=PackedVector3Array()
var lengths:=PackedFloat32Array()
var walls:Array[Rect2]=[]
var wall_angles:=PackedFloat32Array()
var up:=Vector3.UP
var step:=0
var quiet:=0
var sleeping:=false
var facing:=Vector3.RIGHT
var heavy:=false

# A salvo can remove an entire platoon in a single tick. Beyond the live
# solver budget use recorded runs of this solver, indexed by the exact
# starting pose and hit side. Every witnessed member still has a transition.
const TRACK:="res://assets/relief/geometry.crowd.bin"
const RATE:=20
const SAMPLES:=49
static var crowd:=PackedVector3Array()
var offset:=-1
var orientation:=Basis.IDENTITY

func sampled(kit:int,phase:int,yaw:float,impact:Vector2,normal:Vector3):
	if crowd.is_empty(): crowd=bytes_to_var(FileAccess.get_file_as_bytes(TRACK))
	orientation=Basis(Quaternion(Vector3.UP,normal))*basis(yaw)
	var index:=(kit*PHASES+phase)*2+int(Vector2.from_angle(yaw).dot(impact)<0.)
	offset=index*JOINTS*SAMPLES
	points.resize(JOINTS)

func playback(seconds:float) -> PackedVector3Array:
	var frame:=clampf(seconds*RATE,0.,SAMPLES-1)
	var first:=floori(frame)
	var a:=offset+first*JOINTS
	var b:=offset+mini(SAMPLES-1,first+1)*JOINTS
	for j in JOINTS: points[j]=orientation*crowd[a+j].lerp(crowd[b+j],frame-first)
	step=first*3
	sleeping=first>=SAMPLES-1
	return points

static func pose(kit:int,phase:int) -> PackedVector3Array:
	if library.is_empty(): library=bytes_to_var(FileAccess.get_file_as_bytes(SRC))
	var start:=(clampi(kit,0,4)*PHASES+clampi(phase,0,PHASES-1))*JOINTS
	return library.slice(start,start+JOINTS)

static func basis(yaw:float) -> Basis:
	return Basis(Vector3.UP,-yaw)

static func rest(seed_value:int,yaw:float,normal:Vector3,centered:bool) -> PackedVector3Array:
	if resting.is_empty(): resting=bytes_to_var(FileAccess.get_file_as_bytes(BAKED))
	var start:=posmod(seed_value,resting.size()/JOINTS)*JOINTS
	var q:=resting.slice(start,start+JOINTS)
	var tilt:=Basis(Quaternion(Vector3.UP,normal))*basis(yaw)
	var origin:=(q[0]+q[1])*.5 if centered else Vector3.ZERO
	origin.y=0.
	for j in JOINTS: q[j]=tilt*(q[j]-origin)
	return q

func start(kit:int,phase:int,yaw:float,movement:Vector2,impact:Vector2,explosion:bool,seed_value:int,normal:=Vector3.UP):
	var orient:=basis(yaw)
	var rng:=RandomNumberGenerator.new()
	rng.seed=(seed_value+121)*104729
	up=normal.normalized()
	facing=orient.x
	heavy=kit in [2,3]
	points=pose(kit,phase)
	var lean:=rng.randf_range(-.45,.45)
	var dx:=impact.rotated(lean).normalized()
	var back:=Vector3(dx.x,0,dx.y)
	var side:=Vector3(-dx.y,0,dx.x)
	var speed:=rng.randf_range(2.,3.48) if explosion else rng.randf_range(.69,1.56)
	var lift:=rng.randf_range(.65,1.85) if explosion else rng.randf_range(-.47,.05)
	var spin:=rng.randf_range(-1.94,1.94)
	var roll:=rng.randf_range(-2.85,2.85)
	var side_impact:=rng.randf_range(-.84,.84)
	# Forward-leaning live poses have the hands and the rifle well out
	# in front. Apply the hit to the rib cage, not to both feet.
	var pitch:=clampf(back.dot(facing)*1.5+rng.randf_range(-.7,.6)-1.19,-3.25,.9)
	var travel:=Vector3(movement.x,0.,movement.y).limit_length(3.35)
	var mid:=points[0].y
	var hand:=orient.z*(1.33 if rng.randf()>.27 else -1.18)
	previous.resize(JOINTS)
	for j in JOINTS:
		var p:=orient*points[j]
		if up.y<.99999: p=Basis(Quaternion(Vector3.UP,up))*p
		points[j]=p
		var height:=clampf((p.y-mid)*1.41+.54,.025,1.45)
		var v:=back*speed*height+Vector3.UP*lift+travel*(.5+height*.54)
		v+=up.cross(p)*spin
		v+=facing.cross(p-up*mid)*roll
		v+=orient.z*side_impact*height
		v-=orient.z.cross(p-up*.21)*pitch
		if j in [7,8,9,10]:
			v+=side*((1. if j%2==0 else -1.)*rng.randf_range(.04,.73))
			v+=facing*rng.randf_range(-.47,.53)
		elif j in [11,12,13,14]:
			v+=orient.z*((1. if j%2==0 else -1.)*rng.randf_range(.89,2.3))
			v+=Vector3.UP*rng.randf_range(-1.17,.64)
		elif j>=15:
			# The weapon is a free two-point rod from the first impact.
			v=v*.37+hand*(1.4 if j==16 else .77)+facing*rng.randf_range(.19,.75)
		previous[j]=p-v*STEP
	for edge in BONES:
		lengths.append(points[edge[0]].distance_to(points[edge[1]]))
	sample_from=points.duplicate()

func tie(a:int,b:int,lo:float,hi:float):
	var delta:=points[b]-points[a]
	var d2:=delta.length_squared()
	if d2<.0000001 or (d2>=lo*lo and d2<=hi*hi): return
	var length:=sqrt(d2)
	var amount:float=(1.-clampf(length,lo,hi)/length)/(WEIGHT[a]+WEIGHT[b])
	points[a]+=delta*(amount*WEIGHT[a])
	points[b]-=delta*(amount*WEIGHT[b])

func joints():
	for i in BONES.size():
		var edge:Array=BONES[i]
		tie(edge[0],edge[1],lengths[i],lengths[i])
	for bounds in LIMITS: tie(bounds[0],bounds[1],bounds[2],bounds[3])

func hinge():
	var spine:Vector3=points[1]-points[0]
	var across:Vector3=points[6]-points[5]+points[4]-points[3]
	var forward:=spine.cross(across).normalized()
	if forward.is_zero_approx(): forward=facing
	# The pole tracks the rolling torso. Knees may fold forward and elbows
	# backward, but neither can turn through the extended leg/arm.
	for j in 4:
		var idx:Array=LIMBS[j]
		var a:=points[idx[0]]
		var axis:=a.direction_to(points[idx[2]])
		var pole:=forward if j<2 else -forward
		if j>=2: pole+=across*(-.78 if j==2 else .78)
		pole=pole.slide(axis)
		if pole.length_squared()<.085: continue
		pole=pole.normalized()
		var bow:=pole.dot(points[idx[1]]-a)
		if bow<-.015: points[idx[1]]-=pole*(bow+.012)*.55

func wall_contact(j:int,radius:float,wall:Rect2,angle:=0.):
	var q:=points[j]
	var p:=Vector2(q.x,q.z)
	if angle: p=p.rotated(-angle)
	var box:=wall.grow(radius)
	if not box.has_point(p): return
	var gap:=p-box.get_center()
	var half:=box.size*.5
	if half.x-absf(gap.x)<half.y-absf(gap.y):
		p.x=box.end.x if gap.x>0. else box.position.x
	else:
		p.y=box.end.y if gap.y>0. else box.position.y
	var normal:=Vector2.RIGHT if half.x-absf(gap.x)<half.y-absf(gap.y) else Vector2.DOWN
	if angle:
		p=p.rotated(angle)
		normal=normal.rotated(angle)
	var last:=Vector2(previous[j].x,previous[j].z)
	last+=normal*normal.dot(p-last)
	previous[j]=Vector3(last.x,previous[j].y,last.y)
	points[j]=Vector3(p.x,q.y,p.y)

func ground_contact(final:bool):
	var backward:=(points[1]-points[0]).cross(points[6]-points[5]).normalized().dot(up)
	for j in JOINTS:
		var radius:float=RADII[j]
		if j==1: radius+=maxf(0.,backward)*.068
		elif heavy and j>=15: radius+=.054
		for i in walls.size(): wall_contact(j,radius,walls[i],wall_angles[i] if i<wall_angles.size() else 0.)
		var p:=points[j]
		var depth:=radius-p.dot(up)
		if depth<-.0001: continue
		var velocity:=p-previous[j]
		p+=up*maxf(0.,depth)
		points[j]=p
		if final:
			var normal_speed:=velocity.dot(up)
			var drag:=.36 if j<15 else .59
			var tangent:=velocity.slide(up)
			if tangent.length_squared()<.000001: tangent=Vector3.ZERO
			# Dissipate tangential energy. A loose weapon retains more slip.
			previous[j]=p-tangent*drag+up*minf(0.,normal_speed+.018)*.143

func integrate():
	sample_from=points.duplicate()
	for j in JOINTS:
		var p:=points[j]
		points[j]=p+(p-previous[j])*.991+GRAVITY
		previous[j]=p
	for iteration in 4:
		if iteration==0 or iteration==2: hinge()
		joints()
		ground_contact(iteration==3)
	step+=1
	if step>38:
		var still:=points[2].dot(up)<.42
		if still:
			for i in JOINTS:
				if sample_from[i].distance_squared_to(points[i])>.00001225:
					still=false
					break
		quiet=quiet+1 if still else 0
	if quiet>=8 or step>=MAX_STEPS:
		sleeping=true
		previous.clear()
		sample_from.clear()

func at(seconds:float) -> PackedVector3Array:
	if sleeping: return points
	if offset>=0: return playback(seconds)
	var t:=clampf(seconds/STEP,0.,MAX_STEPS)
	while step<ceili(t) and not sleeping: integrate()
	if sleeping or t>=step-.00001 or step==0: return points
	var sample:=points.duplicate()
	for j in JOINTS: sample[j]=sample_from[j].lerp(points[j],clampf(t+1.-step,0.,1.))
	return sample

static func basis_for(start_point:Vector3,end:Vector3,flank:Vector3) -> Basis:
	var axis:=start_point.direction_to(end)
	if axis.length_squared()<.1: axis=Vector3.UP
	var x:=axis.cross(flank)
	if x.length_squared()<.00001: x=axis.cross(Vector3.UP if absf(axis.y)<.94 else Vector3.RIGHT)
	x=x.normalized()
	return Basis(x,axis,x.cross(axis))
