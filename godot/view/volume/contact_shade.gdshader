shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

// The orthographic reverse-Z buffer is linear. Opposed taps cancel planar
// slopes, keeping asphalt flat while seating tyres, walls and treelines.
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform float depth_span;
uniform float pixels_per_unit;

void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}

float recess(vec2 samples,float center,float radius){
	vec2 h=(samples-center)*depth_span*pixels_per_unit/radius;
	float bend=max(0.,min(h.x,6.)+min(h.y,6.));
	return smoothstep(.32,3.7,bend)*(1.-smoothstep(7.,22.,max(h.x,h.y)));
}

void fragment(){
	float depth=textureLod(depth_map,SCREEN_UV,0.).r;
	float amount=0.;
	float radius=clamp(pixels_per_unit*.26,1.,8.);
	for(int i=0;i<2;i++){
		vec2 step_uv=vec2(radius)/VIEWPORT_SIZE;
		float shadow=0.;
		vec2 ray=vec2(1.,0.);
		// GLES declares the special depth sampler after helper functions.
		for(int j=0;j<4;j++){
			vec2 delta=step_uv*ray;
			vec2 taps=vec2(textureLod(depth_map,SCREEN_UV+delta,0.).r,
			               textureLod(depth_map,SCREEN_UV-delta,0.).r);
			shadow+=recess(taps,depth,radius);
			ray=vec2(ray.x-ray.y,ray.x+ray.y)*.70710678;
		}
		amount+=shadow*(i==0?.118:.074);
		radius*=3.1;
	}
	ALBEDO=OUTPUT_IS_SRGB?vec3(.032,.052,.078):vec3(.001,.002,.005);
	ALPHA=depth>0.?min(.58,amount)*smoothstep(1.25,5.,pixels_per_unit):0.;
}
