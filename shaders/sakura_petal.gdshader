shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Organic Notched Japanese Sakura Petal
// Soft alpha-blended (ZERO depth write -> ZERO Sobel black-square artifacts!)
// and Fog-of-War masked so drifting petals NEVER float over unexplored clouds.
// =============================================================================

uniform vec3 center_color : source_color = vec3(1.0, 0.72, 0.84);
uniform vec3 edge_color : source_color = vec3(1.0, 0.92, 0.96);
uniform vec3 rim_color : source_color = vec3(0.55, 0.24, 0.36);
uniform float rim_width : hint_range(0.01, 0.2) = 0.08;
uniform float rim_strength : hint_range(0.0, 1.0) = 0.24;

uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float world_size = 220.0;
uniform float fog_value_scale = 255.0;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fog_alpha = 1.0;
	if (use_fog_map) {
		vec2 map_uv = clamp((v_world_pos.xz + world_size * 0.5) / max(world_size, 1.0), vec2(0.002), vec2(0.998));
		float fog_raw = texture(fog_map, map_uv).r * fog_value_scale;
		fog_alpha = smoothstep(0.65, 1.25, fog_raw);
		if (fog_alpha < 0.03) {
			discard;
		}
	}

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
	float shape_a = smoothstep(-0.04, 0.06, dist);
	if (shape_a < 0.02) {
		discard;
	}

	// Soft rose-pink heart fading outward to luminous ivory-pink edges
	float edge_fade = smoothstep(0.30, 0.03, dist);
	float stem_blush = smoothstep(0.68, 0.14, t);
	float pink_w = clamp(stem_blush * 0.72 + (1.0 - edge_fade) * 0.42, 0.0, 1.0);
	vec3 petal_col = mix(edge_color, center_color, pink_w);

	// Soft plum blossom edge tint
	float rim = 1.0 - smoothstep(0.0, rim_width, dist);
	petal_col = mix(petal_col, rim_color, rim * rim_strength);

	ALBEDO = petal_col * mix(vec3(1.0), COLOR.rgb, 0.22);
	ALPHA = shape_a * fog_alpha * 0.90;
}
