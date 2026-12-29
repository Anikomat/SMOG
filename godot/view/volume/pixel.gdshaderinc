// Common material ramp for metal, cloth, foliage, masonry and soil.
// Quantize light without quantizing the RGB channels independently:
// team paint, wet ground and the blue night palette keep their hue.
float tone(vec3 colour) {
	return dot(colour,vec3(.225,.67,.105));
}

vec3 stepped_paint(vec3 colour,float bands,float threshold) {
	float l=tone(colour);
	float q=floor(l*bands+threshold)/bands;
	return clamp(colour+(q-l)*vec3(1.02,1.,.90),vec3(.012),vec3(1.));
}

// Coordinate input is always an integer material texel or map pixel.
float checker(vec2 cell) {
	vec2 p=mod(cell,2.);
	return (.5+2.*abs(p.x-p.y)+p.y)*.25;
}
