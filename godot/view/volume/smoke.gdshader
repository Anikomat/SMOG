shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://view/weather.gdshaderinc"
#include "res://view/plumes.gdshaderinc"
uniform bool rubble=false;
varying flat vec4 stack;
void vertex(){stack=INSTANCE_CUSTOM;}
void fragment(){
	vec2 uv=vec2(UV.x,1.-UV.y);
	vec4 c=rubble?fallout(uv,stack):plume(uv,stack);
	if(c.a<.013) discard;
	ALBEDO=OUTPUT_IS_SRGB?c.rgb:pow(max(vec3(0.),c.rgb),vec3(2.2));
	ALPHA=c.a;
}
