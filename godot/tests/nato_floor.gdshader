shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
uniform vec2 shade_size;
uniform bool airborne;
varying vec2 plane;
void vertex(){
	plane=VERTEX.xz;
}
float stroke(float d,float width){
	float aa=max(.0001,fwidth(d));
	return 1.-smoothstep(width-aa*.42,width+aa*.58,abs(d));
}
void fragment(){
	vec2 p=plane;
	float r=length(p);
	float glow=1.-smoothstep(.14,1.62,r);
	vec3 c=mix(vec3(.073,.112,.119),vec3(.243,.311,.313),glow);
	vec2 grid=abs(fract(p*10.+.5)-.5);
	float fade=1.-smoothstep(.64,1.42,r);
	float line=min(grid.x,grid.y);
	float disk=1.-smoothstep(.571,.575,r);
	c+=vec3(.019,.023,.024)*disk;
	c+=vec3(.069,.087,.08)*stroke(line,.0042)*fade*(1.-disk*.66);
	float a=atan(p.y,p.x);
	float marks=step(.67,fract((a+3.141593)*11.459156))*step(.535,r)*step(r,.554);
	float arc=stroke(r-.573,.0013)+stroke(r-.559,.00074)*.54+marks*.32;
	c+=vec3(.217,.233,.194)*arc*.62;
	vec2 ellipse=p/(shade_size*.39+vec2(.016));
	float contact=exp(-dot(ellipse,ellipse)*1.18);
	c*=1.-contact*(airborne?.196:.49);
	c*=.966+.039*fract(sin(dot(floor(p*526.),vec2(28.7,88.4)))*4587.5);
	ALBEDO=OUTPUT_IS_SRGB?c:pow(c,vec3(2.2));
	EMISSION=ALBEDO*.503;
}
void light(){
	DIFFUSE_LIGHT+=ALBEDO*.497*ATTENUATION;
}
