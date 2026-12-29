shader_type canvas_item;

// Static phosphor mask at native display-pixel pitch. No screen copy.
void fragment(){
	vec2 v=abs(UV*2.-1.);
	vec2 falloff=v*v*v*v;
	float edge=max(falloff.x,falloff.y);
	float scan=1.-step(1.,mod(floor(FRAGCOORD.y),3.));
	COLOR=vec4(.003,.014,.027,.065*(falloff.x+falloff.y)+.095*scan*edge);
}
