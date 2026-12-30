// Fixed in world space under the units, fog and control overlay.
uniform vec3 blast_scar=vec3(0.);
float ash_rand(vec2 p) {
	vec3 a=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	a+=dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
float ash_noise(vec2 p){
	vec2 a=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(ash_rand(a),ash_rand(a+vec2(1,0)),f.x),mix(ash_rand(a+vec2(0,1)),ash_rand(a+1.),f.x),f.y);
}
vec3 scar_color(vec3 c,vec2 p){
	if(blast_scar.z<.1)return c;
	vec2 d=(p-blast_scar.xy)/blast_scar.z;
	float r=length(d);
	if(r>1.65)return c;
	float ash_coarse=ash_noise(d*6.);
	float ash_fine=ash_noise(d*56.);
	float ash_grit=ash_noise(d*192.);
	vec2 ash_radial=d/max(.002,r);
	float ash_cut=ash_noise(ash_radial*39.+d*3.);
	float w=r+.11*(ash_coarse-.5)+.07*(ash_fine-.5)+.055*(ash_cut-.5);
	float ash_ridge=smoothstep(.30,.51,w)*(1.-smoothstep(.51,.67,w));
	float ash_detail=(ash_coarse+ash_fine+ash_grit*.6+ash_cut*.45)*.41;
	float ash_light=dot(ash_radial,vec2(.65,-.76));
	float ash_shade=.063+.095*ash_detail+.09*ash_light*smoothstep(.09,.54,w);
	ash_shade+=ash_ridge*(.15+.12*ash_detail-.16*ash_light)+.06*smoothstep(.50,1.0,w);
	vec3 ash_stone=vec3(1.,.87,.78)*max(.06,ash_shade)*(.52+ash_detail*.56);
	vec3 ash_dust=mix(ash_stone,c*.42+vec3(.056,.032,.013),smoothstep(.49,.87,w));
	return mix(c,ash_dust,1.-smoothstep(.64,1.19+ash_cut*.42,w));
}
