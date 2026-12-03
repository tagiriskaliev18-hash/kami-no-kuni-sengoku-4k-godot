shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Hero Onijutsu Living Hinokami Kagura Flame
// Turns the sculpted blade flame fins & molten edge into CONTINUOUSLY BURNING,
// WRITHING, DYNAMIC FIRE (animated vertex flame-lick waves + rushing multi-octave
// solar-gold -> incandescent white-gold -> volcanic crimson flame shader + sparks)!
// =============================================================================

uniform float flame_speed = 6.2;
uniform float emission_strength = 4.6;
uniform float sparkle_intensity = 2.2;
uniform float wave_amp = 0.036;
uniform float pure_flame_mix = 1.0;

uniform vec3 crimson_flame_col : source_color = vec3(0.95, 0.14, 0.04);    // Deep Demon Slayer Crimson
uniform vec3 orange_flame_col : source_color = vec3(1.0, 0.44, 0.06);      // Roaring Volcanic Orange
uniform vec3 solar_gold_col : source_color = vec3(1.0, 0.78, 0.18);        // Hinokami Solar Gold
uniform vec3 white_core_col : source_color = vec3(1.0, 0.98, 0.88);        // White-Hot Core

varying vec3 v_local_pos;
varying vec3 v_world_pos;
varying float v_flicker;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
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

float fbm3(vec2 p) {
	float v = 0.0;
	v += 0.54 * vnoise(p);
	v += 0.30 * vnoise(p * 2.17 + vec2(7.3, 13.1));
	v += 0.16 * vnoise(p * 4.43 + vec2(19.7, 5.9));
	return v;
}

float ember_sparkles(vec2 p, float t, float scale, float density_thresh) {
	vec2 gp = p * scale;
	vec2 cell = floor(gp);
	vec2 f = fract(gp) - 0.5;
	float h = hash21(cell);
	if (h < density_thresh) {
		return 0.0;
	}
	vec2 jitter = (vec2(hash21(cell + vec2(17.3, 4.1)), hash21(cell + vec2(9.2, 23.7))) - 0.5) * 0.56;
	vec2 d = f - jitter;
	float diamond = abs(d.x) + abs(d.y);
	float fleck = 1.0 - smoothstep(0.05, 0.24, diamond);
	float twinkle = pow(0.5 + 0.5 * sin(t * (11.5 + h * 16.0) + h * 62.8318), 4.0);
	return fleck * twinkle;
}

void vertex() {
	v_local_pos = VERTEX;
	float t = TIME * flame_speed;
	// Living organic flame-tongue ripple along the blade & fire-ring fins!
	float phase = VERTEX.x * 4.8 + VERTEX.y * 5.2 + VERTEX.z * 6.4;
	float w1 = sin(phase - t * 2.45);
	float w2 = cos(phase * 1.85 - t * 3.85) * 0.55;
	float w3 = sin(VERTEX.y * 9.0 + VERTEX.z * 7.5 - t * 5.2) * 0.30;
	float disp = (w1 + w2 + w3) * wave_amp;
	VERTEX += NORMAL * disp;
	VERTEX.y += abs(w1) * wave_amp * 0.45;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_flicker = 0.86 + 0.14 * sin(t * 3.2 + phase * 0.65);
}

void fragment() {
	float t = TIME * flame_speed;

	// Use BOTH world & local coordinates so the fire rushes violently along the blade regardless of pose/rotation!
	float along = v_local_pos.x * 1.15 - v_local_pos.z * 1.85 + v_local_pos.y * 0.85;
	float across = v_local_pos.y * 2.4 + v_local_pos.x * 1.35 + v_world_pos.y * 0.55;

	// Swirling domain-warped Hinokami Kagura fire tongues rushing rapidly toward the tip & skyward
	float curl = sin(along * 4.8 - t * 1.95) * 0.34 + cos(along * 9.4 - t * 3.1) * 0.16;
	vec2 fuv = vec2(across + curl, along * 1.05 - t * 1.15);

	float warp = fbm3(fuv * vec2(1.9, 1.25) + vec2(0.0, -t * 0.48));
	float flames = fbm3(fuv * vec2(3.1, 1.85) + vec2(warp * 1.55, -t * 0.85));
	float licks = vnoise(fuv * vec2(6.5, 3.8) + vec2(warp * 2.1, -t * 1.45));

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 1.85);

	// Pure raging fire gradient: dark volcanic ember edge -> crimson -> blazing orange -> solar gold -> white-hot inner flame
	float heat = clamp(flames * 0.68 + licks * 0.32 + (1.0 - fresnel) * 0.24, 0.0, 1.35);
	float b_orange = smoothstep(0.24, 0.54, heat);
	float b_gold = smoothstep(0.50, 0.78, heat);
	float b_white = smoothstep(0.76, 1.04, heat);

	vec3 col = mix(crimson_flame_col, orange_flame_col, b_orange);
	col = mix(col, solar_gold_col, b_gold);
	col = mix(col, white_core_col, b_white);

	// Crisp Demon Slayer crimson rim flash on silhouette edges so flames read vividly over bright green grass!
	col = mix(col, crimson_flame_col * 1.35, fresnel * 0.55);

	// Racing sparkling golden embers along the burning blade!
	vec2 sp_uv = vec2(across * 1.25, along * 1.1 - t * 0.88);
	float sp = ember_sparkles(sp_uv, TIME, 9.0, 0.52) + ember_sparkles(sp_uv + vec2(3.7, 1.9), TIME * 1.3, 14.5, 0.62);

	float boost = mix(0.95, 1.95, b_gold) * v_flicker;
	vec3 hdr_fire = col * boost * (0.58 + 0.42 * pure_flame_mix) * (emission_strength * 0.45);
	vec3 hdr_sparks = white_core_col * sp * sparkle_intensity * 2.2;

	ALBEDO = hdr_fire + hdr_sparks;
}
