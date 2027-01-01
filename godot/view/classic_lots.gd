extends RefCounted
## Classic projection of city shells. One pair of texels per parcel drives
## colour, shadows, depth and CPU inspection. Other lots keep the atlas.
const Sites=preload("res://view/volume/city_sites.gd")
const METRES=preload("res://sim/pace.gd").METRES
const HEIGHT_METRES:=METRES*sqrt(2./3.)
enum Shape { ORDINARY, MARKET, OFFICE, WORKSHOP, STORE }
var image:Image
var active:=PackedByteArray()

func _init(count:int):
	active.resize(count)

func add(map,j:int,p:Vector2,s:Vector3,style:int,yaw:float,city:bool):
	var site:=Sites.profile(s,style,p,map.extent) if city else 0
	var flat:=Sites.residential(p,s,style,j) if city and not site and style in [9,10] else 0
	if not site and not flat and not yaw: return
	var angle:=yaw-Sites.facing(map,p,s,style,j,yaw,site,flat)-(PI*.5 if s.y>s.x else 0.)
	var shape:=Shape.ORDINARY
	var width:=maxf(s.x,s.y)
	var depth:=minf(s.x,s.y)
	# A catalogue height is already projected. Only convert it to metres
	# when counting floors. Applying the vertical scale twice made towers.
	var h:=s.z
	var rows:=(site if site else flat)/10%100
	var entry:=Sites.door_offset(site) if site else Sites.MeshBuilder.door_offset(flat)
	var kind:=site/1000
	match kind:
		Sites.Kind.MARKET:
			shape=Shape.MARKET
			width*=.94
			depth*=.88
			rows=clampi(roundi(h*HEIGHT_METRES*.48/3.65),1,4)
		Sites.Kind.OFFICE:
			shape=Shape.OFFICE
			h*=.91 if rows>=16 else .88
			rows=maxi(1,roundi((h*HEIGHT_METRES-4.65)/3.42))
		Sites.Kind.SCHOOL: h*=.76 if rows==2 else .87
		Sites.Kind.SHOP, Sites.Kind.SUPERSTORE, Sites.Kind.POST, Sites.Kind.CINEMA, Sites.Kind.LIBRARY:
			shape=Shape.STORE
			h*=.8
		Sites.Kind.FREIGHT, Sites.Kind.PLANT, Sites.Kind.BOILER, Sites.Kind.DEPOT, Sites.Kind.MILL, Sites.Kind.FIREHOUSE:
			shape=Shape.WORKSHOP
			h*=.84
		_:
			h*=.92
			if style>=18: shape=Shape.WORKSHOP
	if rows==0: rows=1 if shape==Shape.WORKSHOP else maxi(1,roundi(h*HEIGHT_METRES/3.2))
	if not image: image=Image.create(512,ceili(active.size()/256.),false,Image.FORMAT_RGBAF)
	active[j]=1
	image.set_pixel(2*(j%256),j/256,Color(width,depth,h,angle))
	image.set_pixel(2*(j%256)+1,j/256,Color(shape,rows,entry,0.))

# Match the orthographic ray in scenery.gdshader, including the curved
# silhouette. A click in the sky beside a vault must pass through it.
func hit(j:int,offset:Vector2,stage:int) -> bool:
	var lot:=image.get_pixel(2*(j%256),j/256)
	var market:=image.get_pixel(2*(j%256)+1,j/256).r==Shape.MARKET
	var p:=Vector2(offset.y+offset.x*.5,offset.y-offset.x*.5).rotated(-lot.a)
	var v:=Vector2.ONE.rotated(-lot.a)
	var half_size:=Vector2(lot.r,lot.g)*.5
	var height:float=lot.b*[1.,1.,.73,.09][stage]
	var lo:=0.
	var hi:=height
	for k in 2:
		if absf(v[k])<.000001:
			if absf(p[k])>half_size[k]: return false
			continue
		var a:=(-half_size[k]-p[k])/v[k]
		var b:=(half_size[k]-p[k])/v[k]
		lo=maxf(lo,minf(a,b))
		hi=minf(hi,maxf(a,b))
	if lo>hi: return false
	if not market or stage==3 or lo<=height*.51: return true
	var scale:=Vector2(half_size.x,height*.43)
	var u:=Vector2(p.x,-height*.51)/scale
	var d:=Vector2(v.x,1.)/scale
	var t:=clampf(-u.dot(d)/d.length_squared(),lo,hi)
	return (u+d*t).length_squared()<=1.
