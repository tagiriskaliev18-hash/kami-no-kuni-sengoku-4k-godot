shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Hero Tanzen Great Wave Tsunami Shader
// Iconic Hokusai Great Wave off Kanagawa meets ufotable Water Breathing:
// 3-band river-water cel shading, curling vertex swell, roaring white crest
// foam claws, and crisp Prussian blue sumi-e ink contours!
// =============================================================================

uniform float wave_time = 0.0;
uniform float alpha_fade = 1.0;
uniform float blood_mode : hint_range(0.0, 1.0) = 0.0;

uniform vec3 shallow_color : source_color = vec3(0.14, 0.68, 0.78);
uniform vec3 mid_color : source_color = vec3(0.06, 0.39, 0.74);
uniform vec3 deep_color : source_color = vec3(0.03, 0.16, 0.44);
uniform vec3 highlight_cyan : source_color = vec3(0.46, 0.91, 1.00);
uniform vec3 foam_color : source_color = vec3(0.96, 0.99, 1.00);
uniform vec3 ink_color : source_color = vec3(0.035, 0.085, 0.22);

uniform vec3 blood_dark : source_color = vec3(0.14, 0.015, 0.025);
uniform vec3 blood_crimson : source_color = vec3(0.68, 0.045, 0.08);
uniform vec3 blood_rose_foam : source_color = vec3(1.00, 0.42, 0.38);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm3(vec2 p) {
	float v = 0.0;
	v += 0.56 * vnoise(p);
	v += 0.30 * vnoise(p * 2.17 + vec2(7.3, 13.1));
	v += 0.14 * vnoise(p * 4.41 + vec2(19.1, 5.7));
	return v;
}

void vertex() {
	float t = TIME * 4.8 + wave_time * 3.0;
	float crest = smoothstep(0.35, 1.0, UV.y);
	float roll = sin(UV.x * 12.5 - t) * 0.14 + cos(UV.x * 7.2 + t * 1.4) * 0.10;
	VERTEX.z += crest * 0.22 + roll * (0.4 + crest);
	VERTEX.y += cos(UV.x * 9.0 - t * 1.2) * 0.08 * crest;
}

void fragment() {
	float t = TIME * 3.8 + wave_time * 2.5;
	vec2 fuv = vec2(UV.x * 4.5 + sin(UV.y * 5.0 - t) * 0.25, UV.y * 3.2 - t * 0.85);
	float swirl = fbm3(fuv);
	float detail = fbm3(fuv * 2.2 + vec2(swirl * 1.3, -t * 0.5));

	// Vertical Hokusai wave banding: Prussian indigo trough -> cobalt body -> jade turquoise -> crest foam!
	float h = clamp(UV.y * 0.85 + swirl * 0.28, 0.0, 1.0);
	vec3 col = mix(deep_color, mid_color, smoothstep(0.18, 0.42, h));
	col = mix(col, shallow_color, smoothstep(0.45, 0.68, h));
	col = mix(col, highlight_cyan, smoothstep(0.64, 0.82, h) * 0.82);

	// Roaring clawed Hokusai white crest foam near top edge + internal calligraphic foam lines
	float crest_foam = smoothstep(0.72, 0.90, UV.y + (detail - 0.45) * 0.34);
	float streak_foam = smoothstep(0.72, 0.82, detail + UV.y * 0.22);
	float foam_mask = clamp(crest_foam + streak_foam * 0.68, 0.0, 1.0);
	col = mix(col, foam_color, foam_mask);

	// Crisp sumi-e ink contours around the foam edge & silhouette
	float ink_ring = smoothstep(0.28, 0.48, foam_mask) * (1.0 - smoothstep(0.50, 0.72, foam_mask));
	col = mix(col, ink_color, ink_ring * 0.85);

	// Blood of Mujin arterial crimson + rose-ember foam override
	vec3 b_col = mix(blood_dark, blood_crimson, smoothstep(0.18, 0.56, h));
	b_col = mix(b_col, blood_rose_foam, clamp(foam_mask * 0.92 + smoothstep(0.66, 0.86, h) * 0.45, 0.0, 1.0));
	b_col = mix(b_col, vec3(0.05, 0.008, 0.015), ink_ring * 0.88);
	col = mix(col, b_col, blood_mode);

	float side_fade = smoothstep(0.0, 0.10, UV.x) * (1.0 - smoothstep(0.90, 1.0, UV.x));
	float base_fade = smoothstep(0.02, 0.16, UV.y);

	ALBEDO = col;
	EMISSION = col * (0.42 + foam_mask * 0.55 + blood_mode * 0.48);
	ALPHA = clamp(side_fade * base_fade * (0.86 + foam_mask * 0.14) * alpha_fade, 0.0, 0.94);
}
