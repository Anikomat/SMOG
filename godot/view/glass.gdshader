shader_type canvas_item;

// The right rail already has its own scan mask. Never run a second
// display-pixel mask through the two-pixel portraits and category icons.
uniform bool scan_enabled=true;
uniform float rail_start = 1.;
void fragment(){
	if(!scan_enabled || UV.x>=rail_start) discard;
	vec2 v=abs(UV*2.-1.);
	vec2 falloff=v*v*v*v;
	float edge=max(falloff.x,falloff.y);
	float scan=1.-step(1.,mod(floor(FRAGCOORD.y),3.));
	COLOR=vec4(.003,.014,.027,.065*(falloff.x+falloff.y)+.095*scan*edge);
}
