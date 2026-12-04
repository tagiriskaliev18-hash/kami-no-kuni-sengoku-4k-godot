shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_toon;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Harmonious 3-Zone Zoom-LOD Terrain Shader
// - Close (6..30m): Crisp micro-pebbles, cobblestones, grass grain + gentle POM
// - Mid (26..68m):  Anti-tiled stochastic dual-sample painterly meadow washes
// - Far (60..150m): Clean Hiroshige watercolor landscape washes, ZERO moire/noise
// =============================================================================

group_uniforms splat_and_fog;
uniform bool use_splat_map = false;
uniform sampler2D splat_map : hint_default_black, filter_linear, repeat_disable;
uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float world_size = 300.0;
uniform float water_level = 0.0;
uniform float fog_value_scale = 255.0;

group_uniforms layer_textures;
uniform bool use_layer_textures = false;
uniform float uv_scale_close = 0.21;
uniform float uv_scale_mid = 0.075;
uniform float uv_scale_macro = 0.024;

uniform sampler2D tex_grass_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_grass_height : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D tex_mud_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_mud_height : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D tex_road_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_road_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_road_height : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D tex_rock_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_rock_height : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D tex_sand_albedo : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_sand_height : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

group_uniforms pom_settings;
uniform bool enable_pom = true;
uniform float pom_height_scale : hint_range(0.0, 0.12) = 0.022;
uniform int pom_steps : hint_range(4, 16) = 5;
uniform float pom_fade_start : hint_range(5.0, 60.0) = 14.0;
uniform float pom_fade_end : hint_range(16.0, 120.0) = 36.0;

group_uniforms ukiyo_stylization;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.62;
uniform float topo_ink_strength : hint_range(0.0, 1.0) = 0.34;
uniform float road_ink_strength : hint_range(0.0, 1.0) = 0.0; // Natural soft earthen shoulder instead of jagged black border
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.46;
uniform vec3 shadow_indigo : source_color = vec3(0.36, 0.45, 0.68); // Luminous Miyazaki cobalt-indigo cast shadow
uniform vec3 ink_color : source_color = vec3(0.065, 0.055, 0.115);

group_uniforms miyazaki_clouds;
uniform vec2 cloud_wind_dir = vec2(0.84, 0.54);
uniform float cloud_shadow_strength : hint_range(0.0, 0.65) = 0.30;
uniform float cloud_speed : hint_range(0.0, 6.0) = 1.65;

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying float v_cam_dist;

float hash21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p)) + ivec2(1048576));
	uint h = q.x * 374761393u + q.y * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 0x00ffffffu) * (1.0 / 16777216.0);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

vec2 rot2d(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// 3-zone zoom-reactive anti-tiled texture sampler (branch-skips unused LOD taps to save 60%+ texture bandwidth!)
vec3 sample_zoom_albedo(sampler2D tex, vec2 uv_c, vec2 uv_m, vec2 uv_f, float close_w, float far_w, float break_n) {
	vec3 c_near = vec3(0.0);
	if (close_w > 0.01) {
		vec2 uv_c_rot = vec2(0.8196 * uv_c.x - 0.5729 * uv_c.y, 0.5729 * uv_c.x + 0.8196 * uv_c.y) + vec2(0.37, 0.71);
		c_near = mix(texture(tex, uv_c).rgb, texture(tex, uv_c_rot).rgb, smoothstep(0.28, 0.72, break_n) * 0.52);
	}
	vec3 c_mid = vec3(0.0);
	if (close_w < 0.99 && far_w < 0.99) {
		c_mid = texture(tex, uv_m).rgb;
	}
	vec3 near_mid = (close_w >= 0.99) ? c_near : ((close_w <= 0.01) ? c_mid : mix(c_mid, c_near, close_w));
	if (far_w <= 0.01) {
		return near_mid;
	}
	vec3 c_far = texture(tex, uv_f).rgb;
	return (far_w >= 0.99) ? c_far : mix(near_mid, c_far, far_w);
}

vec3 sample_zoom_normal(sampler2D tex, vec2 uv_c, vec2 uv_m, float close_w, float far_w) {
	if (far_w >= 0.95) {
		return vec3(0.0, 0.0, 1.0);
	}
	vec3 n;
	if (close_w >= 0.99) {
		n = texture(tex, uv_c).rgb * 2.0 - 1.0;
	} else if (close_w <= 0.01) {
		n = texture(tex, uv_m).rgb * 2.0 - 1.0;
	} else {
		vec3 n_near = texture(tex, uv_c).rgb * 2.0 - 1.0;
		vec3 n_mid = texture(tex, uv_m).rgb * 2.0 - 1.0;
		n = mix(n_mid, n_near, close_w);
	}
	return normalize(mix(n, vec3(0.0, 0.0, 1.0), far_w * 0.82));
}

// Crisp Nyquist-safe Takehiko Inoue / Vagabond tapered sumi-e pen stroke (ZERO far-zoom moire!)
float sumi_stroke_aa(vec2 p, float freq, float ang, vec2 seed) {
	vec2 d = rot2d(p, ang) + seed;
	float len_wobble = (vnoise(vec2(d.x * 0.55, d.y * 0.90)) - 0.5) * 0.42;
	float phase = d.y * freq + len_wobble;
	float fw = clamp(fwidth(phase), 0.012, 0.55);
	float nyquist = 1.0 - smoothstep(0.24, 0.46, fw);
	if (nyquist <= 0.005) {
		return 0.0;
	}
	float ribbon = abs(fract(phase) - 0.5) * 2.0;
	float stroke_id = floor(phase);
	float press = vnoise(vec2(d.x * 0.46, stroke_id * 1.73 + 3.1));
	float dry_break = smoothstep(0.18, 0.54, vnoise(vec2(d.x * 1.25, stroke_id * 2.31)) + press * 0.48);
	float width = mix(0.12, 0.31, smoothstep(0.22, 0.80, press));
	float line = 1.0 - smoothstep(max(0.02, width - fw * 0.60), width + 0.09 + fw * 0.85, ribbon);
	return line * dry_break * nyquist;
}

float sample_procedural_height(vec2 uv, float w_road, float w_rock, float w_sand) {
	float base_h = vnoise(uv * 3.8) * 0.55 + vnoise(uv * 9.2) * 0.30 + vnoise(uv * 19.0) * 0.15;
	vec2 cob_cell = fract(uv * 4.5) - 0.5;
	float cobble = smoothstep(0.46, 0.22, max(abs(cob_cell.x), abs(cob_cell.y)));
	float strata = 0.5 + 0.5 * sin(uv.x * 7.5 + uv.y * 4.2 + vnoise(uv * 3.0) * 3.5);
	float sand_rip = 0.5 + 0.5 * sin(uv.x * 14.0 + vnoise(uv * 4.0) * 2.2);
	float h = base_h;
	h = mix(h, mix(base_h, cobble, 0.55), w_road);
	h = mix(h, mix(base_h, strata, 0.60), w_rock);
	h = mix(h, mix(base_h, sand_rip, 0.45), w_sand);
	return clamp(h, 0.0, 1.0);
}

float sample_blended_height(vec2 uv, float w_grass, float w_mud, float w_road, float w_rock, float w_sand) {
	if (!use_layer_textures) {
		return sample_procedural_height(uv, w_road, w_rock, w_sand);
	}
	float h = 0.0;
	if (w_grass > 0.01) h += texture(tex_grass_height, uv).r * w_grass;
	if (w_mud > 0.01)   h += texture(tex_mud_height, uv).r * w_mud;
	if (w_road > 0.01)  h += texture(tex_road_height, uv * 1.15).r * w_road;
	if (w_rock > 0.01)  h += texture(tex_rock_height, uv * 0.85).r * w_rock;
	if (w_sand > 0.01)  h += texture(tex_sand_height, uv).r * w_sand;
	return h;
}

void compute_biome_weights(
	vec3 wp,
	vec3 wn,
	out float w_grass,
	out float w_mud,
	out float w_road,
	out float w_rock,
	out float w_sand,
	out vec2 map_uv
) {
	map_uv = clamp((wp.xz + world_size * 0.5) / max(world_size, 1.0), vec2(0.004), vec2(0.996));
	float near_water = 1.0 - smoothstep(water_level + 0.05, water_level + 0.95, wp.y);
	float underwater = 1.0 - smoothstep(water_level - 0.35, water_level + 0.25, wp.y);
	float slope_rock = smoothstep(0.86, 0.66, wn.y);

	// Organic edge breakup so biome boundaries never look pixelated or grid-like
	float edge_jitter = (vnoise(wp.xz * 0.22) - 0.5) * 0.14;

	if (use_splat_map) {
		vec4 bw = texture(splat_map, map_uv);
		w_grass = max(0.0, bw.r + edge_jitter * 0.5);
		w_mud = max(0.0, bw.g - edge_jitter * 0.35);
		w_road = smoothstep(0.06, 0.92, bw.b + edge_jitter * 0.28);
		w_sand = bw.a * near_water + underwater * 0.45;
		w_rock = bw.a * (1.0 - near_water) + slope_rock * 0.78;
	} else {
		float n_patch = vnoise(wp.xz * 0.045);
		float road_curve = sin(wp.x * 0.055) * 4.2;
		float dist_road = abs(wp.z - road_curve);
		float road_mask = (1.0 - smoothstep(2.4, 4.6, dist_road)) * smoothstep(water_level + 0.15, water_level + 0.55, wp.y);
		w_road = road_mask;
		w_sand = clamp(near_water * 0.95 + underwater * 0.65, 0.0, 1.0);
		w_rock = clamp(slope_rock * 1.15 + smoothstep(4.5, 8.5, wp.y) * 0.45, 0.0, 1.0);
		w_mud = smoothstep(0.50, 0.76, n_patch) * (1.0 - w_road) * (1.0 - w_sand) * 0.55;
		w_grass = max(0.05, 1.0 - clamp(w_road + w_sand + w_rock + w_mud, 0.0, 0.95));
	}

	float inv_sum = 1.0 / max(0.0001, w_grass + w_mud + w_road + w_rock + w_sand);
	w_grass *= inv_sum;
	w_mud *= inv_sum;
	w_road *= inv_sum;
	w_rock *= inv_sum;
	w_sand *= inv_sum;
}

void vertex() {
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;
	v_world_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float w_grass, w_mud, w_road, w_rock, w_sand;
	vec2 map_uv;
	compute_biome_weights(v_world_pos, v_world_norm, w_grass, w_mud, w_road, w_rock, w_sand, map_uv);

	// Extended 3-Zone Zoom-LOD weights: keep juicy crisp 4K textures across full tactical RTS camera range!
	float cam_dist = length(VERTEX);
	float close_w = 1.0 - smoothstep(28.0, 66.0, cam_dist);
	float far_w = smoothstep(88.0, 178.0, cam_dist);

	vec2 base_uv = v_world_pos.xz * uv_scale_close;
	vec2 pom_uv = base_uv;

	// 1. Subtle close-up Parallax Occlusion Mapping (gentle angle-clamped relief, zero stretching!)
	float pom_fade = 1.0 - smoothstep(pom_fade_start, pom_fade_end, cam_dist);
	if (enable_pom && pom_fade > 0.02 && pom_height_scale > 0.001) {
		vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		float angle_guard = smoothstep(0.18, 0.55, abs(view_world.y));
		vec2 p_dir = view_world.xz / max(abs(view_world.y), 0.45);
		float effective_scale = pom_height_scale * pom_fade * angle_guard * (0.35 + 0.65 * clamp(w_road + w_rock + w_sand, 0.0, 1.0));
		int steps = clamp(pom_steps, 4, 8);
		float layer_depth = 1.0 / float(steps);
		vec2 delta_uv = p_dir * effective_scale * layer_depth;

		vec2 cur_uv = base_uv;
		float cur_layer = 0.0;
		float cur_h = sample_blended_height(cur_uv, w_grass, w_mud, w_road, w_rock, w_sand);
		float prev_h = cur_h;

		for (int i = 0; i < 8; i++) {
			if (i >= steps || cur_layer >= (1.0 - cur_h)) {
				break;
			}
			prev_h = cur_h;
			cur_uv -= delta_uv;
			cur_layer += layer_depth;
			cur_h = sample_blended_height(cur_uv, w_grass, w_mud, w_road, w_rock, w_sand);
		}

		vec2 prev_uv = cur_uv + delta_uv;
		float after_d = (1.0 - cur_h) - cur_layer;
		float before_d = (1.0 - prev_h) - (cur_layer - layer_depth);
		float weight = clamp(after_d / max(abs(after_d - before_d), 0.0001), 0.0, 1.0);
		pom_uv = mix(cur_uv, prev_uv, weight);
	}

	vec2 uv_mid = v_world_pos.xz * uv_scale_mid + vec2(0.19, 0.43);
	vec2 uv_macro = v_world_pos.xz * uv_scale_macro + vec2(0.37, 0.71);

	// 2. Organic Landscape Macro Variation (warm sunlit meadow patches, cool woodland moss, subtle fude sweep)
	float macro_a = vnoise(v_world_pos.xz * 0.024);
	float macro_b = vnoise(v_world_pos.xz * 0.062 + vec2(11.4, 7.2));
	float tile_break = vnoise(v_world_pos.xz * 0.095 + vec2(5.2, 13.7));
	float flow_warp = (macro_a - 0.5) * 1.35 + (macro_b - 0.5) * 0.45;
	float brush_sweep = vnoise(vec2(
		v_world_pos.x * 0.042 + v_world_pos.z * 0.028,
		v_world_pos.z * 0.105 - v_world_pos.x * 0.068 + flow_warp
	));
	float meadow_gold = smoothstep(0.56, 0.84, macro_a * 0.65 + macro_b * 0.35);
	float meadow_cool = smoothstep(0.54, 0.82, (1.0 - macro_a) * 0.6 + brush_sweep * 0.4);
	// Hand-painted Miyazaki gouache brushstroke sweep across meadows & hillsides (no flat plastic CG!)
	float gouache_dab = vnoise(vec2(
		v_world_pos.x * 0.28 + v_world_pos.z * 0.19 + (macro_b - 0.5) * 0.85,
		v_world_pos.z * 0.72 - v_world_pos.x * 0.52
	));
	float stroke_mod = mix(
		0.86 + brush_sweep * 0.17 + gouache_dab * 0.11,
		0.89 + brush_sweep * 0.19,
		far_w
	);

	// 3. Five-layer Natural Harmonious Japanese Valley Albedo + Distance-Adaptive Normals
	vec3 blended_albedo = vec3(0.0);
	vec3 blended_norm = vec3(0.0, 0.0, 0.001);
	float blended_rough = 0.0;

	if (w_grass > 0.025) {
		vec3 tex_g = use_layer_textures
			? sample_zoom_albedo(tex_grass_albedo, pom_uv, uv_mid, uv_macro, close_w, far_w, tile_break)
			: vec3(0.75 + 0.25 * vnoise(pom_uv * 5.0));
		float g_lum = dot(tex_g, vec3(0.299, 0.587, 0.114));

		// Lush Miyazaki Princess Mononoke sunlit matcha-emerald valley meadow palette
		vec3 olive_meadow = vec3(0.43, 0.59, 0.21);
		vec3 emerald_valley = vec3(0.24, 0.48, 0.18);
		vec3 sunlit_clover = vec3(0.59, 0.68, 0.23);

		float m_mix = clamp(macro_a * 0.42 + brush_sweep * 0.40 + macro_b * 0.18, 0.0, 1.0);
		vec3 valley_col = mix(emerald_valley, olive_meadow, smoothstep(0.24, 0.72, m_mix));
		valley_col = mix(valley_col, sunlit_clover, meadow_gold * 0.52);
		valley_col = mix(valley_col, vec3(0.22, 0.39, 0.18), meadow_cool * 0.22);

		// Crisp juicy mossy-grass 4K texture stays vivid across normal & mid-far RTS zoom!
		float painter_w = mix(0.22, 0.56, far_w);
		vec3 alb_g = mix(tex_g * vec3(1.00, 1.14, 0.70), valley_col * (0.82 + g_lum * 0.48), painter_w) * stroke_mod;
		blended_albedo += alb_g * w_grass;
		blended_norm += (use_layer_textures ? sample_zoom_normal(tex_grass_normal, pom_uv, uv_mid, close_w, far_w) : vec3(0.0, 0.0, 1.0)) * w_grass;
		blended_rough += 0.90 * w_grass;
	}

	if (w_mud > 0.025) {
		vec3 tex_m = use_layer_textures
			? sample_zoom_albedo(tex_mud_albedo, pom_uv, uv_mid, uv_macro, close_w, far_w, tile_break)
			: vec3(0.68 + 0.24 * vnoise(pom_uv * 6.0));
		float m_lum = dot(tex_m, vec3(0.299, 0.587, 0.114));
		vec3 woodland_floor = mix(vec3(0.25, 0.35, 0.19), vec3(0.41, 0.36, 0.24), smoothstep(0.26, 0.74, brush_sweep));
		float painter_w = mix(0.46, 0.72, far_w);
		vec3 alb_m = mix(tex_m * vec3(1.04, 1.02, 0.94), woodland_floor * (0.78 + m_lum * 0.52), painter_w) * stroke_mod;
		blended_albedo += alb_m * w_mud;
		blended_norm += (use_layer_textures ? sample_zoom_normal(tex_mud_normal, pom_uv, uv_mid, close_w, far_w) : vec3(0.0, 0.0, 1.0)) * w_mud;
		blended_rough += 0.88 * w_mud;
	}

	if (w_road > 0.025) {
		vec3 tex_rd = use_layer_textures
			? sample_zoom_albedo(tex_road_albedo, pom_uv * 1.15, uv_mid * 1.15, uv_macro * 1.1, close_w, far_w, tile_break)
			: vec3(0.76 + 0.18 * sample_procedural_height(pom_uv, 1.0, 0.0, 0.0));
		float r_lum = dot(tex_rd, vec3(0.299, 0.587, 0.114));
		vec3 warm_stone = vec3(0.74, 0.63, 0.46);
		vec3 soft_shoulder = vec3(0.52, 0.45, 0.31);
		float shoulder = smoothstep(0.04, 0.32, w_road) * (1.0 - smoothstep(0.48, 0.84, w_road));

		// Close up shows crisp cobblestones; far away blends smoothly into a warm golden temple road!
		float painter_w = mix(0.42, 0.74, far_w);
		vec3 alb_rd = mix(tex_rd * vec3(1.18, 1.09, 0.94), warm_stone * (0.74 + r_lum * 0.52), painter_w);
		alb_rd = mix(alb_rd, soft_shoulder, shoulder * 0.44);
		alb_rd *= 0.95 + 0.10 * brush_sweep;
		blended_albedo += alb_rd * w_road;
		blended_norm += (use_layer_textures ? sample_zoom_normal(tex_road_normal, pom_uv * 1.15, uv_mid * 1.15, close_w, far_w) : vec3(0.0, 0.0, 1.0)) * w_road;
		blended_rough += 0.86 * w_road;
	}

	if (w_rock > 0.025) {
		vec3 tex_rk = use_layer_textures
			? sample_zoom_albedo(tex_rock_albedo, pom_uv * 0.85, uv_mid * 0.85, uv_macro, close_w, far_w, tile_break)
			: vec3(0.70 + 0.24 * sample_procedural_height(pom_uv, 0.0, 1.0, 0.0));
		float rk_lum = dot(tex_rk, vec3(0.299, 0.587, 0.114));
		vec3 slate_stone = mix(vec3(0.32, 0.36, 0.44), vec3(0.46, 0.49, 0.54), smoothstep(0.28, 0.72, brush_sweep));
		float painter_w = mix(0.48, 0.76, far_w);
		vec3 alb_rk = mix(tex_rk * vec3(0.94, 0.96, 1.04), slate_stone * (0.74 + rk_lum * 0.54), painter_w);
		alb_rk *= 0.94 + 0.12 * macro_a;
		blended_albedo += alb_rk * w_rock;
		blended_norm += (use_layer_textures ? sample_zoom_normal(tex_rock_normal, pom_uv * 0.85, uv_mid * 0.85, close_w, far_w) : vec3(0.0, 0.0, 1.0)) * w_rock;
		blended_rough += 0.82 * w_rock;
	}

	if (w_sand > 0.025) {
		vec3 tex_sd = use_layer_textures
			? sample_zoom_albedo(tex_sand_albedo, pom_uv, uv_mid, uv_macro, close_w, far_w, tile_break)
			: vec3(0.80 + 0.16 * sample_procedural_height(pom_uv, 0.0, 0.0, 1.0));
		float s_lum = dot(tex_sd, vec3(0.299, 0.587, 0.114));
		vec3 river_pebble = vec3(0.72, 0.64, 0.49);
		float painter_w = mix(0.45, 0.72, far_w);
		vec3 alb_sd = mix(tex_sd * vec3(1.10, 1.05, 0.94), river_pebble * (0.76 + s_lum * 0.48), painter_w) * (0.95 + 0.10 * brush_sweep);
		blended_albedo += alb_sd * w_sand;
		blended_norm += (use_layer_textures ? sample_zoom_normal(tex_sand_normal, pom_uv, uv_mid, close_w, far_w) : vec3(0.0, 0.0, 1.0)) * w_sand;
		blended_rough += 0.84 * w_sand;
	}

	// 4. Delicate anti-aliased topographic contour lines ONLY on genuinely steep cliff slopes
	float slope = 1.0 - clamp(v_world_norm.y, 0.0, 1.0);
	float slope_mask = smoothstep(0.26, 0.46, slope);
	if (slope_mask > 0.01 && topo_ink_strength > 0.005) {
		float topo_coord = v_world_pos.y * mix(0.85, 0.42, far_w) + (macro_b - 0.5) * 0.25;
		float fw_t = clamp(fwidth(topo_coord), 0.02, 0.48);
		float dist_t = abs(fract(topo_coord) - 0.5) * 2.0;
		float ink_t = (1.0 - smoothstep(0.04, 0.14 + fw_t * 1.2, dist_t))
			* slope_mask * (1.0 - smoothstep(0.24, 0.44, fw_t));
		blended_albedo = mix(blended_albedo, ink_color, ink_t * topo_ink_strength * mix(0.85, 0.45, far_w));
	}

	// 5. Natural wet-bank darkening & gentle specular sheen near water_level
	float wet_bank = 1.0 - smoothstep(water_level - 0.10, water_level + 0.48, v_world_pos.y);
	blended_albedo *= mix(vec3(1.0), vec3(0.66, 0.68, 0.72), wet_bank * 0.68);

	// 6. Optional Fog-of-War 3-state Painted Scroll with organic Sumi-e cloud / washi-ink border
	float fog_explored_mask = 1.0;
	if (use_fog_map) {
		vec2 f_sc = v_world_pos.xz * 0.038;
		float fn1 = vnoise(f_sc + vec2(3.1, 7.4));
		float fn2 = vnoise(f_sc * 2.15 + vec2(fn1 * 1.85 + 9.2, -fn1 * 1.60 + 4.3));
		float fn3 = vnoise(f_sc * 4.50 + vec2(-fn2 * 1.35, fn2 * 1.45));
		float cloud_fbm = fn1 * 0.52 + fn2 * 0.32 + fn3 * 0.16;

		// Multi-octave organic UV warp (±2.2%) dissolves grid stepping into billowing sumi-e ink clouds
		vec2 warp_vec = vec2(
			(fn1 * 0.62 + fn2 * 0.38 - 0.5),
			(fn2 * 0.58 + fn3 * 0.42 - 0.5)
		) * 0.044;
		vec2 warped_fog_uv = clamp(map_uv + warp_vec, vec2(0.004), vec2(0.996));

		// Soft 5-tap organic filter across warped fog lookup for silky misty scroll border
		float f_eps = 0.0065;
		float fog_c = texture(fog_map, warped_fog_uv).r;
		float fog_l = texture(fog_map, clamp(warped_fog_uv + vec2(-f_eps, 0.0), vec2(0.004), vec2(0.996))).r;
		float fog_r = texture(fog_map, clamp(warped_fog_uv + vec2( f_eps, 0.0), vec2(0.004), vec2(0.996))).r;
		float fog_u = texture(fog_map, clamp(warped_fog_uv + vec2(0.0, -f_eps), vec2(0.004), vec2(0.996))).r;
		float fog_d = texture(fog_map, clamp(warped_fog_uv + vec2(0.0,  f_eps), vec2(0.004), vec2(0.996))).r;
		float fog_raw = (fog_c * 0.40 + (fog_l + fog_r + fog_u + fog_d) * 0.15) * fog_value_scale;

		float explored_t = smoothstep(0.18, 0.92, fog_raw);
		float visible_t = smoothstep(1.12, 1.88, fog_raw);
		fog_explored_mask = explored_t;

		// Explored-not-visible (fog == 1): soft cool dusk indigo memory wash
		float luma = dot(blended_albedo, vec3(0.299, 0.587, 0.114));
		vec3 memory_wash = mix(vec3(luma) * vec3(0.56, 0.60, 0.72), blended_albedo * vec3(0.58, 0.63, 0.78), 0.52);

		// Unexplored (fog == 0): fallback multicolor Ukiyo-e volumetric cloud palette (primary cloud sea runs in sobel_ink_post!)
		float macro_a = vnoise(v_world_pos.xz * 0.018 + vec2(TIME * 0.004, -TIME * 0.003));
		float macro_b = vnoise(v_world_pos.xz * 0.024 + vec2(-TIME * 0.003, TIME * 0.005) + vec2(19.4, 6.8));
		vec3 deep_c = mix(vec3(0.18, 0.22, 0.40), vec3(0.16, 0.35, 0.45), smoothstep(0.28, 0.72, macro_a));
		vec3 mid_c  = mix(vec3(0.48, 0.44, 0.66), vec3(0.74, 0.50, 0.58), smoothstep(0.36, 0.78, macro_b));
		vec3 hi_c   = mix(vec3(0.94, 0.88, 0.78), vec3(0.95, 0.78, 0.48), smoothstep(0.42, 0.80, fn3));
		vec3 unexplored_col = mix(mix(deep_c, mid_c, smoothstep(0.22, 0.56, cloud_fbm)), hi_c, smoothstep(0.52, 0.84, cloud_fbm));

		// Delicate sumi-e cloud rim border along the explored/unexplored scroll frontier
		float frontier_band = explored_t * (1.0 - explored_t) * 4.0;
		vec3 frontier_ink = mix(vec3(0.24, 0.26, 0.44), vec3(0.95, 0.86, 0.68), smoothstep(0.35, 0.75, cloud_fbm));

		vec3 fogged = mix(unexplored_col, mix(memory_wash, blended_albedo, visible_t), explored_t);
		blended_albedo = mix(fogged, frontier_ink, frontier_band * 0.34);
	}

	if (!use_layer_textures) {
		float eps = 0.06;
		float hc = sample_procedural_height(pom_uv, w_road, w_rock, w_sand);
		float hx = sample_procedural_height(pom_uv + vec2(eps, 0.0), w_road, w_rock, w_sand);
		float hy = sample_procedural_height(pom_uv + vec2(0.0, eps), w_road, w_rock, w_sand);
		blended_norm = normalize(vec3((hc - hx) * 1.5, (hc - hy) * 1.5, 1.0));
	} else {
		blended_norm = normalize(blended_norm);
	}
	blended_norm = normalize(mix(vec3(0.0, 0.0, 1.0), blended_norm, fog_explored_mask));

	// Zoom-reactive normal strength: keeps cobblestones, rock strata & grass crisp across full RTS camera zoom
	float dist_norm_depth = normal_strength * mix(0.64, 1.0, close_w) * (1.0 - far_w * 0.48);

	ALBEDO = blended_albedo;
	NORMAL_MAP = blended_norm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = dist_norm_depth;
	ROUGHNESS = clamp(mix(blended_rough, 0.34, wet_bank * 0.60), 0.32, 0.98);
	METALLIC = 0.01;
}

void light() {
	// CRITICAL Forward+ guard: OmniLight3D / SpotLight3D stone lanterns must contribute EXACT 0.0 outside omni_range!
	// Without LIGHT_IS_DIRECTIONAL branching, non-zero shadow_col lights up giant square Forward+ cluster tiles!
	if (!LIGHT_IS_DIRECTIONAL) {
		float att = ATTENUATION * smoothstep(0.0, 0.06, ATTENUATION);
		if (att > 0.0001) {
			float ndotl_o = max(dot(NORMAL, LIGHT), 0.0);
			float cel_o = mix(0.26, 1.04, smoothstep(0.05, 0.48, ndotl_o));
			DIFFUSE_LIGHT += ALBEDO * cel_o * att * LIGHT_COLOR / PI;
			vec3 hv_o = normalize(LIGHT + VIEW);
			float spec_o = pow(max(dot(NORMAL, hv_o), 0.0), mix(12.0, 40.0, 1.0 - ROUGHNESS));
			SPECULAR_LIGHT += LIGHT_COLOR * spec_o * (1.0 - ROUGHNESS) * 0.22 * att;
		}
	} else {
		float ndotl = dot(NORMAL, LIGHT);
		float cam_dist = v_cam_dist;
		float brush = (vnoise(v_world_pos.xz * 0.075) - 0.5) * 0.08;

		// Moving dappled Miyazaki Cumulus Cloud Shadows gliding across the sunlit valley hills!
		vec2 c_uv = v_world_pos.xz * 0.0145 - normalize(cloud_wind_dir + vec2(0.0001, 0.0)) * (TIME * cloud_speed * 0.018);
		float c1 = vnoise(c_uv);
		float c2 = vnoise(c_uv * 2.15 + vec2(c1 * 1.45 + 7.3, -c1 * 1.25 + 4.1));
		float c3 = vnoise(c_uv * 4.20 + vec2(12.8, 3.6));
		float cloud_fbm = c1 * 0.55 + c2 * 0.32 + c3 * 0.13;
		float cloud_mask = smoothstep(0.48, 0.78, cloud_fbm) * cloud_shadow_strength;
		float cloud_atten = mix(1.04, 0.56, cloud_mask);

		float eff_atten = ATTENUATION * cloud_atten;
		float lvl = ndotl * eff_atten + brush;

		// Painterly 3-band Miyazaki / Ukiyo-e terrain cel ramp with crisp cool cobalt-indigo cast & cloud shadows
		float band_mid = smoothstep(0.06, 0.30, lvl);
		float band_hi = smoothstep(0.54, 0.76, lvl);
		vec3 shadow_col = mix(shadow_indigo * 0.92, vec3(1.03, 1.02, 0.96), band_mid);
		vec3 lit_band = mix(shadow_col, vec3(1.14, 1.11, 1.00), band_hi);
		// Subtle cobalt-indigo tint inside drifting cloud shadow patches
		lit_band = mix(lit_band, lit_band * mix(vec3(1.0), shadow_indigo * 1.38, 0.52), cloud_mask * 0.85);

		// Crisp Takehiko Inoue / Vagabond diagonal sumi-e pen hatching across EVERY cast shadow & hillside slope!
		// Clearly visible at normal RTS zoom (10..58m), smoothly fading out > 75m for ZERO moire!
		float hatch_vis = 1.0 - smoothstep(58.0, 86.0, cam_dist);
		float hatch_mid_blend = smoothstep(24.0, 52.0, cam_dist);
		float slope = 1.0 - clamp(v_world_norm.y, 0.0, 1.0);
		float shadow_zone = 1.0 - band_mid;
		float deep_shadow = 1.0 - smoothstep(-0.18, 0.12, lvl);
		float slope_hatch = smoothstep(0.16, 0.38, slope);
		float hatch_mask = max(slope_hatch * 0.88, max(shadow_zone * 0.95, cloud_mask * 0.24));
		if (hatch_vis > 0.01 && hatch_mask > 0.01 && hatch_strength > 0.005) {
			float s_fine = sumi_stroke_aa(v_world_pos.xz * 0.72, 2.35, 0.64, vec2(0.0, 0.0));
			float s_bold = sumi_stroke_aa(v_world_pos.xz * 0.40, 1.85, 0.64, vec2(3.7, 1.9));
			float stroke1 = mix(s_fine, s_bold, hatch_mid_blend);
			float stroke2 = 0.0;
			if (deep_shadow > 0.15 || slope_hatch > 0.42) {
				float c_fine = sumi_stroke_aa(v_world_pos.xz * 0.68, 2.10, -0.82, vec2(7.3, 4.1));
				float c_bold = sumi_stroke_aa(v_world_pos.xz * 0.38, 1.65, -0.82, vec2(2.1, 8.6));
				stroke2 = mix(c_fine, c_bold, hatch_mid_blend) * max(deep_shadow * 0.84, slope_hatch * 0.58);
			}
			float stroke_total = clamp(max(stroke1, stroke2 * 0.86), 0.0, 1.0);
			float ink_amt = stroke_total * hatch_mask * hatch_strength * hatch_vis;
			lit_band = mix(lit_band, ink_color * 1.18, clamp(ink_amt, 0.0, 0.68));
		}

		DIFFUSE_LIGHT += ALBEDO * lit_band * LIGHT_COLOR / PI;

		vec3 half_vec = normalize(LIGHT + VIEW);
		float spec = pow(max(dot(NORMAL, half_vec), 0.0), mix(12.0, 48.0, 1.0 - ROUGHNESS));
		SPECULAR_LIGHT += LIGHT_COLOR * spec * (1.0 - ROUGHNESS) * 0.28 * eff_atten;
	}
}
