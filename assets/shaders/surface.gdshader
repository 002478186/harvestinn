shader_type spatial;
render_mode diffuse_toon, specular_schlick_ggx;
//DEFINES
// Every opaque model: grain, relief, gloss, creases, leaf glow and rim light.
uniform vec4 tint : source_color = vec4(1.0);
uniform float base_rough = 0.9;
uniform float earth = 0.0;    // 1 = tilled soil: crumbs instead of wood grain
uniform float wild = 1.0;     // 1 outdoors packs: green means leaves; 0 kitchen and furniture
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D cell_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D bump_tex : repeat_enable, filter_linear_mipmap;
#ifdef SKINNED
const float RIM_FROM = 0.55;
#else
const float RIM_FROM = 0.72;      // big flat faces: only true edges, never a whole side
#endif
varying vec3 op;          // position in metres, turning with the object
varying vec3 on_;
varying float wy;
varying float rim_amount;

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	op = VERTEX * sc;
	on_ = NORMAL;
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 c = tint.rgb;
#ifdef TEXTURED
	c *= texture(tex, UV).rgb;
#endif
	float mx = max(c.r, max(c.g, c.b));
	float sat = (mx - min(c.r, min(c.g, c.b))) / max(mx, 0.001);
	float leaf = smoothstep(0.02, 0.10, c.g - max(c.r, c.b)) * wild;
	float stone = 1.0 - smoothstep(0.18, 0.38, sat);
	float wood = clamp(1.0 - leaf - stone, 0.0, 1.0);
	float rough = base_rough;
	rim_amount = 1.0 - leaf * 0.85;
	SPECULAR = 0.15;
	float near = 1.0 - smoothstep(14.0, 34.0, -VERTEX.z);
#ifndef SKINNED
	// project along the face's main axis: never stretched, one sample instead of three
	vec3 a = abs(on_);
	vec2 uv = a.y > a.x && a.y > a.z ? op.xz : (a.x > a.z ? op.zy : op.xy);
	float big = texture(noise_tex, uv * 0.09 + op.y * 0.03).r;
	float mid = texture(noise_tex, uv * 0.37 + 0.3).r;
	float fine = texture(noise_tex, uv * 1.7 + 0.7).r;
	float crack = texture(cell_tex, uv * 0.22 + (mid - 0.5) * 0.12).r;
#ifdef FX1
	float bands = 0.5 + 0.5 * sin(op.y * 9.0 + big * 14.0);
	float grain = texture(noise_tex, vec2(uv.x * 2.6, uv.y * 0.22)).r;
	vec3 rock = c * mix(vec3(0.66, 0.62, 0.60), vec3(1.16, 1.12, 1.04), bands * 0.45 + mid * 0.75) * (0.82 + fine * 0.5);
	vec3 timber = c * (0.74 + grain * 0.5 + mid * 0.16);
	vec3 leafy = c * mix(vec3(0.62, 0.72, 0.7), vec3(1.35, 1.2, 0.8), smoothstep(0.25, 0.75, mid * 0.55 + fine * 0.45));
	vec3 crumbs = c * (0.45 + mid * 0.45 + fine * 0.75) * mix(0.72, 1.12, smoothstep(0.05, 0.3, texture(cell_tex, uv * 0.9).r));
	timber = mix(timber, crumbs, earth);
	c = rock * stone + timber * wood + leafy * leaf;
#endif
#ifdef FX2
	vec3 b = texture(bump_tex, uv * 0.3).xyz * 2.0 - 1.0;
	vec3 b2 = texture(bump_tex, uv * 1.3).xyz * 2.0 - 1.0;
	vec2 g = (b.xy * 0.9 + b2.xy * 0.45) * near * (stone * 1.0 + wood * mix(0.3, 1.0, earth) + leaf * 0.65);
#ifdef FX5
	g *= 0.75;
#endif
	vec3 bent = a.y > a.x && a.y > a.z ? vec3(g.x, 0.0, g.y) : (a.x > a.z ? vec3(0.0, g.y, g.x) : vec3(g.x, g.y, 0.0));
	NORMAL = normalize(NORMAL + normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * (bent + vec3(1e-5))) * length(bent));
	c *= mix(1.0, smoothstep(0.02, 0.16, crack) * 0.45 + 0.55, stone * near);
#endif
#ifdef FX3
	// worn metal and glazed tiles shine, everything else goes matte
	float metal = stone * (1.0 - wild);                                  // rocks stay matte, pots and hoods are steel
	float enamel = max(smoothstep(0.0, 0.1, c.g - c.r), smoothstep(0.6, 0.85, 1.0 - c.g / max(c.r, 0.001)));   // greens and reds, never wood or cloth yellow
	float glaze = (1.0 - wild) * enamel * (1.0 - stone);
	rough = mix(0.97, 0.16 + fine * 0.35, metal);
	rough = mix(rough, 0.26 + mid * 0.2, max(glaze, leaf * 0.6));
	METALLIC = metal * 0.65;
	SPECULAR = mix(0.1, 0.8, max(metal, max(glaze, leaf * 0.5)));
#endif
#endif
#ifdef FX3
#ifdef SKINNED
	rough = mix(0.95, 0.25, stone * smoothstep(0.1, 0.4, mx));
	SPECULAR = mix(0.1, 0.8, stone);
#endif
#endif
#ifdef FX4
	float ground = smoothstep(-0.05, 0.75, wy);
	c *= mix(vec3(0.58, 0.52, 0.53), vec3(1.0), ground);
#ifndef SKINNED
	c *= mix(0.72, 1.0, smoothstep(-0.9, 0.1, on_.y));      // undersides: eaves, table tops, canopies
#endif
#endif
#ifdef FX6
	BACKLIGHT = c * vec3(9.0, 5.0, 0.8) * leaf * (0.35 + 0.65 * smoothstep(0.3, 0.7, 1.0 - texture(noise_tex, op.xy * 0.5).r));
#endif
	ALBEDO = c;
	ROUGHNESS = rough;
	RIM = 0.35;
	RIM_TINT = 0.6;
}

#ifdef OWN_LIGHT
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, max(ROUGHNESS, 0.01), ndl);
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float shin = exp2(10.0 * (1.0 - ROUGHNESS) + 1.0);
	SPECULAR_LIGHT += min(pow(max(dot(NORMAL, h), 0.0), shin) * (shin + 2.0) * 0.014, 1.2) * (1.0 - ROUGHNESS) * lit * SPECULAR_AMOUNT * ATTENUATION * LIGHT_COLOR;
#ifdef FX6
	DIFFUSE_LIGHT += BACKLIGHT * max(-ndl * 0.9 + 0.35, 0.0) * mix(0.35, 1.0, ATTENUATION) * LIGHT_COLOR / PI;   // a tree shades itself, so some glow survives
#endif
#ifdef FX9
	if (LIGHT_IS_DIRECTIONAL) {
		float edge = smoothstep(RIM_FROM, 0.97, 1.0 - max(dot(NORMAL, VIEW), 0.0));
		float against = 0.25 + 0.75 * smoothstep(-0.2, 0.8, -dot(LIGHT, VIEW) + 0.4);
		SPECULAR_LIGHT += edge * against * vec3(1.0, 0.78, 0.45) * LIGHT_COLOR * mix(0.25, 1.0, ATTENUATION) * 0.95 * rim_amount;
	}
#endif
}
#endif
