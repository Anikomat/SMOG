// Shared by the surface and the top faces of actual bridge decks.
uniform sampler2DArray brushes : filter_linear_mipmap,repeat_enable;
uniform bool grain_ready=false;
float ground_fade(float pixels){
	return (grain_ready && fine)?smoothstep(4.8,13.,pixels):0.;
}
float paint_band(float distance,float width,float aa){
	return 1.-smoothstep(width-aa,width+aa,abs(distance));
}
float cycle(float t,float cadence){
	return abs(mod(t+cadence*.5,cadence)-cadence*.5);
}
vec3 brush_sample(vec2 p,float layer,float rate,float pixels){
	// These mips follow the *rendered* resolution, including FSR/NIS.
	float lod=clamp(log2(max(rate*1.10/pixels,1.)),0.,9.);
	return textureLod(brushes,vec3(p*(rate/1024.),layer),lod).rgb-vec3(.501961);
}
vec3 pigment(vec3 brush,float gain){
	return brush.r*gain*vec3(.762,.742,.706)+brush.g*vec3(.45,.064,-.395);
}
