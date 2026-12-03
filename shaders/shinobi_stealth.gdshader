shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Shinobi Shadow-Cloak Stealth Shader
// Ghostly translucent indigo-violet Sumi-e camouflage veil for cloaked friendly
// Shinobi & Iga Jonin (unmistakably visible as "INVISIBLE / STEALTHED" to the
// owning player, while enemy stealthed Shinobi are completely hidden!).
// =============================================================================

uniform vec4 cloak_core_col : source_color = vec4(0.08, 0.06, 0.16, 1.0);
uniform vec4 cloak_rim_col : source_color = vec4(0.46, 0.34, 0.92, 1.0);
uniform float base_alpha : hint_range(0.08, 0.55) = 0.24;
uniform float rim_alpha : hint_range(0.10, 0.85) = 0.52;
uniform float shimmer_speed : hint_range(0.5, 6.0) = 2.6;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.35);

	// Rising wispy sumi-smoke ripple across silhouette
	float wave1 = sin(v_world_pos.y * 11.0 - TIME * shimmer_speed * 2.2 + v_world_pos.x * 4.5);
	float wave2 = cos(v_world_pos.y * 6.5 - TIME * shimmer_speed * 1.4 - v_world_pos.z * 5.0);
	float wisp = clamp(0.5 + 0.5 * (wave1 * 0.6 + wave2 * 0.4), 0.0, 1.0);

	vec3 col = mix(cloak_core_col.rgb, cloak_rim_col.rgb, fresnel * 0.85 + wisp * 0.18);
	ALBEDO = col;
	ROUGHNESS = 0.42;
	METALLIC = 0.15;
	EMISSION = cloak_rim_col.rgb * (fresnel * 1.35 + wisp * 0.22);
	ALPHA = clamp(base_alpha + fresnel * rim_alpha + wisp * 0.07, 0.14, 0.78);
}
