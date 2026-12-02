shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Hybrid Screen-Space Sobel Ink Post-Process
// Attach to a MeshInstance3D (QuadMesh size=2x2, extra_cull_margin=16384)
// parented under Camera3D. Uses Godot 4.4–4.7 Reverse-Z depth + Normal-Roughness.
// =============================================================================

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_roughness_texture : hint_normal_roughness_texture, filter_nearest, repeat_disable;

group_uniforms ink_outline;
uniform bool enable_ink_pass = true;
uniform vec3 ink_color : source_color = vec3(0.055, 0.035, 0.085); // Deep sumi-e indigo-black
uniform float outline_thickness : hint_range(0.5, 4.0) = 1.45;
uniform float depth_threshold : hint_range(0.01, 1.5) = 0.22;
uniform float normal_threshold : hint_range(0.05, 1.5) = 0.62;
uniform float luma_threshold : hint_range(0.1, 2.0) = 0.78;
uniform float luma_edge_weight : hint_range(0.0, 1.0) = 0.14;
uniform float ink_opacity : hint_range(0.0, 1.0) = 0.90;
uniform float fade_start : hint_range(20.0, 200.0) = 88.0;
uniform float fade_end : hint_range(40.0, 300.0) = 145.0;

group_uniforms washi_and_grading;
uniform float washi_grain_strength : hint_range(0.0, 0.12) = 0.028;
uniform bool enable_color_grading = true;
uniform vec3 shadow_indigo_tint : source_color = vec3(0.11, 0.10, 0.24);
uniform vec3 highlight_warm_tint : source_color = vec3(1.03, 0.99, 0.93);
uniform float grading_strength : hint_range(0.0, 1.0) = 0.32;
uniform float vibrance_boost : hint_range(0.8, 1.5) = 1.12;

void vertex() {
	// Full-screen clip-space quad in Godot 4.3+ Forward+ (Reverse-Z)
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
	// Reverse-Z: sky / far plane approaches 0.0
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

float sample_luma(vec2 uv) {
	vec3 c = texture(screen_texture, uv).rgb;
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 scene_col = texture(screen_texture, uv).rgb;
	float far_clamp = fade_end * 2.2;
	float center_depth = linearize_depth(uv, INV_PROJECTION_MATRIX, far_clamp);

	if (enable_ink_pass && center_depth < fade_end) {
		// Resolution-aware step: 1.5-2.5px at 4K, slightly scaled on 1080p so line weight stays artistic
		float res_scale = clamp(VIEWPORT_SIZE.y / 2160.0, 0.55, 1.35);
		float dist_taper = mix(1.0, 0.62, smoothstep(14.0, fade_end, center_depth));
		vec2 texel = (1.0 / max(VIEWPORT_SIZE, vec2(1.0))) * outline_thickness * res_scale * dist_taper;

		// 3x3 Sobel neighborhood offsets
		vec2 o_tl = clamp(uv + vec2(-texel.x, -texel.y), vec2(0.001), vec2(0.999));
		vec2 o_tc = clamp(uv + vec2(0.0,      -texel.y), vec2(0.001), vec2(0.999));
		vec2 o_tr = clamp(uv + vec2( texel.x, -texel.y), vec2(0.001), vec2(0.999));
		vec2 o_ml = clamp(uv + vec2(-texel.x,  0.0),     vec2(0.001), vec2(0.999));
		vec2 o_mr = clamp(uv + vec2( texel.x,  0.0),     vec2(0.001), vec2(0.999));
		vec2 o_bl = clamp(uv + vec2(-texel.x,  texel.y), vec2(0.001), vec2(0.999));
		vec2 o_bc = clamp(uv + vec2(0.0,       texel.y), vec2(0.001), vec2(0.999));
		vec2 o_br = clamp(uv + vec2( texel.x,  texel.y), vec2(0.001), vec2(0.999));

		// 1. Distance-compensated Depth Sobel (relative to local depth so silhouettes pop cleanly at any zoom)
		float inv_d = 1.0 / max(center_depth, 0.75);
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

		// Grazing-angle compensation prevents flat ground/terrain from turning black at oblique camera angles
		vec3 center_norm = sample_view_normal(uv);
		float grazing = pow(1.0 - clamp(abs(center_norm.z), 0.0, 1.0), 2.5);
		float adj_depth_thresh = depth_threshold * (1.0 + grazing * 4.5);
		float depth_edge = smoothstep(adj_depth_thresh * 0.65, adj_depth_thresh * 1.45, depth_grad);

		// 2. View-space Normal Sobel (sharp interior armor seams, roof eaves, stone stairs)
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
		float normal_edge = smoothstep(normal_threshold * 0.72, normal_threshold * 1.45, normal_grad);

		// 3. Subtle Luminance Sobel (high-contrast painted woodblock details)
		float l_edge = 0.0;
		if (luma_edge_weight > 0.01) {
			float l_tl = sample_luma(o_tl);
			float l_tc = sample_luma(o_tc);
			float l_tr = sample_luma(o_tr);
			float l_ml = sample_luma(o_ml);
			float l_mr = sample_luma(o_mr);
			float l_bl = sample_luma(o_bl);
			float l_bc = sample_luma(o_bc);
			float l_br = sample_luma(o_br);
			float l_gx = -l_tl - 2.0 * l_ml - l_bl + l_tr + 2.0 * l_mr + l_br;
			float l_gy = -l_tl - 2.0 * l_tc - l_tr + l_bl + 2.0 * l_bc + l_br;
			float l_grad = sqrt(l_gx * l_gx + l_gy * l_gy);
			l_edge = smoothstep(luma_threshold * 0.7, luma_threshold * 1.5, l_grad) * luma_edge_weight;
		}

		// Smooth atmospheric fade past ~90-145m so horizon mist & sky stay pristine
		float dist_fade = 1.0 - smoothstep(fade_start, fade_end, center_depth);
		// Slight calligraphic brush modulation on line density
		float fude_var = 0.86 + 0.14 * value_noise(uv * vec2(180.0, 102.0));
		float edge_mask = clamp(max(max(depth_edge, normal_edge * 0.88), l_edge), 0.0, 1.0) * dist_fade * ink_opacity * fude_var;

		// Preserve glowing HDR embers/magic slightly through ink
		float hdr_luma = dot(scene_col, vec3(0.299, 0.587, 0.114));
		float glow_protect = 1.0 - smoothstep(1.4, 3.2, hdr_luma) * 0.65;
		scene_col = mix(scene_col, ink_color, edge_mask * glow_protect);
	}

	// Vibrant Ukiyo-e Indigo-Shadow / Warm-Washi Highlight Color Grading
	if (enable_color_grading) {
		float luma = dot(scene_col, vec3(0.299, 0.587, 0.114));
		float shadow_w = 1.0 - smoothstep(0.05, 0.42, luma);
		float high_w = smoothstep(0.45, 1.15, luma);

		vec3 graded = mix(scene_col, scene_col + shadow_indigo_tint * 0.14, shadow_w * grading_strength);
		graded = mix(graded, graded * highlight_warm_tint, high_w * grading_strength);

		float g_luma = dot(graded, vec3(0.299, 0.587, 0.114));
		graded = max(vec3(0.0), mix(vec3(g_luma), graded, vibrance_boost));
		scene_col = graded;
	}

	// Subtle handmade Washi rice-paper fiber micro-grain (non-flickering screen-space weave)
	if (washi_grain_strength > 0.001) {
		vec2 p_uv = uv * vec2(VIEWPORT_SIZE.x / 5.5, VIEWPORT_SIZE.y / 5.5);
		float fiber_h = value_noise(vec2(p_uv.x * 0.35, p_uv.y * 1.45));
		float fiber_v = value_noise(vec2(p_uv.x * 1.35, p_uv.y * 0.40) + vec2(19.3, 7.1));
		float paper = (fiber_h * 0.55 + fiber_v * 0.45) - 0.5;
		scene_col *= (1.0 + paper * washi_grain_strength * 2.0);
	}

	ALBEDO = scene_col;
	ALPHA = 1.0;
}
