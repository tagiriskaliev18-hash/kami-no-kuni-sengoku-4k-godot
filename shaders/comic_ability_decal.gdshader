shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Comic-Book Sumi-e Ability Targeting Decal
// Authentic Okami HD / Vagabond / Ukiyo-e hand-brushed ground targeting shader
// Zero plastic neon: bold sumi-e ink contours, mineral pigment fills, angled
// Ben-Day comic halftone screens, dry-brush kasure bristles & washi highlights.
//
// Modes:
//   0 = Impact Enso Circle (AoE / Celestial Brush)
//   1 = Dashed Sumi-e Cast Range Ring
//   2 = Directional Ink Slash / Wedge Corridor Beam
//   3 = Unit Lock-On 4-Corner Ink Crosshair
// =============================================================================

uniform int decal_mode = 0;
uniform vec4 ink_color : source_color = vec4(0.06, 0.04, 0.09, 1.0);
uniform vec4 fill_color : source_color = vec4(1.0, 0.55, 0.16, 0.92);
uniform vec4 paper_accent : source_color = vec4(1.0, 0.96, 0.84, 1.0);
uniform float pulse_time = 0.0;
uniform float intensity = 1.0;
uniform float uv_rotation = 0.0;
uniform float aspect_override = 0.0;

const float K_PI = 3.14159265359;
const float K_TAU = 6.28318530718;

varying float v_aspect;
varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	v += 0.62 * vnoise(p);
	v += 0.38 * vnoise(p * 2.13 + vec2(11.7, 5.3));
	return v;
}

mat2 rot2(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, -s), vec2(s, c));
}

// Signed distance to a 2D line segment from a to b
float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.00001), 0.0, 1.0);
	return length(pa - ba * h);
}

// Angled 30-degree comic Ben-Day halftone screen (crisp print dots, never blurry!)
float ben_day_dots(vec2 p, float freq, float fill_factor) {
	vec2 rp = rot2(0.52359877) * p * freq;
	vec2 cell = fract(rp) - 0.5;
	float d = length(cell);
	float r_dot = sqrt(clamp(fill_factor, 0.0, 1.0)) * 0.43;
	float aa = clamp(fwidth(d) * 1.15, 0.025, 0.09);
	return 1.0 - smoothstep(r_dot - aa, r_dot + aa, d);
}

// Layer helper: composite src (rgb, a) cleanly over dst (rgb, a) using straight alpha
vec4 over_layer(vec4 dst, vec3 src_rgb, float src_a) {
	float sa = clamp(src_a, 0.0, 1.0);
	float out_a = sa + dst.a * (1.0 - sa);
	vec3 out_rgb = (out_a > 0.0005)
		? (src_rgb * sa + dst.rgb * dst.a * (1.0 - sa)) / out_a
		: dst.rgb;
	return vec4(out_rgb, out_a);
}

void vertex() {
	float sx = max(0.001, length(MODEL_MATRIX[0].xyz));
	float sy = max(0.001, length(MODEL_MATRIX[1].xyz));
	float sz = max(0.001, length(MODEL_MATRIX[2].xyz));
	// Supports both PlaneMesh (XZ plane, normal +Y), QuadMesh (XY plane, normal +Z),
	// and terrain-conforming subdivided ArrayMeshes (using aspect_override for Mode 2 beams!)
	float len_v = (abs(NORMAL.y) > 0.5) ? sz : sy;
	v_aspect = (aspect_override > 0.05) ? clamp(aspect_override, 0.25, 16.0) : clamp(len_v / sx, 0.25, 12.0);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (decal_mode != 2 && abs(uv_rotation) > 0.0001) {
		p = rot2(uv_rotation) * p;
	}
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Subtle washi-paper fiber variation so pigment feels hand-printed, never flat digital fill
	float paper_grain = 0.94 + 0.06 * fbm2(UV * vec2(18.0, 18.0 * v_aspect));
	vec3 pig_rgb = fill_color.rgb * paper_grain;
	vec3 ink_rgb = ink_color.rgb;
	vec3 hi_rgb = mix(fill_color.rgb, paper_accent.rgb, 0.78);

	vec4 out_col = vec4(0.0);

	// =========================================================================
	// MODE 0: IMPACT ENSO CIRCLE (Hand-Brushed 円相 + Ben-Day Halftone + Ticks)
	// =========================================================================
	if (decal_mode == 0) {
		float breathe = 0.985 + 0.015 * sin(pulse_time * 3.6);
		vec2 q = p / breathe;
		float qr = length(q);
		float qang = atan(q.y, q.x);

		// 1. Interior subtle Ukiyo-e pigment wash + 30-degree Ben-Day comic halftone
		float inner_mask = 1.0 - smoothstep(0.79, 0.84, qr);
		if (inner_mask > 0.002) {
			// Soft radial rim wash (clean center for unit readability, richer near perimeter)
			float rim_grad = smoothstep(0.14, 0.82, qr);
			float wash_a = (0.06 + 0.16 * rim_grad) * inner_mask;
			out_col = over_layer(out_col, pig_rgb, wash_a);

			// Angled Ben-Day comic halftone dots fading cleanly toward center
			float dot_density = smoothstep(0.16, 0.80, qr) * 0.58;
			float dots = ben_day_dots(q, 11.5, dot_density) * inner_mask;
			vec3 dot_col = mix(pig_rgb * 0.92, ink_rgb, smoothstep(0.56, 0.82, qr) * 0.34);
			out_col = over_layer(out_col, dot_col, dots * 0.52);

			// Delicate broken woodblock registration inner circle at r = 0.56
			float reg_n = vnoise(vec2(qang * 6.0, 3.1));
			float reg_gap = smoothstep(0.24, 0.42, reg_n);
			float reg_d = abs(qr - 0.56);
			float reg_aa = clamp(fwidth(reg_d) * 1.2, 0.006, 0.022);
			float reg_line = (1.0 - smoothstep(0.008 - reg_aa, 0.012 + reg_aa, reg_d)) * reg_gap;
			out_col = over_layer(out_col, ink_rgb, reg_line * 0.48);
		}

		// 2. Authentic Hand-Brushed Japanese Enso (円相) Outer Ink Ring
		float start_a = -0.82 * K_PI;
		float arc_len = 1.87 * K_PI; // Crisp ~23 deg calligraphy entry/exit gap
		float sweep = mod(qang - start_a + K_TAU * 2.0, K_TAU);
		float u_arc = sweep / arc_len;

		if (sweep <= arc_len + 0.08) {
			float uc = clamp(u_arc, 0.0, 1.0);
			float wobble = 0.017 * sin(uc * 11.0 + 0.5) + 0.009 * cos(uc * 23.0 - 0.8)
				+ (vnoise(vec2(uc * 14.0, 2.7)) - 0.5) * 0.020;
			float r_mid = 0.845 + wobble;

			// Calligraphic brush pressure: bold entry dab -> full belly -> tapered kasure tail
			float entry_t = smoothstep(0.0, 0.08, uc);
			float exit_t = 1.0 - smoothstep(0.62, 1.0, uc) * 0.72;
			float end_cap = smoothstep(0.0, 0.025, uc) * (1.0 - smoothstep(0.955, 1.0, uc));
			float half_w = (0.036 + 0.044 * sin(uc * K_PI) + 0.014 * entry_t) * (0.42 + 0.58 * exit_t) * end_cap;

			float d_ring = abs(qr - r_mid);
			float aa = clamp(fwidth(d_ring) * 1.2, 0.006, 0.024);

			// Dry-brush bristle texture (kasure) along trailing 42% of stroke
			float bristle = 1.0;
			if (uc > 0.54) {
				float k_str = smoothstep(0.54, 0.96, uc);
				float ridges = 0.5 + 0.5 * sin((qr - r_mid) * 135.0 + vnoise(vec2(uc * 18.0, qr * 24.0)) * 3.8);
				bristle = mix(1.0, smoothstep(0.22, 0.76, ridges), k_str * 0.85);
			}

			// Outer bold black sumi-e ink outline framing the vivid pigment stroke
			float ink_hw = half_w + 0.020 * end_cap;
			float ink_mask = (1.0 - smoothstep(ink_hw - aa, ink_hw + aa, d_ring)) * bristle;
			// Pigment stroke core inside the sumi-e ink border
			float pig_hw = max(0.0, half_w - 0.004);
			float pig_mask = (1.0 - smoothstep(pig_hw - aa, pig_hw + aa, d_ring)) * bristle;
			// Crisp washi paper highlight edge hugging the inner curve of the Enso
			float hi_d = abs((qr - r_mid) + pig_hw * 0.42);
			float hi_mask = (1.0 - smoothstep(0.010 - aa, 0.016 + aa, hi_d)) * pig_mask * 0.82;

			out_col = over_layer(out_col, ink_rgb, ink_mask * 0.96);
			out_col = over_layer(out_col, pig_rgb, pig_mask * 0.96);
			out_col = over_layer(out_col, hi_rgb, hi_mask);
		}

		// Organic calligraphy brush-flick ink splatter dots near Enso opening
		vec2 sp0 = vec2(cos(start_a - 0.14), sin(start_a - 0.14)) * 0.88;
		vec2 sp1 = vec2(cos(start_a + arc_len + 0.12), sin(start_a + arc_len + 0.12)) * 0.82;
		vec2 sp2 = vec2(cos(start_a + arc_len + 0.24), sin(start_a + arc_len + 0.24)) * 0.89;
		float d_sp = min(length(q - sp0) - 0.028, min(length(q - sp1) - 0.022, length(q - sp2) - 0.016));
		float sp_aa = clamp(fwidth(d_sp), 0.005, 0.02);
		out_col = over_layer(out_col, ink_rgb, (1.0 - smoothstep(0.0, sp_aa + 0.010, d_sp)) * 0.92);
		out_col = over_layer(out_col, pig_rgb, (1.0 - smoothstep(-0.012, -0.004 + sp_aa, d_sp)) * 0.88);

		// 3. Four Hand-Inked Cardinal Compass Ticks (N / E / S / W)
		vec2 qa = abs(q);
		// Fold into one cardinal axis (major axis along X, minor along Y)
		vec2 card = (qa.x >= qa.y) ? qa : qa.yx;
		float tick_t = clamp((card.x - 0.70) / 0.27, 0.0, 1.0);
		float tick_w = mix(0.014, 0.030, tick_t) * (1.0 - smoothstep(0.88, 1.0, tick_t));
		float tick_x_mask = step(0.68, card.x) * (1.0 - smoothstep(0.95, 0.985, card.x));
		float tick_d = card.y - tick_w;
		float t_aa = clamp(fwidth(card.y) * 1.2, 0.005, 0.02);
		float tick_ink = (1.0 - smoothstep(0.014 - t_aa, 0.018 + t_aa, tick_d)) * tick_x_mask;
		float tick_core = (1.0 - smoothstep(-0.002 - t_aa, 0.002 + t_aa, tick_d)) * tick_x_mask;
		out_col = over_layer(out_col, ink_rgb, tick_ink * 0.96);
		out_col = over_layer(out_col, paper_accent.rgb, tick_core * 0.94);

		// 4. Subtle Inner Hand-Brushed Impact Crosshair (open center eye)
		float cross_pulse = 1.0 + 0.08 * sin(pulse_time * 5.2);
		vec2 cp = qa / cross_pulse;
		vec2 cc = (cp.x >= cp.y) ? cp : cp.yx;
		float arm_mask = smoothstep(0.048, 0.068, cc.x) * (1.0 - smoothstep(0.155, 0.185, cc.x));
		float arm_w = mix(0.016, 0.007, clamp((cc.x - 0.05) / 0.13, 0.0, 1.0));
		float arm_d = cc.y - arm_w;
		float c_aa = clamp(fwidth(cc.y) * 1.2, 0.004, 0.018);
		float cross_ink = (1.0 - smoothstep(0.012 - c_aa, 0.016 + c_aa, arm_d)) * arm_mask;
		float cross_core = (1.0 - smoothstep(-0.002 - c_aa, 0.002 + c_aa, arm_d)) * arm_mask;
		out_col = over_layer(out_col, ink_rgb, cross_ink * 0.92);
		out_col = over_layer(out_col, hi_rgb, cross_core * 0.92);
	}

	// =========================================================================
	// MODE 1: DASHED SUMI-E CAST RANGE RING (Drawn onto Sengoku Map Scroll)
	// =========================================================================
	else if (decal_mode == 1) {
		float rot_ang = ang + pulse_time * 0.14;
		float r_wobble = 0.007 * sin(rot_ang * 9.0 + 0.4) + 0.004 * cos(rot_ang * 17.0);
		float r_ring = 0.915 + r_wobble;

		// Faint parchment-pigment whisper just inside boundary (keeps battlefield clear!)
		float inner_whisper = smoothstep(0.80, 0.91, r) * (1.0 - smoothstep(0.91, 0.935, r));
		out_col = over_layer(out_col, pig_rgb, inner_whisper * 0.085);

		// 20 hand-brushed calligraphic ink dashes with tapered brush lifts & dry-brush gaps
		float dash_count = 20.0;
		float sector = mod(rot_ang + K_TAU * 2.0, K_TAU) / (K_TAU / dash_count);
		float dash_idx = floor(sector);
		float u_dash = fract(sector); // 0..1 within each dash period

		// Slight per-dash length & pressure variation so it looks genuinely hand-brushed
		float dash_seed = hash21(vec2(dash_idx, 7.13));
		float dash_end = 0.64 + 0.10 * dash_seed;
		float dash_u = clamp(u_dash / dash_end, 0.0, 1.0);
		float in_dash = smoothstep(0.0, 0.07, u_dash) * (1.0 - smoothstep(dash_end - 0.11, dash_end + 0.02, u_dash));

		// Delicate dry-brush bristle flick at the tail of each dash
		float tail_kasure = 1.0;
		if (dash_u > 0.62) {
			float kt = smoothstep(0.62, 1.0, dash_u);
			float fibers = 0.5 + 0.5 * sin((r - r_ring) * 210.0 + dash_idx * 4.7);
			tail_kasure = mix(1.0, smoothstep(0.28, 0.78, fibers), kt * 0.75);
		}

		float taper = 0.55 + 0.45 * sin(dash_u * K_PI);
		float half_w = 0.017 * taper;
		float d_ring = abs(r - r_ring);
		float aa = clamp(fwidth(d_ring) * 1.25, 0.004, 0.018);

		float ink_hw = half_w + 0.012;
		float ink_m = (1.0 - smoothstep(ink_hw - aa, ink_hw + aa, d_ring)) * in_dash * tail_kasure;
		float core_m = (1.0 - smoothstep(half_w - aa, half_w + aa, d_ring)) * in_dash * tail_kasure;

		vec3 range_core = mix(pig_rgb, paper_accent.rgb, 0.36);
		out_col = over_layer(out_col, ink_rgb, ink_m * 0.90);
		out_col = over_layer(out_col, range_core, core_m * 0.88);

		// Secondary delicate inner sumi-e hairline accent
		float d_sub = abs(r - (r_ring - 0.044));
		float sub_gap = smoothstep(0.32, 0.56, vnoise(vec2(rot_ang * 12.0, 1.9)));
		float sub_m = (1.0 - smoothstep(0.003, 0.008 + aa, d_sub)) * sub_gap;
		out_col = over_layer(out_col, ink_rgb, sub_m * 0.36);

		// 4 crisp cardinal compass diamond brush-marks anchored on the ring
		vec2 rp = rot2(-pulse_time * 0.14) * p;
		vec2 qa = abs(rp);
		vec2 card = (qa.x >= qa.y) ? qa : qa.yx;
		float dm = abs(card.x - 0.915) + abs(card.y) * 1.35;
		float dm_aa = clamp(fwidth(dm), 0.004, 0.018);
		out_col = over_layer(out_col, ink_rgb, (1.0 - smoothstep(0.036 - dm_aa, 0.042 + dm_aa, dm)) * 0.94);
		out_col = over_layer(out_col, paper_accent.rgb, (1.0 - smoothstep(0.019 - dm_aa, 0.024 + dm_aa, dm)) * 0.94);
	}

	// =========================================================================
	// MODE 2: DIRECTIONAL INK SLASH / WEDGE BEAM (Fissure / Fireball Corridor)
	// UV.x: 0..1 across width (-1..+1), UV.y: 0 = hero base -> 1 = beam tip
	// =========================================================================
	else if (decal_mode == 2) {
		float u = UV.x * 2.0 - 1.0;
		float abs_u = abs(u);
		float v = UV.y;
		float v_len = v * v_aspect; // Isotropic metric length coordinate

		// Organic hand-brushed corridor width taper + subtle sumi-e ink wobble
		float base_pinch = mix(0.76, 1.0, smoothstep(0.0, 0.09, v));
		float tip_taper = mix(1.0, 0.62, smoothstep(0.88, 1.0, v));
		float edge_wobble = (vnoise(vec2(v_len * 3.8, sign(u) * 2.3 + 4.1)) - 0.5) * 0.075
			+ 0.022 * sin(v_len * 7.5 + sign(u) * 1.4);
		float half_corr = clamp(0.84 * base_pinch * tip_taper + edge_wobble, 0.30, 0.94);

		// Clean calligraphy brush entry at hero feet (v=0) and spear-tip finish (v=1)
		float v_env = smoothstep(0.0, 0.045, v) * (1.0 - smoothstep(0.955, 1.0, v));
		float aa_u = clamp(fwidth(abs_u) * 1.25, 0.010, 0.045);

		float inside_mask = (1.0 - smoothstep(half_corr - aa_u, half_corr + aa_u, abs_u)) * v_env;

		if (inside_mask > 0.002) {
			// 1. Subtle warm mineral-pigment base wash
			float flank_grad = smoothstep(0.08, half_corr, abs_u);
			out_col = over_layer(out_col, pig_rgb, (0.14 + 0.16 * flank_grad) * inside_mask);

			// 2. Isotropic 30-degree Ben-Day comic halftone denser along corridor flanks
			vec2 metric_p = vec2(u * 0.5, v_len * 0.5);
			float dot_fill = smoothstep(0.12, half_corr * 0.95, abs_u) * 0.60;
			float dots = ben_day_dots(metric_p, 8.5, dot_fill) * inside_mask;
			vec3 dot_rgb = mix(pig_rgb * 0.90, ink_rgb, smoothstep(0.42, half_corr, abs_u) * 0.36);
			out_col = over_layer(out_col, dot_rgb, dots * 0.56);

			// 3. Flowing Manga Action Speed-Lines streaking forward toward target tip
			float lane_id = floor((u + 1.0) * 12.0);
			float lane_f = fract((u + 1.0) * 12.0) - 0.5;
			float lane_seed = hash21(vec2(lane_id, 3.71));
			float streak_phase = fract(v_len * (0.48 + 0.35 * lane_seed) - pulse_time * (2.6 + 1.4 * lane_seed) + lane_seed * 6.0);
			float streak_len = smoothstep(0.0, 0.12, streak_phase) * (1.0 - smoothstep(0.32, 0.68, streak_phase));
			float lane_w = mix(0.08, 0.18, lane_seed);
			float line_m = (1.0 - smoothstep(lane_w, lane_w + 0.10, abs(lane_f))) * streak_len;
			// Keep speed lines brisk and readable along inner corridor
			float speed_mask = line_m * smoothstep(0.05, 0.28, abs_u) * (1.0 - smoothstep(half_corr - 0.14, half_corr, abs_u)) * inside_mask;
			vec3 speed_col = (lane_seed > 0.45) ? hi_rgb : ink_rgb;
			out_col = over_layer(out_col, speed_col, speed_mask * ((lane_seed > 0.45) ? 0.52 : 0.42));

			// 4. Four Animated Forward-Marching Hand-Drawn Calligraphy Chevron Arrows (>>>)
			// Apex at u=0 has larger v than wings at |u|>0 -> points forward toward v=1 (tip)!
			float chev_slope = 0.44 / max(1.0, v_aspect * 0.52);
			float chev_wobble = (vnoise(vec2(abs_u * 9.0, v * 8.0)) - 0.5) * 0.035;
			float chev_wave = (v + abs_u * chev_slope + chev_wobble) * 4.0 - pulse_time * 1.45;
			float chev_frac = fract(chev_wave) - 0.5;
			float chev_d = abs(chev_frac);

			// Bold calligraphy brush taper: thick confident apex, sharp tapered swept wings
			float wing_limit = half_corr * 0.78;
			float wing_u = clamp(abs_u / max(0.1, wing_limit), 0.0, 1.0);
			float wing_mask = 1.0 - smoothstep(wing_limit - 0.08, wing_limit + 0.02, abs_u);
			float chev_env = smoothstep(0.04, 0.12, v) * (1.0 - smoothstep(0.88, 0.96, v)) * wing_mask;

			float chev_thick = mix(0.115, 0.040, pow(wing_u, 1.15));
			float c_aa = clamp(fwidth(chev_wave) * 1.15, 0.020, 0.075);

			// Bold dark sumi-e ink contour around each chevron + crisp bright inner fill
			float chev_ink = (1.0 - smoothstep(chev_thick + 0.048 - c_aa, chev_thick + 0.058 + c_aa, chev_d)) * chev_env;
			float chev_core = (1.0 - smoothstep(chev_thick - c_aa, chev_thick + 0.010 + c_aa, chev_d)) * chev_env;
			float chev_hi = (1.0 - smoothstep(chev_thick * 0.42 - c_aa, chev_thick * 0.48 + c_aa, abs(chev_frac - 0.02))) * chev_core;

			out_col = over_layer(out_col, ink_rgb, chev_ink * 0.96);
			out_col = over_layer(out_col, pig_rgb, chev_core * 0.94);
			out_col = over_layer(out_col, paper_accent.rgb, chev_hi * 0.86);
		}

		// 5. Thick Double Hand-Brushed Sumi-e Corridor Borders + Tip Brush Cap
		float d_edge = abs(abs_u - half_corr);
		float border_ink = (1.0 - smoothstep(0.068 - aa_u, 0.082 + aa_u, d_edge)) * v_env;
		float border_pig = (1.0 - smoothstep(0.032 - aa_u, 0.044 + aa_u, d_edge)) * v_env;
		float border_hi = (1.0 - smoothstep(0.012 - aa_u, 0.020 + aa_u, abs(abs_u - (half_corr - 0.014)))) * border_pig;

		// Secondary crisp inner ink pinstripe parallel to outer border
		float d_inner_rail = abs(abs_u - (half_corr - 0.135));
		float rail_kasure = smoothstep(0.18, 0.42, vnoise(vec2(v_len * 5.2, sign(u) * 3.1)));
		float inner_rail = (1.0 - smoothstep(0.016 - aa_u, 0.026 + aa_u, d_inner_rail)) * v_env * rail_kasure;

		// Crisp brushed forward tip accent bar
		float tip_cap = smoothstep(0.925, 0.960, v) * (1.0 - smoothstep(0.965, 0.992, v)) * (1.0 - smoothstep(half_corr - 0.04, half_corr + 0.06, abs_u));

		out_col = over_layer(out_col, ink_rgb, inner_rail * 0.72);
		out_col = over_layer(out_col, ink_rgb, border_ink * 0.96);
		out_col = over_layer(out_col, pig_rgb, border_pig * 0.96);
		out_col = over_layer(out_col, paper_accent.rgb, border_hi * 0.85);
		out_col = over_layer(out_col, ink_rgb, tip_cap * 0.92);
		out_col = over_layer(out_col, paper_accent.rgb, tip_cap * 0.75 * smoothstep(0.942, 0.962, v));
	}

	// =========================================================================
	// MODE 3: UNIT LOCK-ON INK CROSSHAIR (Rotating 4-Corner Brackets ⌜ ⌝ ⌞ ⌟)
	// =========================================================================
	else {
		float lock_pulse = 0.94 + 0.06 * sin(pulse_time * 6.0);
		vec2 rp = rot2(pulse_time * 0.65) * p;
		vec2 q = abs(rp) / lock_pulse; // 4-fold corner symmetry

		// 1. Subtle crimson Ben-Day comic warning screen inside lock ring
		float lock_inner = 1.0 - smoothstep(0.40, 0.48, r);
		if (lock_inner > 0.002) {
			float dots = ben_day_dots(p, 9.0, (1.0 - smoothstep(0.0, 0.46, r)) * 0.45) * lock_inner;
			out_col = over_layer(out_col, pig_rgb, (0.10 + dots * 0.44) * lock_inner);
		}

		// 2. Pulsing Hand-Brushed Inner Sumi-e Ink Ring
		float r_in = 0.44 + 0.025 * sin(pulse_time * 6.0) + 0.010 * sin(ang * 7.0);
		float d_in = abs(r - r_in);
		float in_aa = clamp(fwidth(d_in) * 1.2, 0.006, 0.022);
		float in_ink = 1.0 - smoothstep(0.044 - in_aa, 0.050 + in_aa, d_in);
		float in_core = 1.0 - smoothstep(0.020 - in_aa, 0.026 + in_aa, d_in);
		float in_hi = 1.0 - smoothstep(0.008 - in_aa, 0.013 + in_aa, abs(r - (r_in - 0.006)));

		out_col = over_layer(out_col, ink_rgb, in_ink * 0.95);
		out_col = over_layer(out_col, pig_rgb, in_core * 0.95);
		out_col = over_layer(out_col, hi_rgb, in_hi * 0.72);

		// 3. Rotating 4-Corner Bold Comic Ink Brackets (⌜ ⌝ ⌞ ⌟)
		// Two orthogonal tapered calligraphy brush arms meeting at corner (0.64, 0.64)
		vec2 corner = vec2(0.64, 0.64);
		float d_arm_h = sd_segment(q, vec2(0.30, corner.y), corner);
		float d_arm_v = sd_segment(q, vec2(corner.x, 0.30), corner);
		float d_brack = min(d_arm_h, d_arm_v);

		// Organic hand-inked brush swell at corner vertex, crisp taper at arm tips
		float dist_corner = length(q - corner);
		float b_thick = mix(0.056, 0.026, clamp(dist_corner / 0.36, 0.0, 1.0));
		float b_wobble = (vnoise(q * 18.0 + vec2(3.4, 1.7)) - 0.5) * 0.010;
		float b_dist = d_brack + b_wobble;
		float b_aa = clamp(fwidth(d_brack) * 1.2, 0.006, 0.024);

		float br_ink = 1.0 - smoothstep(b_thick + 0.026 - b_aa, b_thick + 0.032 + b_aa, b_dist);
		float br_core = 1.0 - smoothstep(b_thick - b_aa, b_thick + 0.006 + b_aa, b_dist);
		// Sharp washi highlight right at each corner elbow
		float br_elbow = (1.0 - smoothstep(0.055, 0.11, dist_corner)) * br_core;

		// Diagonal inward target-lock pointer tick from each corner
		float d_diag = sd_segment(q, vec2(0.46, 0.46), vec2(0.63, 0.63));
		float dg_aa = clamp(fwidth(d_diag) * 1.2, 0.005, 0.020);
		float dg_ink = 1.0 - smoothstep(0.030 - dg_aa, 0.036 + dg_aa, d_diag);
		float dg_core = 1.0 - smoothstep(0.012 - dg_aa, 0.017 + dg_aa, d_diag);

		out_col = over_layer(out_col, ink_rgb, max(br_ink, dg_ink) * 0.98);
		out_col = over_layer(out_col, pig_rgb, max(br_core, dg_core) * 0.96);
		out_col = over_layer(out_col, paper_accent.rgb, max(br_elbow * 0.85, dg_core * 0.72));
	}

	// Keep output strictly in crisp matte Ukiyo-e / comic ink tonal range (ZERO plastic bloom neon!)
	float safe_intensity = clamp(intensity, 0.0, 1.5);
	vec3 final_rgb = clamp(out_col.rgb * mix(0.85, 1.08, clamp(safe_intensity, 0.0, 1.2)), vec3(0.0), vec3(1.12));
	float final_alpha = clamp(out_col.a * clamp(fill_color.a, 0.0, 1.0) * clamp(safe_intensity, 0.0, 1.25), 0.0, 0.98);

	ALBEDO = final_rgb;
	ALPHA = final_alpha;
}
