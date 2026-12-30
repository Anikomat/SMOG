// Fixed in world space under the units, fog and control overlay.
#include "res://view/crater.gdshaderinc"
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
vec3 crater_color(vec3 c,vec2 p,vec3 site){
	if(site.z<.1)return c;
	vec2 d=(p-site.xy)/site.z;
	float r=length(d);
	if(r>1.65)return c;
	// Anchor the debris in world space so nearby strikes do not repeat
	// identical noise and touching rims share their surface texture.
	vec2 soil_cell=p/site.z;
	float ash_coarse=ash_noise(soil_cell*6.);
	float ash_fine=ash_noise(soil_cell*56.);
	float ash_grit=ash_noise(soil_cell*192.);
	vec2 ash_radial=d/max(.002,r);
	float ash_cut=ash_noise(ash_radial*39.+d*3.);
	float w=r+.11*(ash_coarse-.5)+.07*(ash_fine-.5)+.055*(ash_cut-.5);
	float ash_ridge=smoothstep(.70,.89,w)*(1.-smoothstep(.89,1.10,w));
	float ash_detail=(ash_coarse+ash_fine+ash_grit*.6+ash_cut*.45)*.41;
	float ash_light=dot(ash_radial,normalize(vec2(.25,.15)-sun_axis()));
	float inner=smoothstep(.08,.42,w)*(1.-smoothstep(.66,.90,w));
	float strata=floor((w+.023*ash_fine+.011*ash_grit)*19.)/19.;
	float ash_shade=.061+.105*ash_detail+.155*strata+inner*(.03+.16*ash_light);
	ash_shade+=ash_ridge*(.075+.09*ash_detail-.115*ash_light);
	vec3 ash_stone=vec3(1.,.86,.73)*max(.045,ash_shade)*(.60+ash_detail*.65);
	vec3 ash_dust=mix(ash_stone,c*.28+vec3(.038,.024,.015),smoothstep(.92,1.18,w));
	return mix(c,ash_dust,1.-smoothstep(1.07,1.32+ash_cut*.28,w));
}
vec3 scar_color(vec3 c,vec2 p){
	ivec2 k=clamp(ivec2(floor(p/crater_pitch+.5)),ivec2(0),textureSize(crater_map,0)-ivec2(1));
	vec3 site=texelFetch(crater_map,k,0).gba;
	site.xy+=vec2(k)*crater_pitch;
	return crater_color(c,p,site);
}
