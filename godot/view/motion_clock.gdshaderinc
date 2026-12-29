// Same time map as Rhythm.phase. Both key and interpolated positions must
// include the first-step wait, including projected contact shadows.
vec2 motion_phases(vec2 pair_time,float wait_time){
	return max(pair_time-vec2(wait_time),vec2(0.))/(1.-wait_time);
}
