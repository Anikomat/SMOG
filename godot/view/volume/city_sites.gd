extends RefCounted
## Interpret Moscow's existing ground lots for both renderers. The
## simulation remains authoritative for cover, footprints and damage.
const MeshBuilder=preload("res://view/volume/apartments.gd")
const Geometry=preload("res://view/volume/geometry.gd")
enum Kind { ORIGINAL, SCHOOL, CLINIC, SHOP, MILL, DEPOT, BOILER, OFFICE, CINEMA,
	MARKET, LIBRARY, POST, FREIGHT, PLANT, FIREHOUSE, FRONTAGE, SUPERSTORE, HISTORIC, COTTAGE }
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
	preload("res://view/volume/city_market.gd"),
	preload("res://view/volume/city_library.gd"),
	preload("res://view/volume/city_post.gd"),
	preload("res://view/volume/city_freight.gd"),
	preload("res://view/volume/city_plant.gd"),
	preload("res://view/volume/city_firehouse.gd"),
	preload("res://view/volume/city_frontage.gd"),
	preload("res://view/volume/city_superstore.gd"),
	preload("res://view/volume/city_historic.gd"),
	preload("res://view/volume/city_cottage.gd"),
]
const LABELS:=["","街区学校","门诊所","食品商店","锯齿车间","公交维修库","区域锅炉房","办公楼","电影院",
	"室内市场","公共图书馆","街区邮局","货运仓库","工业厂房","消防站","沿街商住楼","大型超市","老城街屋","郊外木屋"]
const DOORS:=[0.,-.285,-.08,0.,0.,-.30,-.13,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.]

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
		11: return Kind.FRONTAGE*1000+(70 if size.z>=14. else 50)+1+posmod(stamp,6)
		12: return Kind.COTTAGE*1000+20+1+posmod(stamp,5)
		13: return Kind.HISTORIC*1000+(40 if size.z>=11.5 else 30)+1+posmod(stamp,4)
		15: return Kind.SUPERSTORE*1000+10+1+posmod(stamp,3)
		3:
			if stamp%3==0: kind=Kind.POST
		4:
			if width>=28. and stamp%2: kind=Kind.LIBRARY
			elif width<28.: kind=Kind.MARKET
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
			elif width>32. and stamp%3==0: kind=Kind.MARKET
			elif width>=26. and stamp%3==1: kind=Kind.LIBRARY
			elif width<26. and stamp%2: kind=Kind.POST
		9,10:
			# Keep the tall office clusters near the civic core and reserve
			# the majority of square towers for the residential series.
			if height>=46. and width<=1.25*depth and stamp%3==0 and p.distance_squared_to(Vector2.ONE*extent*.5)<extent*extent*.0256:
				kind=Kind.OFFICE
				floors=14 if height<56. else 18
		18:
			# The long sheds beside the river and rail sidings face the
			# nearest access road, not the centre of the district.
			kind=Kind.FREIGHT
		19:
			kind=Kind.PLANT if stamp%4 else Kind.FIREHOUSE
		24,25:
			if height>=11. and (style==24 or stamp%4==0): kind=Kind.BOILER
			elif width>42.: kind=Kind.PLANT
		23:
			if width<16. and stamp%5: kind=Kind.DEPOT
			elif width>=38. and stamp%3==0: kind=Kind.FIREHOUSE
		20,21,22:
			if style==21 or stamp%3==0:
				kind=Kind.MILL
	if kind==Kind.ORIGINAL: return 0
	return kind*1000+floors*10+(1 if precinct&1 else 5)

static func title(code:int) -> String:
	return LABELS[code/1000]

static func door_offset(code:int) -> float:
	return DOORS[code/1000]

static func residential(p:Vector2,s:Vector3,style:int,j:int) -> int:
	# Share the construction period and finish within a 200 m court.
	var court:=hash(Vector2i((p/100.).floor()))
	return MeshBuilder.profile(s,style,j,court)+5*(court&1)

static func facing(map,p:Vector2,s:Vector3,style:int,j:int,yaw:float,site:int,flat:int) -> float:
	var fallback:=float((style+j)%2)*PI
	if site and style in [11,12,15]: return 0.
	if site or (flat and MeshBuilder.series(flat)!=MeshBuilder.Series.STANDARD):
		return MeshBuilder.street_angle(map,p,s,fallback,yaw)
	return fallback

static func ensure(code:int,state:int,near:bool,metres:=Vector3.ZERO) -> String:
	# Quantise after measuring the renderer transform. Identical parcels
	# share vertex buffers regardless of street rotation or map position.
	var size:=Vector3i((metres*4.).round())
	var key:="site_%d_%d_%d"%[code,state,int(near)]
	if state!=3 and size!=Vector3i.ZERO: key+="_%dx%dx%d"%[size.x,size.y,size.z]
	if Geometry.models.has(key): return key
	var maker:=MeshBuilder.new()
	if size!=Vector3i.ZERO: maker.metres=Vector3(size)*.25
	MODELS[code/1000].build(maker,code/10%100,code%10,state,near)
	return maker.publish(key)
