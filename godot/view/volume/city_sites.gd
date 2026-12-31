extends RefCounted
## Interpret Moscow's existing ground lots for the 3D renderer. The
## simulation remains authoritative for cover, footprints and damage.
const MeshBuilder=preload("res://view/volume/apartments.gd")
const Geometry=preload("res://view/volume/geometry.gd")
enum Kind { ORIGINAL, SCHOOL, CLINIC, SHOP, MILL, DEPOT, BOILER, OFFICE, CINEMA }
const MODELS:=[
	null,
	preload("res://view/volume/city_school.gd"),
	preload("res://view/volume/city_clinic.gd"),
	preload("res://view/volume/city_shop.gd"),
	preload("res://view/volume/city_mill.gd"),
	preload("res://view/volume/city_depot.gd"),
	preload("res://view/volume/city_boiler.gd"),
	preload("res://view/volume/city_office.gd"),
	preload("res://view/volume/city_cinema.gd"),
]
const LABELS:=["","街区学校","门诊所","食品商店","锯齿车间","公交维修库","区域锅炉房","办公楼","电影院"]
const DOORS:=[0.,-.285,-.08,0.,0.,-.30,-.13,0.,0.]

# A profile identifies one reusable shell, floor count and finish. Limit
# variants so instances in the same district share a draw batch.
static func profile(size:Vector3,style:int,p:Vector2,extent:float) -> int:
	var stamp:=hash(Vector2i((p*2.).round()))
	var precinct:=hash(Vector2i((p/100.).floor()))
	var width:=maxf(size.x,size.y)
	var depth:=minf(size.x,size.y)
	var height:=size.z*1.55
	var kind:=Kind.ORIGINAL
	var floors:=1
	match style:
		16:
			if width>=28. and depth<=13.:
				kind=Kind.SCHOOL
				floors=2 if height<9. else 3
		5:
			if height>=9. and stamp%3:
				kind=Kind.CLINIC
				floors=3
		6,7:
			if height<11. and stamp%4:
				kind=Kind.SHOP
		8:
			if width>=24. and depth>=11. and height<15.:
				kind=Kind.CINEMA
		9,10:
			# Keep the tall office clusters near the civic core and reserve
			# the majority of square towers for the residential series.
			if height>=46. and width<=1.25*depth and stamp%3==0 and p.distance_squared_to(Vector2.ONE*extent*.5)<extent*extent*.0256:
				kind=Kind.OFFICE
				floors=14 if height<56. else 18
		24,25:
			if height>=11. and (style==24 or stamp%4==0): kind=Kind.BOILER
		23:
			if width<16. and stamp%5: kind=Kind.DEPOT
		20,21,22:
			if style==21 or stamp%3==0:
				kind=Kind.MILL
	if kind==Kind.ORIGINAL: return 0
	return kind*1000+floors*10+(1 if precinct&1 else 5)

static func title(code:int) -> String:
	return LABELS[code/1000]

static func door_offset(code:int) -> float:
	return DOORS[code/1000]

static func ensure(code:int,state:int,near:bool) -> String:
	var key:="site_%d_%d_%d"%[code,state,int(near)]
	if Geometry.models.has(key): return key
	var maker:=MeshBuilder.new()
	MODELS[code/1000].build(maker,code/10%100,code%10,state,near)
	return maker.publish(key)
