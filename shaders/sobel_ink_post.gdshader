shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Refined Zoom-Aware Sumi-e Ink Post-Process
// Silhouette-first depth outlines + terrain-suppressed normal creases + dark
// surface protection so roofs, roads, grass, and dark armor NEVER crush black.
// =============================================================================

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest, repeat_disable;

group_uniforms ink_outline;
uniform bool enable_ink_pass = true;
uniform vec3 ink_color : source_color = vec3(0.024, 0.018, 0.036); // Deep warm Vagabond / Okami Indian sumi-e ink
uniform float outline_thickness : hint_range(0.5, 4.0) = 2.15;
uniform float depth_threshold : hint_range(0.01, 1.5) = 0.088;
uniform float normal_threshold : hint_range(0.05, 2.5) = 0.50;
uniform float luma_threshold : hint_range(0.1, 2.0) = 1.15;
uniform float luma_edge_weight : hint_range(0.0, 1.0) = 0.0;
uniform float ink_opacity : hint_range(0.0, 1.0) = 0.94;
uniform float fade_start : hint_range(20.0, 200.0) = 88.0;
uniform float fade_end : hint_range(40.0, 300.0) = 175.0;

group_uniforms washi_and_grading;
uniform float washi_grain_strength : hint_range(0.0, 0.12) = 0.048;
uniform bool enable_color_grading = true;
uniform vec3 shadow_indigo_tint : source_color = vec3(0.16, 0.22, 0.42);
uniform vec3 highlight_warm_tint : source_color = vec3(1.045, 1.005, 0.935);
uniform float grading_strength : hint_range(0.0, 1.0) = 0.28;
uniform float vibrance_boost : hint_range(0.8, 1.5) = 1.08;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float linearize_depth(vec2 uv, mat4 inv_proj, float far_clamp) {
	float raw_d = texture(depth_texture, uv).r;
	if (raw_d <= 0.00001) {
		return far_clamp;
	}
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_d);
	vec4 view_pos = inv_proj * vec4(ndc, 1.0);
	float lin = -view_pos.z / max(abs(view_pos.w), 0.00001);
	return clamp(lin, 0.05, far_clamp);
}

vec3 sample_view_normal(vec2 uv) {
	vec3 enc = texture(normal_roughness_texture, uv).xyz;
	vec3 n = enc * 2.0 - 1.0;
	float len_n = length(n);
	return len_n > 0.001 ? n / len_n : vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 scene_col = texture(screen_texture, uv).rgb;
	float eff_fade_start = max(fade_start, 72.0);
	float eff_fade_end = max(fade_end, 155.0);
	float far_clamp = eff_fade_end * 2.2;
	float center_depth = linearize_depth(uv, INV_PROJECTION_MATRIX, far_clamp);

	if (enable_ink_pass && center_depth < eff_fade_end) {
		// Resolution-invariant crisp fude calligraphy lineweight at both 1080p and 4K
		float res_scale = clamp(VIEWPORT_SIZE.y / 1440.0, 0.78, 1.55);
		float close_taper = mix(1.06, 1.24, smoothstep(8.0, 28.0, center_depth));
		float far_taper = mix(1.0, 0.72, smoothstep(44.0, eff_fade_end, center_depth));
		float px_step = max(1.15, outline_thickness * res_scale * close_taper * far_taper);
		vec2 texel = (1.0 / max(VIEWPORT_SIZE, vec2(1.0))) * px_step;

		vec2 o_tl = clamp(uv + vec2(-texel.x, -texel.y), vec2(0.001), vec2(0.999));
		vec2 o_tc = clamp(uv + vec2(0.0,      -texel.y), vec2(0.001), vec2(0.999));
		vec2 o_tr = clamp(uv + vec2( texel.x, -texel.y), vec2(0.001), vec2(0.999));
		vec2 o_ml = clamp(uv + vec2(-texel.x,  0.0),     vec2(0.001), vec2(0.999));
		vec2 o_mr = clamp(uv + vec2( texel.x,  0.0),     vec2(0.001), vec2(0.999));
		vec2 o_bl = clamp(uv + vec2(-texel.x,  texel.y), vec2(0.001), vec2(0.999));
		vec2 o_bc = clamp(uv + vec2(0.0,       texel.y), vec2(0.001), vec2(0.999));
		vec2 o_br = clamp(uv + vec2( texel.x,  texel.y), vec2(0.001), vec2(0.999));

		// 1. Primary Silhouette Depth Sobel (clean separation of units, trees & buildings)
		float inv_d = 1.0 / max(center_depth, 1.0);
		float d_tl = linearize_depth(o_tl, INV_PROJECTION_MATRIX, far_clamp) * inv_d;
		float d_tc = linearize_depth(o_tc, INV_PROJECTION_MATRIX, far_clamp) * inv_d;
		float d_tr = linearize_depth(o_tr, INV_PROJECTION_MATRIX, far_clamp) * inv_d;
		float d_ml = linearize_depth(o_ml, INV_PROJECTION_MATRIX, far_clamp) * inv_d;
		float d_mr = linearize_depth(o_mr, INV_PROJECTION_MATRIX, far_clamp) * inv_d;
		float d_bl = linearize_depth(o_bl, INV_PROJECTION_MATRIX, far_clamp) * inv_d;
		float d_bc = linearize_depth(o_bc, INV_PROJECTION_MATRIX, far_clamp) * inv_d;
		float d_br = linearize_depth(o_br, INV_PROJECTION_MATRIX, far_clamp) * inv_d;

		float d_gx = -d_tl - 2.0 * d_ml - d_bl + d_tr + 2.0 * d_mr + d_br;
		float d_gy = -d_tl - 2.0 * d_tc - d_tr + d_bl + 2.0 * d_bc + d_br;
		float depth_grad = sqrt(d_gx * d_gx + d_gy * d_gy);

		vec3 center_norm = sample_view_normal(uv);
		// Suppress normal noise ONLY on truly flat horizontal terrain/roads (world_norm.y > 0.84),
		// preserving crisp ink creases on sloped Minka thatched roofs, eaves, bridges & soldier shoulders!
		vec3 world_norm = normalize((INV_VIEW_MATRIX * vec4(center_norm, 0.0)).xyz);
		float flat_ground_suppress = 1.0 - smoothstep(0.84, 0.95, world_norm.y) * 0.90;

		float grazing = pow(1.0 - clamp(abs(center_norm.z), 0.0, 1.0), 2.2);
		float adj_depth_thresh = depth_threshold * (1.0 + grazing * 4.0);
		float depth_edge = smoothstep(adj_depth_thresh * 0.68, adj_depth_thresh * 1.42, depth_grad);

		// 2. Crisp Architectural & Character Normal Sobel (Minka roofs, beams, armor plates, hats)
		float normal_dist_fade = 1.0 - smoothstep(38.0, 102.0, center_depth);
		float normal_edge = 0.0;
		if (normal_dist_fade > 0.02 && flat_ground_suppress > 0.08) {
			vec3 n_tl = sample_view_normal(o_tl);
			vec3 n_tc = sample_view_normal(o_tc);
			vec3 n_tr = sample_view_normal(o_tr);
			vec3 n_ml = sample_view_normal(o_ml);
			vec3 n_mr = sample_view_normal(o_mr);
			vec3 n_bl = sample_view_normal(o_bl);
			vec3 n_bc = sample_view_normal(o_bc);
			vec3 n_br = sample_view_normal(o_br);

			vec3 n_gx = -n_tl - 2.0 * n_ml - n_bl + n_tr + 2.0 * n_mr + n_br;
			vec3 n_gy = -n_tl - 2.0 * n_tc - n_tr + n_bl + 2.0 * n_bc + n_br;
			float normal_grad = sqrt(dot(n_gx, n_gx) + dot(n_gy, n_gy));
			normal_edge = smoothstep(normal_threshold * 0.68, normal_threshold * 1.28, normal_grad)
				* flat_ground_suppress * normal_dist_fade * 0.90;
		}

		// 3. Delicate screen-space Vagabond diagonal sumi-e pen hatching in deep cast shadows (luma < 0.22)
		float ss_hatch_fade = 1.0 - smoothstep(36.0, 88.0, center_depth);
		float pre_luma = dot(scene_col, vec3(0.299, 0.587, 0.114));
		float deep_cast_mask = (1.0 - smoothstep(0.08, 0.225, pre_luma)) * smoothstep(0.012, 0.052, pre_luma);
		if (ss_hatch_fade > 0.01 && deep_cast_mask > 0.01) {
			float ss_scale = clamp(1080.0 / max(VIEWPORT_SIZE.y, 1.0), 0.45, 1.25);
			vec2 sp = uv * VIEWPORT_SIZE * ss_scale;
			vec2 sd = vec2(sp.x * 0.7880 + sp.y * 0.6157, -sp.x * 0.6157 + sp.y * 0.7880);
			float jitter = (value_noise(vec2(sd.x * 0.025, sd.y * 0.055)) - 0.5) * 0.36;
			float ph = sd.y * 0.155 + jitter;
			float rib = abs(fract(ph) - 0.5) * 2.0;
			float pen_press = value_noise(vec2(sd.x * 0.032, floor(ph) * 1.91));
			float stroke_w = mix(0.14, 0.30, pen_press);
			float ss_line = (1.0 - smoothstep(stroke_w * 0.45, stroke_w + 0.14, rib))
				* smoothstep(0.20, 0.62, value_noise(vec2(sd.x * 0.058, floor(ph) * 2.71)) + 0.24);
			float very_deep = 1.0 - smoothstep(0.045, 0.135, pre_luma);
			if (very_deep > 0.05) {
				vec2 sd2 = vec2(sp.x * 0.6157 - sp.y * 0.7880, sp.x * 0.7880 + sp.y * 0.6157);
				float ph2 = sd2.y * 0.142 + (value_noise(sd2 * 0.028 + vec2(4.2, 8.7)) - 0.5) * 0.34;
				float rib2 = abs(fract(ph2) - 0.5) * 2.0;
				float ss_line2 = (1.0 - smoothstep(0.10, 0.28, rib2)) * very_deep * 0.72;
				ss_line = max(ss_line, ss_line2);
			}
			scene_col = mix(scene_col, ink_color, ss_line * deep_cast_mask * ss_hatch_fade * 0.44);
		}

		// Smooth atmospheric fade with distance
		float dist_fade = 1.0 - smoothstep(eff_fade_start, eff_fade_end, center_depth);
		float fude_var = 0.84 + 0.16 * value_noise(uv * vec2(170.0, 96.0));
		float edge_mask = clamp(max(depth_edge, normal_edge), 0.0, 1.0) * dist_fade * ink_opacity * fude_var;

		// Protect BOTH bright HDR spirit-fire/lanterns AND deep lacquer from over-darkening
		float hdr_luma = dot(scene_col, vec3(0.299, 0.587, 0.114));
		float glow_protect = 1.0 - smoothstep(1.25, 2.8, hdr_luma) * 0.82;
		float dark_protect = mix(0.66, 1.0, smoothstep(0.02, 0.15, hdr_luma));
		vec3 tinted_ink = mix(ink_color, scene_col * 0.14 + ink_color * 0.86, 0.18);
		scene_col = mix(scene_col, tinted_ink, edge_mask * glow_protect * dark_protect);
	}

	// Balanced Ukiyo-e Indigo-Shadow / Warm-Washi Highlight Color Grading
	if (enable_color_grading) {
		float luma = dot(scene_col, vec3(0.299, 0.587, 0.114));
		float shadow_w = 1.0 - smoothstep(0.04, 0.36, luma);
		float high_w = smoothstep(0.48, 1.15, luma);

		vec3 graded = mix(scene_col, scene_col + shadow_indigo_tint * 0.12, shadow_w * grading_strength);
		graded = mix(graded, graded * highlight_warm_tint, high_w * grading_strength);

		float g_luma = dot(graded, vec3(0.299, 0.587, 0.114));
		graded = max(vec3(0.0), mix(vec3(g_luma), graded, vibrance_boost));
		scene_col = graded;
	}

	// Tactile Okami HD handmade Washi rice-paper weave (kozo mulberry fibers + warm watercolor pigment tooth)
	if (washi_grain_strength > 0.001) {
		float p_scale = clamp(1080.0 / max(VIEWPORT_SIZE.y, 1.0), 0.45, 1.2);
		vec2 px = uv * VIEWPORT_SIZE * p_scale;
		// 1. Laid bamboo-screen horizontal & vertical kozo paper fibers
		float fiber_h = value_noise(vec2(px.x * 0.045, px.y * 0.34));
		float fiber_v = value_noise(vec2(px.x * 0.28, px.y * 0.052) + vec2(19.3, 7.1));
		// 2. Organic fine cold-press watercolor pigment tooth
		float tooth = value_noise(px * 0.42 + vec2(3.7, 11.9));
		// 3. Delicate long organic mulberry cellulose strands (signature Okami HD parchment feel)
		float strand_a = value_noise(vec2(px.x * 0.018 + px.y * 0.010, px.y * 0.19 - px.x * 0.05) + vec2(27.4, 5.2));
		float strand_b = value_noise(vec2(px.x * 0.16 + px.y * 0.04, px.y * 0.022 - px.x * 0.012) + vec2(8.1, 31.6));
		float kozo_strand = smoothstep(0.77, 0.93, max(strand_a, strand_b));

		float paper_val = (fiber_h * 0.40 + fiber_v * 0.32 + tooth * 0.28) - 0.5;
		float sky_soften = mix(1.0, 0.65, smoothstep(eff_fade_end * 0.8, eff_fade_end * 1.4, center_depth));
		float eff_washi = washi_grain_strength * sky_soften;

		vec3 paper_tint = mix(vec3(0.96, 0.95, 0.97), vec3(1.032, 1.012, 0.968), clamp(paper_val + 0.5, 0.0, 1.0));
		scene_col *= mix(vec3(1.0), paper_tint * (1.0 + paper_val * 1.85), clamp(eff_washi * 1.75, 0.0, 0.22));
		scene_col += vec3(0.028, 0.024, 0.016) * kozo_strand * eff_washi * 13.5;
	}

	ALBEDO = scene_col;
	ALPHA = 1.0;
}
