shader_type spatial;
render_mode diffuse_toon, specular_schlick_ggx;
//DEFINES
// Meadow and dirt paths in one surface; the paths are rectangles with worn, ragged edges.
uniform vec4 rects[3];                 // centre x,z and half size x,z
uniform vec4 path_color : source_color;
uniform sampler2D grass_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D cell_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D bump_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wp.xz;
	float near = 1.0 - smoothstep(16.0, 38.0, -VERTEX.z);
	float big = texture(noise_tex, p * 0.013).r;
	float mid = texture(noise_tex, p * 0.071 + 0.4).r;
	float fine = texture(noise_tex, p * 0.43 + 0.1).r;
	float tiny = texture(noise_tex, p * 1.9).r;
	float d = 1e3;
	float along = 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 q = abs(p - rects[i].xy) - rects[i].zw;
		float dd = max(q.x, q.y);
		if (dd < d) {
			d = dd;
			along = rects[i].z > rects[i].w ? p.y - rects[i].y : p.x - rects[i].x;
		}
	}
	float path = 1.0 - step(0.0, d);
	vec3 grass = texture(grass_tex, UV * 30.0).rgb;
	vec3 dirt = path_color.rgb;
	float pebble = 0.0;
#ifdef FX1
	path = 1.0 - smoothstep(-0.12, 0.12, d + (mid - 0.5) * 1.1 + (fine - 0.5) * 0.8);
	grass = mix(vec3(0.060, 0.170, 0.030), vec3(0.235, 0.400, 0.075), smoothstep(0.2, 0.8, big * 0.45 + mid * 0.35 + fine * 0.2));
	grass = mix(grass, vec3(0.42, 0.40, 0.12), smoothstep(0.56, 0.78, mid * 0.6 + big * 0.4) * 0.5);   // sun-dried drifts
	grass *= 0.62 + tiny * 0.75;
	float worn = (1.0 - smoothstep(0.0, 1.3, d)) * (1.0 - path);
	grass = mix(grass, dirt * 0.55, worn * smoothstep(0.35, 0.6, fine) * 0.7);
	float lane = abs(abs(along + (big - 0.5) * 1.2) - 0.75);                                           // two cart tracks
	float track = (1.0 - smoothstep(0.10, 0.26, lane)) * smoothstep(0.25, 0.5, mid + 0.1);
	dirt *= mix(vec3(0.70, 0.64, 0.56), vec3(1.10, 1.06, 1.0), smoothstep(0.25, 0.75, big * 0.3 + mid * 0.45 + fine * 0.25));
	dirt *= (0.84 + tiny * 0.32) * (1.0 - track * 0.30);
	float cell = texture(cell_tex, p * 0.33).r;
	pebble = smoothstep(0.30, 0.42, cell) * smoothstep(0.50, 0.62, texture(noise_tex, p * 0.19 + 0.7).r);
	dirt = mix(dirt, vec3(0.40, 0.36, 0.32) * (0.7 + tiny * 0.7), pebble * 0.8);
	grass = mix(grass, vec3(0.30, 0.31, 0.27), pebble * smoothstep(0.55, 0.65, big) * 0.6);
#endif
	vec3 c = mix(grass, dirt, path);
#ifdef FX2
	vec2 g = (texture(bump_tex, p * 0.16).xy * 2.0 - 1.0) * 0.55 + (texture(bump_tex, p * 0.7).xy * 2.0 - 1.0) * 0.45;
	float ripple = cos(p.y * 7.0 + p.x * 2.0 + mid * 11.0) * 0.16 * path;
	g = (g * mix(0.75, 0.55, path) + vec2(ripple * 0.3, ripple)) * near;
#ifdef FX5
	g *= 0.6;
#endif
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(-g.x, 1.0, -g.y));
	c *= 1.0 - clamp(length(g) * 0.35, 0.0, 0.3);
#endif
	float rough = 0.9;
#ifdef FX3
	rough = mix(0.98, 0.5, pebble);
	SPECULAR = mix(0.08, 0.5, pebble);
#endif
	ALBEDO = c;
	ROUGHNESS = rough;
}
