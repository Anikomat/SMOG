// Shared battlefield-only lighting. Map labels and the CRT HUD stay legible.
uniform sampler2D sky_noise : filter_linear, repeat_enable;
uniform vec4 weather = vec4(.09,.01,0.,0.); // cloud, mist, rain, snow
uniform vec4 surface_state = vec4(0.); // water, snow depth, lightning, winter ground
uniform vec4 sun = vec4(.5,.82,1.,0.); // azimuth, elevation, daylight, dusk
uniform vec2 cloud_offset;
uniform float climate_seconds;
uniform vec2 breeze;
uniform float seconds;
uniform bool fine = true;

// Integrate wind on the simulation clock, then interpolate just the
// current step. A gust after several minutes must not teleport the rain.
vec2 drift_at_display(){
	vec2 wind=vec2(breeze.x-breeze.y,(breeze.x+breeze.y)*.5);
	return cloud_offset+wind*.1*(seconds-climate_seconds);
}

// World-anchored impacts on open water and the wet portions of roads.
// One period per patch. Vary position on each strike so that a strong
// shower does not turn into an array of pulsing dots.
float rain_ripples(vec2 plane,float magnification){
	if(!fine || weather.z<=.01 || magnification<1.1) return 0.;
	vec2 grid=plane*vec2(.207,.414);
	vec2 tile=floor(grid);
	float phase=floor(seconds*24.)/24.*1.87+fract(dot(tile,vec2(.39721,.71143)));
	vec2 key=tile*vec2(107.,61.)+floor(phase)*vec2(83.,137.);
	vec3 pattern=textureLod(sky_noise,(key+.5)/512.,0.).rgb;
	float age=fract(phase);
	vec2 q=fract(grid)-.5-(pattern.gb-.5)*.58;
	float rim=abs(length(q)-(.019+.26*age));
	float edge=clamp(.134/magnification,.016,.074);
	float strength=1.-smoothstep(.08,.59,age);
	strength*=1.-smoothstep(weather.z*.64,weather.z*.64+.12,pattern.r);
	return strength*(1.-smoothstep(edge*.28,edge,rim))*weather.z*smoothstep(1.1,2.8,magnification);
}

float cloud(vec2 p){
	if(!fine) return .0;
	float light=texture(sky_noise,(p-drift_at_display())/vec2(904.,523.)).r;
	return smoothstep(.84-weather.x*.52,1.04-weather.x*.45,light)*(.16+.18*weather.x);
}

vec3 daylight(vec3 c,float cover){
	vec3 warm=vec3(1.17,.938,.735);
	vec3 sky=mix(vec3(.425,.534,.707),mix(vec3(1.024,1.015,.968),warm,sun.w),sun.z);
	sky*=mix(vec3(1.),vec3(.81,.875,.978),weather.x*.86);
	sky*=vec3(1.)-cover*vec3(.91,.81,.58);
	c*=sky;
	c=mix(c,vec3(.044,.081,.148),(.28-.28*sun.z));
	c=mix(c,vec3(.50,.595,.655)*(.45+.55*sun.z),weather.y*.26);
	return c+surface_state.z*vec3(.28,.33,.42);
}
vec2 sun_axis(){
	return normalize(vec2(-.69-sun.x,-.69+sun.x));
}
vec3 ground_fog(vec3 c,float light){
	return mix(c*vec3(.29,.34,.42)+vec3(.008,.031,.052),c,light);
}
// Retain roads, ridges and water on the overview. Only the colour of
// static or previously observed scenery changes. No visibility is granted.
vec3 chart_fog(vec3 c,float light,float overview){
	vec3 quiet=mix(c,vec3(dot(c,vec3(.225,.67,.105))),.32);
	quiet=quiet*vec3(.48,.54,.61)+vec3(.022,.048,.076);
	vec3 shade=mix(ground_fog(c,0.),quiet,overview);
	return mix(shade,c,light);
}
float visibility_at(sampler2D sensor,vec2 p,vec2 period_size){
	vec2 a=floor(p/period_size+.5), b=floor(p/period_size)+.5;
	vec2 d=p-a*period_size,e=p-b*period_size;
	vec2 h=dot(d,d)<=dot(e,e)?a:b;
	return texture(sensor,(vec2(floor(h.x),h.y*2.)+.5)/vec2(textureSize(sensor,0))).r;
}

uniform sampler2D heat_map : filter_linear, repeat_disable;
uniform bool lit_fires = false;
vec3 local_light(vec3 color,vec2 pixel){
	if(!lit_fires || !fine) return color;
	vec3 glow=texture(heat_map,pixel/(vec2(textureSize(heat_map,0))*4.)).rgb;
	float amount=1.24-.48*sun.z;
	return color+amount*(vec3(.77,.291,.068)*glow.r*(.38+color)+vec3(.16,.17,.04)*glow.g);
}
