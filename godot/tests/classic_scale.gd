extends SceneTree
## Match physical hull dimensions and city silhouettes across both cameras.
const Classic=preload("res://view/classic_lots.gd")
const Skyline=preload("res://view/volume/skyline.gd")
const Geometry=Skyline.Geometry
const Battle=preload("res://sim/battle.gd")
const Field=preload("res://view/field.gd")
var checks:=0
var failures:=0

func check(ok:bool,why:String):
	checks+=1
	if ok: return
	failures+=1
	if failures<20: printerr("FAIL ",why)

# The baked yaw increments by 1/32 of a turn and starts at 45 degrees.
# Ignore the translucent contact shadow around each hull.
func span(atlas:Image,cell:Vector2i,tile:int) -> float:
	var cols:=atlas.get_width()/cell.x
	var offset:=Vector2i(tile%cols,tile/cols)*cell
	var low:=cell.x
	var high:=-1
	for x in cell.x:
		for y in cell.y:
			if atlas.get_pixel(offset.x+x,offset.y+y).a<.62: continue
			low=mini(low,x)
			high=maxi(high,x)
			break
	return (high-low+1)/8.

func hulls():
	var army:=Image.load_from_file(ProjectSettings.globalize_path("res://assets/army.png"))
	var defence:=Image.load_from_file(ProjectSettings.globalize_path("res://assets/air_defence.png"))
	var err:=Vector2.ZERO
	for i in 18:
		var id:=i+1 if i<5 else i+3
		var key:="body%d"%id if i<15 else "aa%d"%(i-15)
		var atlas:=army if i<15 else defence
		var cell:=Vector2i(100,72) if i<15 else Vector2i(112,80)
		for roll in 4:
			var tile:=((i if i<15 else i-15)*4+roll)*32
			var actual:=Vector2(span(atlas,cell,tile+28),span(atlas,cell,tile+4))
			var model:=key if not roll else key+"_"+str(roll)
			var size:=Geometry.model(model).get_aabb().size
			var expected:=Vector2(size.x,size.z)
			var delta:=(expected-actual).abs()
			err=err.max(delta)
			check(delta.x<=.25 and delta.y<=.25,"%s atlas %s model %s"%[model,actual,expected])
			if id==2 and not roll: print("T-72 hull atlas ",actual," mesh ",expected)
	print("CLASSIC 72 hull frames max error ",err)

func lots():
	var b:=Battle.new(552,Battle.Maps.load_map(Battle.Maps.folder("moscow"),false,false))
	var p:=b.environment.props
	var footprints:=Classic.new(p.kind.size())
	var count:=0
	for i in p.kind.size():
		if p.kind[i]!=p.HOUSE: continue
		footprints.add(b.map,i,p.pos[i],p.sizes[i],p.style[i],p.yaw[i],p.city_blocks)
		if not footprints.active[i]: continue
		count+=1
		var lot:=footprints.image.get_pixel(2*(i%256),i/256)
		var facade:=footprints.image.get_pixel(2*(i%256)+1,i/256)
		check(lot.b<=p.sizes[i].z+.001 and facade.g>=1.,"projected height "+str(i))
		for stage in 4:
			check(footprints.hit(i,Vector2.ZERO,stage),"base missing %d/%d"%[i,stage])
		if i in [652,701]:
			check(facade.r==Classic.Shape.MARKET and facade.g==(3. if i==652 else 2.),"vault "+str(i))
			var corner:=Vector2(lot.r*.66,-lot.b*.88-lot.g*.3)
			check(not footprints.hit(i,corner,0),"sky beside vault "+str(i))
			check(footprints.hit(i,Vector2(0.,-lot.b*.9),0),"vault centre "+str(i))
			check(not footprints.hit(i,Vector2(0.,-lot.b*.85),3),"ruin "+str(i))
		if i==679: check(facade.r==Classic.Shape.OFFICE and facade.g==12.,"office levels")
		if i==706: check(facade.g==3.,"school levels")
	check(count>100 and footprints.active[652] and footprints.active[679],"city profiles")
	var atlas:=Classic.new(1)
	atlas.add(b.map,0,p.pos[0],p.sizes[0],0,0.,false)
	check(not atlas.active[0] and not atlas.image,"ordinary atlas retained")
	for stage in 4:
		var key:=Skyline.house(8,9015,0,stage)
		var h:=Geometry.model(key).get_aabb().end.y
		check(absf(h-[.94,.94,.6862,.117][stage])<.01,"overview vault "+str(stage))
	check(is_equal_approx(Classic.HEIGHT_METRES*Field.METRE*sqrt(.75),1.),"vertical projection")
	print("CLASSIC projected buildings ",count)

func _init():
	Geometry.open()
	hulls()
	lots()
	print("CLASSIC SCALE checks ",checks," failures ",failures)
	quit(int(failures>0))
