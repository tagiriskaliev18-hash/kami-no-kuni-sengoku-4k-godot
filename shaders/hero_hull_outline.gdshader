shader_type spatial;
render_mode cull_front, unshaded, fog_disabled;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Selective Inverted-Hull Hero/Demon Outline
// Matches AssetManager.ts HIGHLIGHT_OUTLINE_SPECS:
//   0 = Base Sumi-e Dark Ink (#0d0814)
//   1 = selected_ally        (#ffd84d -> #fff6c2)
//   2 = selected_enemy       (#ff3828 -> #ff8a75)
//   3 = hover_ally           (#fff0b0 -> #ffffff)
//   4 = hover_enemy          (#ff6b52 -> #ffb09e)
//   5 = hover_resource       (#7ef2a6 -> #d4ffe4)
// =============================================================================

uniform int highlight_mode : hint_range(0, 5) = 0;
uniform float outline_scale : hint_range(0.2, 3.0) = 1.25;
uniform float min_extrude : hint_range(0.002, 0.05) = 0.019;
uniform float max_extrude : hint_range(0.02, 0.30) = 0.155;

uniform bool use_custom_color = false;
uniform vec3 custom_outline_color : source_color = vec3(0.024, 0.018, 0.036); // Deep warm Vagabond / Okami Indian sumi-e ink
uniform vec3 custom_pulse_color : source_color = vec3(1.0, 0.96, 0.76);
uniform float custom_pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float custom_glow_boost : hint_range(0.5, 2.5) = 1.0;

uniform bool wind_sway = false;
uniform float wind_amp : hint_range(0.0, 0.35) = 0.06;
uniform float wind_speed : hint_range(0.1, 6.0) = 2.0;
uniform bool allow_chop_shake = false;

varying float v_cam_dist;

void get_mode_spec(
	int mode,
	out vec3 base_col,
	out vec3 pulse_col,
	out float mode_scale,
	out float pulse_amt,
	out float breath_amp,
	out float glow_boost
) {
	if (mode == 1) {
		// selected_ally: sleek imperial warm gold silhouette (linear HDR; zero blinding white stripes across armor plates!)
		base_col = vec3(0.760, 0.460, 0.085);
		pulse_col = vec3(0.940, 0.720, 0.220);
		mode_scale = 1.06;
		pulse_amt = 0.45;
		breath_amp = 0.032;
		glow_boost = 0.96;
	} else if (mode == 2) {
		// selected_enemy: crisp crimson-vermilion rim
		base_col = vec3(0.860, 0.085, 0.055);
		pulse_col = vec3(0.960, 0.240, 0.160);
		mode_scale = 1.24;
		pulse_amt = 0.40;
		breath_amp = 0.035;
		glow_boost = 1.05;
	} else if (mode == 3) {
		// hover_ally: subtle sunlit gold highlight
		base_col = vec3(0.840, 0.660, 0.240);
		pulse_col = vec3(0.960, 0.860, 0.520);
		mode_scale = 1.10;
		pulse_amt = 0.22;
		breath_amp = 0.020;
		glow_boost = 0.98;
	} else if (mode == 4) {
		// hover_enemy: crisp scarlet hover rim
		base_col = vec3(0.900, 0.160, 0.105);
		pulse_col = vec3(0.980, 0.360, 0.260);
		mode_scale = 1.18;
		pulse_amt = 0.28;
		breath_amp = 0.025;
		glow_boost = 1.02;
	} else if (mode == 5) {
		// hover_resource: clean jade-mint highlight
		base_col = vec3(0.180, 0.720, 0.360);
		pulse_col = vec3(0.460, 0.920, 0.620);
		mode_scale = 1.12;
		pulse_amt = 0.22;
		breath_amp = 0.020;
		glow_boost = 0.98;
	} else {
		// Deep warm Vagabond / Okami HD Indian sumi-e calligraphy ink silhouette
		base_col = vec3(0.016, 0.012, 0.024);
		pulse_col = base_col;
		mode_scale = 1.0;
		pulse_amt = 0.0;
		breath_amp = 0.0;
		glow_boost = 1.00;
	}
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	if (wind_sway) {
		float h = clamp(max(0.0, VERTEX.y - 0.55) * 0.22, 0.0, 1.35);
		float ph = wp.x * 0.18 + wp.z * 0.15;
		float t = TIME * (wind_speed * 0.56);
		float gust = 0.78 + 0.22 * sin(wp.x * 0.06 - t * 0.42);
		float sway = (sin(t + ph) * (wind_amp * 0.52) + cos(t * 1.45 + ph * 1.2) * (wind_amp * 0.16)) * gust;
		VERTEX.x += sway * h;
		VERTEX.z += sway * 0.58 * h;
		wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	}
	if (allow_chop_shake && INSTANCE_CUSTOM.r > 0.001) {
		float ch = max(0.0, VERTEX.y - 0.55);
		float crown_w = clamp(pow(ch * 0.22, 1.20), 0.0, 1.35);
		float amp = clamp(INSTANCE_CUSTOM.r, 0.0, 1.0);
		float sh_ph = INSTANCE_CUSTOM.a;
		vec2 sh_dir = vec2(INSTANCE_CUSTOM.g, INSTANCE_CUSTOM.b);
		vec2 sh_perp = vec2(-sh_dir.y, sh_dir.x);
		float whip = sin(sh_ph) * amp * crown_w * 0.18;
		float flutter = sin(sh_ph * 1.85 + VERTEX.x * 0.55 + VERTEX.z * 0.50) * amp * crown_w * 0.055 * 0.55;
		VERTEX.x += sh_dir.x * whip + sh_perp.x * flutter;
		VERTEX.z += sh_dir.y * whip + sh_perp.y * flutter;
		VERTEX.y += cos(sh_ph * 1.65 + VERTEX.x * 0.45 + VERTEX.z * 0.45) * amp * crown_w * 0.025 * 0.55;
		wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	}

	vec3 _b_col;
	vec3 _p_col;
	float mode_scale;
	float _p_amt;
	float breath_amp;
	float _glow;
	get_mode_spec(highlight_mode, _b_col, _p_col, mode_scale, _p_amt, breath_amp, _glow);

	// Distance-compensated calligraphic extrusion with strict far-zoom taper so selected units NEVER inflate into yellow blobs!
	vec4 mv_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float cam_dist = max(5.0, -mv_pos.z);
	float dist_thick = cam_dist <= 40.0
		? cam_dist * 0.00145
		: 40.0 * 0.00145 + (cam_dist - 40.0) * 0.00050;
	float breath = 1.0 + breath_amp * sin(TIME * 4.2);
	float eff_max = (highlight_mode == 1)
		? min(max_extrude, 0.022)
		: ((highlight_mode >= 2) ? min(max_extrude, 0.028) : min(max_extrude, 0.072));
	float far_taper = (highlight_mode == 1)
		? mix(1.0, 0.18, smoothstep(18.0, 44.0, cam_dist))
		: ((highlight_mode >= 2)
			? mix(1.0, 0.28, smoothstep(22.0, 52.0, cam_dist))
			: mix(1.0, 0.62, smoothstep(38.0, 92.0, cam_dist)));
	float eff_min = (highlight_mode >= 1) ? min(min_extrude * 0.35, 0.007) : (min_extrude * 0.65);
	float px_scale = clamp(dist_thick, eff_min, eff_max) * outline_scale * mode_scale * breath * far_taper;
	v_cam_dist = cam_dist;

	// Expressive Takehiko Inoue fude brush-pressure taper (organic thick-to-thin ink strokes, zero shimmer)
	float brush_pressure = clamp(
		0.76 + 0.36 * sin(wp.x * 0.95 + wp.y * 1.45 + wp.z * 0.85) * cos(wp.y * 1.10 - wp.x * 0.72),
		0.50,
		1.24
	);

	// Per-axis model scale compensation so thin limbs, pillars & scaled heroes get uniform world-space ink lines
	float sx = max(0.001, length(MODEL_MATRIX[0].xyz));
	float sy = max(0.001, length(MODEL_MATRIX[1].xyz));
	float sz = max(0.001, length(MODEL_MATRIX[2].xyz));
	vec3 inv_scale = vec3(1.0 / sx, 1.0 / sy, 1.0 / sz);
	vec3 n_safe = length(NORMAL) > 0.0001 ? NORMAL : vec3(0.0, 1.0, 0.0);
	vec3 world_n = normalize(mat3(MODEL_MATRIX) * (n_safe * inv_scale * inv_scale));
	vec3 x_hat = MODEL_MATRIX[0].xyz * inv_scale.x;
	vec3 y_hat = MODEL_MATRIX[1].xyz * inv_scale.y;
	vec3 z_hat = MODEL_MATRIX[2].xyz * inv_scale.z;
	vec3 local_dir = vec3(
		dot(world_n, x_hat) * inv_scale.x,
		dot(world_n, y_hat) * inv_scale.y,
		dot(world_n, z_hat) * inv_scale.z
	);

	VERTEX += local_dir * (px_scale * brush_pressure);
}

void fragment() {
	vec3 base_col;
	vec3 pulse_col;
	float _m_scale;
	float pulse_amt;
	float _breath;
	float glow_boost;
	get_mode_spec(highlight_mode, base_col, pulse_col, _m_scale, pulse_amt, _breath, glow_boost);

	if (use_custom_color) {
		base_col = custom_outline_color;
		pulse_col = custom_pulse_color;
		pulse_amt = custom_pulse_amount;
		glow_boost = custom_glow_boost;
	}

	float pulse = 0.5 + 0.5 * sin(TIME * 4.2);
	vec3 final_col = mix(base_col, pulse_col, pulse * pulse_amt) * glow_boost;

	// At far strategic camera zoom, soften selected-ally gold hull smoothly toward burnished dark-gold ink
	// so zoomed-out selected soldiers stay crisp & readable with ZERO glowing yellow blob!
	if (highlight_mode == 1 && !use_custom_color) {
		float far_dim = smoothstep(24.0, 54.0, v_cam_dist);
		final_col = mix(final_col, vec3(0.14, 0.095, 0.032), far_dim * 0.78);
	}

	// CRITICAL: Do NOT write ALPHA here — keep inverted-hull outline in OPAQUE pipeline so it ALWAYS
	// renders BEFORE SobelInkPostQuad's Fog of War cloud sea (ZERO black outlines leaking over fog!)
	ALBEDO = final_col;
}
