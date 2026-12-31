shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

// Orthographic reverse Z is linear on both renderers. A tilted plane runs
// through the ground under the camera centre. Tall silhouettes cross this
// plane at a different screen height than their streets do.
uniform sampler2D scene_color : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 lens; // far, far-near, focal distance, 1 / visible height
uniform float amount;

void vertex(){
	POSITION=vec4(VERTEX.xy,1.,1.);
}
void fragment(){
	float z=textureLod(depth_map,SCREEN_UV,0.).r;
	float axial=(lens.x-z*lens.y-lens.z)*lens.w;
	float band=SCREEN_UV.y-.505+.043*(SCREEN_UV.x-.5);
	float separation=abs(.62*band-.22*axial);
	// A central troop / roof remains readable even over a deep ravine.
	float blur=amount*smoothstep(.13,.50,separation)*smoothstep(.055,.29,abs(band));
	if(blur<.012 || z<=0.)discard;
	float radius=(.8+6.6*blur)/900.;
	vec2 step_uv=radius*vec2(VIEWPORT_SIZE.y/VIEWPORT_SIZE.x,1.);
	vec2 ray=vec2(1.,0.);
	mat2 spin=mat2(vec2(-.737369,.675490),vec2(-.675490,-.737369));
	vec3 sum=textureLod(scene_color,SCREEN_UV,0.).rgb;
	float weight=1.;
	for(int i=0;i<18;i++){
		ray=spin*ray;
		float r2=(float(i)+.5)/18.;
		vec2 uv=SCREEN_UV+step_uv*ray*sqrt(r2);
		float sample_z=textureLod(depth_map,uv,0.).r;
		// Keep foreground walls from spilling onto a sharply focused road.
		float dz=abs(sample_z-z)*lens.y*lens.w;
		float w=(1.-.46*r2)*(1.-.84*smoothstep(.07,.28,dz));
		sum+=textureLod(scene_color,uv,0.).rgb*w;
		weight+=w;
	}
	ALBEDO=sum/weight;
	ALPHA=smoothstep(0.,.42,blur);
}
