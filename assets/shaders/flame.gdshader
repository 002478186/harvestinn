shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
//DEFINES
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying float seed;

void vertex() {
	// stand upright and turn to the camera
	vec3 at = MODEL_MATRIX[3].xyz;
	seed = fract(at.x * 0.37 + at.z * 0.71);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 up = normalize(vec3(0.0, 1.0, 0.0) + INV_VIEW_MATRIX[1].xyz);
	vec3 w = at + side * VERTEX.x + up * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	float y = 1.0 - UV.y;
	float n = texture(noise_tex, vec2(UV.x * 0.35 + seed, UV.y * 0.3 + TIME * 0.55)).r - 0.5;
	float n2 = texture(noise_tex, vec2(UV.x * 0.9 - seed, UV.y * 0.7 + TIME * 0.9)).r - 0.5;
	float x = (UV.x - 0.5) * 2.0 + (n * 1.1 + n2 * 0.5) * y;
	float width = sqrt(clamp(y * 7.0, 0.0, 1.0)) * (1.0 - y) * 0.8;
	float body = smoothstep(0.0, 0.45, width - abs(x));
	float core = smoothstep(0.25, 0.75, width - abs(x) * 1.2);
	vec3 col = mix(vec3(1.6, 0.30, 0.03), vec3(1.9, 1.05, 0.18), smoothstep(0.1, 0.7, body));
	ALBEDO = mix(col, vec3(2.0, 1.9, 1.5), core);
	ALPHA = body;
}
