extends RefCounted
const Bomber=preload("res://view/bomber.gd")
const Pace=preload("res://sim/pace.gd")
const Layout=preload("res://view/hud_layout.gd")
const WINGS=preload("res://assets/air_wings.png")
const Rhythm=preload("res://view/rhythm.gd")
const Fx=preload("res://view/effects.gd")
const Jet=preload("res://sim/airframe.gd")
const CELL:=Vector2(128,76)
const PPM:=4.32

# A fixed wing crosses ridges on a broad flight plane. Use the high
# points of adjacent blocks, not the individual bumps under its wheels.
# Precompute once from the map; a missile and its target share this field.
class FlightLevels:
	const GROUP:=6
	var levels:=PackedFloat32Array()
	var stride:int
	var pitch:float

	func _init(map):
		stride=ceili(float(map.width)/GROUP)+1
		pitch=map.pitch*GROUP
		levels.resize(stride*stride)
		for y in map.width:
			for x in map.width:
				var h:float=map.heights[x+map.width*y]*map.world_scale
				var k:int=x/GROUP+(y/GROUP)*stride
				levels[k]=maxf(levels[k],h)
				levels[k+1]=maxf(levels[k+1],h)
				levels[k+stride]=maxf(levels[k+stride],h)
				levels[k+stride+1]=maxf(levels[k+stride+1],h)

	func at(p:Vector2) -> float:
		var q:=(p/pitch).clampf(0.,stride-1.)
		var x:=mini(floori(q.x),stride-2)
		var y:=mini(floori(q.y),stride-2)
		var k:=x+y*stride
		var a:=smoothstep(0.,1.,q.x-x)
		var b:=smoothstep(0.,1.,q.y-y)
		return lerpf(lerpf(levels[k],levels[k+1],a),lerpf(levels[k+stride],levels[k+stride+1],a),b)

const UP:=1.15470054

# Like ground vehicles, aircraft use their mesh metre at tactical zoom.
# Only the overview has a minimum pixel size. Altitude compression stays
# independent of apparent fuselage length and wingspan.
static func pixels_per_metre(zoom:float,fixed:bool,model_scale:float) -> float:
	return maxf(zoom*sqrt(2.)/Pace.METRES,(1.12 if fixed else 1.19)*model_scale)

static func aircraft_bounds(zoom:float) -> Rect2:
	# Include the longest banked bomber even when its pivot is offscreen.
	return Rect2(Vector2.ZERO,Layout.FIELD).grow(maxf(180.,20.*zoom*sqrt(2.)/Pace.METRES))

# Compression keeps a ground target and the aircraft on the same tactical
# display. Preserve altitude differences at inspection zoom with a soft cap.
static func height(metres:float,zoom:float,fixed:bool) -> float:
	if metres<=0.: return 0.
	if fixed:
		var rise:=(86.+metres*.047)*sqrt(zoom)
		return rise/sqrt(1.+rise*rise/(700.*700.))
	return minf(236.,(.168*metres+4.8)*maxf(.63,zoom))

static func elevation(field,p:Vector2,alt:float,fixed:bool) -> float:
	var z:float=field.scale_factor
	var offset:=height(alt,z,fixed)/z
	var ground:float=field.floor_map.lift(p) if field.volume else field.map.lift(p)
	if fixed:
		# Keep a minimum clearance even at the highest crest. At close
		# zoom cap the extra displacement over the far side of a valley.
		var level:float=field.flight_levels.at(p)*.82+offset
		return UP*clampf(level,ground+offset*.82,ground+offset+minf(.4*offset,85./z))
	if field.volume:
		var rotor:=pixels_per_metre(z,false,field.MODEL_SCALE)/z
		return UP*ground+maxf(UP*offset,rotor*1.37)
	return (ground+offset)*UP

static func project_air(field,p:Vector2,h:float) -> Vector2:
	var q:=Vector2(p.x-p.y,(p.x+p.y)*.5)
	if field.volume: q*=field.view_sign
	q.y-=h*.8660254
	return (q*field.scale_factor+field.ground.position).round()

static func position(field,p:Vector2,alt:float,fixed:bool) -> Vector2:
	return project_air(field,p,elevation(field,p,alt,fixed))

static func path_elevation(field,p:Vector3) -> float:
	var xy:=Vector2(p.x,p.y)
	if p.z*Pace.METRES<=240.: return elevation(field,xy,p.z*Pace.METRES,false)
	if p.z*Pace.METRES>=680.: return elevation(field,xy,p.z*Pace.METRES,true)
	return lerpf(elevation(field,xy,p.z*Pace.METRES,false),elevation(field,xy,p.z*Pace.METRES,true),smoothstep(240.,680.,p.z*Pace.METRES))

static func path_position(field,p:Vector3) -> Vector2:
	return project_air(field,Vector2(p.x,p.y),path_elevation(field,p))

static func paint(c,world:Vector2,alt:float,heading:float,row:int,hp:float,enemy:bool,selected:bool,clock:float,bomber:=-1):
	var field=c.field
	var fixed:=row>=8
	var zoom:float=field.scale_factor
	var high:=elevation(field,world,alt,fixed)
	var at:=project_air(field,world,high)
	var pix:=pixels_per_metre(zoom,fixed,field.MODEL_SCALE)
	if not aircraft_bounds(zoom).has_point(at): return
	var tile:=Rect2(Vector2(field.facing_col(heading),row)*CELL,CELL)
	var pivot:=Vector2(64,41 if fixed else 48)
	var size:Vector2=(CELL*pix/PPM).round()
	var axis:=pivot*pix/PPM
	var body:=Rect2((at-axis).round(),size)
	var shade:Vector2=field.screen(world)
	var light:=minf(44.,alt*.037)*minf(1.6,zoom)
	shade+=(Vector2(1.,.5)*light).round()
	if alt>2. and not field.volume and bomber>=0:
		Bomber.plane(c,shade,bomber,heading+PI*.25,Vector2(pix,pix*.5),Color(.05,.1,.1,.32))
	elif alt>2. and not field.volume:
		c.draw_texture_rect_region(WINGS,Rect2((shade-axis).round(),size),tile,Color(.033,.068,.083,.29 if fixed else .41))
	var color:=Color(1.,.79,.69) if enemy else Color.WHITE
	if not fixed and not field.volume: at.y+=roundf(.082*pix*sin(clock*1.8+world.x*.11))
	body.position=(at-axis).round()
	if not field.volume and bomber>=0:
		Bomber.plane(c,at,bomber,heading+PI*.25,Vector2(pix,pix*.5),color)
	elif not field.volume: c.draw_texture_rect_region(WINGS,body,tile,color)
	var ink=field.volume.particles if field.volume else c
	if field.volume: ink.air(world,high,at)
	var dir:Vector2=field.axis(heading) if not field.volume else Vector2.from_angle(heading+PI*.25)*Vector2(1.,.5)*field.view_sign
	var fire:=at-dir*pix*(7.5 if fixed else 2.7)
	if hp<.49:
		c.effects.stamp(ink,Fx.SOOT,int(clock),fire-Vector2(0,3),pix*2.4,.84)
	if fixed:
		if zoom>1.42: c.effects.stamp(ink,Fx.FIRE,int(clock),fire,pix*.81,.63)
		if selected:
			var corners:=Vector2(11.6,7.1)*pix
			for a in [-1,1]:
				for d in [-1,1]:
					var cut:=at+corners*Vector2(a,d)
					c.pixel_trace(cut,cut-Vector2(a*5,0),c.GOLD)
					c.pixel_trace(cut,cut-Vector2(0,d*4),c.GOLD)

# Project the two fixed endpoints just once per visible shot. Recomputing
# height from each intermediate XY sample used to bend the streak with the
# ground and switch projection partway from rotor to fixed-wing altitude.
static func draw_flak(c,ink,burst:Dictionary,clock:float,z:float):
	var age:float=(clock-burst.tick)*.2+Rhythm.lead(burst.key,burst.tick)
	if age<0.: return
	var f=c.field
	var barrels:=Vector4(19,0,burst.yaw,burst.yaw)
	var offset:Vector2=f.shot_offset(barrels,"auto")
	var shells:PackedVector4Array=burst.shells
	var rect:=Rect2(-80,-80,1420,1060)
	for i in shells.size():
		var delay:float=burst.gap*i
		var t:=age-delay
		if t<0.: break
		var end:=shells[i]
		if t>maxf(.046,end.w): continue
		var start:Vector2=burst.origin+burst.drift*delay
		var muzzle:Vector2=f.screen(start)+offset
		var dest:=Vector2(end.x,end.y)
		var altitude:=end.z*Pace.METRES
		var height_at_end:=elevation(f,dest,altitude,burst.fixed)
		var mark:=project_air(f,dest,height_at_end)
		var frac:=clampf(t/end.w,0.,1.)
		var head:=muzzle.lerp(mark,frac)
		if not rect.has_point(head) and not rect.has_point(muzzle): continue
		if f.volume:
			ink.weapon(start,barrels,"auto",offset,muzzle)
		if t<.038:
			c.effects.stamp(ink,Fx.FLASH,burst.tick+i,muzzle,z*(1.64-t*16.))
		if t>end.w or not rect.has_point(head): continue
		if f.volume:
			ink.last=ink.front.dot(Vector3(dest.x*1.41421356,height_at_end,dest.y*1.41421356))
			ink.fly(frac,0.,head)
		var dir:=muzzle.direction_to(mark)
		var hot:bool=(i+burst.tick)%3!=1
		var length:=minf(muzzle.distance_to(head),clampf(muzzle.distance_to(mark)*(.015 if hot else .008)/end.w,2.,z*(9. if hot else 4.)))
		ink.pixel_trace(head-dir*length,head,Color("ffa547") if hot else Color("b3ac89"),clampf(z*.58,1.,2.))
		if hot: ink.pixel_trace(head-dir*(length*.47),head,Color("fff4b7"),1.)

# A downed airframe has no AI, contact or sensor. Both renderers sample the
# same immutable track until it meets the ground at the wreck location.
static func fall_pose(field,d:Dictionary,clock:float) -> Vector4:
	var t:=clampf((clock-d.start)/float(d.end-d.start),0.,1.)
	var p:Vector2=d.pos.lerp(d.dest,t*(1.19-.19*t))
	if clock<d.start:
		var step:float=clock-d.start+1.
		p=d.prev.lerp(d.pos,step) if step>=0. else d.before.lerp(d.prev,1.+step)
	if p.x<0. or p.y<0. or p.x>field.extent or p.y>field.extent: return Vector4(0.,0.,0.,-1.)
	var surface:float=field.floor_map.lift(p)*1.15470054
	var high:=elevation(field,p,d.alt,d.fixed)
	return Vector4(p.x,p.y,lerpf(high,surface,t*t),t)

static func fall_screen(field,pose:Vector4) -> Vector2:
	return project_air(field,Vector2(pose.x,pose.y),pose.z)

static func draw_fall(c,ink,d:Dictionary,clock:float,z:float):
	if clock>=d.end: return
	var f=c.field
	var pose:=fall_pose(f,d,clock)
	if pose.w<0.: return
	var at:=fall_screen(f,pose)
	if not aircraft_bounds(f.scale_factor).has_point(at): return
	var pix:=pixels_per_metre(f.scale_factor,d.fixed,f.MODEL_SCALE)
	if not f.volume:
		var bank:float=d.bank+d.roll*pose.w*2.16
		var row:int=8+5*(d.era*3+mini(2,d.model-21))+2+clampi(roundi(bank/.522),-2,2) if d.fixed else floori(clock*2.)&7
		var size:Vector2=(CELL*pix/PPM).round()
		var origin:Vector2=at-Vector2(64,41 if d.fixed else 48)*pix/PPM
		var tile:=Rect2(Vector2(f.facing_col(d.yaw),row)*CELL,CELL)
		var tint:=Color.WHITE if d.team==0 else Color(1.,.79,.69)
		if d.model==21+Bomber.C.BOMBER:
			Bomber.plane(c,at,d.era,d.yaw+PI*.25,Vector2(pix,pix*.5),tint.lerp(Color(.30,.21,.15),pose.w))
		else: c.draw_texture_rect_region(WINGS,Rect2(origin.round(),size),tile,tint.lerp(Color(.30,.21,.15),pose.w))
	if clock<d.start: return
	var scale:=maxf(1.25,z)
	for i in range(12,-1,-1):
		var time:=clock-i*(.06+.009*i)
		if time<d.start: continue
		var old:=fall_pose(f,d,time)
		if old.w<0.: continue
		var point:=fall_screen(f,old)
		if f.volume: ink.air(Vector2(old.x,old.y),old.z,point)
		var id:int=d.start+i+floori(clock*2.5)
		var offset:=Vector2(sin(id*2.16)*i*.16,-i*.55)*scale
		c.effects.stamp(ink,Fx.SOOT,id,point+offset,scale*(2.95+i*.43),.97-i*.067)
		if i<5: c.effects.stamp(ink,Fx.FIRE,id,point+offset,scale*(3.42-.42*i),1.-i*.15)

# Only the two world renderers are allowed to draw frozen last reports.
# The radar, selection panel and target acquisition use live tracks alone.
static func silhouettes(a:Dictionary) -> Array:
	if a.has("echoes") and not a.echoes.is_empty(): return a.planes+a.echoes
	return a.planes

# Release-time state only. The flare train does not continue following a
# turning (or no longer observed) aircraft.
static func flare_point(flare:Dictionary,i:int,t:float) -> Vector3:
	var spread:Vector2=Vector2.from_angle(flare.heading).orthogonal()*(1. if i%2 else -1.)
	var delay:=float(i/2)*.093
	var carry:=1.-exp(-t*1.92)
	var offset:Vector2=flare.velocity*(delay+.50*carry)+spread*(8.+i/2*7.)*carry
	return flare.origin+Vector3(offset.x,offset.y,-t*(9.+4.*t+i*1.5))

static func draw_decoys(c,ink,flare:Dictionary,clock:float,z:float):
	var f=c.field
	for i in 6:
		var elapsed:float=(clock-flare.tick)*.2-float(i/2)*.093
		if elapsed<0. or elapsed>=1.78: continue
		var power:=1.-smoothstep(.50,1.78,elapsed)
		var head:=flare_point(flare,i,elapsed)
		var at:=path_position(f,head)
		if not Rect2(Vector2.ZERO,Layout.FIELD).grow(90.).has_point(at): continue
		if f.volume: ink.air(Vector2(head.x,head.y),path_elevation(f,head),at)
		for n in 4:
			var age:=elapsed-.115*float(n+1)
			if age<=0.: break
			var tail:=path_position(f,flare_point(flare,i,age))
			c.effects.stamp(ink,Fx.STEAM,i+n,tail,z*(1.3+.43*n),power*(.46-.085*n))
		var rear:=path_position(f,flare_point(flare,i,maxf(0.,elapsed-.11)))
		ink.pixel_trace(rear,at,Color(1.,.46,.11,.85*power),maxf(1.,z*.88))
		c.effects.stamp(ink,Fx.FIRE,i+floori(clock*3.),at,z*1.75,power)
		c.effects.stamp(ink,Fx.FLASH,i,at,z*1.04,power)

static func draw(c):
	var field=c.field
	var frame:Dictionary=c.frame
	var a:Dictionary=frame.air
	var alpha:float=c.interp
	var t:=alpha if alpha>=0 else alpha+1.
	var clock:float=frame.tick+alpha-1.
	for j in frame.special:
		if frame.equipment[j]/8%21!=18: continue
		var pos:Vector2=frame.prev[j].lerp(frame.pos[j],t) if alpha>=0 else Vector2(frame.history[j].x,frame.history[j].y).lerp(frame.prev[j],t)
		var angles:Vector3=frame.motion[j]
		var heading:=lerp_angle(angles.x,angles.y,t) if alpha>=0 else lerp_angle(frame.history[j].z,angles.x,t)
		var h:Vector3=frame.special[j]
		var alt:=lerpf(h.y,h.z,t) if alpha>=0 else lerpf(h.x,h.y,t)
		var rotor:=floori(clock*(3.25 if alt>3. else .53)+frame.squads[j])&7
		paint(c,pos,alt,heading,rotor,frame.hp[j],frame.sprites[j]>=576,false,clock)
	for p in silhouettes(a):
		var pos:Vector2=p.prev.lerp(p.pos,t) if alpha>=0 else p.before.lerp(p.prev,t)
		var heading:=lerp_angle(p.from,p.heading,t) if alpha>=0 else lerp_angle(p.old,p.from,t)
		var bank:=lerpf(p.old_bank,p.bank,t) if alpha>=0 else lerpf(p.last_bank,p.old_bank,t)
		var alt:=lerpf(p.old_alt,p.alt,t) if alpha>=0 else lerpf(p.last_alt,p.old_alt,t)
		var row:int=8+5*(p.era*3+mini(2,p.kind))+2+clampi(roundi(bank/.522),-2,2)
		paint(c,pos,alt,heading,row,p.hp,p.team==1,c.air_mode and c.air_panel.selected==p.flight,clock,p.era if p.kind==Bomber.C.BOMBER else -1)
	var ink=field.volume.particles if field.volume else c
	var z:=clampf(field.scale_factor,.78,6.2)
	for d in a.get("falls",[]): draw_fall(c,ink,d,clock,z)
	for flare in a.get("decoys",[]): draw_decoys(c,ink,flare,clock,z)
	for salvo in a.get("flak",[]):
		draw_flak(c,ink,salvo,clock,z)
	for r in a.rounds:
		if r[8]>=0 and clock>=r[8]: continue
		var latest:bool=alpha>=0 or (r[8]>=0 and frame.tick>r[8])
		var dot:Vector3=r[3].lerp(r[4],t) if latest else r[5].lerp(r[3],t)
		var at:=path_position(field,dot)
		if field.volume: ink.air(Vector2(dot.x,dot.y),path_elevation(field,dot),at)
		var path:PackedVector3Array=r[2]
		var count:=path.size()-(0 if latest else 1)
		var v:=path_position(field,r[7]).direction_to(at)
		if r.size()>9 and r[9]:
			# Falling stores have a short metal body, never a rocket plume.
			ink.pixel_trace(at-v*2.6*z,at+v*1.6*z,Color("181f23"),maxf(2.,1.58*z))
			ink.pixel_trace(at-v*1.9*z,at+v*.6*z,Color("bac0aa"),maxf(1.,z*.72))
			continue
		for j in range(1,mini(6,count)):
			var rear:=path_position(field,path[count-1-j])
			var front:=at if j==1 else path_position(field,path[count-j])
			ink.pixel_trace(rear,front,Color(.95,.93,.82,.51-j*.078),clampf(z,1.,3.))
			if j<4: c.effects.stamp(ink,Fx.STEAM,j,rear,z*(1.11+.46*j),.42-.077*j)
		c.effects.stamp(ink,Fx.FIRE,int(clock),at-v*2.*z,z*1.84)
		ink.pixel_trace(at-v*1.7*z,at+v*1.3*z,Color("fff5c1"),maxf(1.,z*.85))
	for event in a.effects:
		var age:float=(clock-event[2])*.2
		if age<0. or age>.96: continue
		var at:=path_position(field,event[0])
		if field.volume: ink.air(Vector2(event[0].x,event[0].y),path_elevation(field,event[0]),at)
		var radius:float=event[1]*z*4.15
		c.effects.stamp(ink,Fx.SOOT,event[2],at-Vector2(0,age*radius),radius*(.77+age),.82-age*.79)
		if age<.42:
			c.effects.stamp(ink,Fx.FIRE if event[3] else Fx.SPARK,event[2],at,radius*(.93+age),1.-age*1.91)
			if age<.18: c.effects.stamp(ink,Fx.FLASH,event[2],at,radius*.77)
