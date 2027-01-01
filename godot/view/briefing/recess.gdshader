shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;

void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}

// Perspective equivalent of volume/contact_shade.gdshader. Hardware depth
// varies linearly across a plane. Convert local differences to pixel units
// at the centre sample before comparing the opposed taps.
void fragment(){
	float depth=textureLod(depth_map,SCREEN_UV,0.).r;
	float z_ndc=mix(CLIP_SPACE_FAR,1.,depth);
	float inv_z=INV_PROJECTION_MATRIX[2].w*z_ndc+INV_PROJECTION_MATRIX[3].w;
	float focal=.5*PROJECTION_MATRIX[1].y*VIEWPORT_SIZE.y;
	float scale=focal*abs(INV_PROJECTION_MATRIX[2].w)*(1.-CLIP_SPACE_FAR)/max(inv_z,.001);
	float radius=clamp(.012*inv_z*focal,1.5,8.);
	float amount=0.;
	for(int i=0;i<2;i++){
		vec2 ray=vec2(1.,0.);
		for(int j=0;j<4;j++){
			vec2 delta=ray*radius/VIEWPORT_SIZE;
			vec2 taps=vec2(textureLod(depth_map,SCREEN_UV+delta,0.).r,
			               textureLod(depth_map,SCREEN_UV-delta,0.).r);
			vec2 h=(taps-depth)*scale/radius;
			float bend=min(h.x,6.)+min(h.y,6.);
			float shade=smoothstep(.32,3.7,bend)*(1.-smoothstep(7.,22.,max(h.x,h.y)));
			amount+=shade*(i==0?.112:.065);
			ray=vec2(ray.x-ray.y,ray.x+ray.y)*.70710678;
		}
		radius*=3.1;
	}
	ALBEDO=OUTPUT_IS_SRGB?vec3(.032,.052,.078):vec3(.001,.002,.005);
	ALPHA=depth>0.?min(.55,amount):0.;
}
