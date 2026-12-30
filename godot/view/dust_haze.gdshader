shader_type canvas_item;
render_mode unshaded;
uniform float density;
uniform vec2 origin;
uniform float zoom;
uniform float extent;
uniform vec2 wind;
uniform vec2 viewport;
float speck(vec2 p){
	vec3 q=fract(p.xyx*vec3(.117,.133,.142));
	q+=dot(q,q.yzx+17.17);
	return fract((q.x+q.y)*q.z);
}
float wisp(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(speck(i),speck(i+vec2(1.,0.)),f.x),mix(speck(i+vec2(0.,1.)),speck(i+1.),f.x),f.y);
}
void fragment(){
	vec2 screen=floor(UV*viewport*.5)*2.;
	vec2 q=(screen-origin)/zoom;
	vec2 ground=vec2(q.y+.5*q.x,q.y-.5*q.x);
	if(any(lessThan(ground,vec2(0.)))||any(greaterThan(ground,vec2(extent)))) discard;
	vec2 p=ground-wind*2.;
	float v=.74*wisp(p/vec2(275.,150.))+.26*wisp((p-wind)/vec2(92.,46.));
	float haze=floor(10.*v)*.1;
	vec3 color=mix(vec3(.24,.235,.22),vec3(.69,.615,.495),haze);
	COLOR=vec4(color,density*(.49+.41*haze+.12*speck(screen)));
}
