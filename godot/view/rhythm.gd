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

# Both the live renderer and the first ragdoll step use this phase.
static func foot_pose(moving:bool,backward:bool,elapsed:float,progress:float,braced:bool,alert:bool,kit:int,display_seconds:float,cycle:float) -> int:
	if moving:
		var fire:=elapsed>=-.12 and elapsed<.56
		if fire and backward: progress=-progress
		return (16 if fire else 4)+posmod(floori(progress*12./cycle),12)
	if braced or kit==3:
		return 28 if elapsed>=0. and elapsed<.12 else (31 if elapsed>.42 and elapsed<.94 else 3)
	if elapsed>=0. and elapsed<.115: return 2
	if alert or (elapsed>=-.17 and elapsed<1.12): return 1
	if elapsed<1.33: return 29
	return 30 if fposmod(display_seconds+progress,5.6)>4.25 else 0
