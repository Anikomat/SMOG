shader_type canvas_item;
render_mode unshaded;
#include "res://view/weather.gdshaderinc"
#include "res://view/plumes.gdshaderinc"
varying flat vec4 info;
void vertex(){info=INSTANCE_CUSTOM;}
void fragment(){ COLOR=fallout(UV,info); }
