shader_type canvas_item;
render_mode unshaded;
#include "res://view/weather.gdshaderinc"
uniform vec2 origin;
uniform float zoom;
varying flat vec4 pose;
varying vec2 pos;
void vertex(){
	pose=INSTANCE_CUSTOM;
	pos=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;
}
void fragment(){
	vec2 q=vec2(UV.x,1.-UV.y);
	vec2 tc=(vec2(pose.x,pose.y)+q)*vec2(128.,76.)/vec2(textureSize(TEXTURE,0));
	vec4 spr=texture(TEXTURE,tc);
	float chip=texture(sky_noise,fract(q*1.097+pose.z)).b;
	if((q.x<.28||q.x>.72)&&chip>.65)discard;
	float value=dot(spr.rgb,vec3(.29,.59,.12));
	spr.rgb=vec3(.083,.074,.065)+value*vec3(.313,.288,.244)+step(.62,chip)*vec3(.112,.048,0.);
	spr.rgb=local_light(daylight(spr.rgb,cloud((pos-origin)/zoom)),pos);
	COLOR=spr;
}
