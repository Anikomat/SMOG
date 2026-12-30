shader_type canvas_item;
render_mode unshaded;

uniform float phase;
uniform float span;
uniform float strength;
uniform sampler2D travel : filter_linear, repeat_disable;
uniform float wave;
uniform vec2 wind;

float hash21(vec2 p) {
	vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float mist(vec2 p) {
	vec2 i=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1.,0.)),f.x),
		mix(hash21(i+vec2(0.,1.)),hash21(i+1.),f.x),f.y);
}

float flakes(vec2 p,float seed,float width) {
	vec2 cell=floor(p);
	float h=hash21(cell+seed);
	vec2 at=fract(p)-(.19+.62*vec2(h,fract(h*13.71)));
	return (1.-smoothstep(.54,1.,length(at*vec2(.52,1.))/width))*step(.23,h);
}

void fragment() {
	float cells=float(textureSize(travel,0).x);
	float radius=texture(travel,vec2(.5)+UV*(.5-.5/cells)).r*(255./192.)/max(.01,wave);
	if (radius>=1.) { discard; }
	// Follow the map, even during pause or camera pans. Two depths of
	// wind-driven crystals drift across bands of opaque and clear air.
	vec2 p=vec2(UV.x-UV.y,(UV.x+UV.y)*.5)*span;
	p=floor(p*.5)*2.;
	vec2 axis=vec2(dot(wind,p),dot(vec2(-wind.y,wind.x),p));
	float gust=mist((axis-vec2(phase*46.,0.))/vec2(112.,27.));
	float eddy=mist((axis-vec2(phase*71.,0.))/vec2(46.,12.));
	// Broken, fast-moving streaks of spindrift over the slower cloud.
	// Phase comes from the battle clock, including while zoomed or paused.
	float ribbon=mist((axis-vec2(phase*119.,0.))/vec2(65.,5.5));
	float veil=smoothstep(.33,.84,ribbon)*smoothstep(.21,.72,eddy);
	float layer=floor(clamp(gust*.6+eddy*.4+veil*.2,0.,1.)*8.)/8.;
	float snow=flakes((axis-vec2(phase*97.,phase*5.))/13.,17.,.092);
	snow+=flakes((axis-vec2(phase*151.,phase*12.))/22.,9.,.087);
	snow+=.55*flakes((axis-vec2(phase*203.,phase*7.))/vec2(47.,13.),32.,.096);
	snow=clamp(snow,0.,1.);
	float edge=1.-smoothstep(.50,1.,radius);
	vec3 tint=mix(vec3(.17,.52,.83),vec3(.81,.92,1.),layer);
	vec3 col=mix(tint,vec3(.94,.985,1.),snow);
	float a=min(.94,.18+.29*layer+.12*veil+.59*snow)*edge*strength;
	COLOR=vec4(col,a);
}
