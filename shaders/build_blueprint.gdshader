shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded, fog_disabled;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — AAA Ukiyo-e Architectural Blueprint Ghost
// Real 3D building projection shader with animated drafting scan-band,
// crisp glowing Fresnel silhouette & 3 semantic states (Valid / Snapped / Blocked)
// =============================================================================

uniform vec4 primary_color : source_color = vec4(0.24, 0.94, 0.62, 0.56);
uniform vec4 rim_color : source_color = vec4(0.68, 1.0, 0.86, 1.0);
uniform float pulse_speed : hint_range(0.5, 10.0) = 2.6;
uniform float scan_speed : hint_range(0.5, 8.0) = 1.85;
uniform float is_blocked : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_local_pos;

void vertex() {
	v_local_pos = VERTEX;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndotv = clamp(abs(dot(n, v)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 2.2);

	// Crisp architectural scanline + subtle Edo drafting contour lines
	float scan_phase = fract(v_world_pos.y * 0.42 - TIME * scan_speed * 0.48);
	float scan_band = smoothstep(0.0, 0.14, scan_phase) * (1.0 - smoothstep(0.14, 0.34, scan_phase));
	float fine_lines = smoothstep(0.84, 0.98, abs(sin(v_world_pos.y * 10.5)));

	// Subtle breathing pulse (faster urgent pulse when placement is blocked)
	float speed = mix(pulse_speed, pulse_speed * 2.4, is_blocked);
	float pulse = 0.88 + 0.12 * sin(TIME * speed);

	// Soft top-to-bottom architectural gradient so roof silhouette pops cleanly
	float height_lift = clamp(v_local_pos.y * 0.16 + 0.45, 0.30, 1.18);

	vec3 base_rgb = primary_color.rgb * (0.78 + 0.26 * height_lift);
	vec3 col = mix(base_rgb, rim_color.rgb * 1.48, clamp(fresnel * 0.90 + scan_band * 0.50 + fine_lines * 0.18, 0.0, 1.0));
	col *= pulse;

	float alpha = clamp(primary_color.a * (0.68 + fresnel * 0.62 + scan_band * 0.28 + fine_lines * 0.08), 0.26, 0.90);
	ALBEDO = col;
	ALPHA = alpha;
}
