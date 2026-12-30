shader_type canvas_item;
render_mode unshaded;
// A grounded contact shadow for a body, or the darkened shoulder and small
// fragments under an abandoned car. Drawn in the ground pass below actors.
varying flat vec4 data;
void vertex(){
	data=INSTANCE_CUSTOM;
}
float noise_cell(vec2 q){
	vec2 t=fract(q*vec2(.1099,.11369)+data.z);
	return fract(dot(t,t.yx+vec2(17.8,41.9)));
}
void fragment(){
	vec2 p=2.*UV-1.;
	vec2 grain=floor(p*vec2(51.,25.));
	float n=noise_cell(grain);
	float cluster=noise_cell(floor(grain*.23));
	float d=length(p);
	if(data.x<.5){
		float contact=1.-smoothstep(.22,.96,d);
		COLOR=vec4(.035,.035,.042,(.49+.064*n)*contact*data.w);
	}else{
		float jagged=d+.083*(cluster-.48)+.163*(n-.52);
		float streak=abs(p.y+.071*sin(p.x*4.+data.z*5.));
		float dotting=step(.886,n)*step(.46,cluster)*(1.-smoothstep(.73,1.,d));
		float shadow=(1.-smoothstep(.44,.791,d))*.66;
		float soot=(1.-smoothstep(.37,.941,jagged))*(.35+.418*cluster);
		float tyre=1.-smoothstep(.016,.054,abs(streak-.382));
		tyre*=smoothstep(.16,.52,p.x)*(1.-smoothstep(.819,1.,p.x))*.51;
		vec3 oil=mix(vec3(.074,.069,.064),vec3(.14,.101,.076),cluster*data.y);
		vec3 flecks=mix(vec3(.065,.064,.055),vec3(.45,.367,.225),step(.96,n));
		COLOR=vec4(mix(oil,flecks,dotting),clamp(max(tyre,shadow+soot*.52)+dotting*.6,0.,.913));
	}
}
