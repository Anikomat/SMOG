shader_type canvas_item;
render_mode unshaded;

uniform sampler2D battlefield : hint_screen_texture, repeat_disable, filter_linear;

void fragment() {
	vec3 tint = vec3(0.);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			tint += textureLod(battlefield, SCREEN_UV + vec2(float(x),float(y)) * SCREEN_PIXEL_SIZE * 2.5, 0.).rgb;
		}
	}
	float mask = 1.0 - smoothstep(0.32, 1.0, length(UV*2.0-1.0));
	COLOR = vec4(tint * (0.39/9.) + vec3(0.015,0.07,0.082), mask);
}
