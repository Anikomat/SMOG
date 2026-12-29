shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,fog_disabled,shadows_disabled;
uniform sampler2D pins : source_color, filter_nearest,repeat_disable;
varying flat vec4 pin;
void vertex(){pin=INSTANCE_CUSTOM;}
void fragment(){
	if(pin.a>0.){
		vec4 c=texture(pins,(pin.xy+UV)*.125);
		ALBEDO=c.rgb;
		ALPHA=c.a*pin.a;
	}else{
		ALBEDO=OUTPUT_IS_SRGB?pin.rgb:pow(pin.rgb,vec3(2.2));
		ALPHA=-pin.a;
	}
}
