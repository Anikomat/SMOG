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

// Coverage of a narrow stripe inside the footprint of a screen pixel.
// As a dash shrinks its total energy also shrinks, instead of turning grey.
float street_band(float d,float half_width,float aa){
	float k=paint_band(d,half_width,aa);
	float span=clamp((half_width+aa-abs(d))/(2.*aa),0.,min(1.,half_width/aa));
	return mix(span,k,smoothstep(.42,1.25,half_width/aa));
}

// A worn aggregate course with low-frequency binder variation. The wear
// texture stays in world space across adjoining road and crossing records.
vec3 asphalt(vec2 p,vec3 binder,vec3 fines,float pixels){
	vec3 dust=brush_sample(p+vec2(-15.2,9.),2.,13.,pixels);
	vec3 patch=brush_sample(vec2(p.y,-p.x),1.,7.3,pixels);
	return binder+pigment(fines,.77)+pigment(patch,.49)+pigment(dust,.34)+vec3(.024,.020,.017)*fines.b;
}

float rolling_wear(float center,float lane,float a,vec3 aggregate){
	// Twin tyre paths with soft polished edges and a quieter central strip.
	float tire=abs(center-min(.87,lane*.255)+.045*aggregate.r);
	return .024*street_band(tire,.24,max(.16,a))+.021*street_band(tire,.11,max(.075,a))+
		.014*street_band(center,.74,max(.55,a))+.024*street_band(center-lane*.5,.033,a);
}
