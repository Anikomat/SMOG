extends RefCounted
const Rhythm=preload("res://view/rhythm.gd")

# Bake small, hard-edged, palette-indexed sprites once. No combat RNG or
# per-particle nodes. Rows are materials, columns are silhouette variants.
enum { FIRE, FLASH, SOOT, DUST, STEAM, SPRAY, SCORCH, SPARK }
const TILE := 32
const RAMPS := [
	["8c291e","ce3815","f76117","ffae25","ffe65f","fff6c1","fffef4"],
	["e65513","ff881b","ffbd36","ffda52","fff0a6","fff8ce","fffef4"],
	["232329","302d32","3d3939","494442","59524d","6c6259","82776a"],
	["64503c","786043","957a54","ac9266","bda678","d5bd8d","ecd6ac"],
	["535958","6e7372","828786","9da1a1","b1b6b5","ccd0c8","eef0df"],
	["3875a0","428eb1","65abcb","85cbe5","a8e0f2","d7f4fb","ffffff"],
	["282622","322a24","3f3328","4a3b2e","624c38","826445","987958"],
	["e45613","ff8b14","ffbf28","ffeb63","fff7a1","fffcdf","ffffff"]]
# Projectile width, flash size, impact size, airborne debris count.
const SHAPES := {
	"rifle": [.30,1.45,1.05,1], "mg": [.32,1.65,1.2,2], "hmg": [.43,2.0,1.7,3],
	"auto": [.55,2.5,2.5,4], "light": [.68,3.5,4.3,5], "cannon": [.84,5.0,6.2,7],
	"rocket": [.73,2.9,5.4,6], "missile": [.78,2.4,6.8,9], "shell": [1.0,5.4,9.2,12]}
# Tactical display speeds in map units / game second. The map scale is
# 10 m per unit. Speeds include the game's visual time compression.
const SPEED := {"rifle":540., "mg":510., "hmg":590., "auto":660.,
	"light":460., "cannon":1020., "rocket":145., "missile":126.}
const BELT := {"rifle":10, "mg":5, "hmg":4, "auto":3}

class Volley:
	var sounded:=0 # Muzzle and impact are independent one-shot cues.
	var source: Vector2
	var target: Vector2
	var geometry:=Vector4(-1,0,0,0)
	var shooter:=-1
	var sku:=-1
	var origins:=PackedVector2Array()
	var kind: String
	var team: int
	var shape: Array
	var count: int
	var gap: float
	var flight: float
	var first_round: int
	var armor: bool
	var serial: int
	var age := 0.0
	var previous := -1.0
	var last_hit: float
	var lifetime: float

	func tracer(index: int) -> bool:
		var every: int=BELT.get(kind,0)
		return every>0 and (first_round+index+1)%every==0

var events: Array[Volley] = []
var atlas: ImageTexture
var serial := 0

func _init():
	var img := Image.create(8*TILE,8*TILE,false,Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed=932
	for row in RAMPS.size():
		var colors: Array = RAMPS[row].map(func(c):return Color(c))
		for col in 8:
			var offset := Vector2i(col,row)*TILE
			if row in [SOOT,DUST,STEAM,FIRE]:
				# Overlapping, individually lit lobes, broken up at their edges.
				for n in 12:
					var c := Vector2(rng.randf_range(-8,8),rng.randf_range(-7,6)) if n<10 else Vector2(1,2)
					var r := rng.randf_range(3,7)
					for y in range(-ceili(r),ceili(r)+1):
						for x in range(-ceili(r),ceili(r)+1):
							var p := Vector2(x,y)
							var d := p.length()/r
							if d>rng.randf_range(.83,1.08): continue
							var light := 3.0-(p.y+.45*p.x)/r*2.1-d
							if row==FIRE: light=7.-(p+c).length()*.54-d*1.7
							var index := clampi(roundi(light+rng.randf_range(-.6,.6)),0,6)
							img.set_pixelv(offset+Vector2i(16,16)+Vector2i(p+c),colors[index])
			elif row==SPRAY:
				for j in 14:
					var x := rng.randf_range(-1,1)
					var h := rng.randf_range(8,23)*(1.-absf(x)*.46)
					for y in ceili(h):
						var w := 1 if y>h*.7 else 3
						var pos := Vector2i(15+roundi(x*(3+y*.76)),27-y)
						img.fill_rect(Rect2i(offset+pos,Vector2i(w,1)),colors[clampi(roundi(y/h*5)+rng.randi_range(0,2),0,6)])
			else:
				var rays := rng.randi_range(5,9)
				for y in TILE:
					for x in TILE:
						var p := Vector2(x-16,y-16)
						if row==SCORCH: p.y*=2.1
						var reach := 5.+9.*pow(maxf(0,sin(p.angle()*rays+col)),6)
						if row==SCORCH: reach=rng.randf_range(9,15)
						if row==SPARK: reach=3.+12.*pow(maxf(0,cos(p.angle()*4.)),18)
						if p.length()>reach+rng.randf_range(-1,1): continue
						var shade := p.length()*.4 if row==SCORCH else 7.-p.length()*.61
						img.set_pixelv(offset+Vector2i(x,y),colors[clampi(roundi(shade),0,6)])
	atlas=ImageTexture.create_from_image(img)

# Time to the confirmed shot tick as of the next frame being drawn.
# Replays and live presentation must use the same muzzle / recoil clock.
func queue_shots(frame:Dictionary,delay:float):
	for q in frame.shots:
		var lead:=Rhythm.lead(q[10],frame.tick) if q.size()>10 else 0.
		add(q,maxf(0.,delay-lead))

func add(q: Array,delay:=0.):
	var e := Volley.new()
	e.age=-delay
	if q.size()>9: e.geometry=q[9]
	if q.size()>11: e.sku=q[11]
	e.source=q[0]
	e.target=q[1]
	e.kind=q[2]
	e.team=q[3]
	e.shape=SHAPES[e.kind]
	if e.kind=="shell" and q.size()>8:
		e.shape=e.shape.duplicate()
		e.shape[2]=float(q[8])*.55
	e.count=int(q[5][0])
	if q.size()>10:
		e.shooter=q[10]
		e.origins.resize(e.count)
		e.origins.fill(Vector2.INF)
	e.gap=q[5][1]
	e.first_round=q[6]
	e.armor=q[7]
	# Indirect fire already has a scheduled simulation impact. All other
	# effects use world distance, independent of zoom and camera heading.
	e.flight=q[5][2] if e.kind=="shell" else maxf(.008,e.source.distance_to(e.target)/float(SPEED[e.kind]))
	e.last_hit=e.flight+(e.count-1)*e.gap
	e.lifetime=e.last_hit+(2.65 if e.shape[2]>=4. else .23)
	serial+=1
	e.serial=serial
	events.append(e)

func advance(dt: float):
	var write := 0
	for e in events:
		e.previous=e.age
		e.age+=dt
		if absf(e.age)<.000001: e.age=0.
		if e.age<e.lifetime:
			events[write]=e
			write+=1
	events.resize(write)

func stamp(c,row: int,id: int,p: Vector2,r: float,alpha:=1.0):
	if alpha<.055 or r<.6: return
	if not c is CanvasItem:
		c.stamp(row,id,p,r,alpha)
		return
	var radius := maxf(1,roundf(r))
	var dst := Rect2(p.round()-Vector2.ONE*radius,Vector2.ONE*2*radius)
	c.draw_texture_rect_region(atlas,dst,Rect2((id&7)*32,row*32,32,32),Color(1,1,1,roundf(alpha*12)/12))

func impact(c,at: Vector2,t: float,r: float,id: int,count: int,tile:int,armor:bool,powder:bool,wind:float):
	var heavy := count>=5
	if not heavy and t>.21: return
	if tile==5:
		if t<.43:
			var h := r*(1+minf(t*10,1.))
			stamp(c,SPRAY,id,at-Vector2(0,h*.66),h,1.-t/.43)
		return
	var hard:=tile in [1,6]
	var dust:=STEAM if powder and not hard else (SOOT if hard else DUST)
	if not heavy:
		if armor:
			# Metal strikes throw a few hot chips; dirt stays dark and diffuse.
			if t<.038: stamp(c,SPARK,id,at,r*1.5)
			if t<.105:
				for j in mini(3,count+1):
					var v := Vector2(sin(j*2.4+id),-.35-.6*absf(cos(id+j)))*r
					var head := at+v*(.3+t*22.)
					c.pixel_trace(head-v*.5,head,Color("fff5b1") if t<.05 else Color("ed9841"),1)
		else:
			if hard and t<.055 and id%3==0: stamp(c,SPARK,id,at,r*.91)
			var flow:=Vector2(t*(wind+.64*sin(id)),-t*(3.5 if powder else 2.62))
			stamp(c,dust,id,at+flow*r,r*(.84+t*3.),.86-t*4.1)
		return
	# Ground scars already live on the terrain. A second flat soot disk
	# here would temporarily mask the slope-correct impact during a volley.
	var burst:=count>=9
	var lean:=sin(id*2.18)*.44
	var size:=r*(.89+.19*absf(lean)+.06*(id%3))
	if t<.38 and not armor:
		for side in [-1,1]:
			var shed:=Vector2(side*sqrt(t)*(1.72+lean*side),-.08-t*(.83 if powder else .27))
			stamp(c,dust,id+side,at+shed*size,size*(.57+t*1.82),.91-t*2.36)
	elif armor and t<.086:
		stamp(c,SPARK,id+2,at,size*1.17,.91-t*6.5)
	var clouds:=4 if burst else (3 if armor else 2)
	for j in clouds:
		var s:=t-j*(.067 if burst else .047)
		if s<=0.: continue
		var rise:=sqrt(s)*(1.64 if burst else 1.2)
		var drift:=Vector2(s*wind+.31*sin(id*3+j*4)+lean*rise,-rise-.26*j)
		var haze:=SOOT if armor or (burst and j%2) else dust
		stamp(c,haze,id+j,at+drift*size,size*(.57+.53*sqrt(s)),.88-s*.41)
	var duration:=.234 if burst else (.16 if armor else .108)
	if t<duration:
		var f:=t/duration
		var lobes:=3 if burst else (2 if armor else 1)
		for j in lobes:
			var offset:=Vector2(lean*f+sin(id+j*2)*(.17+f*.55),-f*(.72+.49*j))
			stamp(c,FIRE,id+j,at+offset*size,size*(.62+.49*sin(f*PI)-.4*f),minf(1.,(1.-f)*1.6))
		if t<.052: stamp(c,FLASH,id,at-Vector2(0,.31*size),size*(1.33-t*10.))
	if t<.40 and r>3:
		for j in count:
			var f := t/(.14+.032*((j+id)%9))
			if f>=1: continue
			var v := Vector2(sin(j*2.4+id)*2.,-.9-.25*((j+id)%5))
			var head := at+(v*f+Vector2.DOWN*f*f*1.9)*r
			var tail := head-(v+Vector2.DOWN*f*3.8)*r*.085
			var hot:=armor or (burst and j%3==0)
			var chip:=Color("9daebb") if powder else (Color("6a6864") if hard else Color("624532"))
			if hot: chip=Color("fff1aa") if f<.39 else Color("d46d26")
			c.pixel_trace(tail,head,chip,clampf(r*.06,1,3))

# Render a short exposure of the projectile, never a beam from gun to target.
# If fast-forward crosses an entire flight, show one sample of its final pass.
func projectile(c,e: Volley,i: int,a: Vector2,end: Vector2,t: float,prev: float,z: float):
	var traced := e.tracer(i)
	if not traced and BELT.has(e.kind): return
	if prev>=e.flight: return
	var f := minf(1.,t/e.flight)
	if f>=1. and prev<e.flight*.5: f=.84
	var delta := end-a
	var length := delta.length()
	if length<1.: return
	var heading := delta/length
	var p := a+delta*f
	if e.kind=="shell":
		# A dark shell follows a high arc, with a brief highlight on descent.
		var lift := minf(z*63,length*.188)
		p.y-=4.*f*(1.-f)*lift
		if not c is CanvasItem: c.fly(f,4.*f*(1.-f)*lift,p)
		heading=(delta-Vector2(0,4.*(1.-2.*f)*lift)).normalized()
		c.pixel_trace(p-heading*z*1.3,p,Color("322e2b"),maxf(1.,z*.56))
		if f>.86: c.pixel_mark(p,2,Color("ffc46c"))
		return
	if e.kind in ["missile","rocket"]:
		# Spacing increases after launch. Never put the wake behind the launcher.
		f*=.65+.35*f
		p=a+delta*f
		if not c is CanvasItem: c.fly(f,0.,p)
		for j in 8:
			var d := z*(1.65+j*1.95)
			if d>length*f: break
			var wake := p-heading*d+Vector2(0,sin(e.serial+j)*z*.53)
			stamp(c,STEAM,e.serial+j,wake,z*(.88+j*.22),.78-j*.085)
		stamp(c,FIRE,e.serial,p-heading*z*1.6,z*1.5)
		c.pixel_trace(p-heading*z*1.25,p,Color("fff8c9"),maxf(1.,z*.48))
		return
	if not c is CanvasItem: c.fly(f,0.,p)
	var exposure := .008 if traced else .005
	var size := minf(length*f,clampf(length*exposure/e.flight,3.,z*(6.8 if traced else 4.3)))
	if size<1.: return
	var tail := p-heading*size
	var width := maxf(1.,z*float(e.shape[0])*.8)
	if traced:
		var tint := Color("ff6b32") if e.team else Color("ffb130")
		c.pixel_trace(tail,p,tint,width)
		c.pixel_trace(p-heading*size*.43,p,Color("fffbc1"),1)
		if z>=2.5: c.pixel_mark(p,2,Color("fff4a6"))
	else:
		# Tank rounds give a single, short glint rather than a burning tail.
		c.pixel_trace(tail,p,Color("55483b"),width)
		c.pixel_trace(p-heading*size*.62,p,Color("fff0b5"),maxf(1.,width*.57))

func draw(c,field):
	if field.volume: c=field.volume.particles
	var climate:Dictionary=field.landscape.wind_state.get("climate",{})
	var breeze:Vector2=climate.get("wind",Vector2.ZERO)
	if field.volume: breeze*=field.view_sign
	var wind:=clampf((breeze.x-breeze.y)*.17,-1.75,1.75)
	var powder:bool=climate.get("cold",false) or climate.get("pack",0.)>.33
	var z := clampf(field.scale_factor,.62,5.6)
	var bounds := Rect2(-150,-150,1560,1200)
	for e in events:
		if e.age<0.: continue
		var shape := e.shape
		var b: Vector2=field.screen(e.target)
		var arrived := e.previous>=e.last_hit
		# Fast rounds can hit before their muzzle smoke has dissipated.
		var need_source:bool=not arrived or (shape[2]>=4. and e.age<.46)
		if not need_source and not bounds.has_point(b): continue
		var a: Vector2=field.screen(e.source) if need_source else b
		var lift := minf(z*63,a.distance_to(b)*.188) if e.kind=="shell" else 0.
		if not Rect2(a,b-a).abs().grow(2+lift).intersects(bounds): continue
		var dir := a.direction_to(b)
		var heavy: bool=shape[2]>=4.
		var offset:=Vector2.ZERO
		if e.geometry.x>=0.:
			offset=field.shot_offset(e.geometry,e.kind,e.sku)
			a+=offset
		else:
			a+=dir*minf(z*(4. if heavy else 1.4),a.distance_to(b)*.35)-Vector2(0,1.7*z)
		if field.volume:
			c.target(e.target,e.armor)
			if e.geometry.x<0. and need_source: offset=a-field.screen(e.source)
		var tile:int=field.map.tiles[field.map.index(e.target)]
		var flash_time := .052 if heavy else .023
		for i in e.count:
			var t := e.age-i*e.gap
			if t<0: break
			var prev := e.previous-i*e.gap
			# Freeze a separate world-space origin when each round leaves the
			# moving muzzle. Camera changes must not bend an in-flight tracer.
			if e.shooter>=0 and need_source:
				if not e.origins[i].is_finite():
					e.origins[i]=field.weapon_origin(e.shooter,e.source)
				a=field.screen(e.origins[i])+offset
				dir=a.direction_to(b)
			var id := e.serial+i
			if prev>e.flight+.21 and not heavy: continue
			if field.volume and need_source:
				var origin:Vector2=e.origins[i] if e.shooter>=0 and need_source else e.source
				c.weapon(origin,e.geometry,e.kind,offset,a,e.sku)
			# At low FPS include brief cues whose start was crossed this frame.
			if t<flash_time or prev<0.:
				var fade := 1.-.6*minf(t/flash_time,1.) if prev>=0. else 1.
				stamp(c,FLASH,id,a,z*shape[1]*fade)
			if heavy and t<.46 and z>=1.6 and bounds.has_point(a):
				var gas:=z*float(shape[1])
				if e.kind=="rocket" or e.kind=="missile":
					var exhaust:=a-dir*(gas*(1.08+2.4*t))-Vector2(0,gas*t)
					stamp(c,DUST,id,exhaust,gas*(.8+1.66*t),.52-t*1.3)
				else:
					if t<.14: stamp(c,DUST,id,a-dir*1.5*z,gas,.44-t*3.)
					var drift:=dir*gas*(.38+sqrt(t)*1.55)-Vector2(0,gas*t*1.61)
					stamp(c,STEAM,id+1,a+drift,gas*(.54+1.63*t),.47-t)
			var end := b+Vector2(sin(i*5.+e.serial),cos(i*4.+e.serial))*z*1.2 if e.count>1 else b
			# Off-map rounds have a shared, battle-clock descent in artillery_salvo.
			if prev<e.flight and (e.kind!="shell" or Rect2(0,0,field.extent,field.extent).has_point(e.source)):
				projectile(c,e,i,a,end,t,prev,z)
			if t>=e.flight:
				var elapsed := t-e.flight if prev>=e.flight else 0.
				if field.volume: c.impact(end)
				impact(c,end,elapsed,z*shape[2],id,shape[3],tile,e.armor,powder,wind)
