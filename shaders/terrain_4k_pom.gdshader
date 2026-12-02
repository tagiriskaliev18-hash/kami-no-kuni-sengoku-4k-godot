shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_toon;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — 5-Layer Terrain 4K POM + Ukiyo-e Shader
// Layers: Grass (R), Mud (G), Road (B), Rock/Sand (A split by water_level + slope)
// Features: Distance-faded Parallax Occlusion Mapping (POM), Fog-of-War scroll,
// wet-bank darkening, topographic slope contour ink, road-edge brush borders.
// =============================================================================

group_uniforms splat_and_fog;
uniform bool use_splat_map = false;
uniform sampler2D splat_map : hint_default_black, filter_linear, repeat_disable;
uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float world_size = 300.0;
uniform float water_level = 0.0;
uniform float fog_value_scale = 255.0; // Matches 0=unexplored, 1=explored, 2=visible Uint8

group_uniforms layer_textures;
uniform bool use_layer_textures = false;
uniform float uv_scale_close = 0.14;
uniform float uv_scale_macro = 0.036;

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
uniform float pom_height_scale : hint_range(0.0, 0.12) = 0.045;
uniform int pom_steps : hint_range(4, 16) = 8;
uniform float pom_fade_start : hint_range(5.0, 45.0) = 18.0;
uniform float pom_fade_end : hint_range(20.0, 90.0) = 52.0;

group_uniforms ukiyo_stylization;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.48;
uniform float topo_ink_strength : hint_range(0.0, 1.0) = 0.72;
uniform float road_ink_strength : hint_range(0.0, 1.0) = 0.80;
uniform float hatch_strength : hint_range(0.0, 1.0) = 0.34;
uniform vec3 shadow_indigo : source_color = vec3(0.18, 0.22, 0.46);
uniform vec3 ink_color : source_color = vec3(0.024, 0.018, 0.042);

varying vec3 v_world_pos;
varying vec3 v_world_norm;
varying float v_cam_dist;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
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

float sumi_stroke(vec2 p) {
	vec2 d = vec2(p.x * 0.7880 + p.y * 0.6157, -p.x * 0.6157 + p.y * 0.7880);
	float press = vnoise(vec2(d.x * 0.85, d.y * 2.25));
	float phase = d.y * 2.35 + (vnoise(vec2(d.x * 1.25, d.y * 1.05)) - 0.5) * 0.56;
	float ribbon = abs(fract(phase) - 0.5) * 2.0;
	float bristle = vnoise(vec2(d.x * 1.75, d.y * 7.80));
	float width = mix(0.12, 0.42, smoothstep(0.24, 0.82, press));
	return (1.0 - smoothstep(width * 0.40, width + 0.16, ribbon)) * smoothstep(0.24, 0.72, bristle + press * 0.34);
}

// Procedural height fallback when 4K layer heightmaps are not yet assigned
float sample_procedural_height(vec2 uv, float w_road, float w_rock, float w_sand) {
	float base_h = vnoise(uv * 3.8) * 0.55 + vnoise(uv * 9.2) * 0.30 + vnoise(uv * 19.0) * 0.15;
	// Cobblestone / flagstone relief on roads
	vec2 cob_cell = fract(uv * 4.5) - 0.5;
	float cobble = smoothstep(0.46, 0.22, max(abs(cob_cell.x), abs(cob_cell.y)));
	// Layered strata relief on cliffs
	float strata = 0.5 + 0.5 * sin(uv.x * 7.5 + uv.y * 4.2 + vnoise(uv * 3.0) * 3.5);
	// Ripple dunes on river sand
	float sand_rip = 0.5 + 0.5 * sin(uv.x * 14.0 + vnoise(uv * 4.0) * 2.2);
	float h = base_h;
	h = mix(h, mix(base_h, cobble, 0.65), w_road);
	h = mix(h, mix(base_h, strata, 0.70), w_rock);
	h = mix(h, mix(base_h, sand_rip, 0.55), w_sand);
	return clamp(h, 0.0, 1.0);
}

float sample_blended_height(vec2 uv, float w_grass, float w_mud, float w_road, float w_rock, float w_sand) {
	if (!use_layer_textures) {
		return sample_procedural_height(uv, w_road, w_rock, w_sand);
	}
	float h = 0.0;
	if (w_grass > 0.01) h += texture(tex_grass_height, uv).r * w_grass;
	if (w_mud > 0.01)   h += texture(tex_mud_height, uv).r * w_mud;
	if (w_road > 0.01)  h += texture(tex_road_height, uv * 1.05).r * w_road;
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
	float near_water = 1.0 - smoothstep(water_level + 0.05, water_level + 0.85, wp.y);
	float underwater = 1.0 - smoothstep(water_level - 0.35, water_level + 0.25, wp.y);
	float slope_rock = smoothstep(0.88, 0.70, wn.y);

	if (use_splat_map) {
		vec4 bw = texture(splat_map, map_uv);
		w_grass = bw.r;
		w_mud = bw.g;
		w_road = bw.b;
		w_sand = bw.a * near_water + underwater * 0.45;
		w_rock = bw.a * (1.0 - near_water) + slope_rock * 0.75;
	} else {
		// Showcase procedural biome weights when splat_map isn't bound
		float n_patch = vnoise(wp.xz * 0.045);
		float road_curve = sin(wp.x * 0.055) * 4.2;
		float dist_road = abs(wp.z - road_curve);
		float road_mask = (1.0 - smoothstep(2.4, 4.4, dist_road)) * smoothstep(water_level + 0.15, water_level + 0.55, wp.y);
		w_road = road_mask;
		w_sand = clamp(near_water * 0.95 + underwater * 0.65, 0.0, 1.0);
		w_rock = clamp(slope_rock * 1.15 + smoothstep(4.5, 8.5, wp.y) * 0.45, 0.0, 1.0);
		w_mud = smoothstep(0.52, 0.76, n_patch) * (1.0 - w_road) * (1.0 - w_sand) * 0.55;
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

	vec2 base_uv = v_world_pos.xz * uv_scale_close;
	vec2 pom_uv = base_uv;

	// 1. Distance-faded Parallax Occlusion Mapping (POM) for crisp 4K ground relief
	float cam_dist = length(VERTEX);
	float pom_fade = 1.0 - smoothstep(pom_fade_start, pom_fade_end, cam_dist);
	if (enable_pom && pom_fade > 0.02 && pom_height_scale > 0.001) {
		// View direction projected onto horizontal XZ plane for world-mapped terrain UVs
		vec3 view_world = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec2 p_dir = view_world.xz / max(abs(view_world.y), 0.25);
		float effective_scale = pom_height_scale * pom_fade * (0.45 + 0.55 * clamp(w_road + w_rock + w_sand, 0.0, 1.0));
		int steps = clamp(pom_steps, 4, 16);
		float layer_depth = 1.0 / float(steps);
		vec2 delta_uv = p_dir * effective_scale * layer_depth;

		vec2 cur_uv = base_uv;
		float cur_layer = 0.0;
		float cur_h = sample_blended_height(cur_uv, w_grass, w_mud, w_road, w_rock, w_sand);
		float prev_h = cur_h;

		for (int i = 0; i < 16; i++) {
			if (i >= steps || cur_layer >= (1.0 - cur_h)) {
				break;
			}
			prev_h = cur_h;
			cur_uv -= delta_uv;
			cur_layer += layer_depth;
			cur_h = sample_blended_height(cur_uv, w_grass, w_mud, w_road, w_rock, w_sand);
		}

		// Linear interpolation refinement between last two POM layers
		vec2 prev_uv = cur_uv + delta_uv;
		float after_d = (1.0 - cur_h) - cur_layer;
		float before_d = (1.0 - prev_h) - (cur_layer - layer_depth);
		float weight = clamp(after_d / max(abs(after_d - before_d), 0.0001), 0.0, 1.0);
		pom_uv = mix(cur_uv, prev_uv, weight);
	}

	vec2 uv_macro = v_world_pos.xz * uv_scale_macro + vec2(0.37, 0.71);

	// 2. Sweeping world-space Okami fude watercolor washes
	float macro_a = vnoise(v_world_pos.xz * 0.036);
	float macro_b = vnoise(v_world_pos.xz * 0.082 + vec2(11.4, 7.2));
	float flow_warp = (macro_a - 0.5) * 1.45 + (macro_b - 0.5) * 0.45;
	float brush_sweep = vnoise(vec2(
		v_world_pos.x * 0.058 + v_world_pos.z * 0.038,
		v_world_pos.z * 0.145 - v_world_pos.x * 0.095 + flow_warp
	));
	float brush_bristle = vnoise(vec2(
		v_world_pos.x * 0.16 + v_world_pos.z * 0.11,
		v_world_pos.z * 0.042 - v_world_pos.x * 0.028 + flow_warp * 0.9
	));
	float wash_edge = smoothstep(0.34, 0.50, brush_sweep) * (1.0 - smoothstep(0.52, 0.68, brush_sweep));
	float stroke_mod = 0.90 + brush_sweep * 0.16 + (brush_bristle - 0.5) * 0.12 - wash_edge * 0.06;

	// 3. Five-layer Ukiyo-e Albedo + Normal + Roughness blend
	vec3 blended_albedo = vec3(0.0);
	vec3 blended_norm = vec3(0.0, 0.0, 0.001);
	float blended_rough = 0.0;

	if (w_grass > 0.002) {
		vec3 tex_g = use_layer_textures
			? mix(texture(tex_grass_albedo, pom_uv).rgb, texture(tex_grass_albedo, uv_macro).rgb, 0.55)
			: vec3(0.84 + 0.16 * vnoise(pom_uv * 5.0));
		float g_lum = dot(tex_g, vec3(0.299, 0.587, 0.114));
		vec3 sunlit_matcha = vec3(0.46, 0.80, 0.19);
		vec3 jade_emerald = vec3(0.13, 0.54, 0.24);
		float meadow_mix = clamp(macro_a * 0.38 + brush_sweep * 0.44 + brush_bristle * 0.18, 0.0, 1.0);
		vec3 shinshu = mix(jade_emerald, sunlit_matcha, smoothstep(0.28, 0.56, meadow_mix));
		shinshu = mix(shinshu, vec3(0.09, 0.44, 0.24), wash_edge * 0.34);
		vec3 alb_g = mix(tex_g * vec3(0.86, 1.02, 0.68), shinshu * (0.78 + g_lum * 0.36), 0.86) * stroke_mod;
		blended_albedo += alb_g * w_grass;
		blended_norm += (use_layer_textures ? (texture(tex_grass_normal, pom_uv).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0)) * w_grass;
		blended_rough += 0.88 * w_grass;
	}

	if (w_mud > 0.002) {
		vec3 tex_m = use_layer_textures
			? mix(texture(tex_mud_albedo, pom_uv).rgb, texture(tex_mud_albedo, uv_macro).rgb, 0.52)
			: vec3(0.78 + 0.22 * vnoise(pom_uv * 6.0));
		float m_lum = dot(tex_m, vec3(0.299, 0.587, 0.114));
		vec3 grove_moss = mix(vec3(0.11, 0.42, 0.22), vec3(0.32, 0.60, 0.20), smoothstep(0.24, 0.72, brush_sweep));
		vec3 alb_m = mix(tex_m * vec3(0.80, 0.94, 0.68), grove_moss * (0.76 + m_lum * 0.38), 0.84) * stroke_mod;
		blended_albedo += alb_m * w_mud;
		blended_norm += (use_layer_textures ? (texture(tex_mud_normal, pom_uv).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0)) * w_mud;
		blended_rough += 0.84 * w_mud;
	}

	if (w_road > 0.002) {
		vec3 tex_rd = use_layer_textures
			? mix(texture(tex_road_albedo, pom_uv * 1.05).rgb, texture(tex_road_albedo, uv_macro * 1.1).rgb, 0.50)
			: vec3(0.82 + 0.18 * sample_procedural_height(pom_uv, 1.0, 0.0, 0.0));
		float r_lum = dot(tex_rd, vec3(0.299, 0.587, 0.114));
		vec3 temple_ochre = vec3(0.86, 0.68, 0.38);
		float shoulder = smoothstep(0.06, 0.36, w_road) * (1.0 - smoothstep(0.54, 0.88, w_road));
		float edge_wobble = (brush_bristle - 0.5) * 0.06;
		float road_ink = smoothstep(0.14 + edge_wobble, 0.24 + edge_wobble, w_road)
			* (1.0 - smoothstep(0.27 + edge_wobble, 0.40 + edge_wobble, w_road));
		vec3 alb_rd = mix(tex_rd, temple_ochre * (0.80 + r_lum * 0.36), 0.82);
		alb_rd *= mix(vec3(1.0), vec3(0.74, 0.58, 0.36), shoulder * 0.55);
		alb_rd = mix(alb_rd, ink_color, road_ink * road_ink_strength);
		alb_rd *= 0.94 + 0.14 * brush_sweep;
		blended_albedo += alb_rd * w_road;
		blended_norm += (use_layer_textures ? (texture(tex_road_normal, pom_uv * 1.05).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0)) * w_road;
		blended_rough += 0.86 * w_road;
	}

	if (w_rock > 0.002) {
		vec3 tex_rk = use_layer_textures
			? mix(texture(tex_rock_albedo, pom_uv * 0.85).rgb, texture(tex_rock_albedo, uv_macro).rgb, 0.50)
			: vec3(0.76 + 0.24 * sample_procedural_height(pom_uv, 0.0, 1.0, 0.0));
		float rk_lum = dot(tex_rk, vec3(0.299, 0.587, 0.114));
		vec3 slate_indigo = mix(vec3(0.18, 0.24, 0.42), vec3(0.36, 0.42, 0.58), smoothstep(0.28, 0.72, brush_sweep));
		vec3 alb_rk = mix(tex_rk, slate_indigo * (0.76 + rk_lum * 0.42), 0.84);
		float cliff_ink = smoothstep(0.68, 0.80, v_world_norm.y) * (1.0 - smoothstep(0.82, 0.92, v_world_norm.y));
		alb_rk = mix(alb_rk, ink_color, cliff_ink * 0.80);
		alb_rk *= 0.90 + 0.18 * macro_a;
		blended_albedo += alb_rk * w_rock;
		blended_norm += (use_layer_textures ? (texture(tex_rock_normal, pom_uv * 0.85).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0)) * w_rock;
		blended_rough += 0.80 * w_rock;
	}

	if (w_sand > 0.002) {
		vec3 tex_sd = use_layer_textures
			? mix(texture(tex_sand_albedo, pom_uv).rgb, texture(tex_sand_albedo, uv_macro).rgb, 0.52)
			: vec3(0.84 + 0.16 * sample_procedural_height(pom_uv, 0.0, 0.0, 1.0));
		float s_lum = dot(tex_sd, vec3(0.299, 0.587, 0.114));
		vec3 river_ivory = vec3(0.84, 0.74, 0.50);
		vec3 alb_sd = mix(tex_sd, river_ivory * (0.80 + s_lum * 0.36), 0.80) * (0.94 + 0.12 * brush_sweep);
		blended_albedo += alb_sd * w_sand;
		blended_norm += (use_layer_textures ? (texture(tex_sand_normal, pom_uv).rgb * 2.0 - 1.0) : vec3(0.0, 0.0, 1.0)) * w_sand;
		blended_rough += 0.82 * w_sand;
	}

	// 4. Anti-aliased multi-scale topographic ink contour lines on steep hills & cliffs
	float far_blend = smoothstep(36.0, 96.0, cam_dist);
	float slope = 1.0 - clamp(v_world_norm.y, 0.0, 1.0);
	float slope_mask = smoothstep(0.18, 0.34, slope);

	float topo_near = v_world_pos.y * 1.15 + (brush_bristle - 0.5) * 0.22;
	float fw_near = clamp(fwidth(topo_near), 0.02, 0.48);
	float dist_near = abs(fract(topo_near) - 0.5) * 2.0;
	float ink_near = (1.0 - smoothstep(0.05, 0.16 + fw_near * 1.2, dist_near))
		* slope_mask * (1.0 - smoothstep(0.26, 0.46, fw_near));

	float topo_macro = v_world_pos.y * 0.48 + (brush_bristle - 0.5) * 0.35;
	float fw_macro = clamp(fwidth(topo_macro), 0.02, 0.48);
	float dist_macro = abs(fract(topo_macro) - 0.5) * 2.0;
	float ink_macro = (1.0 - smoothstep(0.06, 0.19 + fw_macro * 1.25, dist_macro))
		* slope_mask * (1.0 - smoothstep(0.32, 0.47, fw_macro));

	float topo_ink = clamp(mix(ink_near, max(ink_near * 0.35, ink_macro), far_blend), 0.0, 1.0);
	blended_albedo = mix(blended_albedo, ink_color, topo_ink * topo_ink_strength * mix(1.0, 0.78, far_blend));

	// 5. Wet-bank darkening & glossy specular moisture near water_level
	float wet_bank = 1.0 - smoothstep(water_level - 0.15, water_level + 0.42, v_world_pos.y);
	blended_albedo *= mix(vec3(1.0), vec3(0.54, 0.58, 0.65), wet_bank * 0.74);

	// 6. Optional Fog-of-War 3-state Painted Scroll (0=unexplored washi, 1=explored sepia-indigo, 2=visible)
	if (use_fog_map) {
		float fog_raw = texture(fog_map, map_uv).r * fog_value_scale;
		float explored_t = smoothstep(0.15, 0.85, fog_raw);
		float visible_t = smoothstep(1.15, 1.85, fog_raw);

		float luma = dot(blended_albedo, vec3(0.299, 0.587, 0.114));
		vec3 memory_wash = mix(vec3(luma) * vec3(0.72, 0.68, 0.64), blended_albedo * vec3(0.60, 0.64, 0.78), 0.52);

		vec2 sc = v_world_pos.xz * 0.042;
		float wn = vnoise(sc + vec2(3.1, 7.4));
		float cn = vnoise(sc * 1.7 + vec2(wn * 1.9, -wn * 1.5));
		vec3 parchment = vec3(0.865, 0.802, 0.675) * (1.0 + (wn - 0.5) * 0.08);
		vec3 sumi_cloud = vec3(0.50, 0.43, 0.36);
		vec3 unexplored_col = mix(parchment, sumi_cloud, smoothstep(0.32, 0.76, cn) * 0.52);

		blended_albedo = mix(unexplored_col, mix(memory_wash, blended_albedo, visible_t), explored_t);
	}

	// Procedural height bump gradient when layer textures are off
	if (!use_layer_textures) {
		float eps = 0.06;
		float hc = sample_procedural_height(pom_uv, w_road, w_rock, w_sand);
		float hx = sample_procedural_height(pom_uv + vec2(eps, 0.0), w_road, w_rock, w_sand);
		float hy = sample_procedural_height(pom_uv + vec2(0.0, eps), w_road, w_rock, w_sand);
		blended_norm = normalize(vec3((hc - hx) * 1.8, (hc - hy) * 1.8, 1.0));
	} else {
		blended_norm = normalize(blended_norm);
	}

	ALBEDO = blended_albedo;
	NORMAL_MAP = blended_norm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = clamp(mix(blended_rough, 0.30, wet_bank * 0.65), 0.28, 0.98);
	METALLIC = 0.02;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float cam_dist = v_cam_dist;
	float brush = (vnoise(v_world_pos.xz * 0.085) - 0.5) * 0.14;
	float lvl = ndotl * ATTENUATION + brush;

	// Painterly 3-band Ukiyo-e terrain cel ramp + royal-indigo cast shadows
	float band_mid = smoothstep(0.14, 0.28, lvl);
	float band_hi = smoothstep(0.56, 0.70, lvl);
	vec3 shadow_col = mix(shadow_indigo * 0.68, vec3(1.06), band_mid);
	vec3 lit_band = mix(shadow_col, vec3(1.22, 1.20, 1.14), band_hi);

	// Sumi-e diagonal hatching on steep cliff faces & cast shadow troughs
	float hatch_far = smoothstep(38.0, 108.0, cam_dist);
	float slope = 1.0 - clamp(v_world_norm.y, 0.0, 1.0);
	float shadow_zone = 1.0 - band_mid;
	float hatch_mask = max(smoothstep(0.18, 0.36, slope), shadow_zone * 0.80);
	float stroke = mix(sumi_stroke(v_world_pos.xz * 0.65), sumi_stroke(v_world_pos.xz * 0.28), hatch_far);
	lit_band *= (1.0 - stroke * hatch_mask * hatch_strength * mix(1.0, 0.55, hatch_far));

	DIFFUSE_LIGHT += ALBEDO * lit_band * LIGHT_COLOR / PI;

	// Wet bank subtle sunlight glint
	vec3 half_vec = normalize(LIGHT + VIEW);
	float spec = pow(max(dot(NORMAL, half_vec), 0.0), mix(12.0, 64.0, 1.0 - ROUGHNESS));
	SPECULAR_LIGHT += LIGHT_COLOR * spec * (1.0 - ROUGHNESS) * 0.35 * ATTENUATION;
}
