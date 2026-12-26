shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
//DEFINES
// One screen pass before anything see-through: soft gaps (screen-space occlusion) and drifting haze.
// Doing both here means the depth picture is read once and nothing is blended twice.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);      // towards the sun
uniform vec3 haze : source_color = vec3(0.95, 0.80, 0.58);
uniform float amount = 1.0;
uniform vec3 stir = vec3(0.0);                   // the farmer: running lifts dust

void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }

// k = the four projection terms that matter: far cheaper than a full inverse matrix per sample
vec3 view_at(vec2 uv, vec4 k) {
	float z = -k.w / (textureLod(depth_tex, uv, 0.0).r + k.z);
	return vec3((1.0 - uv * 2.0) * k.xy, 1.0) * z;
}

void fragment() {
	vec4 k = vec4(1.0 / PROJECTION_MATRIX[0][0], 1.0 / PROJECTION_MATRIX[1][1], PROJECTION_MATRIX[2][2], PROJECTION_MATRIX[3][2]);
	vec3 v = view_at(SCREEN_UV, k);
	float occ = 0.0;
	float fog = 0.0;
#ifdef FX4
	vec3 n = normalize(cross(dFdy(v), dFdx(v)));
	if (n.z < 0.0) { n = -n; }
	float turn = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) * TAU;
	float asp = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float size = clamp(1.0 / max(-v.z, 1.0), 0.004, 0.09);
	for (int i = 0; i < 6; i++) {
		float a = turn * 0.12 + float(i) * 2.39996;
		vec2 o = vec2(cos(a) / asp, sin(a)) * size * sqrt((float(i) + 0.5) / 6.0);
		vec3 e = view_at(SCREEN_UV + o, k) - v;
		float l = length(e);
		occ += max(dot(n, e / max(l, 1e-3)) - 0.12, 0.0) * smoothstep(1.6, 0.3, l);   // far things never leave a halo
	}
	occ *= (1.0 - smoothstep(0.06, 0.2, fwidth(v.z))) * smoothstep(0.25, 0.55, n.z);          // thin blades and outlines: no specks, no halos
	occ = clamp(occ * 0.50, 0.0, 0.7) * (1.0 - smoothstep(40.0, 70.0, -v.z));
#endif
#ifdef FX10
	vec3 w = (INV_VIEW_MATRIX * vec4(v, 1.0)).xyz;
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 ray = w - cam;
	float len = min(length(ray), 90.0);
	ray = normalize(ray);
	float jit = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	float start = max(len - 6.0, 0.0);              // the haze hugs the ground, so only the last metres are stepped
	float step_ = (len - start) / 4.0;
	float puff = textureLod(noise_tex, w.xz * 0.03 + TIME * 0.006, 1.0).r;
	for (int i = 0; i < 4; i++) {
		vec3 q = cam + ray * (start + (float(i) + 0.45 + jit * 0.1) * step_);
		vec2 sh = q.xz - sun_dir.xz / max(sun_dir.y, 0.2) * q.y;            // follow the sunbeam to the ground
		float beam = smoothstep(0.42, 0.62, textureLod(noise_tex, sh * 0.022 + TIME * 0.0025, 1.0).r);
		float dens = exp(-max(q.y, 0.0) * 0.42) * (0.35 + puff) + exp(-dot(q - stir, q - stir) * 0.35) * stir.y * 2.0;
		fog += dens * (0.12 + beam * 2.2) * step_ * 0.045;
	}
	fog += 1.0 - exp(-max(length(w - cam) - 18.0, 0.0) * 0.012);
	fog = clamp(fog * amount, 0.0, 0.42);
#endif
	float alpha = 1.0 - (1.0 - occ) * (1.0 - fog);
	ALBEDO = (haze * fog + vec3(0.05, 0.025, 0.03) * occ * (1.0 - fog)) / max(alpha, 1e-3);
	ALPHA = alpha;
}
