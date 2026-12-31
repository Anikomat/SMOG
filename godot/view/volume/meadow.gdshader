shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://view/weather.gdshaderinc"
uniform sampler2D fog : filter_nearest, repeat_disable;
uniform vec2 period;
uniform float view_sign=1.;
uniform float zoom=1.;
varying vec2 ground_point;
varying vec2 projection;
varying float leaf_light;

void vertex(){
	vec3 origin=MODEL_MATRIX[3].xyz;
	vec3 at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	vec2 dir=breeze;
	float speed=length(dir);
	if(speed>.0001 && fine){
		dir/=speed;
		float speed_factor=smoothstep(0.,12.,speed);
		float wave=sin(dot(origin.xz,dir)*.19-seconds*(1.85+speed_factor*1.5));
		float flutter=sin(dot(origin.xz,vec2(-dir.y,dir.x))*2.7-seconds*4.1);
		// A steady lean with travelling gusts. A storm flattens the
		// tips farther than a clear day's breeze, roots stay anchored.
		float bend=min(speed*.65,1.)*(.088+.16*speed_factor);
		float gust=(.35+wave*.49+flutter*.16)*bend*UV.x*UV.x;
		vec3 shift=vec3(dir.x,0.,dir.y)*gust;
		// Convert world wind into the instance's rotated local frame.
		mat3 frame=mat3(MODEL_MATRIX);
		VERTEX+=vec3(dot(shift,frame[0]),dot(shift,frame[1]),dot(shift,frame[2]))/
			max(dot(frame[0],frame[0]),.001);
	}
	// Tiny plants appear gradually as the camera reaches ground detail.
	float size_fade=smoothstep(8.,13.,zoom);
	VERTEX*=size_fade;
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	ground_point=at.xz*.707106781;
	projection=view_sign*vec2(ground_point.x-ground_point.y,(ground_point.x+ground_point.y)*.5)-vec2(0.,at.y*.8660254);
	vec3 n=normalize(mat3(MODEL_MATRIX)*NORMAL);
	vec3 source=normalize(vec3(-.69-sun.x,max(.32,.39+sun.y*1.22),-.69+sun.x));
	// Thin foliage transmits a little light on its reverse side.
	leaf_light=.42+.37*abs(dot(n,source))+.16*max(n.y,0.);
}

void fragment(){
	vec3 c=COLOR.rgb*leaf_light;
	float wet=surface_state.x;
	c*=vec3(1.)-wet*vec3(.16,.12,.07);
	float snow=surface_state.y*(1.-surface_state.w*.16);
	c=mix(c,vec3(.68,.76,.81)*leaf_light,smoothstep(.33,.94,snow)*.78);
	c=daylight(c,cloud(projection));
	c=chart_fog(c,visibility_at(fog,ground_point,period),0.);
	ALBEDO=OUTPUT_IS_SRGB?c:pow(max(c,vec3(0.)),vec3(2.2));
}
