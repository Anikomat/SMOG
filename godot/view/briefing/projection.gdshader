shader_type canvas_item;
render_mode unshaded;
uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_nearest;
uniform float scan=1.;
uniform float lamp_power=1.;
uniform bool tube=false;

float grain(vec2 p){
	return fract(52.982*fract(dot(p,vec2(.06711,.005837))));
}

void fragment(){
	vec2 px=floor(FRAGCOORD.xy);
	vec3 c=textureLod(frame,SCREEN_UV,0.).rgb;
	vec2 q=abs(UV-.5);
	float dust=grain(px);
	float gate=step(max(q.x,q.y),.465);
	float pool=floor((1.-dot(q,q)*2.)*6.+dust*.38)/6.;
	if(tube){
		c+=vec3(.0,.037,.021)*pool;
	}else{
		c+=gate*vec3(.035,.068,.083)*(.7+pool);
		c+=.008*floor(sin(px.x*.07)+sin(px.x*.171)*.62);
	}
	c+=.04*(dust-.5);
	c*=1.-scan*step(mod(px.y,4.),.5)*.14;
	COLOR=vec4(mix(vec3(.04,.071,.094),floor(c*32.)/32.,lamp_power),1.);
}
