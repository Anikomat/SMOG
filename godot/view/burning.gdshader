shader_type canvas_item;
render_mode unshaded;
#include "res://view/weather.gdshaderinc"
#include "res://view/plumes.gdshaderinc"
varying flat vec4 source;
void vertex(){
	source=INSTANCE_CUSTOM;
}
void fragment(){ COLOR=plume(UV,source); }
