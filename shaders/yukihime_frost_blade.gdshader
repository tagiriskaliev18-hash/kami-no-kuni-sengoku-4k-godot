shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Hero Yukihime Freezing Crystal Naginata
// Translucent jagged glacier facets, swirling icy mist, glittering diamond frost
// glints, and bright pale-cyan Fresnel rim emission!
// =============================================================================

uniform float flow_speed = 4.6;
uniform float emission_strength = 3.6;
uniform float wave_amp = 0.016;
uniform float swing_flare : hint_range(0.0, 2.5) = 0.0;
uniform float frost_shimmer : hint_range(0.0, 2.0) = 1.35;

uniform vec3 frost_deep : source_color = vec3(0.07, 0.28, 0.62);
uniform vec3 frost_mid : source_color = vec3(0.28, 0.78, 0.98);
uniform vec3 frost_ice : source_color = vec3(0.76, 0.96, 1.00);
uniform vec3 frost_core : source_color = vec3(0.97, 0.995, 1.00);

varying vec3 v_local_pos;
varying float v_glint;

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
	v += 0.55 * vnoise(p);
	v += 0.30 * vnoise(p * 2.25 + vec2(5.1, 9.4));
	v += 0.15 * vnoise(p * 4.45 + vec2(13.7, 3.3));
	return v;
}

void vertex() {
	v_local_pos = VERTEX;
	float t = TIME * flow_speed;
	float along = VERTEX.y * 6.5 - VERTEX.z * 3.8;
	float sh = sin(along - t * 2.4) * 0.65 + cos(along * 2.1 + t * 3.1) * 0.35;
	VERTEX += NORMAL * sh * wave_amp * (1.0 + swing_flare * 0.75);
	v_glint = 0.90 + 0.10 * sin(t * 3.4 + along);
}

void fragment() {
	float t = TIME * flow_speed;
	float along = v_local_pos.y * 1.85 - v_local_pos.z * 1.65;
	float across = v_local_pos.x * 2.6 + v_local_pos.z * 1.4;
	vec2 fuv = vec2(across, along * 1.35 - t * 0.55);

	float n1 = fbm3(fuv * vec2(2.4, 1.7));
	float facets = step(0.54, fract(n1 * 4.2 + vnoise(fuv * 6.5) * 0.35));
	float ndotv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 1.60);

	float glint_spark = step(0.84, fract(n1 * 6.5 + vnoise(fuv * 9.5 + t * 0.7)));
	vec3 col = mix(frost_deep, frost_mid, smoothstep(0.22, 0.48, n1));
	col = mix(col, frost_ice, smoothstep(0.48, 0.72, n1));
	col = mix(col, frost_core, clamp(facets * 0.74 + smoothstep(0.72, 0.90, n1) * 0.55 + glint_spark * 0.48 * frost_shimmer + fresnel * 0.42, 0.0, 1.0));

	float boost = emission_strength * (1.0 + swing_flare * 0.95) * v_glint;
	ALBEDO = col * (0.65 + 0.35 * facets) * boost * 0.42 + frost_core * glint_spark * frost_shimmer * 1.25;
}
