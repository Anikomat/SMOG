shader_type canvas_item;
render_mode unshaded;

// Read the home lettering after rasterisation. Coordinates are screen heights
// so the optical effects keep their scale on wide and high-density displays.
uniform sampler2D frame : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float scan = 1.;

float grain(vec2 p) {
	vec3 h = fract(p.xyx * vec3(.1031, .1030, .0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

void fragment() {
	vec2 pos = UV;
	float x = pos.x-.5;
	float y = pos.y-.5;
	// The projector is just off axis, with a brighter centre and soft gate.
	vec2 q = vec2(x + y*.008, y*(1.+.012*x) + .008*x);
	float blend = smoothstep(.003,.024,min(.5-abs(x),.5-abs(y)));
	float gate = min(.468-abs(q.y), .469-abs(q.x));
	float light = smoothstep(-.007,.008,gate);
	float halo = smoothstep(-.055,.025,gate);
	float lamp = exp(-dot(q*vec2(2.45,1.95), q*vec2(2.45,1.95)));
	float fold = sin(pos.x*73.+y*.24) + .47*sin(pos.x*152.+y*.73)
	           + .18*sin(pos.x*311.-y*.14) + .28*sin(pos.x*39.-y*.38);
	float dust = grain(floor(FRAGCOORD.xy))-.5;
	float linen = grain(floor(pos*vec2(538.,642.)))-.5;
	float weave = .012*fold + .026*dust + .021*linen;
	vec3 spill = vec3(.044,.067,.079)*halo;
	spill += light*(vec3(.058,.081,.094) + vec3(.087,.123,.134)*lamp);
	spill += weave*(.32+.68*light);

	vec3 raw = textureLod(frame,SCREEN_UV,0.).rgb;
	float lod = max(0.,log2(1./(1080.*SCREEN_PIXEL_SIZE.y)));
	vec3 near_glow = textureLod(frame,SCREEN_UV,lod+1.45).rgb;
	vec3 far_glow = textureLod(frame,SCREEN_UV,lod+3.7).rgb;
	vec3 bloom = .33*max(near_glow-.084,vec3(0.))+.42*max(far_glow-.084,vec3(0.));
	vec3 core = mix(raw,near_glow,.105);
	vec3 lit = spill*.48 + core*.94 + bloom*vec3(.69,.83,.82);
	// A shoulder keeps the folds visible in the bright stencil.
	vec3 high = max(lit-.71,vec3(0.));
	lit = min(lit,vec3(.71))+.29*(1.-exp(-high*4.6));
	lit += light*(dust*.023+linen*.021+.008*fold);
	float lines = min(167.,.172/SCREEN_PIXEL_SIZE.y);
	float stripe = .5+.5*cos(6.2831853*lines*(pos.y+.0016*x));
	lit *= 1.-scan*light*(.088*stripe*stripe);
	COLOR = vec4(mix(raw,lit,blend),1.);
}
