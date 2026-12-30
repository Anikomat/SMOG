shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

varying flat vec3 plume;
varying vec3 local;
void vertex() {
	plume = INSTANCE_CUSTOM.rgb;
	local = VERTEX;
	VERTEX *= 1. + .09 * sin(VERTEX.x * 11.8 + VERTEX.y * 5.4 + VERTEX.z * 8.5);
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.);
	vec2 grid = VIEWPORT_SIZE * .25;
	clip.xy = floor(clip.xy * grid + .5) / grid;
	POSITION = clip;
}

void fragment(){
	// Screen door transparency keeps overlapping facets depth-tested.
	ivec2 tile = ivec2(floor(FRAGCOORD.xy / 2.)) % 4;
	int bayer[16] = int[16](0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5);
	float grain = (float(bayer[tile.x + 4*tile.y])+.5)/16.;
	if (plume.b < grain) discard;
	float light = dot(NORMAL,normalize(vec3(-.54,.8,.45)));
	vec3 cells = floor(local * 10.);
	float fleck = fract(sin(dot(cells,vec3(17.1,33.2,9.7)))*1387.32)-.5;
	float shade = clamp(.6*plume.g+.38*light+.14+(grain-.5)*.04+fleck*.092,0.,1.);
	shade = floor(shade*8.+.5)/8.;
	vec3 ash = mix(vec3(.105,.098,.13),vec3(.44,.405,.39),smoothstep(.02,.64,shade));
	ash = mix(ash,vec3(.94,.875,.76),smoothstep(.54,1.,shade));
	float fire = clamp(plume.r*(.75+.62*shade)+fleck*.035,0.,1.);
	vec3 glow = mix(vec3(.44,.115,.055),vec3(1.,.43,.075),smoothstep(.22,.67,fire));
	glow = mix(glow,vec3(1.,.97,.74),smoothstep(.63,.99,fire));
	vec3 color = mix(ash,glow,smoothstep(.19,.62,fire));
	ALBEDO = OUTPUT_IS_SRGB ? color : pow(color,vec3(2.2));
}
