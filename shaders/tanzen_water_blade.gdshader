shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

// =============================================================================
// Kami no Kuni: Sengoku Legends 4K — Hero Tanzen Living Water-Breathing Waves
// Modeled after `onijutsu_hinokami_blade.gdshader`: organic rushing 3-octave FBM
// ocean surges, swirling Hokusai white foam crests, glittering droplet glints,
// and seamless transition into boiling crimson Mujin Demon Blood on Ultimate!
// =============================================================================

uniform float flow_speed = 6.0;
uniform float emission_strength = 4.4;
uniform float sparkle_intensity = 2.1;
uniform float wave_amp = 0.036;
uniform float pure_water_mix = 1.0;
uniform float blood_mode : hint_range(0.0, 1.0) = 0.0;
uniform float swing_flare : hint_range(0.0, 2.5) = 0.0;

uniform vec3 deep_ocean_col : source_color = vec3(0.025, 0.14, 0.48);   // Deep Prussian Indigo
uniform vec3 surging_cobalt_col : source_color = vec3(0.06, 0.46, 0.88); // Surging Ocean Cobalt
uniform vec3 turquoise_crest_col : source_color = vec3(0.16, 0.86, 0.98);// Luminous Seafoam Cyan
uniform vec3 white_foam_col : source_color = vec3(0.94, 0.99, 1.00);     // Hokusai Breaking Foam Crest

uniform vec3 blood_dark_col : source_color = vec3(0.24, 0.015, 0.035);
uniform vec3 blood_crimson_col : source_color = vec3(0.84, 0.06, 0.12);
uniform vec3 blood_ember_col : source_color = vec3(1.00, 0.34, 0.22);
uniform vec3 blood_core_col : source_color = vec3(1.00, 0.84, 0.80);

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

float droplet_sparkles(vec2 p, float t, float scale, float density_thresh) {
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
	float twinkle = pow(0.5 + 0.5 * sin(t * (10.5 + h * 15.0) + h * 62.8318), 4.0);
	return fleck * twinkle;
}

void vertex() {
	v_local_pos = VERTEX;
	float t = TIME * flow_speed;
	float phase = VERTEX.x * 4.8 + VERTEX.y * 5.2 + VERTEX.z * 6.4;
	float w1 = sin(phase - t * 2.35);
	float w2 = cos(phase * 1.85 - t * 3.70) * 0.55;
	float w3 = sin(VERTEX.y * 9.0 + VERTEX.z * 7.5 - t * 5.1) * 0.30;
	float amp = wave_amp * (1.0 + swing_flare * 0.85);
	VERTEX += NORMAL * (w1 + w2 + w3) * amp;
	VERTEX.y += abs(w1) * amp * 0.40;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_flicker = 0.86 + 0.14 * sin(t * 3.1 + phase * 0.65);
}

void fragment() {
	float t = TIME * flow_speed;

	// Use 3D position coordinates (NOT stretched quad UV bands!) so churning ocean curls flow organically along the blade!
	float along = v_local_pos.x * 1.15 - v_local_pos.z * 1.85 + v_local_pos.y * 0.85;
	float across = v_local_pos.y * 2.4 + v_local_pos.x * 1.35 + v_world_pos.y * 0.55;

	float curl = sin(along * 4.8 - t * 1.95) * 0.36 + cos(along * 9.2 - t * 3.0) * 0.18;
	vec2 wuv = vec2(across + curl, along * 1.08 - t * 1.10);

	float warp = fbm3(wuv * vec2(1.9, 1.25) + vec2(0.0, -t * 0.48));
	float surges = fbm3(wuv * vec2(3.1, 1.85) + vec2(warp * 1.60, -t * 0.85));
	float ripples = vnoise(wuv * vec2(6.8, 4.1) + vec2(warp * 2.1, -t * 1.45));

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 1.85);

	float energy = clamp(surges * 0.66 + ripples * 0.34 + (1.0 - fresnel) * 0.22, 0.0, 1.35);
	float b_cobalt = smoothstep(0.24, 0.54, energy);
	float b_cyan = smoothstep(0.50, 0.78, energy);
	float b_foam = smoothstep(0.75, 1.02, energy);

	vec3 water_col = mix(deep_ocean_col, surging_cobalt_col, b_cobalt);
	water_col = mix(water_col, turquoise_crest_col, b_cyan);
	water_col = mix(water_col, white_foam_col, b_foam);
	water_col = mix(water_col, surging_cobalt_col * 1.35, fresnel * 0.45);

	vec3 blood_col = mix(blood_dark_col, blood_crimson_col, b_cobalt);
	blood_col = mix(blood_col, blood_ember_col, b_cyan);
	blood_col = mix(blood_col, blood_core_col, b_foam);
	blood_col = mix(blood_col, blood_crimson_col * 1.35, fresnel * 0.45);

	vec3 col = mix(water_col, blood_col, blood_mode);

	// Sparkling flying water droplets / foam spray glints along the churning crests!
	vec2 sp_uv = vec2(across * 1.25, along * 1.15 - t * 0.88);
	float sp = droplet_sparkles(sp_uv, TIME, 9.2, 0.50) + droplet_sparkles(sp_uv + vec2(3.7, 1.9), TIME * 1.3, 14.5, 0.60);
	vec3 glint_col = mix(white_foam_col, blood_core_col, blood_mode);

	float boost = mix(0.95, 1.90, b_cyan) * (1.0 + swing_flare * 0.75) * v_flicker;
	vec3 hdr_water = col * boost * (0.58 + 0.42 * pure_water_mix) * (emission_strength * 0.45);
	vec3 hdr_sparks = glint_col * sp * sparkle_intensity * 2.1;

	ALBEDO = hdr_water + hdr_sparks;
}
