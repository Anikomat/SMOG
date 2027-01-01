extends RefCounted
# Presentation-only timings. The same stable key is used by the snapshot,
# muzzle, mounted weapon, and flak effect, even if the actor is culled.
static func sample(key:int) -> float:
	var x:=(key+41)*1103515245+12345
	return float(((x>>16)^x)&1023)/1024.

# Start within the presentation buffer just before the simulated shot.
# Reload times, projectile resolution and the simulation RNG are unchanged.
static func lead(key:int,tick:int) -> float:
	return .084*sample(key+37*tick)

# A single stagger at rest -> move. Both endpoints stay at their confirmed
# times, so stops, replays and changes of camera never accumulate a delay.
static func delay(key:int,tick:int) -> float:
	return .30*sample(key+tick*13+61)

static func phase(t:float,wait:float) -> float:
	return maxf(t-wait,0.)/(1.-wait)

static func stride(travel:float,key:int,cycle:float) -> float:
	# Small variation in gait per soldier. Never use a frame-based random
	# offset: marching, stopping, backing up and resuming must stay continuous.
	return travel*(.962+.076*sample(key+119))+cycle*sample(key)

const PHASES:=40
const KIT_POSES:=5*PHASES
const SILHOUETTES:=5

static func silhouette(kit:int,phase:int) -> int:
	if phase>=35: return 3
	if phase>=32 or phase in [3,28,31] or kit==3 and (phase<4 or phase>=28): return 2
	if phase>=4 and phase<28:
		var step:=posmod(phase-4,12)
		if step in [11,0,1]: return 1
		if step in [5,6,7]: return 4
	return 0

# Both the live renderer and the first ragdoll step use this phase.
# A signed simulation time survives pauses, visibility changes and cuts.
# The first interval brings a knee down, the last puts weight on the elbows.
static func foot_pose(moving:bool,backward:bool,elapsed:float,progress:float,braced:bool,alert:bool,kit:int,display_seconds:float,cycle:float,stance:=0.) -> int:
	if stance!=0.:
		var age:=display_seconds-absf(stance)
		if stance>0. and age>=0.:
			if age<.70: return 32+floori(age/.14)
			if elapsed>=0. and elapsed<.14: return 39
			return 38 if alert or (elapsed>=-.14 and elapsed<1.12) else 37
		if stance<0. and age<.75:
			if age<0.: return 38 if alert else 37
			return 36-floori(age/.15)
	if moving:
		var fire:=elapsed>=-.12 and elapsed<.56
		if backward: progress=-progress
		return (16 if fire else 4)+posmod(floori(progress*12./cycle),12)
	if braced or kit==3:
		return 28 if elapsed>=0. and elapsed<.12 else (31 if elapsed>.42 and elapsed<.94 else 3)
	if elapsed>=0. and elapsed<.115: return 2
	if alert or (elapsed>=-.17 and elapsed<1.12): return 1
	if elapsed<1.33: return 29
	return 30 if fposmod(display_seconds+progress,5.6)>4.25 else 0
