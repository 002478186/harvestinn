shader_type spatial;
render_mode specular_schlick_ggx;
//DEFINES
// The pond: a mirror on top, and under it the bottom seen through refraction, with a web of light.
uniform float radius = 7.0;
uniform vec3 centre;
uniform sampler2D mirror : source_color, filter_linear_mipmap, hint_default_black;
uniform float has_mirror = 0.0;
uniform float daylight = 1.0;
uniform vec4 sky_color : source_color = vec4(0.6, 0.8, 0.95, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D cell_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D bump_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 deep : source_color = vec4(0.20, 0.55, 0.78, 1.0);
uniform vec4 shallow : source_color = vec4(0.45, 0.80, 0.92, 1.0);
varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

// thin joined lines: the borders between drifting cells
float web(vec2 p, float t) {
	vec2 warp = vec2(texture(noise_tex, p * 0.11 + t * 0.013).r, texture(noise_tex, p * 0.11 - t * 0.011 + 0.5).r) - 0.5;
	float a = texture(cell_tex, p * 0.16 + warp * 0.22 + vec2(t * 0.012, t * 0.007)).r;
	float b = texture(cell_tex, p * 0.21 + warp * 0.18 - vec2(t * 0.009, t * 0.015)).r;
	return pow(1.0 - smoothstep(0.0, 0.15, min(a, b)), 2.0) * 0.8 + (1.0 - smoothstep(0.0, 0.2, a + b)) * 1.6;
}

void fragment() {
	vec2 p = wp.xz;
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - wp);
	float r = clamp(length(p - centre.xz) / radius, 0.0, 1.0);
	vec2 g = (texture(bump_tex, p * 0.10 + TIME * vec2(0.010, 0.006)).xy + texture(bump_tex, p * 0.17 - TIME * vec2(0.007, 0.011)).xy) * 2.0 - 2.0;
	// rings from fish coming up, each somewhere new
	for (int i = 0; i < 3; i++) {
		float t = TIME * 0.22 + float(i) * 0.33;
		float k = floor(t) + float(i) * 17.0;
		vec2 at = centre.xz + (vec2(fract(sin(k * 12.9) * 437.5), fract(sin(k * 78.2) * 437.5)) - 0.5) * radius * 1.2;
		float life = fract(t);
		float dist = length(p - at) - life * 2.6;
		g += normalize(p - at + 1e-4) * sin(dist * 9.0) * exp(-dist * dist * 5.0) * (1.0 - life) * 0.9;
	}
	vec3 c = mix(deep.rgb, shallow.rgb, 0.5);
	float under = 0.0;
	float depth = mix(1.7, 0.12, smoothstep(0.3, 1.0, r));
#ifdef FX7
	under = exp(-depth * 1.15);
#endif
#ifdef FX8
	under = exp(-depth * 1.15);
#endif
	vec2 bed = p - to_cam.xz / max(to_cam.y + 0.6, 0.3) * depth + g * 0.12 * depth;
	vec3 sand = vec3(0.50, 0.41, 0.25) * (0.65 + texture(noise_tex, bed * 0.3).r * 0.6);
	float st = smoothstep(0.26, 0.40, texture(cell_tex, bed * 0.2 + 0.3).r);
	sand = mix(sand, vec3(0.24, 0.25, 0.25) * (0.6 + texture(noise_tex, bed * 0.8).r), st * 0.85);
	c = mix(deep.rgb * 0.45, sand * vec3(0.72, 0.95, 0.92), under);
#ifdef FX8
	// lit by the sun like the bed itself, so shade puts it out
	c += vec3(1.0, 0.95, 0.75) * web(bed, TIME) * under * under * 1.1 * daylight * smoothstep(1.02, 0.93, r);
#endif
	ALBEDO = c;
	ROUGHNESS = 0.08;
	SPECULAR = 0.5;
#ifdef FX7
	float fres = 0.30 + 0.70 * pow(1.0 - clamp(to_cam.y, 0.0, 1.0), 3.0);
	vec2 suv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + vec2(-g.x, g.y) * 0.022;
	vec3 refl = mix(sky_color.rgb * 0.8, texture(mirror, suv).rgb, has_mirror);
	ALBEDO = c * (1.0 - fres);
	EMISSION = refl * fres;
	SPECULAR = 0.0;
#endif
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(-g.x * 0.10, 1.0, -g.y * 0.10));
}
