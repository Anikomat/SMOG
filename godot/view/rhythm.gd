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
