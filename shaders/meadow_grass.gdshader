shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Living Wind-Rippling Meadow Grass & Flowers
// Double-sided tapered tufts, MultiMesh COLOR wildflower support, traveling
// Ghost-of-Tsushima wind waves, soft sunlit translucency, smooth distance fade.
// =============================================================================

uniform vec3 root_color : source_color = vec3(0.18, 0.24, 0.14);
uniform vec3 tip_color : source_color = vec3(0.54, 0.66, 0.24);
uniform vec3 shadow_tint : source_color = vec3(0.46, 0.52, 0.66);
uniform float wind_strength : hint_range(0.0, 0.5) = 0.19;
uniform float wind_speed : hint_range(0.2, 5.0) = 1.95;
uniform vec2 wind_dir = vec2(0.84, 0.54);
uniform float wind_gust : hint_range(0.0, 3.0) = 1.0;
uniform float fade_start : hint_range(20.0, 150.0) = 92.0;
uniform float fade_end : hint_range(35.0, 200.0) = 152.0;

uniform bool use_fog_map = false;
uniform sampler2D fog_map : hint_default_white, filter_linear, repeat_disable;
uniform float world_size = 220.0;
uniform float fog_value_scale = 255.0;

varying vec3 v_col;
varying float v_tip;
varying float v_gust;
varying float v_cam_dist;
varying float v_fog_vis;

void vertex() {
	// UV.y = 1.0 at root, 0.0 at blade tip
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float cam_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);

	// Hide grass blades completely inside unexplored Fog of War (zero blades poking through clouds!)
	float fog_vis = 1.0;
	if (use_fog_map) {
		vec2 map_uv = clamp((wp.xz + world_size * 0.5) / max(world_size, 1.0), vec2(0.002), vec2(0.998));
		float fog_raw = texture(fog_map, map_uv).r * fog_value_scale;
		fog_vis = smoothstep(0.24, 0.88, fog_raw);
	}

	// Smoothly scale grass down into the terrain as camera zooms out or enters Fog of War
	float dist_scale = (1.0 - smoothstep(fade_start, fade_end, cam_d)) * fog_vis;
	VERTEX *= max(0.0, dist_scale);
	if (fog_vis < 0.03) {
		VERTEX.y -= 4.0;
	}

	// Directional traveling Ghost-of-Tsushima gust fronts + secondary eddy + fine tip flutter
	float wd_len = length(wind_dir);
	vec2 wd = (wd_len > 0.001) ? (wind_dir / wd_len) : vec2(0.84, 0.54);
	vec2 perp = vec2(-wd.y, wd.x);
	float along = dot(wp.xz, wd);
	float across = dot(wp.xz, perp);
	float gust_amp = clamp(wind_gust, 0.35, 2.2);

	float ocean_wave = 0.5 + 0.5 * sin(along * 0.13 - TIME * wind_speed * 1.15 + sin(across * 0.08) * 1.4);
	float surge = pow(ocean_wave, 1.3);
	float eddy = 0.5 + 0.5 * sin(along * 0.27 + across * 0.14 - TIME * wind_speed * 1.72 + cos(along * 0.07) * 1.1);
	float fine = sin(TIME * (wind_speed * 2.35) + along * 1.35 + across * 1.15) * 0.28;
	float cross_flutter = sin(TIME * (wind_speed * 1.85) + across * 0.90 - along * 0.42) * 0.22 + (eddy - 0.5) * 0.34;

	float gust = clamp(surge * 0.72 + eddy * 0.28, 0.0, 1.0);
	float tip2 = tip * tip;
	float main_bend = (0.12 + surge * 0.78 + eddy * 0.26 + fine) * wind_strength * gust_amp * tip2 * dist_scale;
	float cross_sway = cross_flutter * wind_strength * gust_amp * tip2 * dist_scale;

	// Project world-space wind displacement into tuft-local XZ so all Y-rotated tufts bend in unison!
	vec2 world_disp = wd * main_bend + perp * cross_sway;
	vec2 mx = MODEL_MATRIX[0].xz;
	vec2 mz = MODEL_MATRIX[2].xz;
	float mx_len2 = max(dot(mx, mx), 0.0001);
	float mz_len2 = max(dot(mz, mz), 0.0001);
	VERTEX.x += dot(world_disp, mx) / mx_len2;
	VERTEX.z += dot(world_disp, mz) / mz_len2;
	VERTEX.y -= abs(main_bend) * 0.26;

	// Upward-blended normal prevents harsh lighting seams & Sobel black speckles on grass!
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, 0.18));

	v_col = COLOR.rgb;
	v_tip = tip;
	v_gust = gust;
	v_cam_dist = cam_d;
	v_fog_vis = fog_vis;
}

void fragment() {
	if (use_fog_map && v_fog_vis < 0.06) {
		discard;
	}
	// Rich earth-root AO gradient rising smoothly into sunlit matcha blade tips
	float root_ao = mix(0.64, 1.0, smoothstep(0.0, 0.45, v_tip));
	vec3 base_grass = mix(root_color, tip_color, smoothstep(0.08, 0.90, v_tip)) * root_ao;
	// Only tint true wildflower clusters (golden rapeseed / sakura pink — NOT ordinary grass!)
	float is_flower = smoothstep(0.12, 0.28, max(v_col.r - v_col.g, v_col.b - v_col.g * 0.92));
	vec3 col = mix(base_grass * v_col, mix(base_grass, v_col, smoothstep(0.42, 0.85, v_tip)), is_flower);
	// Sunlit silver-emerald shimmer on the crests of passing Ghost-of-Tsushima gust waves
	float crest_shimmer = smoothstep(0.46, 0.96, v_gust) * v_tip;
	col *= (0.94 + v_gust * 0.14 * v_tip);
	col += vec3(0.09, 0.14, 0.10) * crest_shimmer * (1.0 - is_flower * 0.65) * clamp(wind_gust, 0.45, 1.6);

	ALBEDO = col;
	ROUGHNESS = 0.88;
	METALLIC = 0.0;
}

void light() {
	// CRITICAL Forward+ guard: OmniLight3D lanterns must contribute EXACT 0.0 outside omni_range (ZERO cluster squares!)
	if (!LIGHT_IS_DIRECTIONAL) {
		float att = ATTENUATION * smoothstep(0.0, 0.06, ATTENUATION);
		if (att > 0.0001) {
			float ndotl_o = max(dot(NORMAL, LIGHT), 0.0);
			float cel_o = mix(0.35, 1.05, smoothstep(0.05, 0.50, ndotl_o));
			DIFFUSE_LIGHT += ALBEDO * cel_o * att * LIGHT_COLOR / PI;
		}
	} else {
		float ndotl = dot(NORMAL, LIGHT);
		float lit = smoothstep(-0.12, 0.42, ndotl * ATTENUATION);
		vec3 band = mix(shadow_tint * 0.85, vec3(1.06, 1.04, 0.98), lit);
		// Warm backlit grass translucency when looking toward sunlight
		float backlit = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * v_tip * 0.28 * ATTENUATION;
		DIFFUSE_LIGHT += ALBEDO * (band + vec3(0.85, 0.95, 0.55) * backlit) * LIGHT_COLOR / PI;
	}
}
