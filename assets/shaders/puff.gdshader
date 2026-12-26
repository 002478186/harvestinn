shader_type spatial;
render_mode depth_draw_never, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
//DEFINES
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.79, 0.65, 0.48, 1.0);
varying float life;
varying float seed;

void vertex() {
	// billboard that keeps the particle's size
	life = INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.z + INSTANCE_CUSTOM.x * 0.1;
	mat4 b = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * b * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(noise_tex, UV * 0.4 + seed).r;
	float a = smoothstep(1.0, 0.1, length(p) + (n - 0.5) * 0.9);
	NORMAL = normalize(vec3(p.x, -p.y, 1.0));
	ALBEDO = tint.rgb * (0.85 + n * 0.3);
	ALPHA = a * 0.6;
}
