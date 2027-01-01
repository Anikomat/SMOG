shader_type canvas_item;
render_mode unshaded;
#include "res://view/weather.gdshaderinc"
uniform vec2 origin;
uniform float zoom;
uniform vec2 canvas;
uniform vec2 pan;

// Permute the noise atlas lattice. Direct neighbours in the clouds texture
// correlate too strongly to represent separate snow crystals.
vec3 weather_cell(vec2 cell,float seed){
	vec2 key=vec2(dot(cell,vec2(53.,107.)),dot(cell,vec2(-83.,59.)));
	return textureLod(sky_noise,(key+vec2(seed,seed*13.)+.5)/512.,0.).rgb;
}

float snow_layer(vec2 p,float spacing,float depth,float seed,float density){
	vec2 grid=p/spacing;
	grid.y+=fract(floor(grid.x)*.754878+seed*.367);
	vec3 pick=weather_cell(floor(grid),seed);
	vec2 local=(fract(grid)-.5)*spacing;
	float wave=seconds*(.92+pick.r*.77)+pick.b*28.+seed;
	local.x-=sin(wave)*spacing*.113+sin(wave*1.73)*.67;
	local.y-=cos(wave*.79)*spacing*.046;
	local-=(pick.gb-.5)*spacing*.56;
	float width=(.49+depth*.72)*(.63+.73*pick.b);
	float shape=max(abs(local.x),abs(local.y))+.28*min(abs(local.x),abs(local.y));
	float flake=1.-smoothstep(width-.28,width+.44,shape);
	float visibility=1.-smoothstep(density*.67,density*.67+.055,pick.r);
	return visibility*flake*(.14+.55*depth)*(.61+.43*pick.g+.074*sin(wave*3.));
}

float rain_layer(vec2 p,float spacing,float rate,float depth,float density){
	vec2 pitch=vec2(spacing,spacing*1.74);
	vec2 grid=p/pitch;
	// Offset each column along its own falling axis. The next row
	// crosses the viewport independently, even in a dense squall.
	grid.y+=fract(floor(grid.x)*.618034+rate*.41);
	vec3 pick=weather_cell(floor(grid),rate);
	vec2 q=(fract(grid)-.5-(pick.gb-.5)*vec2(.48,.39))*pitch;
	float lean=clamp((breeze.x-breeze.y)*.024,-.39,.39);
	q.x-=q.y*lean;
	float half_len=(1.42+depth*5.5)*(.63+pick.g*.61);
	float tail=1.-smoothstep(.16,1.,abs(q.y)/half_len);
	float width=1.-smoothstep(.19,.91,abs(q.x));
	float visible_drop=1.-smoothstep(density*.7,density*.7+.043,pick.r);
	return visible_drop*tail*width*(.083+depth*.264)*(.72+.51*pick.b);
}

void fragment(){
	vec2 px=floor(UV*canvas)+.5;
	vec2 offset=drift_at_display();
	// Near-camera droplets have independent pixel speeds and parallax.
	vec2 drift=offset*.2;
	vec2 ground=(px-origin)/max(.01,zoom);
	float intensity=.72+.28*smoothstep(.47,3.,zoom);
	vec3 c=vec3(.69,.767,.815);
	float alpha=0.;
	// Two different length scales break up the low banks without painting
	// the entire screen white. The projected wind also drives the droplets.
	vec2 mist_uv=(ground-offset)/vec2(231.,113.);
	float bank=textureLod(sky_noise,mist_uv,0.).r;
	float gust=textureLod(sky_noise,mist_uv*vec2(.46,.75)-drift*.004,0.).g;
	float squall=.71+.46*smoothstep(.20,.78,.62*bank+.38*gust);
	if(weather.y>.12){
		float haze=smoothstep(.27,.83,.68*bank+.32*gust);
		alpha=weather.y*(.018+.18*haze);
	}
	if(weather.z>.005){
		float strength=weather.z*squall;
		vec2 a=px+pan*.85-drift*vec2(75.,11.)-vec2(.0,seconds*316.);
		vec2 b=px+pan*1.06-drift*vec2(122.,17.)-vec2(.0,seconds*503.);
		float rain=rain_layer(a,11.,37.,.31,strength)+rain_layer(b,17.,241.,.92,strength);
		alpha+=rain*sqrt(weather.z)*intensity;
		c=mix(c,vec3(.803,.863,.91),min(1.,rain*3.8));
	}
	if(weather.w>.005){
		float strength=weather.w*squall;
		vec2 far_air=px+pan*.78-drift*vec2(28.,6.)-vec2(0.,seconds*21.);
		vec2 mid_air=px+pan*.95-drift*vec2(49.,8.)-vec2(0.,seconds*36.);
		vec2 lens=px+pan*1.12-drift*vec2(76.,11.)-vec2(0.,seconds*55.);
		float snow=snow_layer(far_air,15.,.14,51.,strength);
		snow+=snow_layer(mid_air,24.,.57,197.,strength);
		snow+=snow_layer(lens,41.,1.,313.,strength*.82);
		c=mix(c,vec3(.91,.952,.98),smoothstep(.0,.31,snow));
		alpha+=snow*sqrt(weather.w)*intensity;
		// A cold front lifts porous streaks of powder close to the
		// ground. In still air the three flake layers are enough.
		float spindrift=smoothstep(5.4,11.,length(breeze))*weather.w;
		if(spindrift>.01){
			vec2 wisp=(ground-drift*14.)/vec2(143.,39.);
			float veil=textureLod(sky_noise,wisp,0.).r;
			alpha+=spindrift*.155*smoothstep(.47,.83,veil*.67+gust*.33);
		}
	}
	COLOR=vec4(c*(.43+.57*sun.z),min(.72,alpha));
}
