extends RefCounted
## Baked western meshes use the same lazily decoded streams as the original
## fleet. Mount points and muzzle coordinates travel with the artwork.
const Geometry=preload("res://view/volume/geometry.gd")
const PATH:=Geometry.ROOT+"geometry.nato.bin"
const Gait=preload("res://view/rhythm.gd")
const HULLS:=[1,2,3,4,5,8,9,10,11,12,13,14,15,16,17,19,20]
const TRUCKS:=[5,16,17]
const ART:=[4,14,15]
const INFANTRY:=[0,6,7]
const YEARS:=[1,0,2] # generation bits in the sprite stream -> catalogue era
const SEATS:=[Vector3(.24,.929,-.545),Vector3(.24,.929,.545),
	Vector3(-.611,.929,-.545),Vector3(-.611,.929,.545),
	Vector3(-1.342,.929,-.545),Vector3(-1.342,.929,.545)]
const ELEVATION:=.29
static var pivots:=PackedVector3Array()
static var tips:=PackedVector3Array()
static var body_keys:=[]
static var turret_keys:=[]
static var man_keys:=[]

static func install():
	if not pivots.is_empty(): return
	Geometry.open()
	var file:=FileAccess.open(PATH,FileAccess.READ)
	var index:Dictionary=file.get_var()
	var base:=Geometry.raw.size()
	for key in index.parts:
		var row:Array=index.parts[key]
		row[0]+=base
		Geometry.keys[key]=row
	Geometry.raw.append_array(file.get_buffer(file.get_length()-file.get_position()))
	pivots=index.pivots
	tips=index.tips
	for small in [false,true]:
		var prefix:="small_" if small else ""
		for era in 3:
			for id in 21:
				body_keys.append(prefix+"west%d_%d"%[id,era])
				turret_keys.append(prefix+"mount%d_%d"%[id,era])
			for kit in 5:
				for i in Gait.PHASES:
					var stance:=Gait.silhouette(kit,i)
					man_keys.append(prefix+"rifleman%d_%d_%d"%[0 if small else era,kit,stance if small else i])

static func pivot(id:int,era:int) -> Vector3:
	return pivots[id+era*21]

static func tip(id:int,era:int) -> Vector3:
	return tips[id+era*21]

static func trunnion(id:int) -> Vector2:
	match id:
		4: return Vector2(1.446,.586)
		14: return Vector2(1.129,.49)
		_: return Vector2(-.076,1.016)

static func artillery(id:int,era:int) -> bool:
	return id in ART and not (id==14 and era==2)

static func deployed_tip(id:int,era:int) -> Vector3:
	var point:=tip(id,era)
	if artillery(id,era):
		var center:=trunnion(id)
		var rotated:=(Vector2(point.x,point.y)-center).rotated(ELEVATION)+center
		point.x=rotated.x
		point.y=rotated.y
	return point
