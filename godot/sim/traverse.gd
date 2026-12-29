extends RefCounted
# Gameplay degrees / simulation second. Rows use the art slot, not the
# era-expanded purchase index. The second speed is relative to the hull.
# A negative traverse arc means a continuously rotating mount.
const DRIVE:=[
#    hull, ring, arc, settling ticks after a slew
	[132,  0,   0,0], # rifle
	[ 46, 48,  -1,1], # BMP-2
	[ 36, 28,  -1,1], # T-72
	[ 62, 54,  -1,1], # BRDM
	[ 30, 17,  -1,2], # 2S3
	[ 42,  0,   0,0], # Ural
	[124,  0,   0,0], # support infantry
	[108,  0,   0,0], # missile team
	[ 51, 42,  -1,1], # BTR
	[ 48, 45,  -1,1], # BMP-3
	[ 29, 20,  -1,2], # T-62
	[ 42, 34,  -1,1], # T-80
	[ 52, 40,  -1,1], # BRM
	[ 37, 26,  -1,1], # PT-76
	[ 34, 21,  -1,2], # 2S1
	[ 23, 11,11.25,2], # 2S7, narrow rear carriage
	[ 41,  0,   0,0], # MT-LB supply
	[ 44,  0,   0,0], # ZiL
	[ 54,  0,   0,0], # helicopter points its nose
	[ 44, 88,  -1,0], # anti-aircraft gun
	[ 37, 60,  -1,0]  # SAM
]
# Minimum radius in world units at low speed for wheeled chassis.
# Tracked vehicles may pivot, rolling turns still have a minimum radius.
const WHEEL_RADIUS:={3:2.45,5:3.75,8:3.05,17:3.5,20:3.65}
const CONE:={"cannon":1.8,"light":2.1,"shell":1.6,"auto":3.4,"hmg":4.5,
	"mg":5.,"rifle":6.,"missile":2.,"rocket":3.}

static func configure(models:Array,dt:float):
	for model in models:
		var profile:Array=DRIVE[model.id]
		var era:int=model.era
		# The launcher slot changes from the Osa wheels to the Tor tracks.
		model.wheel_radius=0. if model.id==20 and era==2 else WHEEL_RADIUS.get(model.id,0.)
		model.hull_step=deg_to_rad(float(profile[0]))*dt*(1. if model.k==0 else [.92,1.,1.06][era])
		model.ring_step=deg_to_rad(float(profile[1]))*dt*[.82,1.,1.16][era]
		model.yaw_arc=deg_to_rad(float(profile[2])) if profile[2]>=0 else PI
		model.settle=int(profile[3])+(1 if era==0 and profile[3]>0 else 0)
		for w in model.weapons:
			var cone:float=CONE[w.kind]
			if w.get("air_only",false): cone=5. if w.kind=="missile" else 6.
			elif model.id==18: cone=6.
			w.cone=deg_to_rad(cone)
