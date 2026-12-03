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
uniform float washi_grain_strength : hint_range(0.0, 0.12) = 0.0;
uniform bool enable_color_grading = true;
uniform vec3 shadow_indigo_tint : source_color = vec3(0.16, 0.22, 0.42);
uniform vec3 highlight_warm_tint : source_color = vec3(1.045, 1.005, 0.935);
uniform float grading_strength : hint_range(0.0, 1.0) = 0.28;
uniform float vibrance_boost : hint_range(0.8, 1.5) = 1.08;

group_uniforms volumetric_fog_of_war;
uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float world_size = 220.0;
uniform float fog_value_scale = 255.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float hash21(vec2 p) {
	// Bit-exact integer PCG2D hash: immune to GPU FMA rounding at cell borders (ZERO triangular/grid discontinuities!)
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(1048576));
	uint h = q.x * 374761393u + q.y * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 0x00ffffffu) * (1.0 / 16777216.0);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	// C2-continuous quintic Hermite curve for velvety smooth cloud billows
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float cloud_fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.52;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = rot * p * 2.04 + vec2(11.3, 7.1);
		a *= 0.50;
	}
	return v;
}

// Sculpted 3D Parallax Multi-Color Ukiyo-e / Byobu Sea-of-Clouds (Unkai) in true Linear HDR RGB space!
vec3 eval_volumetric_unkai_clouds(vec3 world_pos, vec3 ray_dir, out float out_cloud_height) {
	// True 3D camera-ray parallax across 3 cloud deck altitudes!
	vec2 ray_xz = ray_dir.xz / max(abs(ray_dir.y), 0.34);
	float t = TIME;

	vec2 p_low  = (world_pos.xz - ray_xz * 1.40) * 0.046 + vec2(t * 0.015, -t * 0.009);
	vec2 p_high = (world_pos.xz - ray_xz * 4.10) * 0.062 + vec2(t * 0.026, -t * 0.015) + vec2(4.7, 9.2);
	vec2 p_wisp = (world_pos.xz - ray_xz * 6.80) * 0.098 + vec2(t * 0.038, -t * 0.020) + vec2(13.1, 3.4);

	// Domain-warped organic Ukiyo-e cloud billows
	float w0 = cloud_fbm4(p_low * 0.72);
	vec2 swirl = vec2(w0 - 0.5, cloud_fbm4(p_low * 0.72 + vec2(5.2, 1.3)) - 0.5) * 1.55;
	float h_low  = cloud_fbm4(p_low + swirl * 0.68);
	float h_high = cloud_fbm4(p_high + swirl * 0.96);
	float h_wisp = cloud_fbm4(p_wisp - swirl * 0.52);

	float cloud_h = h_low * 0.42 + h_high * 0.44 + h_wisp * 0.14;
	out_cloud_height = cloud_h;

	// Directional 3D self-shadowing across the volumetric cloud tops (sun from upper-left!)
	vec2 sun_off = normalize(vec2(-0.68, -0.73)) * 0.28;
	float h_sun = cloud_fbm4(p_low + swirl * 0.68 + sun_off) * 0.42
				+ cloud_fbm4(p_high + swirl * 0.96 + sun_off * 1.35) * 0.44
				+ h_wisp * 0.14;
	float slope_lit = clamp(0.48 + (cloud_h - h_sun) * 4.40 + (h_high - 0.48) * 0.72, 0.0, 1.0);

	// Broad chromatic atmosphere bands so the sea of clouds shimmers with vivid Ghibli / Ukiyo-e color richness!
	float macro_a = cloud_fbm4(world_pos.xz * 0.026 + vec2(t * 0.004, -t * 0.003));
	float macro_b = cloud_fbm4(world_pos.xz * 0.034 + vec2(-t * 0.003, t * 0.005) + vec2(19.4, 6.8));

	// NOTE: spatial unshaded ALBEDO is in LINEAR HDR space (AgX tonemapped)!
	// Deep shaded cloud valleys: rich Prussian indigo, misty mountain teal-jade & twilight plum
	vec3 deep_indigo  = vec3(0.026, 0.036, 0.155);
	vec3 deep_teal    = vec3(0.018, 0.102, 0.165);
	vec3 deep_plum    = vec3(0.115, 0.038, 0.185);
	vec3 shadow_base  = mix(deep_indigo, deep_teal, smoothstep(0.28, 0.70, macro_a));
	shadow_base       = mix(shadow_base, deep_plum, smoothstep(0.32, 0.72, macro_b) * 0.72);

	// Mid-volume swirling cloud banks: vivid wisteria-lavender, mountain azure & sakura-sunset rose
	vec3 mid_wisteria = vec3(0.220, 0.140, 0.455);
	vec3 mid_azure    = vec3(0.082, 0.270, 0.450);
	vec3 mid_sakura   = vec3(0.560, 0.155, 0.275);
	vec3 mid_band     = mix(mid_wisteria, mid_azure, smoothstep(0.26, 0.72, macro_a));
	mid_band          = mix(mid_band, mid_sakura, smoothstep(0.34, 0.74, macro_b) * 0.74);

	// Sunlit upper cloud puffs: warm pearl-ivory kissed with apricot-gold & sakura sunset light!
	vec3 crest_pearl  = vec3(0.84, 0.74, 0.58);
	vec3 crest_gold   = vec3(0.92, 0.50, 0.16);
	vec3 crest_rose   = vec3(0.88, 0.40, 0.44);
	vec3 crest_col    = mix(crest_pearl, crest_gold, smoothstep(0.34, 0.76, h_wisp) * 0.58);
	crest_col         = mix(crest_col, crest_rose, smoothstep(0.42, 0.78, macro_b) * 0.46);

	// Compose 3-tier volumetric light ramp (deep valley -> sculpted mid billow -> sunlit crest!)
	vec3 col = mix(shadow_base, mid_band, smoothstep(0.16, 0.55, slope_lit));
	col      = mix(col, crest_col, smoothstep(0.48, 0.88, slope_lit));

	// Soft layered parallax puff separation (upper deck catching extra warm sunlit glow over deeper deck)
	float puff_rim = smoothstep(0.54, 0.82, h_high) * smoothstep(0.38, 0.72, slope_lit);
	col = mix(col, crest_pearl * vec3(1.06, 1.00, 0.90), puff_rim * 0.36);

	// Delicate Edo Byobu Kinpaku (gold-leaf) silk currents gliding across high cloud ridges
	float silk_wave = sin((p_wisp.x * 2.1 + p_wisp.y * 1.4) + swirl.x * 3.4);
	float gold_ribbon = smoothstep(0.85, 0.97, silk_wave) * smoothstep(0.46, 0.76, h_wisp);
	col = mix(col, vec3(0.96, 0.58, 0.12), gold_ribbon * 0.48);

	return col;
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
	float raw_d = texture(depth_texture, uv).r;
	float center_depth = linearize_depth(uv, INV_PROJECTION_MATRIX, far_clamp);

	// Reconstruct exact 3D world position for world-space volumetric Fog of War (covers terrain, partial buildings, bridges, lanterns & grass!)
	float fog_explored_t = 1.0;
	float fog_visible_t = 1.0;
	bool fog_active_pixel = false;
	vec3 world_pos = vec3(0.0);
	vec3 ray_dir = vec3(0.0, -1.0, 0.0);
	if (use_fog_map && raw_d > 0.00001 && center_depth < far_clamp * 0.96) {
		vec3 ndc_p = vec3(uv * 2.0 - 1.0, raw_d);
		vec4 view_p4 = INV_PROJECTION_MATRIX * vec4(ndc_p, 1.0);
		vec3 view_p3 = view_p4.xyz / view_p4.w;
		world_pos = (INV_VIEW_MATRIX * vec4(view_p3, 1.0)).xyz;
		ray_dir = normalize(world_pos - CAMERA_POSITION_WORLD);

		float half_w = world_size * 0.5;
		float border_d = max(abs(world_pos.x), abs(world_pos.z));
		// Playable battlefield gets full 3D volumetric clouds; distant Japanese Alps & Mt. Fuji stay unobstructed!
		if (border_d < half_w + 14.0) {
			vec2 map_uv = clamp((world_pos.xz + half_w) / max(world_size, 1.0), vec2(0.003), vec2(0.997));
			// Organic slow-drifting cloud warp dissolves fog grid into billowing Ukiyo-e cloud edges
			vec2 w_sc = world_pos.xz * 0.042 + vec2(TIME * 0.014, -TIME * 0.008);
			float wn1 = value_noise(w_sc + vec2(3.1, 7.4));
			float wn2 = value_noise(w_sc * 2.15 + vec2(wn1 * 1.7 + 9.2, -wn1 * 1.5 + 4.3));
			vec2 warp_uv = vec2(wn1 - 0.5, wn2 - 0.5) * 0.036;
			vec2 w_uv = clamp(map_uv + warp_uv, vec2(0.004), vec2(0.996));

			// Smooth 9-tap filter eliminates jagged grid steps across half-revealed buildings & bridges
			float fe = 0.0068;
			float f_c = texture(fog_map, w_uv).r;
			float f_card = texture(fog_map, clamp(w_uv + vec2(-fe, 0.0), vec2(0.004), vec2(0.996))).r
						 + texture(fog_map, clamp(w_uv + vec2( fe, 0.0), vec2(0.004), vec2(0.996))).r
						 + texture(fog_map, clamp(w_uv + vec2(0.0, -fe), vec2(0.004), vec2(0.996))).r
						 + texture(fog_map, clamp(w_uv + vec2(0.0,  fe), vec2(0.004), vec2(0.996))).r;
			float f_diag = texture(fog_map, clamp(w_uv + vec2(-fe, -fe), vec2(0.004), vec2(0.996))).r
						 + texture(fog_map, clamp(w_uv + vec2( fe, -fe), vec2(0.004), vec2(0.996))).r
						 + texture(fog_map, clamp(w_uv + vec2(-fe,  fe), vec2(0.004), vec2(0.996))).r
						 + texture(fog_map, clamp(w_uv + vec2( fe,  fe), vec2(0.004), vec2(0.996))).r;
			float fog_raw = (f_c * 0.34 + f_card * 0.115 + f_diag * 0.05) * fog_value_scale;

			float border_fade = 1.0 - smoothstep(half_w - 2.0, half_w + 14.0, border_d);
			fog_explored_t = mix(1.0, smoothstep(0.22, 0.88, fog_raw), border_fade);
			fog_visible_t = mix(1.0, smoothstep(1.12, 1.88, fog_raw), border_fade);
			fog_active_pixel = border_fade > 0.01;
		}
	}

	if (enable_ink_pass && center_depth < eff_fade_end && fog_explored_t > 0.04) {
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

		// Smooth atmospheric fade with distance AND suppress ink completely BEFORE clouds veil border fronds/roofs!
		float dist_fade = 1.0 - smoothstep(eff_fade_start, eff_fade_end, center_depth);
		float fude_var = 0.84 + 0.16 * value_noise(uv * vec2(170.0, 96.0));
		float fog_ink_mask = smoothstep(0.52, 0.92, fog_explored_t);
		float edge_mask = clamp(max(depth_edge, normal_edge), 0.0, 1.0) * dist_fade * ink_opacity * fude_var * fog_ink_mask;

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

	// Unified 3D Volumetric Multi-Color Ukiyo-e Cloud Sea Fog of War (hides unexplored terrain, partial buildings, bridges, lanterns & foliage!)
	if (fog_active_pixel && fog_visible_t < 0.999) {
		float cloud_h = 0.5;
		vec3 cloud_col = eval_volumetric_unkai_clouds(world_pos, ray_dir, cloud_h);

		// Organic 3D billow edge modulation so clouds curl softly around half-revealed roofs & bridges
		float organic_exp = clamp(fog_explored_t + (cloud_h - 0.50) * 0.34 * (1.0 - abs(fog_explored_t * 2.0 - 1.0)), 0.0, 1.0);

		// Explored-but-not-currently-visible (fog == 1): cohesive twilight indigo-wisteria memory veil (linear HDR!)
		float s_luma = dot(scene_col, vec3(0.299, 0.587, 0.114));
		vec3 memory_wash = mix(vec3(s_luma) * vec3(0.24, 0.30, 0.52), scene_col * vec3(0.30, 0.36, 0.58), 0.55);
		// Faint drifting high mist veil across explored fogged territory
		memory_wash = mix(memory_wash, cloud_col * 0.55, 0.12 * smoothstep(0.32, 0.85, cloud_h));

		vec3 explored_scene = mix(memory_wash, scene_col, fog_visible_t);
		// Soft sunlit pearl-gold + wisteria mist rim right where clouds part to reveal land & buildings
		float frontier_band = organic_exp * (1.0 - organic_exp) * 4.0;
		vec3 frontier_mist = mix(cloud_col * 1.12, vec3(0.82, 0.66, 0.42), smoothstep(0.42, 0.82, cloud_h) * 0.42);

		vec3 fogged_col = mix(cloud_col, explored_scene, organic_exp);
		scene_col = mix(fogged_col, frontier_mist, frontier_band * 0.36);
	}

	ALBEDO = scene_col;
	ALPHA = 1.0;
}
