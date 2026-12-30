// Shared display grid from sim/crater.gd. R interpolates signed heights;
// the other channels describe the nearest ash imprint and must not blend.
uniform sampler2D crater_map : hint_default_black,filter_linear,repeat_disable;
uniform float crater_pitch=0.;
float crater_lift(vec2 p,float scale_m){
	if(crater_pitch<=0.)return 0.;
	vec2 uv=(p/crater_pitch+.5)/vec2(textureSize(crater_map,0));
	return scale_m*textureLod(crater_map,uv,0.).r;
}
