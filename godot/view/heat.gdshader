shader_type canvas_item;
render_mode unshaded,blend_add;
uniform float seconds;
varying flat vec4 pulse;
void vertex(){ pulse=INSTANCE_CUSTOM; }
void fragment(){
	vec2 d=2.*UV-1.;
	float r2=dot(d,d);
	float x=max(0.,1.-r2);
	float f=x*x/(1.+4.1*r2);
	float flicker=.87+.09*sin(seconds*16.8+pulse.w)+.04*sin(seconds*41.5+pulse.w);
	float a=clamp((pulse.y*.2-seconds)*1.78,.0,1.);
	float v=clamp(f*pulse.x*a*flicker,.0,1.);
	COLOR=vec4(v,v*v,v*v*v,1.);
}
