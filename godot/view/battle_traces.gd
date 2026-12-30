extends RefCounted
# Render-only road scars. All persistent gameplay effects live in battlefield.gd.
const Hex=preload("res://sim/hex_grid.gd")
const Sim=preload("res://sim/battlefield.gd")
const MAX_TRACKS:=1960
const WINGS=preload("res://assets/air_wings.png")
var field
var road:MultiMeshInstance2D
var scars:MultiMeshInstance2D
var hulks:MultiMeshInstance2D
var crashes:MultiMeshInstance2D
var columns:MultiMeshInstance2D
var particles
var lamps:MultiMeshInstance2D
var dust:MultiMeshInstance2D
var light_view:=SubViewport.new()
var surfaces:=[]
var responses:=[]
var cursor:=0
var last_roll:={}
var last_tick:=-1
var last_marks:=-1
var remembered:={}
var known_hulks:={}
var pending_marks:={}
var pending_hulks:={}
var on:=false
var secondary:=[]
var hotlights:=[]
var changed:=false
var shot_tick:=-1
var origin:=Vector2.ZERO
var zoom:=0.

func batch(parent:Node,shader:Shader,size:int,tex:Texture2D=null) -> MultiMeshInstance2D:
	var node:=MultiMeshInstance2D.new()
	var table:=MultiMesh.new()
	table.transform_format=MultiMesh.TRANSFORM_2D
	table.use_custom_data=true
	table.mesh=field.landscape.quad
	table.instance_count=size
	table.visible_instance_count=0
	node.multimesh=table
	node.material=ShaderMaterial.new()
	node.material.shader=shader
	node.texture=tex
	node.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	parent.add_child(node)
	if parent!=light_view: surfaces.append(node)
	return node

func setup(f):
	field=f
	var land=field.landscape
	var surface:Node=field.volume.ink if field.volume else land
	road=batch(surface,preload("res://view/scars.gdshader"),MAX_TRACKS)
	road.material.set_shader_parameter("tracks",true)
	scars=batch(surface,preload("res://view/scars.gdshader"),Sim.MAX_SCARS)
	if not field.volume:
		hulks=batch(land,preload("res://view/units.gdshader"),Sim.MAX_HULKS,field.batch.texture)
		hulks.material=field.batch.material.duplicate()
		hulks.material.set_shader_parameter("wreck_pass",true)
		crashes=batch(land,preload("res://view/air_wreck.gdshader"),Sim.MAX_HULKS,WINGS)
	if field.volume:
		particles=field.volume.particles
		land.materials.append(particles.fire.node.material_override)
		land.materials.append(particles.dust.node.material_override)
	else:
		columns=batch(field,preload("res://view/burning.gdshader"),Sim.MAX_FIRES)
		dust=batch(field,preload("res://view/collapse.gdshader"),96)
	for node in surfaces:
		land.materials.append(node.material)
	for node in [road,scars,hulks,crashes]:
		if node: land.camera_materials.append(node.material)
	light_view.size=Vector2i(field.SIZE*.25)
	light_view.disable_3d=true
	light_view.world_2d=World2D.new()
	light_view.transparent_bg=true
	light_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if field.volume: field.volume.window.add_child(light_view)
	else: land.add_child(light_view)
	lamps=batch(light_view,preload("res://view/heat.gdshader"),Sim.MAX_FIRES+48)

func bind_lighting():
	if field.volume:
		responses=[field.land,field.volume.moving,field.volume.structures]
	else: responses=[field.land,hulks.material,field.batch.material,crashes.material]
	for sheet in field.landscape.sheets:
		if sheet.material.get_shader_parameter("pass_id")==0: responses.append(sheet.material)
	for mat in responses: mat.set_shader_parameter("heat_map",light_view.get_texture())

func reframe():
	origin=field.ground.position
	zoom=field.scale_factor
	for node in surfaces:
		node.position=origin
		node.scale=Vector2.ONE*zoom
	lamps.position=origin*.25
	lamps.scale=Vector2.ONE*zoom*.25
	road.visible=zoom>=1.6 and field.landscape.enhanced
	if particles:
		particles.fire.node.visible=zoom>=.49
		particles.dust.node.visible=zoom>=1.1
	else:
		columns.visible=zoom>=.49
		dust.visible=zoom>=1.1
	scars.visible=zoom>=.65
	if not field.volume:
		hulks.visible=zoom>=.52
		crashes.visible=zoom>=.52

func reset():
	remembered.clear()
	known_hulks.clear()
	pending_marks.clear()
	pending_hulks.clear()
	hotlights.clear()
	last_roll.clear()
	secondary.clear()
	last_marks=-1
	cursor=0
	for node in surfaces: node.multimesh.visible_instance_count=0
	changed=true

func stamp(p:Vector2) -> Vector2:
	return Vector2(p.x-p.y,(p.x+p.y)*.5) if field.volume else field.project(p)

func roll(frame:Dictionary):
	# Long, continuous strokes, capped by a reusable circular buffer. One
	# sample per vehicle every few metres; no trails through unseen territory.
	if not field.landscape.enhanced or zoom<1.2: return
	var now:int=frame.tick
	var table:=road.multimesh
	var used:=table.visible_instance_count
	for i in frame.pos.size():
		if frame.members[i]>=0: continue
		var id:int=frame.squads[i]
		var base:int=(frame.equipment[i]/8)%21
		if base==18: continue
		var p:Vector2=frame.pos[i]
		var last:Vector3=last_roll.get(id,Vector3(p.x,p.y,-100.))
		var start:=Vector2(last.x,last.y)
		var d:=p.distance_to(start)
		if d<1.45 and now-last.z<6: continue
		last_roll[id]=Vector3(p.x,p.y,now)
		if d<.16 or d>11. or now-last.z>9: continue
		var mid:Vector2=(p+start)*.5
		if field.map.ground_type[field.map.index(mid)]==5: continue
		var at:=stamp(mid)
		var screen:Vector2=field.project(mid)*zoom+origin
		if not Rect2(-80,-80,1420,1060).has_point(screen): continue
		var tracked:=base in [1,2,4,9,10,11,14,15,16,19,20]
		var right:Vector2=start.direction_to(p).orthogonal()*(2.54 if tracked else 1.99)
		var across:=Vector2(right.x-right.y,(right.x+right.y)*.5)
		var along:Vector2=(stamp(p)-stamp(start))*1.065
		table.set_instance_transform_2d(cursor,Transform2D(along,across,at))
		table.set_instance_custom_data(cursor,Color(float(tracked),now,id%17,d))
		cursor=(cursor+1)%MAX_TRACKS
		used=mini(MAX_TRACKS,used+1)
	table.visible_instance_count=used
	if now%90==0:
		for id in last_roll.keys():
			if now-last_roll[id].z>12: last_roll.erase(id)

func announce(p:Vector2,kind:int,at:int,now:int):
	if now-at>6 or at<0: return
	if secondary.size()>=96: secondary.pop_front()
	secondary.append([p if particles else field.project(p),kind,at,now+10])

func sync_lists(env:Dictionary):
	var marks:Dictionary=env.marks
	if marks.revision!=last_marks:
		last_marks=marks.revision
		var valid:={}
		for m in marks.scars:
			var key:int=m.key
			valid[key]=true
			if not remembered.has(key): pending_marks[key]=m
		for key in remembered.keys():
			if not valid.has(key):
				remembered.erase(key)
				changed=true
		for key in pending_marks.keys():
			if not valid.has(key): pending_marks.erase(key)
		valid.clear()
		for m in marks.hulks:
			valid[m.key]=true
			if not known_hulks.has(m.key): pending_hulks[m.key]=m
		for key in known_hulks.keys():
			if not valid.has(key):
				known_hulks.erase(key)
				changed=true
		for key in pending_hulks.keys():
			if not valid.has(key): pending_hulks.erase(key)
	for key in pending_marks.keys():
		var m:Dictionary=pending_marks[key]
		if not field.landscape.visible_here(m.p): continue
		remembered[key]=m
		pending_marks.erase(key)
		changed=true
	for key in pending_hulks.keys():
		var m:Dictionary=pending_hulks[key]
		if not field.landscape.visible_here(m.p): continue
		known_hulks[key]=m
		pending_hulks.erase(key)
		changed=true
	if not changed: return
	changed=false
	var j:=0
	for m in remembered.values():
		var span:float=m.size_m
		var t:=Transform2D.IDENTITY.scaled(Vector2(1.414214,.707107)*span)
		t.origin=stamp(m.p)
		if not field.volume:
			# The flat fallback only has a height sampler. Fit the decal
			# to the two local tangents, including cross-slope shear.
			var dx:=Vector2(1.,-1.)*span*.3535534
			var dy:=Vector2(dx.x,dx.x)
			t.x=stamp(m.p+dx)-stamp(m.p-dx)
			t.y=stamp(m.p+dy)-stamp(m.p-dy)
			t.y.y=maxf(.14*span,t.y.y)
		scars.multimesh.set_instance_transform_2d(j,t)
		scars.multimesh.set_instance_custom_data(j,Color(m.type,m.born,m.style,span))
		j+=1
	scars.multimesh.visible_instance_count=j
	if field.volume:
		field.volume.actors.wreck_dirty=true
		field.volume.ink.render_target_update_mode=SubViewport.UPDATE_ONCE
		return
	j=0
	var jets:=0
	for m in known_hulks.values():
		var p:Vector2=m.p
		var at:Vector2=field.project(p)
		var angle:int=field.facing_col(m.yaw)
		var id:int=m.model
		if id==18 or id>=21:
			var fixed:=id>=21
			var span:Vector2=Vector2(128,76)*field.METRE/4.32
			var pitch:=41. if fixed else 48.
			var t:=Transform2D.IDENTITY.scaled(span)
			t.origin=at+Vector2(0.,(38.-pitch)*span.y/76.)
			var row:int=8+(3*m.era+id-21)*5+2 if fixed else m.variant
			crashes.multimesh.set_instance_transform_2d(jets,t)
			crashes.multimesh.set_instance_custom_data(jets,Color(angle,row,m.variant,0.))
			jets+=1
			continue
		var tr:=Transform2D.IDENTITY.scaled(Vector2.ONE*field.HULL_SPAN*field.METRE)
		tr.origin=at-Vector2(0.,1.5*field.METRE)
		var gen:int=[1,0,2][m.era]
		var pose:int=angle+32*(32 if id==19 else (36+4*m.era if id==20 else 0))
		var row:int=(1 if id>=19 else id)+18*m.team+36*field.facing_col(m.turret)
		hulks.multimesh.set_instance_transform_2d(j,tr)
		hulks.multimesh.set_instance_custom_data(j,Color(pose,row,4.*gen,(p.x+p.y)*.5))
		j+=1
	hulks.multimesh.visible_instance_count=j
	crashes.multimesh.visible_instance_count=jets

func lamp(idx:int,p:Vector2,r:float,power:float,until:float,phase:float):
	var t:=Transform2D.IDENTITY.scaled(Vector2(r,r*.79))
	t.origin=p
	lamps.multimesh.set_instance_transform_2d(idx,t)
	lamps.multimesh.set_instance_custom_data(idx,Color(power,until,0.,phase))

func sources(env:Dictionary,frame:Dictionary):
	var count:=0
	var k:=0
	var tick:int=frame.tick
	if particles:
		particles.fire.count=0
		particles.dust.count=0
	for fire in env.burning:
		if not field.landscape.visible_here(fire.p): continue
		var p:Vector2=field.project(fire.p)
		# This seed belongs to the original impact. Rebuilding visible
		# batches, scrolling away or changing zoom never re-rolls a fire.
		var wreck:Dictionary=known_hulks.get(-fire.key,{}) if fire.key<0 else {}
		var seed_id:=posmod(int(fire.key)*73+int(fire.born)*17,251)
		var kind:=int(wreck.get("variant",seed_id%4))
		var size:float=[.92,1.09,1.22,.81][kind]
		var r:float=18.*fire.power*size*(.88+.023*(seed_id%12))
		var info:=Color(fire.born,fire.end,fire.until,seed_id*4+kind)
		if particles: particles.column(particles.fire,fire.p,r,info)
		else:
			var t:=Transform2D.IDENTITY.scaled(Vector2.ONE*r)
			t.origin=p-Vector2(0.,r*.39)
			columns.multimesh.set_instance_transform_2d(count,t)
			columns.multimesh.set_instance_custom_data(count,info)
		count+=1
		if tick<=fire.end+1:
			var age:float=clampf(float(tick-fire.born)/maxi(1,fire.end-fire.born),0.,1.)
			var fuel:float=[.67,.27,.88,.115][kind]
			var warmth:float=fuel*(1.-.68*smoothstep(.33,.95,age))
			lamp(k,p,r*(.76+fuel*.65),warmth*fire.power,fire.end,seed_id)
			k+=1
	if particles: particles.fire.flush()
	else: columns.multimesh.visible_instance_count=count
	if shot_tick!=tick:
		shot_tick=tick
		for shot in frame.shots:
			if shot[2] in ["rifle","mg","hmg"]: continue
			if not field.landscape.visible_here(shot[0]): continue
			if hotlights.size()>=48: hotlights.pop_front()
			hotlights.append([field.project(shot[0]),tick,shot[2]=="shell"])
	while not hotlights.is_empty() and tick-hotlights[0][1]>3: hotlights.pop_front()
	for flash in hotlights:
		lamp(k,flash[0],19. if flash[2] else 10.,1.7,flash[1]+.35,k)
		k+=1
	lamps.multimesh.visible_instance_count=k
	var live:bool=k>0 and field.landscape.enhanced and zoom>.52
	if live!=on:
		on=live
		for mat in responses: mat.set_shader_parameter("lit_fires",on)
		light_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	while not secondary.is_empty() and tick>secondary[0][3]: secondary.pop_front()
	var n:=0
	for m in secondary:
		var span:=19. if m[1]==1 else 12.
		var info:=Color(m[1],m[2],float(n),0.)
		if particles: particles.column(particles.dust,m[0],span,info)
		else:
			var tf:=Transform2D.IDENTITY.scaled(Vector2(span,span*.88))
			tf.origin=m[0]-Vector2(0.,span*.22)
			dust.multimesh.set_instance_transform_2d(n,tf)
			dust.multimesh.set_instance_custom_data(n,info)
		n+=1
	if particles: particles.dust.flush()
	else: dust.multimesh.visible_instance_count=n

func present(frame:Dictionary,env:Dictionary,clock:float):
	if frame.tick<last_tick: reset()
	if frame.tick!=last_tick:
		roll(frame)
		last_tick=frame.tick
	sync_lists(env)
	sources(env,frame)
	if on: lamps.material.set_shader_parameter("seconds",clock)
