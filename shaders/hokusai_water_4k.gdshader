shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_toon;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Demon Slayer (Kimetsu no Yaiba / ufotable)
// × Hokusai Hand-Drawn Anime Water Shader
// - Rich 3-band hand-painted cel water palette (Jade Shallows -> Cobalt -> Prussian Indigo)
// - Organic flowing Ukiyo-e / Water-Breathing calligraphic foam ribbons with crisp
//   Prussian sumi-e ink contours (ZERO sine-grid polka dots, ZERO white specular blowout!)
// - Painted shallow turquoise caustic webs + graphic layered shoreline foam lace
// - 16x dynamic sumi-e ripple rings for wading units & spells
// =============================================================================

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

group_uniforms water_maps;
uniform bool use_normal_textures = false;
uniform sampler2D tex_normal_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_normal_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

group_uniforms anime_water_palette;
uniform vec3 shallow_color : source_color = vec3(0.14, 0.68, 0.78);    // Luminous Kimetsu aquamarine-jade shallows
uniform vec3 mid_color : source_color = vec3(0.06, 0.39, 0.74);        // Vivid ufotable azure-cobalt stream
uniform vec3 deep_color : source_color = vec3(0.03, 0.16, 0.44);       // Deep Hokusai Prussian-indigo channel
uniform vec3 highlight_cyan : source_color = vec3(0.46, 0.91, 1.00);   // Hand-painted Water-Breathing ice-cyan ribbon
uniform vec3 foam_color : source_color = vec3(0.96, 0.99, 1.00);       // Crisp anime white wave foam (capped < bloom)
uniform vec3 ink_color : source_color = vec3(0.035, 0.085, 0.22);      // Bold Prussian sumi-e calligraphy contour ink
uniform vec3 sky_reflect_color : source_color = vec3(0.28, 0.64, 0.90);
uniform float absorption_rate : hint_range(0.1, 4.0) = 2.05;
uniform float cel_depth_quantize : hint_range(0.0, 1.0) = 0.80;

group_uniforms waves_and_refraction;
uniform vec2 flow_direction = vec2(0.7071, 0.7071);
uniform float flow_speed : hint_range(0.0, 3.0) = 0.62;
uniform float wave_scale : hint_range(0.05, 2.0) = 0.42;
uniform float wave_height : hint_range(0.0, 0.25) = 0.032;
uniform float normal_strength : hint_range(0.0, 1.5) = 0.32;
uniform float refraction_strength : hint_range(0.0, 0.08) = 0.014;
uniform float shoreline_foam_depth : hint_range(0.1, 2.5) = 0.44;
uniform float sparkle_intensity : hint_range(0.0, 3.0) = 0.85;

group_uniforms dynamic_ripples;
uniform vec4 ripples[16];
uniform int active_ripple_count = 0;
uniform float sim_time = -1.0;

group_uniforms fog_of_war;
uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float world_size = 300.0;
uniform float fog_value_scale = 255.0;

varying vec3 v_world_pos;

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
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

vec2 rot2(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float fbm3(vec2 p) {
	float a = vnoise(p);
	float b = vnoise(rot2(p, 0.64) * 2.07 + vec2(7.3, 13.1));
	return a * 0.64 + b * 0.36;
}

float sample_wave_field(vec2 xz, float t) {
	float s1 = sin(dot(xz, vec2( 0.866,  0.500)) * 0.78 - t * flow_speed * 2.0);
	float s2 = sin(dot(xz, vec2(-0.342,  0.940)) * 1.24 - t * flow_speed * 2.4);
	float s3 = sin(dot(xz, vec2( 0.616, -0.788)) * 1.85 - t * flow_speed * 2.9);
	return 0.5 + (s1 * 0.45 + s2 * 0.35 + s3 * 0.20) * 0.5;
}

vec2 sample_wave_grad(vec2 xz, float t) {
	vec2 g = vec2(0.0);
	vec2 d1 = vec2( 0.866,  0.500); g += d1 * cos(dot(xz, d1) * 1.05 - t * 1.45) * 0.22;
	vec2 d2 = vec2(-0.342,  0.940); g += d2 * cos(dot(xz, d2) * 1.62 - t * 1.82) * 0.17;
	vec2 d3 = vec2( 0.616, -0.788); g += d3 * cos(dot(xz, d3) * 2.45 - t * 2.25) * 0.12;
	return g;
}

float linearize_depth(vec2 uv, mat4 inv_proj) {
	float raw_d = texture(depth_texture, uv).r;
	if (raw_d <= 0.00001) {
		return 500.0;
	}
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_d);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -vp.z / max(abs(vp.w), 0.00001);
}

void vertex() {
	float t = (sim_time >= 0.0) ? sim_time : TIME;
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float w = sample_wave_field(wp.xz, t);
	VERTEX.y += (w - 0.5) * wave_height * 2.0;
	wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	v_world_pos = wp.xyz;
}

void fragment() {
	float t = (sim_time >= 0.0) ? sim_time : TIME;
	vec2 f_dir = normalize(flow_direction + vec2(0.0001, 0.0));
	vec2 p_dir = vec2(-f_dir.y, f_dir.x);

	// 1. Reverse-Z linear water depth
	float surface_depth = -VERTEX.z;
	float scene_depth = linearize_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_depth = max(0.0, scene_depth - surface_depth);

	// 2. Gentle stylized water surface normal (keeps anime brushwork flat-lit & readable, never noisy!)
	vec2 grad = sample_wave_grad(v_world_pos.xz, t);
	vec3 wave_n = normalize(vec3(-grad.x * normal_strength * 0.72, -grad.y * normal_strength * 0.72, 1.0));

	// 3. Dynamic unit/spell sumi-e ripple rings (skipped cleanly when zero ripples active!)
	float ripple_foam = 0.0;
	float ripple_ink = 0.0;
	vec2 ripple_grad = vec2(0.0);
	if (active_ripple_count > 0) {
		for (int i = 0; i < 16; i++) {
			if (i >= active_ripple_count) {
				break;
			}
			vec4 rp = ripples[i];
			if (rp.w <= 0.001) {
				continue;
			}
			float age = t - rp.z;
			if (age < 0.0 || age > 3.2) {
				continue;
			}
			vec2 delta = v_world_pos.xz - rp.xy;
			float dist = length(delta);
			float radius = age * 3.4 + 0.35;
			float band = abs(dist - radius);
			if (band < 1.15) {
				float fade = (1.0 - smoothstep(0.0, 3.2, age)) * rp.w;
				float crest = smoothstep(0.45, 0.85, exp(-band * band * 11.0)) * fade;
				float outer_ink = smoothstep(0.18, 0.48, exp(-pow(band - 0.16, 2.0) * 16.0)) * fade;
				vec2 dir = dist > 0.001 ? delta / dist : vec2(1.0, 0.0);
				ripple_grad += dir * sin((dist - radius) * 9.5) * exp(-band * band * 6.0) * fade * 0.30;
				ripple_foam = max(ripple_foam, crest);
				ripple_ink = max(ripple_ink, outer_ink);
			}
		}
	}
	wave_n = normalize(vec3(wave_n.xy + ripple_grad, wave_n.z));
	NORMAL_MAP = wave_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.65;

	// 4. Subtle depth-guarded screen-space refraction (reveals riverbeds cleanly at shallow fords)
	vec2 refr_offset = wave_n.xy * refraction_strength * clamp(water_depth * 0.85, 0.0, 1.0);
	vec2 refr_uv = clamp(SCREEN_UV + refr_offset, vec2(0.002), vec2(0.998));
	float refr_scene_depth = linearize_depth(refr_uv, INV_PROJECTION_MATRIX);
	if (refr_scene_depth < surface_depth - 0.05) {
		refr_uv = SCREEN_UV;
		refr_scene_depth = scene_depth;
	}
	float refr_depth = max(0.0, refr_scene_depth - surface_depth);
	vec3 bg_col = texture(screen_texture, refr_uv).rgb;

	// 5. Crisp 3-Band Hand-Painted Anime Depth Cel Gradient (Jade -> Cerulean -> Deep Prussian Indigo)
	vec2 p_w = v_world_pos.xz;
	// Stream-aligned coordinates: s_along flows downstream, s_across spans river width
	float s_along = dot(p_w, f_dir);
	float s_across = dot(p_w, p_dir);

	// Multi-scale domain-warped ufotable brush flow noise (zero grid artifacts!)
	vec2 flow_p = vec2(s_along * 0.14 - t * flow_speed * 0.58, s_across * 0.24);
	float warp_a = fbm3(flow_p);
	float warp_b = fbm3(flow_p * 1.85 + vec2(warp_a * 2.4 + 4.1, -warp_a * 1.9 + 8.7) - vec2(t * flow_speed * 0.35, 0.0));
	float warp_fine = vnoise(vec2(s_along * 0.42 - t * flow_speed * 1.05, s_across * 0.72) + vec2(warp_b * 1.8, -warp_a * 1.5));

	float depth_raw = clamp(1.0 - exp(-refr_depth * absorption_rate), 0.0, 1.0);
	float depth_wobble = clamp(depth_raw + (warp_a - 0.5) * 0.14, 0.0, 1.0);
	// Graphic anime cel bands: distinct jade shallow shelf, vibrant cobalt midstream, rich Prussian core!
	float band_mid = smoothstep(0.20, 0.30, depth_wobble);
	float band_deep = smoothstep(0.56, 0.68, depth_wobble);
	vec3 cel_body = mix(shallow_color, mid_color, band_mid);
	cel_body = mix(cel_body, deep_color, band_deep);
	vec3 smooth_body = mix(shallow_color, mid_color, smoothstep(0.08, 0.55, depth_raw));
	smooth_body = mix(smooth_body, deep_color, smoothstep(0.45, 0.96, depth_raw));
	vec3 water_body = mix(smooth_body, cel_body, cel_depth_quantize);

	// 6. Hand-Drawn Demon Slayer / Hokusai Water-Breathing Current Ribbons, Foam Curls & Ink Outlines!
	// Elongated sinuous brushstrokes flowing along river current
	float stream_coord_1 = s_across * 0.52 + (warp_a - 0.5) * 3.8 + sin(s_along * 0.28 - t * flow_speed * 1.55 + warp_b * 2.8) * 0.85;
	float ribbon_wave_1 = sin(stream_coord_1 * 3.2 + warp_b * 2.2);
	float taper_1 = smoothstep(0.34, 0.74, vnoise(vec2(s_along * 0.22 - t * flow_speed * 0.78, floor(stream_coord_1 * 0.52 + 0.5) * 2.13 + warp_a)));

	// Secondary curling Hokusai eddy / spray-curl arcs
	float stream_coord_2 = s_across * 0.88 - (warp_b - 0.5) * 3.2 + cos(s_along * 0.44 - t * flow_speed * 2.05 + warp_a * 3.1) * 0.72;
	float ribbon_wave_2 = sin(stream_coord_2 * 3.6 - warp_fine * 2.4);
	float taper_2 = smoothstep(0.42, 0.80, warp_fine * 0.6 + warp_b * 0.4);

	float open_water = smoothstep(0.18, 0.62, refr_depth);

	// Layer A: Broad painted luminous cyan-aquamarine current bands (Kimetsu Water Breathing sheen!)
	float cyan_band = smoothstep(0.32, 0.52, ribbon_wave_1 + (warp_b - 0.5) * 0.45) * smoothstep(0.28, 0.62, taper_1) * open_water;
	// Layer B: Deep Prussian ink shadow troughs hugging alongside the flowing ribbons (hand-drawn depth!)
	float deep_ribbon = smoothstep(0.42, 0.68, -ribbon_wave_1 + (warp_a - 0.5) * 0.35) * open_water;
	// Layer C: Crisp hand-inked WHITE Ukiyo-e foam streaks framed by DARK PRUSSIAN SUMI-E INK CONTOURS!
	float foam_signal = max(
		smoothstep(0.76, 0.88, ribbon_wave_1) * taper_1,
		smoothstep(0.80, 0.91, ribbon_wave_2) * taper_2 * 0.88
	) * open_water;
	// Ink outline hugs right around the white foam crest (signature anime/Demon Slayer water linework!)
	float foam_ink_outline = max(
		smoothstep(0.62, 0.76, ribbon_wave_1) * (1.0 - smoothstep(0.77, 0.86, ribbon_wave_1)) * taper_1,
		smoothstep(0.66, 0.80, ribbon_wave_2) * (1.0 - smoothstep(0.81, 0.90, ribbon_wave_2)) * taper_2 * 0.85
	) * open_water;

	// Layer D: Hand-painted shallow turquoise caustic web in river fords & near banks
	float shallow_zone = smoothstep(0.05, 0.25, refr_depth) * (1.0 - smoothstep(0.45, 1.25, refr_depth));
	float caust_a = abs(vnoise(vec2(s_along * 0.82 - t * 0.65, s_across * 0.92 + warp_a * 1.4)) - 0.5);
	float caust_b = abs(vnoise(vec2(s_along * 1.15 + t * 0.48, s_across * 1.05 - warp_b * 1.6) + vec2(6.2, 3.8)) - 0.5);
	float caustic_web = (1.0 - smoothstep(0.03, 0.11, min(caust_a, caust_b))) * shallow_zone;

	// Compose vivid painted anime water body (blends gently with refracted shallow pebbles)
	water_body = mix(water_body, deep_color * 0.72, deep_ribbon * 0.44);
	water_body = mix(water_body, highlight_cyan, cyan_band * 0.42);
	water_body = mix(water_body, highlight_cyan * 1.12, caustic_web * 0.55);

	float body_opacity = mix(0.68, 0.94, depth_raw);
	vec3 refr_tinted = mix(bg_col * vec3(0.46, 0.86, 0.94), shallow_color, 0.58);
	vec3 col = mix(refr_tinted, water_body, body_opacity);

	// Crisp subtle sky-azure Fresnel tint along distant grazing angles (strictly controlled — NEVER blinding white!)
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	col = mix(col, mix(sky_reflect_color, mid_color * 1.15, 0.45), clamp(fresnel * 0.28, 0.0, 0.26));

	// Paint the signature dark Prussian sumi-e ink contours + crisp white anime foam crests!
	col = mix(col, ink_color, clamp(foam_ink_outline * 0.72, 0.0, 0.75));
	col = mix(col, foam_color, clamp(foam_signal * 0.92, 0.0, 0.94));

	// 7. Graphic Layered Kimetsu / Hokusai Shoreline Foam + Sumi-e Bank Line (hugs banks & bridge piers!)
	float organic_depth = max(0.0, water_depth + (warp_b - 0.5) * 0.11);
	float shore_foam = 0.0;
	if (organic_depth < shoreline_foam_depth * 1.65) {
		float lap = sin(organic_depth * 18.0 - t * 2.5 + warp_a * 4.2);
		float scallop = 0.5 + 0.5 * sin(s_along * 1.05 - t * 1.6 + warp_b * 3.6);
		// Primary crisp cel-stepped white foam edge right at the bank
		float primary_foam = (1.0 - smoothstep(0.04, shoreline_foam_depth * 0.58, organic_depth + (scallop - 0.5) * 0.09))
			* smoothstep(0.015, 0.06, organic_depth);
		// Secondary detached anime foam ripple ribbon slightly further out
		float ripple_band = smoothstep(0.55, 0.82, lap) * (1.0 - smoothstep(shoreline_foam_depth * 0.35, shoreline_foam_depth * 1.40, organic_depth))
			* smoothstep(0.18, 0.32, organic_depth);
		// Thin crisp Prussian sumi-e ink outline tracing the outer border of the shoreline foam!
		float shore_ink = smoothstep(shoreline_foam_depth * 0.44, shoreline_foam_depth * 0.58, organic_depth + (scallop - 0.5) * 0.09)
			* (1.0 - smoothstep(shoreline_foam_depth * 0.62, shoreline_foam_depth * 0.78, organic_depth + (scallop - 0.5) * 0.09));

		shore_foam = clamp(max(primary_foam * 0.92, ripple_band * 0.78), 0.0, 0.94);
		col = mix(col, highlight_cyan, (1.0 - smoothstep(0.05, shoreline_foam_depth * 1.55, organic_depth)) * 0.28);
		col = mix(col, ink_color, shore_ink * 0.64);
		col = mix(col, foam_color, shore_foam);
	}

	// Dynamic sumi-e ripple rings from wading soldiers
	if (ripple_foam > 0.01 || ripple_ink > 0.01) {
		col = mix(col, ink_color, clamp(ripple_ink * 0.68, 0.0, 0.72));
		col = mix(col, foam_color, clamp(ripple_foam * 0.92, 0.0, 0.95));
	}

	// 8. Optional Fog-of-War scroll shading — matches unified 3D Volumetric Multi-Color Ukiyo-e Cloud Sea!
	float fog_cloud_alpha = 0.0;
	if (use_fog_map) {
		vec2 map_uv = clamp((v_world_pos.xz + world_size * 0.5) / max(world_size, 1.0), vec2(0.003), vec2(0.997));
		vec2 w_sc = v_world_pos.xz * 0.042 + vec2(TIME * 0.014, -TIME * 0.008);
		float wn1 = vnoise(w_sc + vec2(3.1, 7.4));
		float wn2 = vnoise(w_sc * 2.15 + vec2(wn1 * 1.7 + 9.2, -wn1 * 1.5 + 4.3));
		vec2 w_uv = clamp(map_uv + vec2(wn1 - 0.5, wn2 - 0.5) * 0.036, vec2(0.004), vec2(0.996));
		float fe = 0.0068;
		float f_c = texture(fog_map, w_uv).r;
		float f_n = texture(fog_map, clamp(w_uv + vec2(-fe, 0.0), vec2(0.004), vec2(0.996))).r
				  + texture(fog_map, clamp(w_uv + vec2( fe, 0.0), vec2(0.004), vec2(0.996))).r
				  + texture(fog_map, clamp(w_uv + vec2(0.0, -fe), vec2(0.004), vec2(0.996))).r
				  + texture(fog_map, clamp(w_uv + vec2(0.0,  fe), vec2(0.004), vec2(0.996))).r;
		float fog_raw = (f_c * 0.44 + f_n * 0.14) * fog_value_scale;
		float explored_t = smoothstep(0.22, 0.88, fog_raw);
		float visible_t = smoothstep(1.12, 1.88, fog_raw);

		// Matching 3D parallax volumetric cloud sea over unexplored river waters (so rivers disappear smoothly under clouds!)
		vec3 ray_d = normalize(v_world_pos - CAMERA_POSITION_WORLD);
		vec2 ray_xz = ray_d.xz / max(abs(ray_d.y), 0.30);
		vec2 p_lo = (v_world_pos.xz - ray_xz * 1.45) * 0.044 + vec2(TIME * 0.015, -TIME * 0.009);
		vec2 p_hi = (v_world_pos.xz - ray_xz * 4.20) * 0.058 + vec2(TIME * 0.028, -TIME * 0.016) + vec2(4.7, 9.2);
		float h_lo = fbm3(p_lo);
		float h_hi = fbm3(p_hi);
		float ch = h_lo * 0.48 + h_hi * 0.52;
		float macro_a = fbm3(v_world_pos.xz * 0.016 + vec2(TIME * 0.004, -TIME * 0.003));
		float macro_b = fbm3(v_world_pos.xz * 0.021 + vec2(-TIME * 0.003, TIME * 0.005) + vec2(19.4, 6.8));
		vec3 s_col = mix(vec3(0.16, 0.20, 0.38), vec3(0.15, 0.34, 0.43), smoothstep(0.30, 0.72, macro_a));
		s_col = mix(s_col, vec3(0.30, 0.22, 0.40), smoothstep(0.45, 0.82, macro_b) * 0.58);
		vec3 m_col = mix(vec3(0.47, 0.43, 0.66), vec3(0.34, 0.56, 0.70), smoothstep(0.28, 0.74, macro_a));
		m_col = mix(m_col, vec3(0.76, 0.49, 0.58), smoothstep(0.46, 0.80, macro_b) * 0.62);
		vec3 c_col = mix(vec3(0.95, 0.90, 0.80), vec3(0.96, 0.78, 0.48), smoothstep(0.38, 0.78, h_hi) * 0.65);
		vec3 cloud_col = mix(mix(s_col, m_col, smoothstep(0.24, 0.56, ch)), c_col, smoothstep(0.52, 0.84, ch));

		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 memory_wash = mix(vec3(luma) * vec3(0.46, 0.52, 0.70), col * vec3(0.50, 0.58, 0.78), 0.54);
		// Make unexplored water 0% transparent (let the unified world-space sobel_ink_post volumetric cloud bed shine through cleanly!)
		fog_cloud_alpha = explored_t;
		col = mix(cloud_col, mix(memory_wash, col, visible_t), explored_t);
	}

	float shore_feather = smoothstep(0.0, 0.18, organic_depth);
	float painted_alpha = mix(0.74, 0.96, depth_raw) * shore_feather;
	float base_alpha = clamp(max(painted_alpha, max(foam_signal, max(shore_foam * shore_feather, ripple_foam))), 0.0, 1.0);
	if (use_fog_map) {
		base_alpha *= fog_cloud_alpha;
	}

	// Cap albedo cleanly below bloom blowout threshold so the river stays vibrant indigo-cyan at ALL angles!
	ALBEDO = clamp(col, vec3(0.0), vec3(0.92, 0.95, 0.98));
	ROUGHNESS = 0.62;
	METALLIC = 0.0;
	SPECULAR = 0.18;
	ALPHA = base_alpha;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		float att = ATTENUATION * smoothstep(0.0, 0.06, ATTENUATION);
		if (att > 0.0001) {
			float ndotl_o = max(dot(NORMAL, LIGHT), 0.0);
			DIFFUSE_LIGHT += ALBEDO * mix(0.32, 0.96, smoothstep(0.08, 0.52, ndotl_o)) * att * LIGHT_COLOR / PI;
		}
	} else {
		float ndotl = max(dot(NORMAL, LIGHT), 0.0);
		// Crisp 2-step anime cel water illumination (never blows out to white, keeps saturated indigo/cyan!)
		float cel_lit = mix(0.68, 1.02, smoothstep(0.16, 0.44, ndotl * ATTENUATION));
		DIFFUSE_LIGHT += ALBEDO * cel_lit * LIGHT_COLOR / PI;

		// Delicate hand-drawn anime water glint ribbons (organic warped noise, ZERO polka-dot sine grid, ZERO white glare!)
		vec3 half_vec = normalize(LIGHT + VIEW);
		float ndoth = max(dot(NORMAL, half_vec), 0.0);
		float t = (sim_time >= 0.0) ? sim_time : TIME;
		vec2 f_dir = normalize(flow_direction + vec2(0.0001, 0.0));
		vec2 p_dir = vec2(-f_dir.y, f_dir.x);
		vec2 g_uv = vec2(dot(v_world_pos.xz, f_dir) * 0.36 - t * 0.68, dot(v_world_pos.xz, p_dir) * 1.15);
		float g_warp = vnoise(g_uv * 0.55 + vec2(3.7, 9.2));
		float glint_streak = smoothstep(0.76, 0.90, vnoise(g_uv + vec2(g_warp * 1.8, -g_warp * 1.2)));
		float sun_band = smoothstep(0.84, 0.94, ndoth) * glint_streak;
		vec3 glint_tint = mix(vec3(0.76, 0.96, 1.0), LIGHT_COLOR, 0.35);
		SPECULAR_LIGHT += glint_tint * sun_band * (0.28 * sparkle_intensity) * ATTENUATION;
	}
}
