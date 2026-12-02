shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Living Spirit Fire (Kitsunebi / Solar Flame)
// Animated rising flame distortion, pulsing incandescent core, flickering edge
// wisps, and HDR bloom glow so foxfire orbs & sacred flames feel truly alive.
// =============================================================================

uniform vec3 core_color : source_color = vec3(1.0, 0.96, 0.78);
uniform vec3 mid_color : source_color = vec3(0.32, 0.92, 1.0);
uniform vec3 outer_color : source_color = vec3(0.14, 0.56, 0.96);
uniform float emission_strength : hint_range(0.5, 10.0) = 3.2;
uniform float flame_speed : hint_range(0.5, 12.0) = 4.6;
uniform float wobble_amp : hint_range(0.0, 0.25) = 0.045;
uniform float alpha_boost : hint_range(0.2, 1.0) = 0.92;
uniform bool is_core = false;

varying vec3 v_world_pos;
varying vec3 v_local_pos;
varying vec3 v_normal_v;
varying float v_flicker;

float hash31(vec3 p) {
	p = fract(p * vec3(127.1, 311.7, 74.7));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);
	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	return mix(
		mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y),
		u.z
	);
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float t = TIME * flame_speed;
	float phase = wp.x * 2.7 + wp.z * 2.3;
	float flicker = 0.85 + 0.15 * sin(t * 2.1 + phase) + 0.08 * cos(t * 3.9 - phase * 1.4);

	// Rising turbulent flame sway + gentle breathing pulse
	float n1 = sin(t * 1.8 + wp.y * 9.0 + phase);
	float n2 = cos(t * 2.6 + wp.y * 13.0 - phase * 0.8);
	float up_factor = is_core ? 0.35 : 1.0;

	vec3 disp = vec3(
		n1 * wobble_amp * up_factor,
		(sin(t * 2.3 + phase) * 0.5 + 0.5) * wobble_amp * 0.9 * up_factor,
		n2 * wobble_amp * up_factor
	);
	VERTEX += disp + NORMAL * (sin(t * 3.1 + phase) * wobble_amp * 0.35);

	wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;
	v_local_pos = VERTEX;
	v_normal_v = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_flicker = flicker;
}

void fragment() {
	float t = TIME * flame_speed;
	vec3 flow = vec3(v_world_pos.x * 3.2, v_world_pos.y * 4.2 - t * 1.15, v_world_pos.z * 3.2);
	float n_main = vnoise3(flow);
	float n_fine = vnoise3(flow * 2.25 + vec3(4.2, -t * 0.6, 7.8));
	float fire = clamp(n_main * 0.65 + n_fine * 0.35, 0.0, 1.0);

	float fresnel = pow(1.0 - clamp(abs(dot(normalize(v_normal_v), normalize(VIEW))), 0.0, 1.0), 1.8);

	vec3 col;
	float alpha_out;
	if (is_core) {
		float hot = smoothstep(0.15, 0.82, 1.0 - fresnel * 0.75 + (fire - 0.5) * 0.32);
		col = mix(mid_color, core_color, hot);
		col = mix(col, outer_color, fresnel * 0.45);
		alpha_out = 1.0;
	} else {
		float body = smoothstep(0.18, 0.88, fire * 0.78 + (1.0 - fresnel) * 0.42);
		col = mix(outer_color, mid_color, body);
		col = mix(col, core_color, smoothstep(0.62, 0.95, body));
		alpha_out = clamp(smoothstep(0.12, 0.55, fire + (1.0 - fresnel) * 0.5) * alpha_boost, 0.18, 1.0);
	}

	ALBEDO = col * emission_strength * v_flicker;
	ALPHA = alpha_out;
}
