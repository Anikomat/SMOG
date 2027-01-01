shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;
#include "res://view/volume/pixel.gdshaderinc"

// The battlefield's solid.gdshader also handles unit animation, fog of war
// and weather. Only the facet, pigment and diffuse rules apply indoors.
uniform vec3 pigment = vec3(1.);
uniform sampler2D stock : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool textured;
uniform bool photograph;
varying vec3 local;

void vertex(){
	local=VERTEX;
}
void fragment(){
	vec3 n=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if(dot(n,VIEW)<0.)n=-n;
	NORMAL=n;
	vec3 up=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	vec3 c=pigment;
	if(textured){
		c=texture(stock,UV).rgb;
		if(!OUTPUT_IS_SRGB)c=pow(c,vec3(1./2.2));
	}
	if(photograph){
		c=mix(c,vec3(tone(c)),.18)*.89+.022;
	}else{
		c*=COLOR.rgb;
		vec2 grain=floor((local.xz+local.y*vec2(.36,.93))*95.);
		c+=.051*step(.914,up.y)*vec3(.98,.95,.8);
		c+=vec3(.035,.045,.05)*step(.25,up.y)*(1.-step(.91,up.y));
		c=stepped_paint(c,23.,.5+(checker(grain)-.5)*.42);
	}
	ALBEDO=OUTPUT_IS_SRGB?c:pow(max(c,vec3(0.)),vec3(2.2));
	vec3 bounce=vec3(.243,.303,.395);
	EMISSION=ALBEDO*(OUTPUT_IS_SRGB?bounce:pow(bounce,vec3(2.2)));
}
void light(){
	// Retain the room's spotlight cones and shadow maps.
	float diffuse=floor(clamp(dot(NORMAL,LIGHT),0.,1.)*4.+.5)*.25;
	DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*(.11+.89*diffuse)/PI;
}
