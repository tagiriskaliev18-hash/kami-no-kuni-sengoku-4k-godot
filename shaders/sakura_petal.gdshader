shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_opaque;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Organic Notched Japanese Sakura Petal
// Shapes a GPUParticles3D QuadMesh into a delicate cherry-blossom petal with
// teardrop stem taper, classic top-tip cleft notch (sakura-kiri), rose-pink to
// luminous ivory-pink gradient, and subtle dark-plum calligraphic rim.
// =============================================================================

uniform vec3 center_color : source_color = vec3(1.0, 0.72, 0.84);
uniform vec3 edge_color : source_color = vec3(1.0, 0.92, 0.96);
uniform vec3 rim_color : source_color = vec3(0.24, 0.09, 0.17);
uniform float rim_width : hint_range(0.01, 0.2) = 0.08;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.45;

void fragment() {
	// UV.y = 0 at top tip, 1 at bottom stem -> map t in [0..1] from stem (0) to tip (1)
	float x = UV.x * 2.0 - 1.0;
	float t = 1.0 - UV.y;
	float ax = abs(x);

	// Authentic cherry-blossom contour: slender stem base, fuller upper lobes
	float y_norm = clamp((t - 0.04) / 0.92, 0.0, 1.0);
	float half_width = sin(pow(y_norm, 1.16) * 3.14159265) * 0.88;
	float d_side = half_width - ax;

	// Delicate V-shaped sakura cleft notch at the top tip
	float top_ceiling = 0.96 - 0.22 * exp(-ax * 8.5);
	float d_top = (top_ceiling - t) * 2.2;
	float d_bot = (t - 0.04) * 2.6;

	float dist = min(d_side, min(d_top, d_bot));

	// Crisp alpha-cutout petal silhouette
	ALPHA = smoothstep(-0.03, 0.03, dist);
	ALPHA_SCISSOR_THRESHOLD = 0.5;

	// Soft rose-pink heart fading outward to luminous ivory-pink edges
	float edge_fade = smoothstep(0.30, 0.03, dist);
	float stem_blush = smoothstep(0.68, 0.14, t);
	float pink_w = clamp(stem_blush * 0.72 + (1.0 - edge_fade) * 0.42, 0.0, 1.0);
	vec3 petal_col = mix(edge_color, center_color, pink_w);

	// Subtle dark-plum calligraphic rim along the petal edge
	float rim = 1.0 - smoothstep(0.0, rim_width, dist);
	petal_col = mix(petal_col, rim_color, rim * rim_strength);

	// Blend lightly with per-particle tint while preserving luminous cherry glow
	ALBEDO = petal_col * mix(vec3(1.0), COLOR.rgb, 0.22);
}
