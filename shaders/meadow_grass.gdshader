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
uniform float fade_start : hint_range(20.0, 150.0) = 92.0;
uniform float fade_end : hint_range(35.0, 200.0) = 152.0;

varying vec3 v_col;
varying float v_tip;
varying float v_gust;
varying float v_cam_dist;

void vertex() {
	// UV.y = 1.0 at root, 0.0 at blade tip
	float tip = clamp(1.0 - UV.y, 0.0, 1.0);
	vec4 wp = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float cam_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);

	// Smoothly scale grass down into the terrain as camera zooms out (ZERO pop-in!)
	float dist_scale = 1.0 - smoothstep(fade_start, fade_end, cam_d);
	VERTEX *= max(0.001, dist_scale);

	// Traveling valley wind gust waves + fine local flutter
	float wave_phase = wp.x * 0.16 + wp.z * 0.11 - TIME * wind_speed;
	float gust = 0.5 + 0.5 * sin(wave_phase) * cos(wp.z * 0.09 - TIME * wind_speed * 0.65);
	float fine = sin(TIME * (wind_speed * 1.9) + wp.x * 1.3 + wp.z * 1.1) * 0.35;
	float bend = (gust * 0.85 + fine * 0.35) * wind_strength * (tip * tip) * dist_scale;

	VERTEX.x += bend;
	VERTEX.z += bend * 0.55;
	VERTEX.y -= abs(bend) * 0.22;

	// Upward-blended normal prevents harsh lighting seams & Sobel black speckles on grass!
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, 0.18));

	v_col = COLOR.rgb;
	v_tip = tip;
	v_gust = gust;
	v_cam_dist = cam_d;
}

void fragment() {
	// Rich earth-root AO gradient rising smoothly into sunlit matcha blade tips
	float root_ao = mix(0.64, 1.0, smoothstep(0.0, 0.45, v_tip));
	vec3 base_grass = mix(root_color, tip_color, smoothstep(0.08, 0.90, v_tip)) * root_ao;
	// Only tint true wildflower clusters (golden rapeseed / sakura pink — NOT ordinary grass!)
	float is_flower = smoothstep(0.12, 0.28, max(v_col.r - v_col.g, v_col.b - v_col.g * 0.92));
	vec3 col = mix(base_grass * v_col, mix(base_grass, v_col, smoothstep(0.42, 0.85, v_tip)), is_flower);
	// Sunlit wind-gust shimmer across the swaying meadow
	col *= (0.94 + v_gust * 0.15 * v_tip);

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
