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
uniform float outline_scale : hint_range(0.2, 3.0) = 1.05;
uniform float min_extrude : hint_range(0.002, 0.05) = 0.012;
uniform float max_extrude : hint_range(0.02, 0.30) = 0.145;

uniform bool use_custom_color = false;
uniform vec3 custom_outline_color : source_color = vec3(0.051, 0.031, 0.078); // #0d0814
uniform vec3 custom_pulse_color : source_color = vec3(1.0, 0.96, 0.76);
uniform float custom_pulse_amount : hint_range(0.0, 1.0) = 0.0;
uniform float custom_glow_boost : hint_range(0.5, 2.5) = 1.0;

uniform bool wind_sway = false;
uniform float wind_amp : hint_range(0.0, 0.35) = 0.06;
uniform float wind_speed : hint_range(0.1, 6.0) = 2.0;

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
		// selected_ally: 0xffd84d -> 0xfff6c2
		base_col = vec3(1.000, 0.847, 0.302);
		pulse_col = vec3(1.000, 0.965, 0.761);
		mode_scale = 1.65;
		pulse_amt = 0.65;
		breath_amp = 0.055;
		glow_boost = 1.22;
	} else if (mode == 2) {
		// selected_enemy: 0xff3828 -> 0xff8a75
		base_col = vec3(1.000, 0.220, 0.157);
		pulse_col = vec3(1.000, 0.541, 0.459);
		mode_scale = 1.65;
		pulse_amt = 0.45;
		breath_amp = 0.050;
		glow_boost = 1.20;
	} else if (mode == 3) {
		// hover_ally: 0xfff0b0 -> 0xffffff
		base_col = vec3(1.000, 0.941, 0.690);
		pulse_col = vec3(1.000, 1.000, 1.000);
		mode_scale = 1.38;
		pulse_amt = 0.25;
		breath_amp = 0.025;
		glow_boost = 1.10;
	} else if (mode == 4) {
		// hover_enemy: 0xff6b52 -> 0xffb09e
		base_col = vec3(1.000, 0.420, 0.322);
		pulse_col = vec3(1.000, 0.690, 0.620);
		mode_scale = 1.45;
		pulse_amt = 0.30;
		breath_amp = 0.030;
		glow_boost = 1.12;
	} else if (mode == 5) {
		// hover_resource: 0x7ef2a6 -> 0xd4ffe4
		base_col = vec3(0.494, 0.949, 0.651);
		pulse_col = vec3(0.831, 1.000, 0.894);
		mode_scale = 1.35;
		pulse_amt = 0.25;
		breath_amp = 0.025;
		glow_boost = 1.08;
	} else {
		// Base sumi-e calligraphy dark ink: 0x0d0814
		base_col = vec3(0.051, 0.031, 0.078);
		pulse_col = base_col;
		mode_scale = 1.00;
		pulse_amt = 0.0;
		breath_amp = 0.0;
		glow_boost = 1.00;
	}
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	if (wind_sway) {
		float h = max(0.0, VERTEX.y - 0.35);
		float ph = wp.x * 0.45 + wp.z * 0.35;
		float t = TIME * wind_speed;
		float sway = sin(t + ph) * wind_amp + cos(t * 1.7 + ph * 1.6) * (wind_amp * 0.35);
		VERTEX.x += sway * h;
		VERTEX.z += sway * 0.6 * h;
		wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	}

	vec3 _b_col;
	vec3 _p_col;
	float mode_scale;
	float _p_amt;
	float breath_amp;
	float _glow;
	get_mode_spec(highlight_mode, _b_col, _p_col, mode_scale, _p_amt, breath_amp, _glow);

	// Distance-compensated extrusion clamped to keep silhouettes crisp from 4m portrait to 90m tactical zoom
	vec4 mv_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float cam_dist = max(4.5, -mv_pos.z);
	float dist_thick = cam_dist <= 55.0
		? cam_dist * 0.00142
		: 55.0 * 0.00142 + (cam_dist - 55.0) * 0.00102;
	float breath = 1.0 + breath_amp * sin(TIME * 4.2);
	float px_scale = clamp(dist_thick, min_extrude, max_extrude) * outline_scale * mode_scale * breath;

	// Expressive calligraphic fude brush-pressure taper (low-frequency world wave, zero shimmer)
	float brush_pressure = clamp(
		0.74 + 0.34 * sin(wp.x * 0.95 + wp.y * 1.45 + wp.z * 0.85) * cos(wp.y * 1.10 - wp.x * 0.72),
		0.38,
		1.18
	);

	// Compensate uniform model scale so world thickness stays consistent across scaled heroes/bosses
	float scale_x = length(MODEL_MATRIX[0].xyz);
	float scale_y = length(MODEL_MATRIX[1].xyz);
	float scale_z = length(MODEL_MATRIX[2].xyz);
	float avg_scale = max(0.001, (scale_x + scale_y + scale_z) / 3.0);

	VERTEX += normalize(NORMAL) * (px_scale * brush_pressure / avg_scale);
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

	ALBEDO = final_col;
	ALPHA = 1.0;
}
