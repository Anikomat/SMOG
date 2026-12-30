shader_type canvas_item;
render_mode unshaded;
#include "res://view/weather.gdshaderinc"

uniform sampler2D bridge : source_color,filter_nearest_mipmap,repeat_disable;
uniform sampler2D surface_map : filter_nearest, repeat_disable;
uniform sampler2D fog : filter_nearest, repeat_disable;
uniform vec2 period;
uniform vec2 origin;
uniform float zoom;
// 0 albedo, 1 cast shadow, 2 contact, 3 depth-only in a small offscreen buffer.
uniform int pass_id;
varying flat vec4 obj;
varying flat vec2 floor_pos;
varying flat vec2 actual;
varying flat vec2 uv0;
varying flat vec2 span;
varying flat float species;
varying flat float stage;
varying vec2 loc;
const vec2 cells=vec2(16.,17.);
const float foot=.734375;

void vertex(){
	obj=INSTANCE_CUSTOM;
	float idx=obj.x;
	species=mod(idx,68.);
	stage=floor(idx/68.);
	span=vec2(MODEL_MATRIX[0].x,MODEL_MATRIX[1].y)/zoom;
	floor_pos=(MODEL_MATRIX[3].xy-origin)/zoom+vec2(0.,span.y*.234375);
	actual=vec2(obj.y+floor_pos.x*.5,obj.y-floor_pos.x*.5);
	uv0=vec2(mod(idx,16.),floor(idx/16.));
	loc=vec2(obj.z<0.?1.-UV.x:UV.x,1.-UV.y);
	bool tree=species<28.;
	if(tree&&stage<2.&&fine&&pass_id!=2){
		float phase=seconds*1.35+dot(drift_at_display(),vec2(.29,.48))+actual.x*.62+actual.y*.13;
		VERTEX.x+=(foot-loc.y)*(.009*sin(phase)+.0021*breeze.x*sin(phase*1.69));
	}
	if(pass_id==1){
		// Sun-projected silhouette. Keep the roots fixed while the sun moves.
		float length_factor=min(1.84,.50/(.24+sun.y));
		float h=max(-.18,foot-loc.y);
		VERTEX.x+=h*length_factor*sun.x*span.y/span.x;
		VERTEX.y=.234375+h*length_factor*(.42+.19*abs(sun.x));
	}
}
void fragment(){
	vec2 st=(uv0+clamp(loc,vec2(.005),vec2(.995)))/cells;
	float lod=zoom<.62?3.:(zoom<1.23?2.:(zoom<3.6?1.:0.));
	vec4 pix=textureLod(TEXTURE,st,lod);
	if(species==55.){
		if(pass_id!=0)discard;
		vec2 deck_uv=vec2(loc.x,(loc.y+stage)*.25);
		pix=textureLod(bridge,deck_uv,zoom<1.1?3.:(zoom<2.5?2.:(zoom<5.?1.:0.)));
	}
	if(pix.a<.012)discard;
	if(pass_id==3){
		if(pix.a<.48||stage==3.||species==55.)discard;
		// Encode the front edge of the visible wall, not the back corner.
		float wall=species>=28.&&species<55.?max(0.,.15-abs(loc.x-.548)*.48)*span.x:.0;
		float z=floor(clamp((obj.y+wall)*12.+1.,1.,65534.));
		COLOR=vec4(floor(z/256.),mod(z,256.),0.,255.)/255.;
	}else if(pass_id==1||pass_id==2){
		float ambient=pass_id==2?.39:.37*(.12+.88*sun.z)*(1.-.8*weather.x);
		if(pass_id==1&&species==55.)discard;
		COLOR=vec4(.046,.068,.090,pix.a*ambient);
	}else{
		vec3 mat=species==55.?vec3(.51,.55,.39):texture(surface_map,st).rgb;
		float light=visibility_at(fog,actual,period);
		vec3 c=pix.rgb;
		if(fine){
			vec2 slope=(mat.rg*255.-128.)*.0082;
			if(obj.z<0.)slope=slope.yx;
			float facing=dot(slope,sun_axis());
			float wet=surface_state.x;
			float frost=surface_state.y;
			bool lamp=mat.b>.95;
			float snow=lamp?0.:smoothstep(.45,.78,mat.b+frost*.58-.14)*min(1.,frost*2.);
			float scatter=texture(sky_noise,st*vec2(7.,11.)).g;
			snow*=.85+.15*scatter;
			vec3 ice=mix(vec3(.61,.718,.782),vec3(.948,.96,.915),mat.b);
			c=mix(c,ice,snow);
			if(species<28.){
				c*=vec3(.928,.92,.9);
				if(surface_state.w>.5) c=mix(c,c*vec3(.81,.98,1.23),.83);
			}
			c*=1.+clamp(facing*.39+.135,-.28,.22)*(1.-weather.x*.77);
			c*=1.-wet*.13;
			c+=max(0.,mat.b-.68)*wet*.21;
			if(lamp){
				float glow=(1.-sun.z)*.93*light;
				c=mix(c,vec3(1.76,1.19,.48),glow);
			}
		}
		c=local_light(daylight(c,cloud(floor_pos)),(floor_pos+(loc-vec2(.5,foot))*span)*zoom+origin);
		c=ground_fog(c,light);
		COLOR=vec4(c,min(1.,pix.a*(lod>0.?1.12:1.)));
	}
}
