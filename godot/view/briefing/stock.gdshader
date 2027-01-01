shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D page : source_color,filter_nearest,repeat_disable;
uniform bool chart=false;
varying float facet;

float speck(vec2 p){
	vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
void vertex(){
	// Fold ridges coincide with the map grid's centre and quarter panels.
	vec2 g=UV*vec2(16.,12.);
	float peak=mod(round(g.x),2.)*.0015;
	float buckle=step(5.9,g.x)*(.002+.003*mod(floor(g.x*.5+.05),2.));
	VERTEX.z+=peak+(chart?buckle:.001)+.001*speck(round(g));
	facet=VERTEX.z;
}
void fragment(){
	vec2 p=floor(UV*vec2(1600.,1000.));
	vec3 c=texture(page,UV).rgb;
	if(!OUTPUT_IS_SRGB)c=pow(c,vec3(.45455));
	vec3 pigment=c;
	float grit=speck(floor(p/2.));
	float stain=speck(floor(p/vec2(13.,5.)));
	float fibre=speck(vec2(floor(p.x/7.),p.y));
	c+=(grit-.5)*.074+(stain-.5)*.023+(fibre-.5)*.024;
	float height=floor(facet*950.);
	c*=.88+.015*height;
	if(chart && p.x>600. && p.x<1574. && p.y>25. && p.y<972.){
		vec2 d=mod(p-vec2(800.,500.)+vec2(100.,125.),vec2(200.,250.))-vec2(100.,125.);
		float crease=min(abs(d.x),abs(d.y));
		c*=1.-.105*step(d.x,0.)-.038*step(d.y,0.);
		c+=.115*step(crease,2.+grit*3.)-.078*step(abs(crease-6.),1.5);
		c+=.045*step(crease,13.)*step(.75,grit);
	}
	// The steel spine and the jaws shadow the paper.
	c*=1.-.19*step(abs(p.x-559.),19.)-.11*step(abs(p.x-559.),36.);
	if(p.y<106. && abs(p.x-286.)<142.)c*=.78;
	if(p.x>1490. && p.y<94.)c*=.8;
	// Leave the opaque type and pencil strokes solid even on a fold.
	bool printed=p.x<510. || chart || (mod(p.y-75.,288.)>177.);
	if(printed && max(max(pigment.r,pigment.g),pigment.b)<.67){
		c=pigment*.84;
	}
	c=clamp(c,.01,1.);
	ALBEDO=OUTPUT_IS_SRGB?c:pow(c,vec3(2.2));
}
