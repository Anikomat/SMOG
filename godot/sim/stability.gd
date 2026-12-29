extends RefCounted

# Local RTS balance data. Each mount has independent vertical and horizontal
# damping. The two channels attenuate different disturbances, not accuracy at rest.
enum { NONE, VERTICAL, DUAL, HAND, GUIDED, CARRIAGE, ROTOR, LAUNCHER }
const NAME:=["无稳定","垂直稳定","双向稳定","单兵","制导","炮架","机载","发射架"]
# Weapon sensitivity to translation, rough ground, hull turn, sight motion.
# Range, weapon accuracy, target movement and cover are applied separately.
const PROFILE:={
	"rifle":Vector4(.32,.28,.22,.20), "mg":Vector4(.23,.52,.42,.22),
	"hmg":Vector4(.16,.64,.55,.23), "auto":Vector4(.10,.70,.58,.22),
	"light":Vector4(.15,1.04,.86,.29), "cannon":Vector4(.11,.98,.93,.32),
	"rocket":Vector4(.85,.78,.63,.46), "missile":Vector4(1.70,1.62,.95,.48),
	"shell":Vector4(.26,.74,.60,.22)}
const SURFACE:=[1.,.39,1.32,1.12,1.56,1.34,.50]
# Indices are shared with the era catalogue, including fictional upgrades.
const MOUNTS:={
	1:[Vector2.ZERO,Vector2(.78,.70),Vector2(.85,.79)], # BMP
	2:[Vector2(.58,.49),Vector2(.75,.67),Vector2(.89,.85)],
	3:[Vector2.ZERO,Vector2.ZERO,Vector2(.49,0.)],
	8:[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],
	9:[Vector2.ZERO,Vector2(.81,.77),Vector2(.89,.86)],
	10:[Vector2(.37,.28),Vector2(.51,.43),Vector2(.65,.55)],
	11:[Vector2(.67,.60),Vector2(.83,.79),Vector2(.91,.88)],
	12:[Vector2.ZERO,Vector2.ZERO,Vector2(.78,.72)],
	13:[Vector2.ZERO,Vector2(.47,.36),Vector2(.58,.51)],
	19:[Vector2(.35,.42),Vector2(.50,.56),Vector2(.62,.70)]}

static func configure(units:Array,dt:float):
	for model in units:
		model.step_speed=maxf(.001,model.speed*dt)
		for j in model.weapons.size():
			var w:Dictionary=model.weapons[j]
			var id:int=model.id
			var mount:=Vector2.ZERO
			var mode:=NONE
			var costs:Vector4=PROFILE[w.kind]
			if model.k==0:
				mode=HAND
				if w.kind=="mg": costs=Vector4(.50,.42,.31,.28)
				if w.kind=="missile": mode=GUIDED
			elif id==20:
				mode=LAUNCHER
			elif id==18:
				mode=ROTOR
				costs=Vector4(.33,.13,.32,.18) if w.kind=="missile" else Vector4(.23,.21,.29,.21)
			elif w.indirect:
				mode=CARRIAGE
			elif w.kind=="missile":
				# A roof-mounted launcher does not inherit a coaxial gun's stabilizer.
				mode=GUIDED
				costs*= [1.18,1.,.77][model.era]
			else:
				if MOUNTS.has(id): mount=MOUNTS[id][model.era]
				if id in [2,11] and j==2: mount=Vector2.ZERO
				if mount.x>0.: mode=DUAL if mount.y>0. else VERTICAL
			w.mount=mode
			w.damping=mount
			w.sensitivity=Vector4(costs.x,costs.y*(1.-mount.x),costs.z*(1.-mount.y),costs.w*(1.-.50*mount.y))
			# Backwards-compatible comparison value, at cruise on a level field.
			if not w.indirect: w.moving=retention(w,Vector4(1,1,0,0),w.range*.5)

static func roughness(map,point:Vector2) -> float:
	return cell_roughness(map,map.index(point))

static func cell_roughness(map,cell:int) -> float:
	return minf(1.8,SURFACE[map.tiles[cell]]+.62*map.debris[cell])

# X speed, Y bounce, Z yaw disturbance. Update once per vehicle and tick.
# Actual displacement includes reverse travel, road speed and slowing for bends.
static func update(u,map):
	var speed:=minf(1.55,u.pos.distance_to(u.prev)/u.model.step_speed)
	var turn:=minf(1.,absf(angle_difference(u.turn_from,u.heading))/maxf(.001,u.model.hull_step))
	var old:Vector3=u.drive_load
	if speed<.001 and turn<.001 and old==Vector3.ZERO: return
	var ground:=.58 if u.aerial else (roughness(map,u.pos) if speed>.001 else 0.)
	var bounce:=maxf(speed*ground+.21*absf(speed-old.x),old.y*.51)
	var yaw:=maxf(turn*(.82+.28*speed),old.z*.44)
	u.drive_load=Vector3(speed if speed>.001 else 0.,bounce if bounce>.025 else 0.,yaw if yaw>.025 else 0.)

static func foot_load(model:Dictionary,pos:Vector2,prev:Vector2,before:Vector2,old_face:float,facing:float) -> Vector4:
	var step:float=model.step_speed
	var speed:=minf(1.48,pos.distance_to(prev)/step)
	var last:=minf(1.48,prev.distance_to(before)/step)
	var yaw:float=absf(angle_difference(old_face,facing))/model.hull_step
	return Vector4(speed,maxf(speed,.38*last),0.,yaw)

static func vehicle_load(state:Vector3,gun_from:float,gun_yaw:float) -> Vector4:
	var sight:=minf(1.35,absf(angle_difference(gun_from,gun_yaw))/.21)
	return Vector4(state.x,state.y,state.z,sight)

static func load_at(u,person:=-1) -> Vector4:
	if person>=0:
		var p=u.people
		return foot_load(u.model,p.pos[person],p.prev[person],p.before[person],p.old_face[person],p.facing[person])
	return vehicle_load(u.drive_load,u.gun_from,u.gun_yaw)

static func retention(w:Dictionary,load:Vector4,dist:float) -> float:
	var strain:float=load.dot(w.sensitivity)
	# The same disturbance is less significant at point-blank range.
	return 1./(1.+strain*(.62+.76*clampf(dist/w.range,0.,1.)))

static func spread_factor(retained:float) -> float:
	return 1.+1.1*(1.-retained)

static func target_factor(v,origin:Vector2,point:Vector2) -> float:
	var delta:Vector2=v.pos-v.prev
	if v.people.foot:
		var i:int=v.people.pos.find(point)
		if i>=0: delta=point-v.people.prev[i]
	if delta.length_squared()<.0001: return 1.
	var step:float=v.model.step_speed
	var cross:=absf(origin.direction_to(point).cross(delta))
	return 1.-minf(.28,(.065*delta.length()+.105*cross)/step)
